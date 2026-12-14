#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

fail() {
    echo "Erro: $*" >&2
    exit 1
}

echo "[1/3] Verificando Docker..."
command -v docker >/dev/null 2>&1 ||
    fail "Docker nao foi encontrado. Instale o Docker Desktop ou Docker Engine."

docker info >/dev/null 2>&1 ||
    fail "O daemon Docker nao esta ativo."

docker compose version >/dev/null 2>&1 ||
    fail "Docker Compose nao esta disponivel."

echo "[2/3] Instalando dependencias Python..."
PYTHON=""
if command -v py >/dev/null 2>&1; then
    PYTHON="py"
elif command -v python3 >/dev/null 2>&1; then
    PYTHON="python3"
elif command -v python >/dev/null 2>&1; then
    PYTHON="python"
else
    fail "Python nao foi encontrado."
fi

"$PYTHON" -m pip install --user -r requirements.txt ||
    fail "falha ao instalar requirements.txt"

echo "[3/3] Construindo e iniciando os containers..."
docker compose up --build -d

for _ in {1..30}; do
    if curl -fsS http://localhost:5000/api/health >/dev/null 2>&1 &&
       curl -fsS http://localhost:5001/api/health >/dev/null 2>&1; then
        echo
        echo "Instalacao concluida."
        echo "API vulneravel: http://localhost:5000"
        echo "API segura:     http://localhost:5001"
        docker compose ps
        exit 0
    fi
    sleep 2
done

docker compose ps
docker compose logs --tail=50
fail "as APIs nao ficaram prontas em 60 segundos"
