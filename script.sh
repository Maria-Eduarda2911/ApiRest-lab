#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME_DIR="$(mktemp -d)"
VULNERABLE_PID=""
SECURE_PID=""

cleanup() {
    for pid in "$VULNERABLE_PID" "$SECURE_PID"; do
        if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
        fi
    done
    rm -f "$RUNTIME_DIR/vulnerable.log" "$RUNTIME_DIR/secure.log"
    rmdir "$RUNTIME_DIR" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

stop_api() {
    local pid="$1"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
}

wait_for_api() {
    local url="$1"
    local pid="$2"
    local log="$3"
    for _ in {1..20}; do
        if curl -fsS "$url/api/health" >/dev/null 2>&1; then
            return 0
        fi
        if ! kill -0 "$pid" 2>/dev/null; then
            cat "$log"
            return 1
        fi
        sleep 0.5
    done
    cat "$log"
    return 1
}

if ! command -v python3 >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
    echo "Erro: este script precisa de python3 e curl instalados."
    exit 1
fi

if curl -fsS http://127.0.0.1:5000/api/health >/dev/null 2>&1 \
    || curl -fsS http://127.0.0.1:5001/api/health >/dev/null 2>&1; then
    echo "Erro: a porta 5000 ou 5001 já está em uso por uma API."
    echo "Encerre os servidores existentes antes de executar este script."
    exit 1
fi

python3 "$ROOT_DIR/vulnerable_api/init_db.py"
python3 "$ROOT_DIR/secure_api/init_db.py"

HOST=127.0.0.1 python3 "$ROOT_DIR/vulnerable_api/app.py" \
    >"$RUNTIME_DIR/vulnerable.log" 2>&1 &
VULNERABLE_PID=$!

HOST=127.0.0.1 JWT_SECRET="local-lab-only-secret-not-for-production" \
    python3 "$ROOT_DIR/secure_api/app.py" \
    >"$RUNTIME_DIR/secure.log" 2>&1 &
SECURE_PID=$!

ready=0
for _ in {1..20}; do
    if curl -fsS http://127.0.0.1:5000/api/health >/dev/null 2>&1 \
        && curl -fsS http://127.0.0.1:5001/api/health >/dev/null 2>&1; then
        ready=1
        break
    fi
    if ! kill -0 "$VULNERABLE_PID" 2>/dev/null \
        || ! kill -0 "$SECURE_PID" 2>/dev/null; then
        break
    fi
    sleep 0.5
done

if [[ "$ready" -ne 1 ]]; then
    echo "Erro: não foi possível iniciar as duas APIs."
    echo "--- API vulnerável ---"
    cat "$RUNTIME_DIR/vulnerable.log"
    echo "--- API segura ---"
    cat "$RUNTIME_DIR/secure.log"
    exit 1
fi

echo
echo "APIs locais iniciadas:"
echo "  1) Vulnerável: http://127.0.0.1:5000"
echo "  2) Segura:     http://127.0.0.1:5001"
echo "Os ataques deste menu só podem acessar essas APIs locais."

while true; do
    echo
    echo "Escolha um ataque:"
    echo "  1) BOLA / IDOR — leitura de perfis e posts"
    echo "  2) Autenticação fraca — tentativas de senha"
    echo "  3) Mass assignment — tentativa de virar administrador"
    echo "  4) BFLA — acesso de usuário comum a função administrativa"
    echo "  0) Sair"
    read -r -p "Opção: " attack

    case "$attack" in
        0)
            break
            ;;
        1|2|3|4)
            ;;
        *)
            echo "Opção inválida."
            continue
            ;;
    esac

    echo
    echo "Escolha a API de teste:"
    echo "  1) Vulnerável"
    echo "  2) Segura (para comparar as proteções)"
    read -r -p "API: " target

    case "$target" in
        1)
            export API_PORT=5000
            export API_PASSWORD=123456
            target_name="vulnerável"
            stop_api "$VULNERABLE_PID"
            python3 "$ROOT_DIR/vulnerable_api/init_db.py"
            HOST=127.0.0.1 python3 "$ROOT_DIR/vulnerable_api/app.py" \
                >"$RUNTIME_DIR/vulnerable.log" 2>&1 &
            VULNERABLE_PID=$!
            if ! wait_for_api "http://127.0.0.1:5000" "$VULNERABLE_PID" \
                "$RUNTIME_DIR/vulnerable.log"; then
                echo "Erro: não foi possível reiniciar a API vulnerável."
                exit 1
            fi
            ;;
        2)
            export API_PORT=5001
            export API_PASSWORD='UmaSenhaBemMaisForte!9'
            target_name="segura"
            stop_api "$SECURE_PID"
            python3 "$ROOT_DIR/secure_api/init_db.py"
            HOST=127.0.0.1 JWT_SECRET="local-lab-only-secret-not-for-production" \
                python3 "$ROOT_DIR/secure_api/app.py" \
                >"$RUNTIME_DIR/secure.log" 2>&1 &
            SECURE_PID=$!
            if ! wait_for_api "http://127.0.0.1:5001" "$SECURE_PID" \
                "$RUNTIME_DIR/secure.log"; then
                echo "Erro: não foi possível reiniciar a API segura."
                exit 1
            fi
            ;;
        *)
            echo "Opção inválida; voltando ao menu."
            continue
            ;;
    esac

    case "$attack" in
        1) attack_script="01_bola_idor.py" ;;
        2) attack_script="02_broken_auth_bruteforce.py" ;;
        3) attack_script="03_mass_assignment_privesc.py" ;;
        4) attack_script="04_broken_function_level_auth.py" ;;
    esac

    echo
    echo "Banco de teste da API $target_name reiniciado; alterações anteriores serão perdidas."
    echo "Executando o teste na API $target_name..."
    python3 "$ROOT_DIR/attacks/$attack_script"
done

echo "Encerrando as APIs locais..."
