param(
    [Parameter(Mandatory = $false)]
    [string]$Token = $env:SONAR_TOKEN,

    [Parameter(Mandatory = $false)]
    [switch]$StartOnly,

    [Parameter(Mandatory = $false)]
    [switch]$SaveToken
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot

Set-Location $Root

Write-Host "Levantando SonarQube en http://localhost:9000 ..."
docker compose up -d sonarqube

if ($StartOnly) {
    Write-Host "SonarQube queda arrancando."
    exit 0
}

# If no token was provided and process env is empty, try user-level env var.
if ([string]::IsNullOrWhiteSpace($Token)) {
    $Token = [Environment]::GetEnvironmentVariable("SONAR_TOKEN", "User")
}

# Ask interactively only as a last resort.
if ([string]::IsNullOrWhiteSpace($Token)) {
    $secureToken = Read-Host "Ingresa tu SONAR_TOKEN" -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureToken)
    try {
        $Token = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

if ([string]::IsNullOrWhiteSpace($Token)) {
    Write-Host "No se recibió token. Analisis cancelado."
    exit 1
}

if ($SaveToken) {
    [Environment]::SetEnvironmentVariable("SONAR_TOKEN", $Token, "User")
    Write-Host "Token guardado en variable de entorno de usuario SONAR_TOKEN."
}

$env:SONAR_TOKEN = $Token

Write-Host "Ejecutando analisis con sonar-scanner-cli ..."
docker compose --profile scan run --rm sonar-scanner

Write-Host ""
Write-Host "Analisis enviado. Revisa http://localhost:9000/dashboard?id=projecto-seguridad"
