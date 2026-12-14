$ErrorActionPreference = "Stop"

$baseVulnerable = "http://localhost:5000"
$baseSecure = "http://localhost:5001"

function Test-Health {
    param(
        [Parameter(Mandatory)]
        [string]$BaseUrl,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $response = Invoke-RestMethod -Method Get -Uri "$BaseUrl/api/health"
    if ($response.status -ne "ok") {
        throw "$Name nao passou no health check."
    }

    Write-Host "OK - $Name health: $($response.mode)"
}

function Test-ProtectedGet {
    param(
        [Parameter(Mandatory)]
        [string]$BaseUrl,

        [Parameter(Mandatory)]
        [string]$Username,

        [Parameter(Mandatory)]
        [string]$Password,

        [Parameter(Mandatory)]
        [string]$Name,

        [switch]$ExpectForbidden
    )

    $body = @{
        username = $Username
        password = $Password
    } | ConvertTo-Json

    $login = Invoke-RestMethod -Method Post `
        -Uri "$BaseUrl/api/login" `
        -ContentType "application/json" `
        -Body $body

    if (-not $login.token) {
        throw "$Name login nao retornou token."
    }

    try {
        $user = Invoke-RestMethod -Method Get `
            -Uri "$BaseUrl/api/users/1" `
            -Headers @{ Authorization = "Bearer $($login.token)" }

        if ($ExpectForbidden) {
            throw "$Name deveria bloquear o GET protegido."
        }

        if (-not $user.id) {
            throw "$Name nao retornou o usuario protegido."
        }

        Write-Host "OK - $Name login e GET protegido"
    }
    catch {
        if ($ExpectForbidden) {
            $statusCode = $null
            if ($_.Exception.PSObject.Properties.Name -contains "Response") {
                $statusCode = $_.Exception.Response.StatusCode.value__
            }

            if ($statusCode -eq 403) {
                Write-Host "OK - $Name bloqueou o GET protegido com 403"
                return
            }
        }

        throw
    }
}

Write-Host "Iniciando containers Docker..."
docker compose up --build -d
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao iniciar o Docker Compose."
}

$deadline = (Get-Date).AddSeconds(60)
do {
    $ready = $false
    try {
        Test-Health -BaseUrl $baseVulnerable -Name "API vulneravel"
        Test-Health -BaseUrl $baseSecure -Name "API segura"
        $ready = $true
    }
    catch {
        Start-Sleep -Seconds 2
    }
}
while (-not $ready -and (Get-Date) -lt $deadline)

if (-not $ready) {
    docker compose ps
    docker compose logs --tail=50
    throw "As APIs nao ficaram prontas em 60 segundos."
}

Test-ProtectedGet `
    -BaseUrl $baseVulnerable `
    -Username "bob" `
    -Password "123456" `
    -Name "API vulneravel"

Test-ProtectedGet `
    -BaseUrl $baseSecure `
    -Username "bob" `
    -Password "UmaSenhaBemMaisForte!9" `
    -Name "API segura" `
    -ExpectForbidden

Write-Host ""
Write-Host "Teste Docker concluido com sucesso."
