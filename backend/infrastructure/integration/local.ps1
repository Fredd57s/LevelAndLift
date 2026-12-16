param(
    [ValidateSet('Start','Stop','Status','Logs')]
    [string]$Action = 'Status'
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
Push-Location -LiteralPath $repo
try {
    if (!(Test-Path -LiteralPath .env.integration)) {
        throw 'Falta .env.integration. Este comando usa las bases de integración ya preparadas.'
    }
    $options = @('--env-file', '.env.integration', '-p', 'levelandlift-integracion',
        '-f', 'compose.yaml', '-f', 'backend/infrastructure/integration/compose.yaml',
        '--profile', 'auth', '--profile', 'training', '--profile', 'gamification',
        '--profile', 'progress', '--profile', 'ai')
    switch ($Action) {
        'Start' { docker compose @options up -d --no-build --wait --wait-timeout 150 }
        'Stop' { docker compose @options stop }
        'Status' { docker compose @options ps }
        'Logs' { docker compose @options logs --tail 50 }
    }
    if ($LASTEXITCODE -ne 0) { throw "Docker Compose terminó con código $LASTEXITCODE" }
} finally {
    Pop-Location
}
