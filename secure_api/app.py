"""
VulnBlog API - versão CORRIGIDA
---------------------------------
Mesma API do diretório vulnerable_api/, mas com as contramedidas técnicas
aplicadas para cada falha demonstrada:

  1. BOLA/IDOR          -> checagem de propriedade do recurso (ownership)
                           + papel (role) de admin para exceções legítimas.
  2. Broken Authentication -> segredo forte via variável de ambiente,
                           expiração curta do token, rate limiting no login.
  3. Excessive Data Exposure -> serialização explícita (whitelist de campos).
  4. Mass Assignment     -> whitelist de campos editáveis; is_admin nunca
                           é aceito vindo do cliente.

Execute com: python secure_api/app.py
"""

import datetime
import os
import sqlite3

import jwt
from flask import Flask, g, jsonify, request
from flask_limiter import Limiter
from flask_limiter.util import get_remote_address
from werkzeug.security import check_password_hash, generate_password_hash

app = Flask(__name__)

DB_PATH = os.path.join(os.path.dirname(__file__), "vulnblog_secure.db")

# Correção #1: segredo forte, lido do ambiente (nunca hardcoded/versionado).
JWT_SECRET = os.environ.get("JWT_SECRET", os.urandom(32).hex())
JWT_ALGO = "HS256"

# Correção #2: rate limiting global + específico no login, para mitigar
# força bruta e credential stuffing.
limiter = Limiter(get_remote_address, app=app, default_limits=["100 per hour"])


def get_db():
    if "db" not in g:
        g.db = sqlite3.connect(DB_PATH)
        g.db.row_factory = sqlite3.Row
    return g.db


@app.teardown_appcontext
def close_db(exc=None):
    db = g.pop("db", None)
    if db is not None:
        db.close()


def make_token(user_id, is_admin):
    payload = {
        "user_id": user_id,
        "is_admin": bool(is_admin),
        # Correção: expiração curta (1h) em vez de 7 dias.
        "exp": datetime.datetime.utcnow() + datetime.timedelta(hours=1),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGO)


def get_current_claims():
    auth = request.headers.get("Authorization", "")
    if not auth.startswith("Bearer "):
        return None
    token = auth.split(" ", 1)[1]
    try:
        return jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGO])
    except jwt.PyJWTError:
        return None


def public_user(row):
    """Correção #3: whitelist explícita de campos -> nunca vaza password_hash."""
    return {"id": row["id"], "username": row["username"], "email": row["email"]}


# ---------------------------------------------------------------------------
# Auth
# ---------------------------------------------------------------------------
@app.post("/api/register")
@limiter.limit("10 per hour")
def register():
    body = request.get_json(force=True) or {}
    username = body.get("username")
    password = body.get("password")
    email = body.get("email", "")
    if not username or not password:
        return jsonify({"error": "username e password são obrigatórios"}), 400
    if len(password) < 8:
        return jsonify({"error": "senha deve ter ao menos 8 caracteres"}), 400

    db = get_db()
    try:
        db.execute(
            "INSERT INTO users (username, password_hash, email, is_admin) "
            "VALUES (?, ?, ?, 0)",
            (username, generate_password_hash(password), email),
        )
        db.commit()
    except sqlite3.IntegrityError:
        return jsonify({"error": "username já existe"}), 409
    return jsonify({"message": "usuário criado"}), 201


@app.post("/api/login")
@limiter.limit("5 per minute")  # Correção: trava força bruta por IP.
def login():
    body = request.get_json(force=True) or {}
    username = body.get("username")
    password = body.get("password")

    db = get_db()
    user = db.execute(
        "SELECT * FROM users WHERE username = ?", (username,)
    ).fetchone()

    if user is None or not check_password_hash(user["password_hash"], password):
        return jsonify({"error": "credenciais inválidas"}), 401

    token = make_token(user["id"], user["is_admin"])
    return jsonify({"token": token})


# ---------------------------------------------------------------------------
# Usuários
# ---------------------------------------------------------------------------
@app.get("/api/users/<int:user_id>")
def get_user(user_id):
    claims = get_current_claims()
    if claims is None:
        return jsonify({"error": "não autenticado"}), 401

    # Correção #4 (BOLA): só pode ver o próprio perfil, a menos que seja admin.
    if claims["user_id"] != user_id and not claims.get("is_admin"):
        return jsonify({"error": "acesso negado a este recurso"}), 403

    db = get_db()
    user = db.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if user is None:
        return jsonify({"error": "usuário não encontrado"}), 404

    return jsonify(public_user(user))


@app.put("/api/users/<int:user_id>")
def update_user(user_id):
    claims = get_current_claims()
    if claims is None:
        return jsonify({"error": "não autenticado"}), 401

    if claims["user_id"] != user_id and not claims.get("is_admin"):
        return jsonify({"error": "acesso negado a este recurso"}), 403

    body = request.get_json(force=True) or {}

    # Correção #5 (Mass Assignment): whitelist estrita; is_admin e
    # password_hash NUNCA são aceitos diretamente do cliente comum.
    allowed_cols = {"username", "email"}
    if claims.get("is_admin"):
        allowed_cols.add("is_admin")  # só admin pode alterar papéis

    updates = {k: v for k, v in body.items() if k in allowed_cols}
    if not updates:
        return jsonify({"error": "nenhum campo válido/autorizado"}), 400

    db = get_db()
    set_clause = ", ".join(f"{k} = ?" for k in updates)
    db.execute(
        f"UPDATE users SET {set_clause} WHERE id = ?",
        (*updates.values(), user_id),
    )
    db.commit()
    return jsonify({"message": "usuário atualizado", "campos": list(updates)})


# ---------------------------------------------------------------------------
# Posts privados
# ---------------------------------------------------------------------------
@app.get("/api/posts/<int:post_id>")
def get_post(post_id):
    claims = get_current_claims()
    if claims is None:
        return jsonify({"error": "não autenticado"}), 401

    db = get_db()
    post = db.execute("SELECT * FROM posts WHERE id = ?", (post_id,)).fetchone()
    if post is None:
        return jsonify({"error": "post não encontrado"}), 404

    # Correção #6 (BOLA): posts privados só para o dono ou admin.
    if post["is_private"] and post["owner_id"] != claims["user_id"] \
            and not claims.get("is_admin"):
        return jsonify({"error": "acesso negado a este recurso"}), 403

    return jsonify(dict(post))


# Correção API5: somente usuários autenticados com papel de admin podem listar usuários.
@app.get("/api/admin/users")
def list_admin_users():
    claims = get_current_claims()
    if claims is None:
        return jsonify({"error": "não autenticado"}), 401
    if not claims.get("is_admin"):
        return jsonify({"error": "acesso negado a esta função"}), 403

    db = get_db()
    users = db.execute("SELECT id, username FROM users ORDER BY id").fetchall()
    return jsonify({"users": [dict(user) for user in users]})


@app.get("/api/health")
def health():
    return jsonify({"status": "ok", "mode": "SECURE"})


if __name__ == "__main__":
    app.run(
        host=os.environ.get("HOST", "0.0.0.0"),
        port=int(os.environ.get("PORT", "5001")),
        debug=False,
    )
