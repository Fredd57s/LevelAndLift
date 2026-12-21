param(
    [string]$MavenCommand,
    [string]$PythonCommand = 'python',
    [switch]$SkipImage,
    [string]$RabbitImage = 'rabbitmq:4-management@sha256:55a4d0c7057da93a9888eaba861745a673c863b6fd161e2bb01f0de4802c1df5'
)
$ErrorActionPreference='Stop'
$windowsHost=[Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
$npmCommand=if ($windowsHost) { 'npm.cmd' } else { 'npm' }
$serviceRoot=Split-Path -Parent $PSScriptRoot
$repoRoot=(Resolve-Path (Join-Path $serviceRoot '../../..')).Path
if (-not $MavenCommand) { $MavenCommand=Join-Path $repoRoot $(if ($windowsHost) {'backend/mvnw.cmd'} else {'backend/mvnw'}) }
$nonce=[guid]::NewGuid().ToString('N').Substring(0,12)
$network="level-notif16-net-$nonce"
$pg="level-notif16-pg-$nonce"
$rabbit="level-notif16-rabbit-$nonce"
$appContainer="level-notif16-app-$nonce"
$image="level-notif16-test:$nonce"
$password=[guid]::NewGuid().ToString('N')
$secret=[guid]::NewGuid().ToString('N')
$containers=@()
$networkCreated=$false
$oldEnvironment=@{}
$opsImage="level-events17-ops:$nonce"
function Assert-Exit([string]$step) { if ($LASTEXITCODE -ne 0) { throw "$step failed with exit code $LASTEXITCODE" } }
function Set-TestEnvironment([string]$key,[string]$value) {
    if (-not $oldEnvironment.ContainsKey($key)) { $oldEnvironment[$key]=[Environment]::GetEnvironmentVariable($key,'Process') }
    [Environment]::SetEnvironmentVariable($key,$value,'Process')
}
function Free-Port {
    $listener=[System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,0)
    $listener.Start()
    try { return $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}
function Wait-Container([string]$name,[string[]]$probe) {
    $deadline=[DateTime]::UtcNow.AddSeconds(180)
    do { & docker exec $name @probe *> $null; if ($LASTEXITCODE -eq 0) { return }; Start-Sleep -Seconds 1 } while ([DateTime]::UtcNow -lt $deadline)
    throw "Test container $name not ready"
}
function Wait-Http([string]$url) {
    $deadline=[DateTime]::UtcNow.AddSeconds(120)
    do { try { if ((Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec 3).StatusCode -eq 200) { return } } catch {}; Start-Sleep -Seconds 1 } while ([DateTime]::UtcNow -lt $deadline)
    throw 'Notification image not ready'
}
Push-Location $serviceRoot
try {
    Set-TestEnvironment NODE_USE_SYSTEM_CA '1'
    & docker info --format '{{.ServerVersion}}'; Assert-Exit 'Docker'
    & $PythonCommand -m venv target/verify-venv; Assert-Exit 'Python venv'
    $python=Join-Path $serviceRoot $(if ($windowsHost) {'target/verify-venv/Scripts/python.exe'} else {'target/verify-venv/bin/python'})
    & $python -m pip install --disable-pip-version-check -r (Join-Path $repoRoot 'backend/services/progress-service/requirements.txt'); Assert-Exit 'Progress dependency installation'
    & $npmCommand ci --no-audit --no-fund; Assert-Exit 'Node dependencies'
    & $npmCommand test; Assert-Exit 'Notification unit tests'
    Push-Location (Join-Path $repoRoot 'backend/services/progress-service')
    try { & $python -m unittest discover -s tests -p 'test_*.py' -v; Assert-Exit 'Progress unit regression' } finally { Pop-Location }
    & docker network create --label "level.notif16-test=$nonce" $network | Out-Null; Assert-Exit 'Test network'; $networkCreated=$true
    $pgPort=Free-Port
    $containers+=$pg
    & docker run -d --name $pg --label "level.notif16-test=$nonce" --network $network -p "127.0.0.1:${pgPort}:5432" -e POSTGRES_DB=notification16_test -e POSTGRES_USER=notification16 -e "POSTGRES_PASSWORD=$password" postgres:16 | Out-Null; Assert-Exit 'Test PostgreSQL'
    $rabbitPort=Free-Port
    $containers+=$rabbit
    & docker run -d --name $rabbit --label "level.notif16-test=$nonce" --network $network -p "127.0.0.1:${rabbitPort}:5672" -e RABBITMQ_DEFAULT_USER=notification16 -e "RABBITMQ_DEFAULT_PASS=$password" -e RABBITMQ_DEFAULT_VHOST=levelandlift $RabbitImage | Out-Null; Assert-Exit 'Test RabbitMQ'
    Wait-Container $pg @('pg_isready','-h','127.0.0.1','-U','notification16','-d','notification16_test')
    Wait-Container $rabbit @('rabbitmq-diagnostics','-q','check_port_listener','5672')
    foreach ($db in @('auth16_test','game16_test','progress16_test')) {
        & docker exec $pg psql -v ON_ERROR_STOP=1 -U notification16 -d notification16_test -c "CREATE DATABASE $db;" | Out-Null; Assert-Exit 'Separate test database'
    }
    $dbUrl="postgresql://notification16:${password}@127.0.0.1:${pgPort}/notification16_test?connect_timeout=2"
    Set-TestEnvironment NOTIF_TEST_DB_URL $dbUrl
    Set-TestEnvironment NOTIFICATION_DATABASE_URL $dbUrl
    foreach ($domain in @('AUTH','GAME','PROGRESS')) {
        $dbName=$domain.ToLower()+'16_test'
        Set-TestEnvironment "NOTIF_TEST_${domain}_DB_URL" "postgresql://notification16:${password}@127.0.0.1:${pgPort}/${dbName}?connect_timeout=2"
    }
    Set-TestEnvironment NOTIF_TEST_PASSWORD $password
    Set-TestEnvironment NOTIF_TEST_TOKEN $secret
    Set-TestEnvironment NOTIFICATION_INTERNAL_TOKEN $secret
    Set-TestEnvironment NOTIF_TEST_PG_CONTAINER $pg
    Set-TestEnvironment NOTIF_TEST_RABBIT_CONTAINER $rabbit
    Set-TestEnvironment RABBITMQ_HOST '127.0.0.1'
    Set-TestEnvironment RABBITMQ_PORT ([string]$rabbitPort)
    Set-TestEnvironment RABBITMQ_USER 'notification16'
    Set-TestEnvironment RABBITMQ_PASSWORD $password
    Set-TestEnvironment RABBITMQ_VHOST 'levelandlift'
    Set-TestEnvironment RABBITMQ_EXCHANGE 'levelandlift.events'
    Set-TestEnvironment NOTIFICATION_MIGRATION_DATABASE_URL $dbUrl
    Set-TestEnvironment NOTIF_TEST_PROGRESS_ROOT (Join-Path $repoRoot 'backend/services/progress-service')
    Set-TestEnvironment NOTIF_TEST_PYTHON $python
    $java=if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME $(if ($windowsHost) {'bin/java.exe'} else {'bin/java'}) } else { (Get-Command java).Source }
    Set-TestEnvironment NOTIF_TEST_JAVA $java
    foreach ($module in @('services/auth-service','services/gamification-service','api-gateway')) {
        & $MavenCommand -f (Join-Path $repoRoot "backend/$module/pom.xml") -B -ntp package; Assert-Exit "Build/tests $module"
    }
    Set-TestEnvironment NOTIF_TEST_AUTH_JAR (Join-Path $repoRoot 'backend/services/auth-service/target/auth-service.jar')
    Set-TestEnvironment NOTIF_TEST_GAME_JAR (Join-Path $repoRoot 'backend/services/gamification-service/target/gamification-service.jar')
    Set-TestEnvironment NOTIF_TEST_GATEWAY_JAR (Join-Path $repoRoot 'backend/api-gateway/target/api-gateway.jar')
    & $npmCommand run test:integration; Assert-Exit 'Real notification integration'
    & docker compose --project-directory $repoRoot --env-file (Join-Path $repoRoot '.env.example') --profile notification --profile progress --profile auth --profile gamification config --quiet; Assert-Exit 'Compose contract'
    & node src/cli.js migrate; Assert-Exit 'Migration CLI'
    if (-not $SkipImage) {
        & docker build --label "level.notif16-test=$nonce" -t $image $serviceRoot; Assert-Exit 'Progress Dockerfile'
        "CREATE ROLE notification16_runtime LOGIN PASSWORD '$password'; GRANT CONNECT ON DATABASE notification16_test TO notification16_runtime; GRANT USAGE ON SCHEMA public TO notification16_runtime; GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA public TO notification16_runtime;" | & docker exec -i $pg psql -v ON_ERROR_STOP=1 -U notification16 -d notification16_test | Out-Null; Assert-Exit 'Restricted runtime role'
        $containers+=$appContainer
        & docker run -d --name $appContainer --label "level.notif16-test=$nonce" --network $network -p '127.0.0.1::8086' -e "NOTIFICATION_DATABASE_URL=postgresql://notification16_runtime:${password}@${pg}:5432/notification16_test" -e "NOTIFICATION_INTERNAL_TOKEN=$secret" -e "RABBITMQ_HOST=$rabbit" -e RABBITMQ_USER=notification16 -e "RABBITMQ_PASSWORD=$password" -e RABBITMQ_VHOST=levelandlift -e NOTIFICATION_REMINDERS_ENABLED=false $image | Out-Null; Assert-Exit 'Notification container'
        $appPort=((& docker port $appContainer 8086/tcp | Select-Object -First 1) -split ':')[-1]; Assert-Exit 'Notification port'
        Wait-Http "http://127.0.0.1:$appPort/health"
        $probeUser=[guid]::NewGuid().ToString()
        & docker exec $appContainer node --input-type=module -e "import {Store} from './src/adapters/postgres.js'; const db=new Store(process.env.NOTIFICATION_DATABASE_URL); await db.withUser('$probeUser',r=>r.preferences()); await db.close();"; Assert-Exit 'Runtime DML write'
        $runtimeUser=& docker exec $appContainer id -u; Assert-Exit 'Container user'
        if ($runtimeUser.Trim() -ne '10001') { throw 'Container must run without root' }
        Write-Host 'PASS: image runs with a DML-only database role and Linux UID 10001.'
    }
    if ($env:EVENTS17_ENABLED -eq 'true' -and -not $SkipImage) {
        & docker build --label "level.notif16-test=$nonce" -t $opsImage (Join-Path $repoRoot 'backend/infrastructure/rabbitmq'); Assert-Exit 'Event operations Dockerfile'
        & docker run --rm --network $network -e "RABBITMQ_HOST=$rabbit" -e RABBITMQ_USER=notification16 -e "RABBITMQ_PASSWORD=$password" -e RABBITMQ_VHOST=levelandlift $opsImage topology apply; Assert-Exit 'Containerized event bootstrap'
        & docker run --rm --network $network -e "RABBITMQ_HOST=$rabbit" -e RABBITMQ_USER=notification16 -e "RABBITMQ_PASSWORD=$password" -e RABBITMQ_VHOST=levelandlift $opsImage stats; Assert-Exit 'Containerized event inspection'
    }
    Write-Host 'PASS: #16 verified with disposable databases/broker and real T13/T14/T15/Gateway.'
} catch {
    $logs=Join-Path $serviceRoot 'target/integration-containers'
    New-Item -ItemType Directory -Force $logs | Out-Null
    foreach ($name in $containers) { & docker logs --tail 120 $name *> (Join-Path $logs "$name.log") }
    throw
} finally {
    foreach ($name in $containers) {
        $owner=& docker inspect --format '{{index .Config.Labels "level.notif16-test"}}' $name 2>$null
        if ($LASTEXITCODE -eq 0 -and $owner -eq $nonce) { & docker rm -f -v $name *> $null }
    }
    if ($networkCreated) { & docker network rm $network *> $null }
    if (-not $SkipImage) {
        $owner=& docker image inspect --format '{{index .Config.Labels "level.notif16-test"}}' $image 2>$null
        if ($LASTEXITCODE -eq 0 -and $owner -eq $nonce) { & docker image rm $image *> $null }
    }
    if ($env:EVENTS17_ENABLED -eq 'true' -and -not $SkipImage) {
        $owner=& docker image inspect --format '{{index .Config.Labels "level.notif16-test"}}' $opsImage 2>$null
        if ($LASTEXITCODE -eq 0 -and $owner -eq $nonce) { & docker image rm $opsImage *> $null }
    }
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
    Pop-Location
}
