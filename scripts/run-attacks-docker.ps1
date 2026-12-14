$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$rootDir = if (Test-Path (Join-Path $scriptDir "attacks")) {
    $scriptDir
} else {
    Split-Path -Parent $scriptDir
}
Set-Location $rootDir

$python = $null
foreach ($candidate in @("py", "python", "python3")) {
    $command = Get-Command $candidate -ErrorAction SilentlyContinue
    if ($command) {
        $python = $candidate
        break
    }
}

if (-not $python) {
    throw "Python nao foi encontrado."
}

function Wait-Api {
    param(
        [Parameter(Mandatory)]
        [string]$Url
    )

    for ($i = 0; $i -lt 30; $i++) {
        try {
            Invoke-RestMethod -Method Get -Uri "$Url/api/health" -TimeoutSec 2 | Out-Null
            return
        }
        catch {
            Start-Sleep -Seconds 1
        }
    }

    throw "A API em $Url nao ficou pronta."
}

function Prepare-Target {
    param(
        [Parameter(Mandatory)]
        [ValidateSet("vulneravel", "segura")]
        [string]$Target
    )

    $service = if ($Target -eq "vulneravel") { "vampi-vulnerable" } else { "vampi-secure" }
    docker compose up -d --force-recreate $service
    if ($LASTEXITCODE -ne 0) {
        throw "Falha ao recriar o container $service."
    }

    $port = if ($Target -eq "vulneravel") { "5000" } else { "5001" }
    Wait-Api "http://localhost:$port"
}

function Run-Attacks {
    param(
        [Parameter(Mandatory)]
        [ValidateSet("vulneravel", "segura")]
        [string]$Target
    )

    $port = if ($Target -eq "vulneravel") { "5000" } else { "5001" }
    $password = if ($Target -eq "vulneravel") { "123456" } else { "UmaSenhaBemMaisForte!9" }

    Write-Host ""
    Write-Host "=========================================="
    Write-Host "Target: API $Target ($port)"
    Write-Host "=========================================="

    $attacks = @(
        (Join-Path $rootDir "attacks\01_bola_idor.py"),
        (Join-Path $rootDir "attacks\02_broken_auth_bruteforce.py"),
        (Join-Path $rootDir "attacks\03_mass_assignment_privesc.py"),
        (Join-Path $rootDir "attacks\04_broken_function_level_auth.py")
    )

    foreach ($attack in $attacks) {
        Prepare-Target $Target
        $env:API_PORT = $port
        $env:API_PASSWORD = $password

        & $python $attack
        if ($LASTEXITCODE -ne 0) {
            throw "Falha ao executar $attack."
        }
    }

    Remove-Item Env:API_PORT -ErrorAction SilentlyContinue
    Remove-Item Env:API_PASSWORD -ErrorAction SilentlyContinue
}

while ($true) {
    Write-Host ""
    Write-Host "Selecione o alvo:"
    Write-Host "  1) API vulneravel"
    Write-Host "  2) API segura"
    Write-Host "  3) Ambas"
    Write-Host "  0) Sair"
    $choice = Read-Host "Opcao"

    switch ($choice) {
        "1" { Run-Attacks "vulneravel"; break }
        "2" { Run-Attacks "segura"; break }
        "3" {
            Run-Attacks "vulneravel"
            Run-Attacks "segura"
            break
        }
        "0" { exit 0 }
        default { Write-Host "Opcao invalida." }
    }

    if ($choice -in @("1", "2", "3")) {
        Write-Host ""
        Write-Host "Teste concluido."
    }
}
