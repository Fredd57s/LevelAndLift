#Requires -Version 7.4
param(
    [string]$BuildRoot = (Join-Path $PSScriptRoot '../../..'),
    [ValidateRange(1, 65535)][int]$BackendPort = 18081,
    [switch]$LocalJava,
    [string]$TrustedCaFile,
    [switch]$FlutterSmoke,
    [switch]$Android
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $BuildRoot).Path
$project = 'levelandlift-t12-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
$work = [IO.Directory]::CreateTempSubdirectory("$project-")
$envFile = Join-Path $work.FullName 'compose.env'
$base = Join-Path $root 'compose.yaml'
$integration = Join-Path $root 'backend/infrastructure/integration/compose.yaml'
$composeArgs = @('--project-directory', $root, '--env-file', $envFile, '-p', $project,
    '-f', $base, '-f', $integration, '--profile', 'services')
$services = @('auth', 'training', 'gamification', 'progress', 'ai', 'notifications')
$migrations = @{
    auth = @('services/auth-service/src/main/resources/db/migration')
    training = @('services/training-service/src/main/resources/db/migration',
        'features/athlete-profile/src/main/resources/db/profile')
    gamification = @('services/gamification-service/src/main/resources/db/migration')
    progress = @('services/progress-service/migrations')
    ai = @('services/ai-service/migrations')
    notifications = @('services/notification-service/migrations')
}
$saved = @{}
$started = $false

function Invoke-DeploymentCompose {
    & docker compose @composeArgs @args
    if ($LASTEXITCODE -ne 0) { throw "Docker Compose falló en $($args[0]) con código $LASTEXITCODE." }
}

function Invoke-TestSql([string]$Database, [string]$Command) {
    $Command | docker compose @composeArgs exec -T postgres-test psql -X -At -v ON_ERROR_STOP=1 -U postgres -d $Database
    if ($LASTEXITCODE -ne 0) { throw "Falló la operación SQL en $Database." }
}

function Wait-Deployment([string]$Description, [scriptblock]$Check) {
    $limit = [DateTime]::UtcNow.AddSeconds(55)
    do {
        if (& $Check) { return }
        Start-Sleep -Seconds 1
    } while ([DateTime]::UtcNow -lt $limit)
    throw "No se confirmó $Description."
}

function Get-TestQueues {
    Invoke-DeploymentCompose exec -T rabbitmq rabbitmqctl --quiet list_queues -p levelandlift name messages
}

