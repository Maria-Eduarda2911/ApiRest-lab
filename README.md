# Ataques a APIs REST — Laboratório Prático 

**Disciplina:** Segurança da Informação — IFPE Campus Paulista — 2026.2
**Professor:** Paulo Roger
**Tema do projeto:** Ataques a APIs REST (OWASP API Security Top 10)

> ⚠️ **Aviso de uso ético:** este repositório contém uma API **intencionalmente
> vulnerável**, criada apenas para fins didáticos. Toda a atividade deve ser
> executada em ambiente isolado (container / GitHub Codespaces), com dados
> fictícios, sem acesso à internet para os alvos e sem jamais ser apontada
> para sistemas reais ou de terceiros.

---

## 1. Objetivo

Demonstrar, de forma prática e controlada, como falhas comuns de
autorização e autenticação em APIs REST podem ser exploradas, usando como
alvo uma API própria ("VulnBlog API") construída especificamente para este
projeto — nos mesmos moldes de laboratórios conhecidos como **OWASP crAPI**
e **VAmPI**, citados no enunciado da disciplina.

O projeto cobre quatro categorias do **OWASP API Security Top 10 (2023)**:

| Código  | Nome                                             | Onde foi implementada |
|---------|--------------------------------------------------|------------------------|
| API1:2023 | Broken Object Level Authorization (BOLA / IDOR) | `GET/PUT /api/users/<id>`, `GET /api/posts/<id>` |
| API2:2023 | Broken Authentication                          | `/api/login` (segredo fraco, sem rate limit, token de validade longa) |
| API3:2023 | Broken Object Property Level Authorization (Excessive Data Exposure + Mass Assignment) | `GET /api/users/<id>` (vaza `password_hash`/`is_admin`) e `PUT /api/users/<id>` (aceita `is_admin` do cliente) |
| API5:2023 | Broken Function Level Authorization             | `GET /api/admin/users` (usuário comum acessa função administrativa na versão vulnerável) |

---

## 2. Arquitetura do laboratório

```
rest-api-attack-lab/
├── vulnerable_api/      # API com as falhas (porta 5000) — o ALVO
│   ├── app.py
│   └── init_db.py
├── secure_api/          # Mesma API, porém corrigida (porta 5001) — comparação
│   ├── app.py
│   └── init_db.py
├── attacks/             # Scripts Python que exploram cada falha
│   ├── 01_bola_idor.py
│   ├── 02_broken_auth_bruteforce.py
│   ├── 03_mass_assignment_privesc.py
│   └── 04_broken_function_level_auth.py
├── .devcontainer/       # Configuração para rodar em GitHub Codespaces
└── requirements.txt
```

A API simula um mini "blog social": usuários se cadastram, autenticam via
JWT e podem ter posts marcados como privados. É um cenário simples o
suficiente para a turma entender em poucos minutos, mas que reproduz com
fidelidade os erros de autorização mais comuns em APIs reais.

---

## 3. Como executar

### Scripts prontos para Linux, macOS e Git Bash

Instale as dependencias, construa as imagens e suba os Docker Containers:

```bash
chmod +x scripts/install-dependencies.sh scripts/run-attacks-docker.sh
./scripts/install-dependencies.sh
```

Execute os quatro scripts de ataque contra ambas as APIs Docker:

```bash
./scripts/run-attacks-docker.sh all
```

Para executar somente uma versao:

```bash
./scripts/run-attacks-docker.sh vulneravel
./scripts/run-attacks-docker.sh segura
```

No Windows PowerShell, entre na pasta de scripts e execute o menu:

```powershell
cd scripts
.\run-attacks-docker.ps1
```

O PowerShell oferece opcoes para vulneravel, segura, ambas ou sair.

### 3.1 Docker (Docker Desktop ou Docker Engine)

Na raiz do projeto, construa as imagens e inicie as duas APIs:

```bash
docker compose up --build -d
```

