#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

BASE_VULNERABLE="http://localhost:5000"
BASE_SECURE="http://localhost:5001"
RESPONSE_FILE="${TMPDIR:-/tmp}/api-test-response.json"

fail() {
    echo "Erro: $*" >&2
    exit 1
}

test_health() {
    local base_url="$1"
    local name="$2"
    local response

    response="$(curl -fsS "$base_url/api/health")" ||
        fail "$name nao respondeu ao health check"

    echo "$response" | grep -q '"status":"ok"' ||
        fail "$name nao passou no health check"

    echo "OK - $name health"
}

test_login_and_get() {
    local base_url="$1"
    local username="$2"
    local password="$3"
    local name="$4"
    local expect_forbidden="${5:-false}"
    local login_response
    local token
    local http_status

    login_response="$(curl -fsS -X POST "$base_url/api/login" \
        -H "Content-Type: application/json" \
        -d "{\"username\":\"$username\",\"password\":\"$password\"}")" ||
        fail "$name login falhou"

    token="$(printf '%s' "$login_response" |
        sed -n 's/.*"token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"

    [[ -n "$token" ]] ||
        fail "$name nao retornou token"

    http_status="$(curl -sS -o "$RESPONSE_FILE" -w "%{http_code}" \
        "$base_url/api/users/1" \
        -H "Authorization: Bearer $token")"

    if [[ "$expect_forbidden" == "true" ]]; then
        [[ "$http_status" == "403" ]] ||
            fail "$name deveria bloquear o GET protegido com 403"
        echo "OK - $name bloqueou o GET protegido com 403"
    else
        [[ "$http_status" == "200" ]] ||
            fail "$name nao passou no GET protegido"
        echo "OK - $name login e GET protegido"
    fi

    rm -f "$RESPONSE_FILE"
}

echo "Iniciando containers Docker..."
docker compose up --build -d ||
    fail "falha ao iniciar o Docker Compose"

ready=false
for _ in {1..30}; do
    if test_health_quiet="$(
        curl -fsS "$BASE_VULNERABLE/api/health" >/dev/null 2>&1 &&
        curl -fsS "$BASE_SECURE/api/health" >/dev/null 2>&1
    )"; then
        ready=true
        break
    fi
    sleep 2
done

if [[ "$ready" != "true" ]]; then
    docker compose ps
    docker compose logs --tail=50
    fail "as APIs nao ficaram prontas em 60 segundos"
fi

test_health "$BASE_VULNERABLE" "API vulneravel"
test_health "$BASE_SECURE" "API segura"

test_login_and_get \
    "$BASE_VULNERABLE" \
    "bob" \
    "123456" \
    "API vulneravel"

test_login_and_get \
    "$BASE_SECURE" \
    "bob" \
    "UmaSenhaBemMaisForte!9" \
    "API segura" \
    "true"

echo
echo "Teste Docker concluido com sucesso."