try {
    $config = @{
        GATEWAY_PORT = $BackendPort; ROUTING_MODE = 'services'; APP_TIME_ZONE = 'America/Guayaquil'
        TEST_POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N')
        RABBITMQ_USER = 'test_runner'; RABBITMQ_PASSWORD = [guid]::NewGuid().ToString('N')
        GAMIFICATION_INTERNAL_TOKEN = [guid]::NewGuid().ToString('N')
        TRAINING_PROFILE_CONTEXT_TOKEN = [guid]::NewGuid().ToString('N')
    }
    $passwords = @{}
    foreach ($service in $services) {
        $database = "level_$service"
        $user = "${database}_app"
        $passwords[$service] = [guid]::NewGuid().ToString('N')
        $prefix = if ($service -eq 'notifications') { 'NOTIFICATION' } else { $service.ToUpperInvariant() }
        if ($service -in @('auth', 'training', 'gamification')) {
            $config["${prefix}_DB_URL"] = "jdbc:postgresql://postgres-test:5432/$database"
            $config["${prefix}_DB_USER"] = $user
            $config["${prefix}_DB_PASSWORD"] = $passwords[$service]
        } else {
            $config["${prefix}_DATABASE_URL"] = "postgresql://${user}:$($passwords[$service])@postgres-test:5432/$database"
        }
    }
    if ($LocalJava) {
        foreach ($key in @('ARTIFACT_SOURCE','AUTH_ARTIFACT_SOURCE','TRAINING_ARTIFACT_SOURCE','GAMIFICATION_ARTIFACT_SOURCE')) {
            $config[$key] = 'local'
        }
    }
    if ($TrustedCaFile) {
        $config['T12_CA_FILE'] = (Resolve-Path -LiteralPath $TrustedCaFile).Path.Replace('\', '/')
        $caOverlay = Join-Path $work.FullName 'compose.ca.yaml'
        @'
services:
  event-topology:
    build:
      secrets: [npm_ca]
  notification-service:
    build:
      secrets: [npm_ca]
  progress-service:
    build:
      secrets: [pip_ca]
  ai-service:
    build:
      secrets: [pip_ca]
secrets:
  pip_ca:
    file: ${T12_CA_FILE}
  npm_ca:
    file: ${T12_CA_FILE}
'@ | Set-Content -LiteralPath $caOverlay -Encoding utf8NoBOM
        $composeArgs += @('-f', $caOverlay)
    }

    $composeText = (Get-Content -LiteralPath @($base, $integration) -Raw) -join [Environment]::NewLine
    $interpolation = [regex]::Matches($composeText, '\$\{([A-Z0-9_]+)')
    $vars = @($interpolation | ForEach-Object { $_.Groups[1].Value }) + @($config.Keys)
    foreach ($key in ($vars | Sort-Object -Unique)) {
        $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
        Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue
    }
    $config.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" } |
        Set-Content -LiteralPath $envFile -Encoding utf8NoBOM

    Invoke-DeploymentCompose config --quiet
    $started = $true
    Invoke-DeploymentCompose build
    Invoke-DeploymentCompose up -d --no-build --wait postgres-test
    $neon = Join-Path $root 'backend/infrastructure/neon'
    Invoke-DeploymentCompose cp (Join-Path $neon 'create.psql') 'postgres-test:/tmp/create.psql'
    Invoke-DeploymentCompose cp (Join-Path $neon 'permissions.psql') 'postgres-test:/tmp/permissions.psql'
    Invoke-DeploymentCompose exec -T -w /tmp postgres-test psql -X -U postgres -f create.psql
    foreach ($service in $services) {
        $database = "level_$service"
        Invoke-TestSql postgres "ALTER ROLE ${database}_app LOGIN PASSWORD '$($passwords[$service])';" | Out-Null
        foreach ($directory in $migrations[$service]) {
            $files = Get-ChildItem -LiteralPath (Join-Path $root "backend/$directory") -Filter 'V*__*.sql' |
                Sort-Object Name
            if (!$files) { throw "Faltan migraciones de $service en $directory." }
            foreach ($file in $files) {
                Invoke-TestSql $database (Get-Content -LiteralPath $file.FullName -Raw) | Out-Null
            }
        }
    }
    $matrix = @'
SELECT count(*) FROM pg_database a CROSS JOIN pg_database b
WHERE a.datname LIKE 'level_%' AND b.datname LIKE 'level_%'
AND has_database_privilege(a.datname || '_app', b.datname, 'CONNECT') <> (a.datname = b.datname);
'@
    if ((Invoke-TestSql postgres $matrix) -ne '0') { throw 'Hay permisos cruzados entre las seis bases.' }
    Write-Output 'OK Seis bases, seis roles y 36 combinaciones de CONNECT verificadas.'

    Invoke-DeploymentCompose up -d --no-build --wait --wait-timeout 180
    Invoke-DeploymentCompose ps -a
    $health = Invoke-RestMethod "http://127.0.0.1:$BackendPort/health" -TimeoutSec 8
    if ($health.status -ne 'UP') { throw 'El Gateway no está disponible.' }

    $checks = @{
        StopNotification = { Invoke-DeploymentCompose stop notification-service }
        CheckQueued = {
            param([guid]$QuestId)
            Wait-Deployment 'el evento pendiente en la cola de Notificaciones' {
                $published = Invoke-TestSql level_training "SELECT count(*) FROM training_outbox WHERE event_type='training.completed' AND payload::jsonb #>> '{data,questId}'='$QuestId' AND published_at IS NOT NULL;"
                $published -eq '1' -and @(Get-TestQueues | Where-Object {
                    $_ -match '^notification-service\.events\s+[1-9]\d*$'
                }).Count -eq 1
            }
        }
        StartNotification = {
            Invoke-DeploymentCompose up -d --no-build --no-deps --wait --wait-timeout 90 notification-service
        }
        Republish = {
            param([guid]$QuestId, [guid]$OwnerId)
            $eventFilter = "event_type='training.completed' AND payload::jsonb #>> '{data,questId}'='$QuestId'"
            $delivery = [guid](Invoke-TestSql level_training "SELECT event_id FROM training_outbox WHERE $eventFilter AND published_at IS NOT NULL;")
            Invoke-TestSql level_training "UPDATE training_outbox SET published_at=NULL, next_attempt_at=now() WHERE event_id='$delivery';" | Out-Null
            Wait-Deployment 'la republicación del evento original' {
                (Invoke-TestSql level_training "SELECT count(*) FROM training_outbox WHERE event_id='$delivery' AND published_at IS NOT NULL;") -eq '1'
            }
            Wait-Deployment 'el drenaje de reentregas en RabbitMQ' {
                @(Get-TestQueues | Where-Object {
                    $_ -match '^(gamification|progress|notification)-service\.events(?:\.(?:retry\.\d+|failed))?\s+[1-9]\d*$'
                }).Count -eq 0
            }
            if ((Invoke-TestSql level_gamification "SELECT count(*) FROM game_rewards WHERE quest_id='$QuestId' AND user_id='$OwnerId';") -ne '1') {
                throw 'La misión debe producir exactamente una recompensa persistida.'
            }
        }
        CheckOllamaOutage = {
            param([string]$Token)
            try {
                [Environment]::SetEnvironmentVariable('OLLAMA_BASE_URL', 'http://127.0.0.1:1', 'Process')
                Invoke-DeploymentCompose up -d --no-deps --no-build --force-recreate ai-service
                $params = @{
                    Uri = "http://127.0.0.1:$BackendPort/api/ai/chat"; Method = 'POST'
                    Body = '{"messages":[{"role":"user","content":"Hola"}]}'
                    Headers = @{ Authorization = "Bearer $Token" }; ContentType = 'application/json'
                    SkipHttpErrorCheck = $true; TimeoutSec = 8
                }
                Wait-Deployment 'el error 503 de Ollama desde el servicio de IA' {
                    try {
                        $reply = Invoke-WebRequest @params
                        $reply.StatusCode -eq 503 -and ($reply.Content | ConvertFrom-Json).message -like 'Ollama*'
                    } catch { $false }
                }
                $missions = @{
                    Uri = "http://127.0.0.1:$BackendPort/api/quests"
                    Headers = @{ Authorization = "Bearer $Token" }
                    TimeoutSec = 8
                }
                $null = Invoke-RestMethod @missions
            } finally {
                Remove-Item -LiteralPath Env:OLLAMA_BASE_URL -ErrorAction SilentlyContinue
                Invoke-DeploymentCompose up -d --no-build --no-deps --force-recreate --wait --wait-timeout 90 ai-service
            }
        }
    }
    & (Join-Path $PSScriptRoot 'smoke.ps1') -BackendPort $BackendPort -DeploymentChecks $checks
    if ($FlutterSmoke) {
        Push-Location -LiteralPath (Join-Path $PSScriptRoot '../../../frontend')
        try {
            flutter test --reporter expanded --dart-define=LEVEL_DEPLOYMENT_SMOKE=true "--dart-define=API_BASE_URL=http://127.0.0.1:$BackendPort/api" test/deployment_smoke_test.dart
            if ($LASTEXITCODE -ne 0) { throw 'Falló la prueba de humo desde Flutter.' }
        } finally {
            Pop-Location
        }
    }
    if ($Android) {
        & (Join-Path $root 'frontend/scripts/iniciar_android_usb.ps1') -BackendPort $BackendPort
    }
} finally {
    try {
        if ($started) { Invoke-DeploymentCompose down --volumes --rmi local }
    } finally {
        foreach ($key in $saved.Keys) {
            if ($null -eq $saved[$key]) {
                Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue
            } else {
                [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process')
            }
        }
        foreach ($file in @($envFile, $caOverlay)) {
            if ($file -and (Test-Path -LiteralPath $file)) { Remove-Item -LiteralPath $file -Force }
        }
        $work.Delete()
    }
}