- API vulnerável: `http://localhost:5000`
- API segura: `http://localhost:5001`

Confira se os containers estão ativos e veja os logs:

```bash
docker compose ps
docker compose logs --tail=50
```

### Testar os endpoints com GET

Verifique primeiro o estado das APIs; o endpoint de saúde não exige login:

```bash
curl http://localhost:5000/api/health
curl http://localhost:5001/api/health
```

## Dicionario de endpoints para testes manuais

Use as portas `5000` para a API vulneravel e `5001` para a API segura.
Os endpoints marcados com `Token` exigem o campo `Authorization: Bearer <token>`.

<table>
<tr>
<td valign="top">

| Metodo | Endpoint | Token | Teste |
|--------|----------|-------|-------|
| `GET` | `/api/health` | Nao | Health check |
| `POST` | `/api/register` | Nao | Cadastro |
| `POST` | `/api/login` | Nao | Login/JWT |
| `GET` | `/api/users/{id}` | Sim | Perfil |
| `PUT` | `/api/users/{id}` | Sim | Atualizar perfil |
| `GET` | `/api/posts/{id}` | Sim | Consultar post |
| `GET` | `/api/admin/users` | Sim | Funcao administrativa |

</td>
<td valign="top">

| Metodo | Comando no PowerShell |
|--------|-----------------------|
| `GET` | `Invoke-RestMethod -Method Get -Uri "http://localhost:5000/api/health"` |
| `POST` | `Invoke-RestMethod -Method Post -Uri ".../api/login" -Body $loginBody -ContentType "application/json"` |
| `GET` | `Invoke-RestMethod -Method Get -Uri ".../api/users/1" -Headers $headers` |
| `PUT` | `Invoke-RestMethod -Method Put -Uri ".../api/users/2" -Headers $headers -Body $putBody -ContentType "application/json"` |
| `GET` | `Invoke-RestMethod -Method Get -Uri ".../api/posts/1" -Headers $headers` |
| `GET` | `Invoke-RestMethod -Method Get -Uri ".../api/admin/users" -Headers $headers` |

</td>
</tr>
</table>

### Comandos no Windows PowerShell com `Invoke-RestMethod`

Os exemplos abaixo usam a API vulneravel em `http://localhost:5000`.
Troque `5000` por `5001` para usar a API segura.

#### Health check

```powershell
Invoke-RestMethod -Method Get -Uri "http://localhost:5000/api/health"
```

#### Cadastro de usuario

```powershell
$body = @{
    username = "novo_usuario"
    password = "SenhaTeste123!"
    email = "novo_usuario@example.test"
} | ConvertTo-Json

Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5000/api/register" `
  -ContentType "application/json" `
  -Body $body
```

#### Login e obtencao do token

```powershell
$loginBody = @{
    username = "bob"
    password = "123456"
} | ConvertTo-Json

$login = Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5000/api/login" `
  -ContentType "application/json" `
  -Body $loginBody

$headers = @{
    Authorization = "Bearer $($login.token)"
}
```

#### GET: consultar usuario pelo ID

```powershell
Invoke-RestMethod -Method Get `
  -Uri "http://localhost:5000/api/users/1" `
  -Headers $headers
```

#### GET: consultar post pelo ID

```powershell
Invoke-RestMethod -Method Get `
  -Uri "http://localhost:5000/api/posts/1" `
  -Headers $headers
```

#### GET: consultar usuarios pela funcao administrativa

```powershell
Invoke-RestMethod -Method Get `
  -Uri "http://localhost:5000/api/admin/users" `
  -Headers $headers
```

#### PUT: alterar o perfil do usuario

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

#### Chamada da API segura

Para logar na API segura, use a senha forte cadastrada no banco corrigido:

