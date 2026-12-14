#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

FAIL() {
    echo "Erro: $*" >&2
    exit 1
}

PYTHON=""
if command -v py >/dev/null 2>&1; then
    PYTHON="py"
elif command -v python3 >/dev/null 2>&1; then
    PYTHON="python3"
elif command -v python >/dev/null 2>&1; then
    PYTHON="python"
else
    FAIL "Python nao foi encontrado."
fi

WAIT_API() {
    local url="$1"
    local i
    for i in {1..30}; do
        if curl -fsS "$url/api/health" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done
    return 1
}

RUN_ATTACKS() {
    local target="$1"
    local port="$2"
    local password="$3"
    local service="$4"
    local attack

    echo
    echo "=========================================="
    echo "Target: API $target ($port)"
    echo "=========================================="

    for attack in \
        "01_bola_idor.py" \
        "02_broken_auth_bruteforce.py" \
        "03_mass_assignment_privesc.py" \
        "04_broken_function_level_auth.py"
    do
        docker compose up -d --force-recreate "$service" >/dev/null ||
            FAIL "falha ao recriar o container $service"
        WAIT_API "http://localhost:$port" ||
            FAIL "a API $target nao ficou pronta"

        echo
        echo "Executando $attack"
        API_PORT="$port" API_PASSWORD="$password" \
            "$PYTHON" "api-local/attacks/$attack"
    done
}

TARGET="${1:-}"

if [[ -z "$TARGET" ]]; then
    while true; do
        echo
        echo "Selecione o alvo:"
        echo "  1) API vulneravel"
        echo "  2) API segura"
        echo "  3) Ambas"
        echo "  0) Sair"
        read -r -p "Opcao: " choice

        case "$choice" in
            1) TARGET="vulneravel"; break ;;
            2) TARGET="segura"; break ;;
            3) TARGET="all"; break ;;
            0) echo "Encerrado."; exit 0 ;;
            *) echo "Opcao invalida." ;;
        esac
    done
fi

case "$TARGET" in
    vulneravel|vulnerable)
        RUN_ATTACKS "vulneravel" "5000" "123456" "vampi-vulnerable"
        ;;
    segura|secure)
        RUN_ATTACKS "segura" "5001" "UmaSenhaBemMaisForte!9" "vampi-secure"
        ;;
    all)
        RUN_ATTACKS "vulneravel" "5000" "123456" "vampi-vulnerable"
        RUN_ATTACKS "segura" "5001" "UmaSenhaBemMaisForte!9" "vampi-secure"
        ;;
    *)
        FAIL "use: $0 {all|vulneravel|segura}"
        ;;
esac
