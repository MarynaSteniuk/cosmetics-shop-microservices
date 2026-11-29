<#
  Лаб. 10: тестовий JWT для перевірки /api/products у кластері.
  У кластері немає seed-користувачів Auth Service, тому токен підписується тим самим ключем (HMAC-SHA256),
  що зберігається в Secret gateway-secrets (Лаб. 09: issuer cosmetics-auth, audience cosmetics-platform, роль Admin).

    $token = .\deploy\k8s\new-dev-token.ps1                      # ключ береться з Secret gateway-secrets
    $token = .\deploy\k8s\new-dev-token.ps1 -SecretKey "<ключ>"  # або явно (наприклад, jwt-secret з aspirate)
    curl.exe -i http://localhost:8080/api/products -H "Authorization: Bearer $token"
#>
param(
    [string]$SecretKey = "",
    [string]$Role = "Admin",
    [int]$Minutes = 15,
    [string]$Issuer = "cosmetics-auth",
    [string]$Audience = "cosmetics-platform"
)

$ErrorActionPreference = "Stop"
$utf8 = [Text.Encoding]::UTF8

if ([string]::IsNullOrWhiteSpace($SecretKey)) {
    $encoded = kubectl get secret gateway-secrets -o jsonpath="{.data.Jwt__SecretKey}"
    if ([string]::IsNullOrWhiteSpace($encoded)) { throw "Secret gateway-secrets with key Jwt__SecretKey not found" }
    $SecretKey = $utf8.GetString([Convert]::FromBase64String($encoded))   # Secret лише закодований у Base64
}

function ConvertTo-Base64Url([byte[]]$Bytes) {
    [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$header = '{"alg":"HS256","typ":"JWT"}'
$payload = [ordered]@{
    sub = "k8s-demo-admin"; jti = [guid]::NewGuid().ToString(); unique_name = "k8s-demo"; username = "k8s-demo"
    role = $Role; iss = $Issuer; aud = $Audience; iat = $now; nbf = $now; exp = $now + 60 * $Minutes
} | ConvertTo-Json -Compress

$unsigned = "$(ConvertTo-Base64Url $utf8.GetBytes($header)).$(ConvertTo-Base64Url $utf8.GetBytes($payload))"
$hmac = New-Object System.Security.Cryptography.HMACSHA256 (, $utf8.GetBytes($SecretKey))
$signature = ConvertTo-Base64Url $hmac.ComputeHash($utf8.GetBytes($unsigned))
"$unsigned.$signature"
