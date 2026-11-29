<#
  Лаб. 10, частина 3: Secrets для ручного розгортання. Значення передаються лише командами kubectl
  і НЕ потрапляють у YAML-файли репозиторію. Повторний запуск безпечний (dry-run + apply оновлює Secret).

  Запуск з кореня репозиторію (PowerShell):
    powershell -ExecutionPolicy Bypass -File deploy\k8s\create-secrets.ps1
  Власні значення:
    ... -SqlPassword "..." -RabbitPassword "..." -JwtSecret "<ключ підпису JWT з Лаб. 09>"
#>
param(
    [string]$SqlPassword = "Sql!K8s2026Pass",
    [string]$RabbitUser = "cosmetics",
    [string]$RabbitPassword = "RabbitK8s2026",
    [string]$JwtSecret = ""
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($JwtSecret)) {
    # Випадковий ключ HMAC-SHA256 (48 символів); той самий ключ отримують gateway і catalog-api
    $JwtSecret = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 48 | ForEach-Object { [char]$_ })
}

$CatalogDb = "Server=sql,1433;Database=CosmeticsCatalogEfDb;User ID=sa;Password=$SqlPassword;TrustServerCertificate=True;Encrypt=False"
$Messaging = "amqp://${RabbitUser}:${RabbitPassword}@rabbitmq:5672"

function Set-Secret([string]$Name, [string[]]$Literals) {
    $arguments = @("create", "secret", "generic", $Name) + ($Literals | ForEach-Object { "--from-literal=$_" }) + @("--dry-run=client", "-o", "yaml")
    $yaml = & kubectl @arguments
    if ($LASTEXITCODE -ne 0) { throw "kubectl create secret $Name failed" }
    $yaml | kubectl apply -f -
    if ($LASTEXITCODE -ne 0) { throw "kubectl apply secret $Name failed" }
}

Set-Secret "sql-secrets" @("MSSQL_SA_PASSWORD=$SqlPassword")
Set-Secret "rabbitmq-secrets" @("RABBITMQ_DEFAULT_USER=$RabbitUser", "RABBITMQ_DEFAULT_PASS=$RabbitPassword")
Set-Secret "catalog-secrets" @("ConnectionStrings__CatalogDb=$CatalogDb", "ConnectionStrings__messaging=$Messaging", "Jwt__SecretKey=$JwtSecret")
Set-Secret "gateway-secrets" @("Jwt__SecretKey=$JwtSecret")

Write-Host "Secrets created: sql-secrets, rabbitmq-secrets, catalog-secrets, gateway-secrets" -ForegroundColor Green
