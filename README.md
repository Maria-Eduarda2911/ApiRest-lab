<div align="center">

# 🔐 Ataques a APIs REST
### Laboratório Prático

**Segurança da Informação · IFPE Campus Paulista · 2026.2**

Duas APIs Flask lado a lado: uma **vulnerável** e outra **segura**.

</div>

> [!WARNING]
> Execute **somente em ambiente controlado e isolado**. Usuários, dados e vulnerabilidades são fictícios. Não use os ataques, senhas ou configurações vulneráveis em sistemas reais.

---

## 📑 Sumário

1. [Visão geral](#-1-visão-geral)
2. [Início rápido](#-2-início-rápido)
3. [Testes automáticos](#-3-testes-automáticos)
4. [Endpoints](#-4-endpoints)
5. [Praticando as requisições](#-5-praticando-as-requisições)
6. [Executando os ataques](#-6-executando-os-ataques)
7. [Execução sem Docker](#-7-execução-sem-docker)
8. [Usuários de teste](#-8-usuários-de-teste)
9. [OWASP e contramedidas](#-9-owasp-e-contramedidas)
10. [Estrutura do projeto](#-10-estrutura-do-projeto)

---

## 🧭 1. Visão geral

| API | Endereço | Comportamento |
|-----|----------|---------------|
| 🔴 **Vulnerável** | `http://localhost:5000` | Contém falhas OWASP para demonstração |
| 🟢 **Segura** | `http://localhost:5001` | Aplica contramedidas para as mesmas falhas |

```mermaid
flowchart LR
    A[💻 Seu computador<br>requisições e ataques] --> B[🔴 API vulnerável<br>porta 5000]
    A --> C[🟢 API segura<br>porta 5001]
```

**Roteiro sugerido:** subir o ambiente → testar → fazer login → atacar a API vulnerável → repetir na segura → comparar os resultados.

---

## 🚀 2. Início rápido

Todos os comandos devem ser executados **na raiz do projeto**.

### Instalar dependências e subir os containers

<table>
<tr>
<th width="50%">🐧 Bash (Linux, macOS, Git Bash)</th>
<th width="50%">🪟 PowerShell (Windows)</th>
</tr>
<tr>
<td valign="top">

```bash
chmod +x scripts/install-dependencies.sh
./scripts/install-dependencies.sh
```

</td>
<td valign="top">

```powershell
py -m pip install -r requirements.txt
docker compose up --build -d
```

</td>
</tr>
</table>

O script Bash verifica o Docker, instala o `requirements.txt` e inicia os containers.

### Comandos do Docker (iguais nos dois terminais)

| Ação | Comando |
|------|---------|
| ▶️ Subir as APIs | `docker compose up --build -d` |
| 🔎 Ver o estado | `docker compose ps` |
| 📜 Ver os logs | `docker compose logs --tail=50` |
| ⏹️ Parar e remover | `docker compose down` |

---

## ✅ 3. Testes automáticos

Os scripts verificam `/api/health`, o login e um GET protegido nas duas APIs.

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
chmod +x scripts/test-docker.sh
./scripts/test-docker.sh
```

</td>
<td valign="top">

```powershell
.\scripts\test-docker.ps1
```

</td>
</tr>
</table>

> [!TIP]
> Se o PowerShell bloquear a execução de scripts, libere apenas para a janela atual:
> `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`

---

## 📚 4. Endpoints

Use a porta `5000` (vulnerável) ou `5001` (segura).

| Método | Endpoint | Token? | Finalidade |
|:------:|----------|:------:|------------|
| `GET` | `/api/health` | — | Verifica se a API está ativa |
| `POST` | `/api/register` | — | Cadastra um usuário |
| `POST` | `/api/login` | — | Autentica e retorna um JWT |
| `GET` | `/api/users/{id}` | 🔑 | Consulta um usuário |
| `PUT` | `/api/users/{id}` | 🔑 | Atualiza campos do usuário |
| `GET` | `/api/posts/{id}` | 🔑 | Consulta um post |
| `GET` | `/api/admin/users` | 🔑 | Lista usuários (função administrativa) |

---

## 🧪 5. Praticando as requisições

Siga os passos **na ordem e no mesmo terminal**, pois o token do login é reutilizado.

### Passo 1: Health check

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
curl http://localhost:5000/api/health

curl http://localhost:5001/api/health
```

</td>
<td valign="top">

```powershell
Invoke-RestMethod `
  -Uri "http://localhost:5000/api/health"

Invoke-RestMethod `
  -Uri "http://localhost:5001/api/health"
```

</td>
</tr>
</table>

### Passo 2: Login na API vulnerável 🔴

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
TOKEN=$(curl -s -X POST \
  http://localhost:5000/api/login \
  -H "Content-Type: application/json" \
  -d '{"username":"bob","password":"123456"}' \
  | sed -n 's/.*"token" *: *"\([^"]*\)".*/\1/p')

echo "$TOKEN"
```

</td>
<td valign="top">

```powershell
$body = @{
  username = "bob"
  password = "123456"
} | ConvertTo-Json

$login = Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5000/api/login" `
  -ContentType "application/json" `
  -Body $body

$headers = @{
  Authorization = "Bearer $($login.token)"
}
```

</td>
</tr>
</table>

### Passo 3: Login na API segura 🟢

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
SECURE_TOKEN=$(curl -s -X POST \
  http://localhost:5001/api/login \
  -H "Content-Type: application/json" \
  -d '{"username":"bob","password":"UmaSenhaBemMaisForte!9"}' \
  | sed -n 's/.*"token" *: *"\([^"]*\)".*/\1/p')

echo "$SECURE_TOKEN"
```

</td>
<td valign="top">

```powershell
$secureBody = @{
  username = "bob"
  password = "UmaSenhaBemMaisForte!9"
} | ConvertTo-Json

$secureLogin = Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5001/api/login" `
  -ContentType "application/json" `
  -Body $secureBody

$secureHeaders = @{
  Authorization = "Bearer $($secureLogin.token)"
}
```

</td>
</tr>
</table>

### Passo 4: GET protegido na API vulnerável 🔴

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
BASE="http://localhost:5000"
AUTH="Authorization: Bearer $TOKEN"

curl -H "$AUTH" "$BASE/api/users/1"

curl -H "$AUTH" "$BASE/api/posts/1"

curl -H "$AUTH" "$BASE/api/admin/users"
```

</td>
<td valign="top">

```powershell
$base = "http://localhost:5000"


Invoke-RestMethod "$base/api/users/1" -Headers $headers

Invoke-RestMethod "$base/api/posts/1" -Headers $headers

Invoke-RestMethod "$base/api/admin/users" -Headers $headers
```

</td>
</tr>
</table>

### Passo 5: Compare com a API segura 🟢

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
BASE="http://localhost:5001"
AUTH="Authorization: Bearer $SECURE_TOKEN"

curl -i -H "$AUTH" "$BASE/api/users/1"

curl -i -H "$AUTH" "$BASE/api/admin/users"
```

</td>
<td valign="top">

```powershell
$base = "http://localhost:5001"


Invoke-RestMethod "$base/api/users/1" -Headers $secureHeaders

Invoke-RestMethod "$base/api/admin/users" -Headers $secureHeaders
```

</td>
</tr>
</table>

> [!NOTE]
> `bob` é um usuário comum. Na API segura, o acesso a dados de outra pessoa ou à rota administrativa deve ser **negado**. O PowerShell mostra essa negação como um erro.

### Passo 6: Cadastro de usuário

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
curl -X POST http://localhost:5000/api/register \
  -H "Content-Type: application/json" \
  -d '{
    "username": "novo_usuario",
    "password": "SenhaTeste123!",
    "email": "novo_usuario@example.test"
  }'
```

</td>
<td valign="top">

```powershell
$registerBody = @{
  username = "novo_usuario"
  password = "SenhaTeste123!"
  email    = "novo_usuario@example.test"
} | ConvertTo-Json

Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5000/api/register" `
  -ContentType "application/json" `
  -Body $registerBody
```

</td>
</tr>
</table>

### Passo 7: Atualização de usuário (PUT)

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

```bash
curl -X PUT http://localhost:5000/api/users/2 \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"email":"bob-atualizado@example.test"}'
```

</td>
<td valign="top">

```powershell
$putBody = @{
  email = "bob-atualizado@example.test"
} | ConvertTo-Json

Invoke-RestMethod -Method Put `
  -Uri "http://localhost:5000/api/users/2" `
  -ContentType "application/json" `
  -Headers $headers `
  -Body $putBody
```

</td>
</tr>
</table>

---

## ⚔️ 6. Executando os ataques

Os ataques rodam no seu computador e usam as portas publicadas pelos containers.

<table>
<tr>
<th width="50%">🐧 Bash</th>
<th width="50%">🪟 PowerShell</th>
</tr>
<tr>
<td valign="top">

**Menu interativo**

```bash
chmod +x scripts/run-attacks-docker.sh
./scripts/run-attacks-docker.sh
```

**Execução direta**

```bash
./scripts/run-attacks-docker.sh vulneravel
./scripts/run-attacks-docker.sh segura
./scripts/run-attacks-docker.sh all
```

</td>
<td valign="top">

**Menu interativo**

```powershell
.\scripts\run-attacks-docker.ps1
```

**Opções do menu**

- API vulnerável
- API segura
- Ambas
- Sair

</td>
</tr>
</table>

### Os quatro ataques

| # | Script (`api-local/attacks/`) | Vulnerabilidade |
|:-:|-------------------------------|-----------------|
| 1 | `01_bola_idor.py` | BOLA / IDOR |
| 2 | `02_broken_auth_bruteforce.py` | Broken Authentication |
| 3 | `03_mass_assignment_privesc.py` | Excessive Data Exposure / Mass Assignment |
| 4 | `04_broken_function_level_auth.py` | Broken Function Level Authorization |

---

## 🖥️ 7. Execução sem Docker

O script interativo inicia as duas APIs diretamente em `127.0.0.1`. No Windows, use o **Git Bash**.

```bash
chmod +x api-local/local-script.sh
./api-local/local-script.sh
```

| API | Endereço local |
|-----|----------------|
| 🔴 Vulnerável | `http://127.0.0.1:5000` |
| 🟢 Segura | `http://127.0.0.1:5001` |

---

## 👥 8. Usuários de teste

| Usuário | Papel | Senha na API vulnerável 🔴 | Senha na API segura 🟢 |
|---------|-------|----------------------------|------------------------|
| `alice` | comum | `SenhaForte123!` | `SenhaForte123!` |
| `bob` | comum | `123456` | `UmaSenhaBemMaisForte!9` |
| `admin` | administrador | `AdminSecreto2026!` | `AdminSecreto2026!` |

---

## 🛡️ 9. OWASP e contramedidas

| OWASP | 🔴 Vulnerabilidade | 🟢 Contramedida |
|-------|-------------------|-----------------|
| **API1:2023** | BOLA / IDOR em perfis e posts | Verificação de propriedade e do papel admin |
| **API2:2023** | Senha fraca e sem *rate limiting* | Senha forte, JWT curto e limite de login |
| **API3:2023** | Vazamento de campos e *mass assignment* | Serialização e *whitelist* de campos editáveis |
| **API5:2023** | Usuário comum acessa rota administrativa | Verificação obrigatória do papel admin |

---

## 🗂️ 10. Estrutura do projeto

```text
ApiRest-lab/
├── api-local/
│   ├── vulnerable_api/          # 🔴 API vulnerável
│   │   ├── app.py
│   │   ├── init_db.py
│   │   └── vulnblog.db
│   ├── secure_api/              # 🟢 API segura
│   │   ├── app.py
│   │   ├── init_db.py
│   │   └── vulnblog_secure.db
│   ├── attacks/                 # ⚔️ Scripts de ataque
│   │   ├── 01_bola_idor.py
│   │   ├── 02_broken_auth_bruteforce.py
│   │   ├── 03_mass_assignment_privesc.py
│   │   └── 04_broken_function_level_auth.py
│   └── local-script.sh          # Execução sem Docker
├── scripts/                     # Automação (Bash e PowerShell)
│   ├── install-dependencies.sh
│   ├── run-attacks-docker.sh
│   ├── run-attacks-docker.ps1
│   ├── test-docker.sh
│   └── test-docker.ps1
├── docker-compose.yaml
├── Dockerfile
├── requirements.txt
└── README.md
```

---

<div align="center">

🎓 *Material destinado exclusivamente ao aprendizado em ambiente isolado.*

</div>