param(
    [string]$MavenCommand,
    [switch]$SkipImage,
    [string]$RabbitImage = 'rabbitmq:4-management@sha256:55a4d0c7057da93a9888eaba861745a673c863b6fd161e2bb01f0de4802c1df5'
)
$ErrorActionPreference = 'Stop'
$serviceRoot = Split-Path -Parent $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $serviceRoot '../../..')).Path
if (-not $MavenCommand) { $MavenCommand = Join-Path $repoRoot 'backend/mvnw.cmd' }
$nonce = [guid]::NewGuid().ToString('N').Substring(0,12)
$network = "level-game14-net-$nonce"
$pg = "level-game14-pg-$nonce"
$rabbit = "level-game14-rabbit-$nonce"
$gameContainer = "level-game14-app-$nonce"
$image = "level-game14-test:$nonce"
$password = [guid]::NewGuid().ToString('N')
$containers = @()
$networkCreated = $false
$oldEnvironment = @{}
function Get-FreeTestPort {
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,0)
    $listener.Start()
    try { return $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}
function Assert-Exit([string]$step) { if ($LASTEXITCODE -ne 0) { throw "$step failed with exit code $LASTEXITCODE" } }
function Set-TestEnvironment([string]$key,[string]$value) {
    if (-not $oldEnvironment.ContainsKey($key)) { $oldEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process') }
    [Environment]::SetEnvironmentVariable($key,$value,'Process')
}
function Wait-Container([string]$name,[string[]]$probe) {
    $deadline = [DateTime]::UtcNow.AddSeconds(180)
    do {
        & docker exec $name @probe *> $null
        if ($LASTEXITCODE -eq 0) { return }
        Start-Sleep -Seconds 1
    } while ([DateTime]::UtcNow -lt $deadline)
    throw "Test container $name did not become ready"
}
function Wait-Http([string]$url) {
    $deadline = [DateTime]::UtcNow.AddSeconds(180)
    do {
        try { if ((Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec 3).StatusCode -eq 200) { return } } catch {}
        Start-Sleep -Seconds 1
    } while ([DateTime]::UtcNow -lt $deadline)
    throw 'Gamification image did not become ready'
}
try {
    & docker info --format '{{.ServerVersion}}'; Assert-Exit 'Docker'
    & docker network create --label "level.game14-test=$nonce" $network | Out-Null; Assert-Exit 'Test network'; $networkCreated=$true
    $requestedPgPort = Get-FreeTestPort
    $containers += $pg
    & docker run -d --name $pg --label "level.game14-test=$nonce" --network $network -p "127.0.0.1:${requestedPgPort}:5432" -e POSTGRES_DB=game14_test -e POSTGRES_USER=game14 -e "POSTGRES_PASSWORD=$password" postgres:16 | Out-Null; Assert-Exit 'PostgreSQL'
    $requestedRabbitPort = Get-FreeTestPort
    $containers += $rabbit
    & docker run -d --name $rabbit --label "level.game14-test=$nonce" --network $network -p "127.0.0.1:${requestedRabbitPort}:5672" -e RABBITMQ_DEFAULT_USER=game14 -e "RABBITMQ_DEFAULT_PASS=$password" -e RABBITMQ_DEFAULT_VHOST=levelandlift $RabbitImage | Out-Null; Assert-Exit 'RabbitMQ'
    Wait-Container $pg @('pg_isready','-h','127.0.0.1','-U','game14','-d','game14_test')
    Wait-Container $rabbit @('rabbitmq-diagnostics','-q','check_port_listener','5672')
    $pgPort = ((& docker port $pg 5432/tcp | Select-Object -First 1) -split ':')[-1]; Assert-Exit 'PostgreSQL port'
    $rabbitPort = ((& docker port $rabbit 5672/tcp | Select-Object -First 1) -split ':')[-1]; Assert-Exit 'RabbitMQ port'
    Set-TestEnvironment GAME_TEST_DB_URL "jdbc:postgresql://127.0.0.1:$pgPort/game14_test?connectTimeout=2&socketTimeout=3"
    Set-TestEnvironment GAME_TEST_DB_USER 'game14'
    Set-TestEnvironment GAME_TEST_DB_PASSWORD $password
    Set-TestEnvironment GAME_TEST_PG_CONTAINER $pg
    Set-TestEnvironment GAME_TEST_RABBIT_CONTAINER $rabbit
    Set-TestEnvironment GAME_TEST_RABBIT_PORT $rabbitPort
    Set-TestEnvironment GAME_TEST_RABBIT_USER 'game14'
    Set-TestEnvironment GAME_TEST_RABBIT_PASSWORD $password
    & docker exec $pg psql -U game14 -d game14_test -c 'CREATE DATABASE auth14_test;' | Out-Null; Assert-Exit 'Separate Auth test database'
    Set-TestEnvironment GAME_TEST_AUTH_DB_URL "jdbc:postgresql://127.0.0.1:$pgPort/auth14_test?connectTimeout=2&socketTimeout=3"
    Set-TestEnvironment GAME_TEST_INTERNAL_TOKEN ([guid]::NewGuid().ToString('N'))
    Set-TestEnvironment GAME_TEST_AUTH_JAR (Join-Path $repoRoot 'backend/services/auth-service/target/auth-service.jar')
    Set-TestEnvironment GAME_TEST_GATEWAY_JAR (Join-Path $repoRoot 'backend/api-gateway/target/api-gateway.jar')
    & $MavenCommand -f (Join-Path $repoRoot 'backend/services/auth-service/pom.xml') -B -ntp package; Assert-Exit 'Auth tests/package'
    & $MavenCommand -f (Join-Path $repoRoot 'backend/api-gateway/pom.xml') -B -ntp package; Assert-Exit 'Gateway tests/package'
    & $MavenCommand -f (Join-Path $serviceRoot 'pom.xml') -B -ntp -P integration verify; Assert-Exit 'Gamification unit and integration tests'
    Set-TestEnvironment RABBITMQ_USER 'game14'
    Set-TestEnvironment RABBITMQ_PASSWORD $password
    & docker compose --project-directory $repoRoot --env-file (Join-Path $repoRoot '.env.example') --profile auth --profile gamification config --quiet; Assert-Exit 'Compose contract'
    if (-not $SkipImage) {
        & docker build --build-arg ARTIFACT_SOURCE=local --label "level.game14-test=$nonce" -t $image $serviceRoot; Assert-Exit 'Gamification Dockerfile'
        Set-TestEnvironment GAMIFICATION_DB_URL "jdbc:postgresql://127.0.0.1:$pgPort/game14_test?connectTimeout=2&socketTimeout=3"
        Set-TestEnvironment GAMIFICATION_DB_USER 'game14'
        Set-TestEnvironment GAMIFICATION_DB_PASSWORD $password
        $javaCommand = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin/java.exe' } else { 'java' }
        & $javaCommand -jar (Join-Path $serviceRoot 'target/gamification-service.jar') --spring.profiles.active=migrate; Assert-Exit 'One-shot migration profile'
        "CREATE ROLE game14_runtime LOGIN PASSWORD '$password'; GRANT CONNECT ON DATABASE game14_test TO game14_runtime; GRANT USAGE ON SCHEMA public TO game14_runtime; GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA public TO game14_runtime;" | & docker exec -i $pg psql -v ON_ERROR_STOP=1 -U game14 -d game14_test | Out-Null; Assert-Exit 'Restricted runtime role'
        $containers += $gameContainer
        & docker run -d --name $gameContainer --label "level.game14-test=$nonce" --network $network -p '127.0.0.1::8083' -e "GAMIFICATION_DB_URL=jdbc:postgresql://${pg}:5432/game14_test" -e GAMIFICATION_DB_USER=game14_runtime -e "GAMIFICATION_DB_PASSWORD=$password" -e GAMIFICATION_RUN_MIGRATIONS=false -e "RABBITMQ_HOST=$rabbit" -e RABBITMQ_USER=game14 -e "RABBITMQ_PASSWORD=$password" -e RABBITMQ_VHOST=levelandlift $image | Out-Null; Assert-Exit 'Gamification container'
        $gamePort = ((& docker port $gameContainer 8083/tcp | Select-Object -First 1) -split ':')[-1]; Assert-Exit 'Gamification port'
        Wait-Http "http://127.0.0.1:$gamePort/health"
        $uid = & docker exec $gameContainer id -u; Assert-Exit 'Container user'
        if ($uid.Trim() -ne '10001') { throw 'Gamification image must run without root' }
        Write-Host 'PASS: Docker image is ready with pre-applied migrations, a DML-only database role and a non-root user.'
    }
    Write-Host 'PASS: #14 verification completed using isolated disposable PostgreSQL/RabbitMQ resources.'
} catch {
    $logDirectory = Join-Path $serviceRoot 'target/integration-containers'
    New-Item -ItemType Directory -Force -Path $logDirectory | Out-Null
    foreach ($name in $containers) {
        & docker logs --tail 200 $name *> (Join-Path $logDirectory "$name.log")
    }
    throw
} finally {
    foreach ($name in $containers) {
        $owner = & docker inspect --format '{{index .Config.Labels "level.game14-test"}}' $name 2>$null
        if ($LASTEXITCODE -eq 0 -and $owner -eq $nonce) { & docker rm -f -v $name *> $null }
    }
    if ($networkCreated) { & docker network rm $network *> $null }
    if (-not $SkipImage) {
        $owner = & docker image inspect --format '{{index .Config.Labels "level.game14-test"}}' $image 2>$null
        if ($LASTEXITCODE -eq 0 -and $owner -eq $nonce) { & docker image rm $image *> $null }
    }
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
}
