"""
VulnBlog API - versão VULNERÁVEL (propósito educacional)
---------------------------------------------------------
API REST de um mini "blog social" usada para demonstrar, em laboratório
isolado, falhas do OWASP API Security Top 10 (2023):

  - API1:2023 - Broken Object Level Authorization (BOLA / IDOR)
  - API2:2023 - Broken Authentication (sem rate limiting, segredo fraco)
  - API3:2023 - Broken Object Property Level Authorization
                 (excessive data exposure + mass assignment)

NUNCA use este código em produção ou exposto na internet.
Execute apenas em ambiente isolado (container/Codespace) com dados fictícios.
"""

import datetime
import os
import sqlite3

import jwt
from flask import Flask, g, jsonify, request
from werkzeug.security import check_password_hash, generate_password_hash

app = Flask(__name__)

DB_PATH = os.path.join(os.path.dirname(__file__), "vulnblog.db")

# --- Falha #1 (API2): segredo fraco, fixo no código-fonte -------------------
# Um segredo previsível/curto permite ataques de força bruta offline contra
# o segredo do JWT, além de ficar exposto caso o repositório vaze.
JWT_SECRET = "123456"
JWT_ALGO = "HS256"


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


def make_token(user_id):
    payload = {
        "user_id": user_id,
        # Falha #2 (API2): expiração longa demais + sem renovação/blacklist
        "exp": datetime.datetime.utcnow() + datetime.timedelta(days=7),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGO)


def get_current_user():
    """Decodifica o token, mas (de propósito) não valida nada além da assinatura."""
    auth = request.headers.get("Authorization", "")
    if not auth.startswith("Bearer "):
        return None
    token = auth.split(" ", 1)[1]
    try:
        data = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGO])
        return data.get("user_id")
    except jwt.PyJWTError:
        return None


# ---------------------------------------------------------------------------
# Auth
# ---------------------------------------------------------------------------
@app.post("/api/register")
def register():
    body = request.get_json(force=True) or {}
    username = body.get("username")
    password = body.get("password")
    email = body.get("email", "")
    if not username or not password:
        return jsonify({"error": "username e password são obrigatórios"}), 400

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


# Falha #3 (API2): nenhum rate limiting / bloqueio de conta aqui.
# Isso permite ataque de força bruta / credential stuffing ilimitado.
@app.post("/api/login")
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

    token = make_token(user["id"])
    return jsonify({"token": token})


# ---------------------------------------------------------------------------
# Usuários
# ---------------------------------------------------------------------------
@app.get("/api/users/<int:user_id>")
def get_user(user_id):
    """Falha #4 (API1 - BOLA/IDOR):
    Qualquer usuário autenticado pode consultar o perfil de QUALQUER outro
    usuário apenas trocando o ID na URL — não há checagem de que
    get_current_user() == user_id.

    Falha #5 (API3 - Excessive Data Exposure):
    O endpoint devolve o registro inteiro do banco, incluindo o hash da
    senha e a flag is_admin, que nunca deveriam ir para o cliente.
    """
    caller_id = get_current_user()
    if caller_id is None:
        return jsonify({"error": "não autenticado"}), 401

    db = get_db()
    user = db.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if user is None:
        return jsonify({"error": "usuário não encontrado"}), 404

    # Devolve TODAS as colunas (inclusive password_hash e is_admin) - de propósito.
    return jsonify(dict(user))


@app.put("/api/users/<int:user_id>")
def update_user(user_id):
    """Falha #6 (API1 - BOLA): não verifica se caller_id == user_id.
    Falha #7 (API3 - Mass Assignment): aceita QUALQUER campo enviado pelo
    cliente, inclusive is_admin, permitindo escalonamento de privilégio.
    """
    caller_id = get_current_user()
    if caller_id is None:
        return jsonify({"error": "não autenticado"}), 401

    body = request.get_json(force=True) or {}
    db = get_db()
    user = db.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if user is None:
        return jsonify({"error": "usuário não encontrado"}), 404

    allowed_cols = {"username", "email", "is_admin", "password_hash"}
    updates = {k: v for k, v in body.items() if k in allowed_cols}
    if not updates:
        return jsonify({"error": "nenhum campo válido"}), 400

    set_clause = ", ".join(f"{k} = ?" for k in updates)
    db.execute(
        f"UPDATE users SET {set_clause} WHERE id = ?",
        (*updates.values(), user_id),
    )
    db.commit()
    return jsonify({"message": "usuário atualizado", "campos": list(updates)})


# ---------------------------------------------------------------------------
# Posts privados (para demonstrar IDOR em outro tipo de recurso)
# ---------------------------------------------------------------------------
@app.get("/api/posts/<int:post_id>")
def get_post(post_id):
    """Falha #8 (API1 - BOLA): posts marcados como privados de outro usuário
    são retornados sem qualquer checagem de propriedade."""
    caller_id = get_current_user()
    if caller_id is None:
        return jsonify({"error": "não autenticado"}), 401

    db = get_db()
    post = db.execute("SELECT * FROM posts WHERE id = ?", (post_id,)).fetchone()
    if post is None:
        return jsonify({"error": "post não encontrado"}), 404
    return jsonify(dict(post))


# Falha API5: a rota exige autenticação, mas não confere se o usuário é admin.
@app.get("/api/admin/users")
def list_admin_users():
    if get_current_user() is None:
        return jsonify({"error": "não autenticado"}), 401

    db = get_db()
    users = db.execute("SELECT id, username FROM users ORDER BY id").fetchall()
    return jsonify({"users": [dict(user) for user in users]})


@app.get("/api/health")
def health():
    return jsonify({"status": "ok", "mode": "VULNERABLE"})


if __name__ == "__main__":
    app.run(
        host=os.environ.get("HOST", "0.0.0.0"),
        port=int(os.environ.get("PORT", "5000")),
        debug=False,
    )