```powershell
$secureLoginBody = @{
    username = "bob"
    password = "UmaSenhaBemMaisForte!9"
} | ConvertTo-Json

$secureLogin = Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5001/api/login" `
  -ContentType "application/json" `
  -Body $secureLoginBody

$secureHeaders = @{
    Authorization = "Bearer $($secureLogin.token)"
}

Invoke-RestMethod -Method Get `
  -Uri "http://localhost:5001/api/users/1" `
  -Headers $secureHeaders
```

### Exemplos GET prontos para usar

Health check:

```bash
curl http://localhost:5000/api/health
curl http://localhost:5001/api/health
```

Obter um token vulneravel:

```bash
curl -X POST http://localhost:5000/api/login \
  -H "Content-Type: application/json" \
  -d '{"username":"bob","password":"123456"}'
```

Usar o token recebido:

```bash
curl -H "Authorization: Bearer SEU_TOKEN" \
  http://localhost:5000/api/users/1

curl -H "Authorization: Bearer SEU_TOKEN" \
  http://localhost:5000/api/posts/1

curl -H "Authorization: Bearer SEU_TOKEN" \
  http://localhost:5000/api/admin/users
```

No PowerShell, armazene o token automaticamente:

```powershell
$login = Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5000/api/login" `
  -ContentType "application/json" `
  -Body '{"username":"bob","password":"123456"}'

$headers = @{ Authorization = "Bearer $($login.token)" }

Invoke-RestMethod -Uri "http://localhost:5000/api/users/1" -Headers $headers
Invoke-RestMethod -Uri "http://localhost:5000/api/posts/1" -Headers $headers
Invoke-RestMethod -Uri "http://localhost:5000/api/admin/users" -Headers $headers
```

### Scripts de ataque (laboratorio)

Os scripts abaixo devem ser executados na raiz do projeto. Use `5000` para
a API vulneravel e `5001` para comparar com a API segura. Os scripts Python
rodam no computador ou Codespaces (fora do Docker), mas acessam as APIs pelos
portas publicadas pelo Docker. Instale as dependencias do projeto antes:

```bash
python3 -m pip install -r requirements.txt
```

No Windows PowerShell:

```powershell
py -m pip install -r requirements.txt
```

Linux/macOS/Git Bash:

```bash
# BOLA / IDOR: enumera perfis e posts privados
API_PORT=5000 API_PASSWORD=123456 python3 attacks/01_bola_idor.py

# Broken Authentication: testa um dicionario pequeno no login
API_PORT=5000 python3 attacks/02_broken_auth_bruteforce.py

# Mass Assignment: tenta transformar bob em administrador
API_PORT=5000 API_PASSWORD=123456 python3 attacks/03_mass_assignment_privesc.py

# BFLA: tenta acessar uma funcao administrativa
API_PORT=5000 API_PASSWORD=123456 python3 attacks/04_broken_function_level_auth.py

# Mesmos testes contra a API segura
API_PORT=5001 API_PASSWORD='UmaSenhaBemMaisForte!9' python3 attacks/01_bola_idor.py
API_PORT=5001 python3 attacks/02_broken_auth_bruteforce.py
API_PORT=5001 API_PASSWORD='UmaSenhaBemMaisForte!9' python3 attacks/03_mass_assignment_privesc.py
API_PORT=5001 API_PASSWORD='UmaSenhaBemMaisForte!9' python3 attacks/04_broken_function_level_auth.py
```

Windows PowerShell:

```powershell
$env:API_PORT = "5000"
$env:API_PASSWORD = "123456"

py attacks/01_bola_idor.py
py attacks/02_broken_auth_bruteforce.py
py attacks/03_mass_assignment_privesc.py
py attacks/04_broken_function_level_auth.py

$env:API_PORT = "5001"
$env:API_PASSWORD = "UmaSenhaBemMaisForte!9"

py attacks/01_bola_idor.py
py attacks/02_broken_auth_bruteforce.py
py attacks/03_mass_assignment_privesc.py
py attacks/04_broken_function_level_auth.py
```

