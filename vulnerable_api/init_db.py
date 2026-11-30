"""Cria e popula o banco vulnblog.db com dados de TESTE (fictícios)."""
import os
import sqlite3

from werkzeug.security import generate_password_hash

DB_PATH = os.path.join(os.path.dirname(__file__), "vulnblog.db")

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    username TEXT UNIQUE NOT NULL,
    password_hash TEXT NOT NULL,
    email TEXT,
    is_admin INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS posts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner_id INTEGER NOT NULL,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    is_private INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (owner_id) REFERENCES users(id)
);
"""

SEED_USERS = [
    ("alice", "SenhaForte123!", "alice@example.test", 0),
    ("bob", "123456", "bob@example.test", 0),         # senha fraca, de propósito
    ("admin", "AdminSecreto2026!", "admin@example.test", 1),
]

SEED_POSTS = [
    (1, "Diário de viagem", "Fui para a praia com a família.", 0),
    (1, "Segredo", "Minha senha do banco é 1234 (NUNCA faça isso de verdade).", 1),
    (2, "Notas pessoais", "Lembrar de pagar o boleto dia 10.", 1),
    (3, "Painel interno", "Credenciais de produção: trocar antes do deploy.", 1),
]


def main():
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)

    conn = sqlite3.connect(DB_PATH)
    conn.executescript(SCHEMA)

    for username, password, email, is_admin in SEED_USERS:
        conn.execute(
            "INSERT INTO users (username, password_hash, email, is_admin) "
            "VALUES (?, ?, ?, ?)",
            (username, generate_password_hash(password), email, is_admin),
        )

    for owner_id, title, content, is_private in SEED_POSTS:
        conn.execute(
            "INSERT INTO posts (owner_id, title, content, is_private) "
            "VALUES (?, ?, ?, ?)",
            (owner_id, title, content, is_private),
        )

    conn.commit()
    conn.close()
    print(f"Banco criado em {DB_PATH} com {len(SEED_USERS)} usuários e "
          f"{len(SEED_POSTS)} posts (credenciais de teste, não usar em produção).")


if __name__ == "__main__":
    main()
