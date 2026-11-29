<#
  Лаб. 10: aspirate шифрує лише рядки підключення та MSSQL_SA_PASSWORD, а решту паролів
  (Redis, RabbitMQ, MongoDB, Keycloak), ключ JWT і змінні *_URI Aspire 13 (mssql://sa:<пароль>@...)
  записує відкритим текстом у configMapGenerator файлів kustomization.yaml.
  Перед комітом цей скрипт замінює такі значення (або пароль усередині URI) на <redacted>.

  Порядок: aspirate generate -> aspirate apply -> перевірка -> цей скрипт -> git commit.
  Для повторного розгортання знову виконайте aspirate generate (папка перезапишеться зі справжніми значеннями).

    powershell -ExecutionPolicy Bypass -File Platform.AppHost\redact-aspirate-secrets.ps1
#>
param([string]$OutputPath = (Join-Path $PSScriptRoot "aspirate-output"))

$ErrorActionPreference = "Stop"
$sensitiveKey = '(?i)(password|passwd|pwd|secret|token|apikey|api_key|_pass$|^connectionstrings__)'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$redacted = 0

Get-ChildItem -Path $OutputPath -Recurse -File | Where-Object { $_.Extension -in ".yaml", ".yml", ".env" } | ForEach-Object {
    $file = $_.FullName
    $changed = $false
    $lines = [IO.File]::ReadAllLines($file) | ForEach-Object {
        $line = $_
        if ($line -match '^(\s*-\s*)([A-Za-z0-9_.\-]+)=(.+)$') {
            $prefix = $Matches[1]; $key = $Matches[2]; $value = $Matches[3]
            if ($key -match $sensitiveKey -and $value -ne '<redacted>') {
                $script:redacted++
                $changed = $true
                return "$prefix$key=<redacted>"
            }

            # Aspire 13 додає змінні *_URI (mssql://sa:<пароль>@sql:14333/...) та рядки з Password=...
            $clean = $value -replace '(://[^:/@\s]*:)[^@\s]+@', '$1<redacted>@'
            $clean = $clean -replace '(?i)((password|pwd)=)[^;]+', '$1<redacted>'
            if ($clean -ne $value) {
                $script:redacted++
                $changed = $true
                return "$prefix$key=$clean"
            }
        }
        $line
    }
    if ($changed) {
        [IO.File]::WriteAllLines($file, [string[]]$lines, $utf8NoBom)
        Write-Host "redacted: $file"
    }
}

Get-ChildItem -Path $OutputPath -Recurse -Force -Filter ".*.secrets" -File | Remove-Item -Force
Write-Host "Done: $redacted value(s) replaced with <redacted>" -ForegroundColor Green