Resposta esperada da API vulnerável:

```json
{"mode":"VULNERABLE","status":"ok"}
```

Para testar um GET protegido na API vulnerável, faça login para obter o token
e use-o no cabeçalho `Authorization`:

```bash
TOKEN=$(curl -s -X POST http://localhost:5000/api/login \
  -H "Content-Type: application/json" \
  -d '{"username":"bob","password":"123456"}' \
  | python3 -c "import json,sys; print(json.load(sys.stdin)['token'])")

curl -i http://localhost:5000/api/users/1 \
  -H "Authorization: Bearer $TOKEN"
```

Para verificar a API segura, use a mesma estrutura e a senha forte definida
no banco corrigido:

```bash
TOKEN=$(curl -s -X POST http://localhost:5001/api/login \
  -H "Content-Type: application/json" \
  -d '{"username":"bob","password":"UmaSenhaBemMaisForte!9"}' \
  | python3 -c "import json,sys; print(json.load(sys.stdin)['token'])")

curl -i http://localhost:5001/api/users/1 \
  -H "Authorization: Bearer $TOKEN"
```

No Windows PowerShell, use variáveis e cabeçalhos neste formato:

```powershell
$body = '{"username":"bob","password":"123456"}'
$response = Invoke-RestMethod -Method Post `
  -Uri "http://localhost:5000/api/login" `
  -ContentType "application/json" `
  -Body $body

Invoke-RestMethod -Method Get `
  -Uri "http://localhost:5000/api/users/1" `
  -Headers @{ Authorization = "Bearer $($response.token)" }
```

Para parar e remover os containers:

```bash
docker compose down
```

Para recriar o laboratório do zero e reinicializar os bancos:

```bash
docker compose down
docker compose up --build -d
```

### Testar o Docker automaticamente

No Windows PowerShell, execute o script de verificacao da raiz do projeto:

```powershell
.\scripts\test-docker.ps1
```

O script inicia os containers, aguarda as APIs ficarem prontas e testa os
endpoints `/api/health`, login e um GET protegido em ambas as versoes.

No Linux, macOS ou GitHub Codespaces, use a versao Bash:

```bash
chmod +x scripts/test-docker.sh
./scripts/test-docker.sh
```

### 3.2 GitHub Codespaces

Para iniciar as duas APIs e escolher ataques por um menu interativo, execute
na raiz do projeto:

```bash
./script.sh
```

Escolha um dos quatro ataques e, em seguida, a API vulnerável ou a segura. O
menu exibe o resultado e mantém os servidores ativos até escolher `0`.
Cada teste recria o banco fictício da API selecionada; os servidores iniciados
por esse script aceitam conexões apenas de `127.0.0.1`.

1. Suba este repositório no GitHub (crie o repo e faça `git push`).
2. No GitHub, clique em **Code → Codespaces → Create codespace on main**.
   O `devcontainer.json` já instala as dependências automaticamente
   (`pip install -r requirements.txt`).
3. Dentro do Codespace, abra um terminal e rode:

```bash
# 1) Popular o banco de dados de teste da API vulnerável
python vulnerable_api/init_db.py

