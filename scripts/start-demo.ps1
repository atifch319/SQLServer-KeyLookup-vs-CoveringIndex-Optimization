[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $root

if (-not (Test-Path (Join-Path $root '.env'))) {
    Copy-Item (Join-Path $root '.env.example') (Join-Path $root '.env')
    Write-Host 'Created .env from .env.example. Edit MSSQL_SA_PASSWORD before using this in a shared environment.'
}

Get-Content (Join-Path $root '.env') | ForEach-Object {
    if ($_ -match '^\s*#' -or $_ -match '^\s*$') { return }
    $parts = $_.Split('=', 2)
    if ($parts.Count -eq 2) {
        [Environment]::SetEnvironmentVariable($parts[0].Trim(), $parts[1].Trim(), 'Process')
    }
}

Write-Host 'Starting SQL Server 2025 container...'
docker compose up -d
if ($LASTEXITCODE -ne 0) { throw 'docker compose up failed.' }

$port = if ($env:SQLSERVER_HOST_PORT) { $env:SQLSERVER_HOST_PORT } else { '14335' }
$deadline = (Get-Date).AddMinutes(3)
do {
    Start-Sleep -Seconds 3
    $health = docker inspect keylookup-sqlserver-2025 --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}'
    Write-Host "Container health: $health"
    if ($health -eq 'healthy') { break }
} while ((Get-Date) -lt $deadline)

if ($health -ne 'healthy') { throw 'SQL Server container did not become healthy.' }

sqlcmd -S "localhost,$port" -U sa -P $env:MSSQL_SA_PASSWORD -C -b -Q "SELECT @@VERSION;"
if ($LASTEXITCODE -ne 0) { throw 'SQL Server connectivity check failed.' }

Write-Host "SQL Server 2025 is reachable on localhost,$port."
Write-Host 'Next: .\scripts\run-benchmarks.ps1'