# 2) Subir a API vulnerável (porta 5000)
python vulnerable_api/app.py
```

4. Em **outro terminal** (Codespaces permite abrir vários), rode os ataques:

```bash
python attacks/01_bola_idor.py
python attacks/02_broken_auth_bruteforce.py
python attacks/03_mass_assignment_privesc.py
python attacks/04_broken_function_level_auth.py
```

5. Para comparar com a versão corrigida, pare a API vulnerável e rode:

```bash
python secure_api/init_db.py
python secure_api/app.py   # sobe na porta 5001
```

   Para executar os scripts individualmente contra a API segura, defina
   `API_PORT=5001` e, nos ataques que autenticam `bob`, também
   `API_PASSWORD='UmaSenhaBemMaisForte!9'`. O menu `./script.sh` configura
   esses valores automaticamente.

### Usuários de teste já cadastrados (seed)

| username | senha                | papel  |
|----------|-----------------------|--------|
| alice    | `SenhaForte123!`      | comum  |
| bob      | `123456` *(fraca, de propósito na versão vulnerável)* | comum |
| admin    | `AdminSecreto2026!`   | admin  |

---

## 4. Metodologia

A atividade seguiu as etapas clássicas de um teste de intrusão em escopo
reduzido e autorizado (o próprio ambiente do grupo):

1. **Reconhecimento:** leitura do código-fonte da API (abordagem
   *white-box*, adequada ao contexto didático) para mapear endpoints e
   identificar onde faltam checagens de autorização.
2. **Prova de conceito (PoC):** criação de scripts Python (`requests`)
   que reproduzem cada falha de forma determinística e repetível.
3. **Evidência:** cada script imprime no terminal os dados sensíveis
   obtidos indevidamente (hash de senha, posts privados, escalonamento de
   privilégio), permitindo demonstrar o impacto em sala.
4. **Contramedida:** para cada falha, uma versão corrigida equivalente foi
   implementada em `secure_api/`, e os mesmos scripts de ataque foram
   executados contra ela para comprovar que a exploração deixa de
   funcionar (regressão controlada).

---

## 5. Detalhamento das falhas e dos ataques

### 5.1 BOLA / IDOR (`attacks/01_bola_idor.py`)

**O que acontece:** após autenticar como `bob` (usuário comum), o script
troca o `id` na URL de `/api/users/<id>` e `/api/posts/<id>` de 1 a N. A
API nunca compara o dono do recurso com o usuário do token, então `bob`
consegue ler o perfil completo de `alice` e do `admin`, além de posts
marcados como privados de outras pessoas.

**Impacto:** vazamento de dados pessoais, credenciais internas (no cenário
simulado) e informações confidenciais de terceiros.

### 5.2 Broken Authentication (`attacks/02_broken_auth_bruteforce.py`)

**O que acontece:** o endpoint `/api/login` não tem rate limiting nem
bloqueio de conta. O script tenta uma pequena lista de senhas comuns contra
o usuário `bob`, que usa a senha fraca `123456`, e consegue autenticar em
segundos, sem nenhuma penalidade ou captcha.

**Impacto:** contas com senha fraca podem ser comprometidas por força
bruta ou *credential stuffing* em escala, sem que o atacante seja detido
ou sequer detectado.

### 5.3 Excessive Data Exposure + Mass Assignment (`attacks/03_mass_assignment_privesc.py`)

**O que acontece:** o endpoint `GET /api/users/<id>` devolve o registro
inteiro do banco (incluindo `password_hash` e `is_admin`), e o endpoint
`PUT /api/users/<id>` aceita qualquer campo enviado pelo cliente. O script
mostra `bob` enviando `{"is_admin": 1}` no corpo da requisição e virando
administrador do sistema.

**Impacto:** escalonamento de privilégio completo a partir de uma conta
comum — um dos impactos mais graves possíveis em uma API.

### 5.4 Broken Function Level Authorization (`attacks/04_broken_function_level_auth.py`)

**O que acontece:** `bob`, um usuário comum autenticado, tenta acessar
`GET /api/admin/users`. A API vulnerável valida apenas o token, sem conferir
o papel do usuário. A API segura exige papel de administrador e responde
`403` para `bob`.

**Impacto:** usuários comuns podem executar funções reservadas a
administradores, como consultar a lista de usuários.

---

## 6. Contramedidas aplicadas (ver `secure_api/app.py`)

### Técnicas

- **Autorização por propriedade do recurso (ownership check):** antes de
  retornar ou alterar qualquer recurso, o servidor compara o `user_id` do
  token com o dono do objeto, liberando exceção apenas para quem tem papel
  de `admin`. Resolve o BOLA/IDOR (API1).
- **Whitelist de serialização:** a função `public_user()` define
  explicitamente quais campos podem sair para o cliente (`id`, `username`,
  `email`), nunca `password_hash` ou campos internos. Resolve a exposição
  excessiva de dados (API3).
- **Whitelist de campos editáveis (anti mass assignment):** o `PUT`
  só aceita `username`/`email` de usuários comuns; `is_admin` só pode ser
  alterado por quem já é admin. Resolve o mass assignment (API3).
- **Rate limiting:** `Flask-Limiter` aplica `5 tentativas por minuto` no
  login e um limite geral de requisições por IP, mitigando força bruta e
  *credential stuffing* (API2).
- **Autorização por função:** `/api/admin/users` verifica o papel `is_admin`
  antes de executar a função administrativa, corrigindo a falha API5.
- **Segredo de JWT forte e fora do código:** lido de variável de ambiente
  (`JWT_SECRET`), nunca versionado no repositório.
- **Expiração curta de token:** de 7 dias para 1 hora, reduzindo a janela
  de uso de um token vazado ou roubado.
- **Senhas com política mínima:** exige ao menos 8 caracteres no cadastro
  (em um cenário real, adicionar também verificação contra listas de
  senhas vazadas, ex. *Have I Been Pwned* API).

### Organizacionais

- **Princípio do menor privilégio:** nenhum endpoint deveria, por padrão,
  devolver mais dados do que o estritamente necessário para o caso de uso.
- **Revisão de código focada em autorização:** incluir checklist de
  BOLA/IDOR e mass assignment em *code review* e em pipelines de CI
  (ex. testes automatizados que tentam acessar recursos de outro usuário).
- **Uso do OWASP API Security Top 10 como checklist de design:** adotado
  desde a especificação da API, não apenas como auditoria posterior.
- **Monitoramento e alertas:** registrar tentativas de login malsucedidas
  e padrões de enumeração de IDs (muitas requisições sequenciais a
  `/api/users/<id>`) para detecção de abuso.
- **Gestão de segredos:** segredos de aplicação (como `JWT_SECRET`) devem
  ficar em um cofre de segredos (ex. GitHub Actions secrets, Vault, AWS
  Secrets Manager), nunca no código-fonte.
- **Treinamento da equipe de desenvolvimento** sobre autorização a nível
  de objeto, já que é consistentemente a vulnerabilidade nº1 do OWASP API
  Security Top 10 em aplicações reais.

---

## 7. Ferramentas e tecnologias usadas

- **Python 3.11 + Flask** — implementação das duas versões da API.
- **PyJWT** — geração/validação de tokens JWT.
- **Flask-Limiter** — rate limiting na versão corrigida.
- **SQLite** — banco de dados local, sem dependências externas.
- **requests** — scripts de ataque em Python puro (poderia ser adaptado
  para `curl`/Postman/Burp Suite Community, conforme sugerido no
  enunciado).
- **GitHub Codespaces** — ambiente isolado e padronizado para execução em
  sala de aula, sem necessidade de instalar nada localmente.

---

## 8. Limitações e próximos passos

- O laboratório foi simplificado (SQLite, sem HTTPS) para rodar facilmente
  em Codespaces; em um ambiente real, adicionar TLS, logging estruturado e
  testes automatizados de segurança (ex. `OWASP ZAP`, `schemathesis`) seria
  o próximo passo.
- Não foram exploradas aqui falhas de *Server-Side Request Forgery* (API7)
  ou *Unrestricted Resource Consumption* (API4); ficam como sugestão de
  extensão do projeto.

---

## 9. Autoria

Projeto desenvolvido para a disciplina de Segurança da Informação
(2026.2), como parte da avaliação da 2ª unidade — tema "Ataques a APIs
REST" (OWASP API Security Top 10), seguindo o roteiro proposto pelo
professor Paulo Roger.
