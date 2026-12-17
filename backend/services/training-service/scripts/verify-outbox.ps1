param(
    [string]$MavenCommand,
    [string[]]$MavenOptions = @()
)

$ErrorActionPreference = 'Stop'
$module = Split-Path -Parent $PSScriptRoot
$repository = (Resolve-Path -LiteralPath (Join-Path $module '../../..')).Path
if (!$MavenCommand) { $MavenCommand = Join-Path $repository 'backend/mvnw.cmd' }

$id = [Guid]::NewGuid().ToString('N').Substring(0, 12)
$password = [Guid]::NewGuid().ToString('N')
$pg = "training-outbox-pg-$id"
$rabbit = "training-outbox-rabbit-$id"
$containers = @()
$previous = @{}

function Assert-TrainingTestCommand([string]$Step) {
    if ($LASTEXITCODE -ne 0) { throw "$Step terminó con código $LASTEXITCODE." }
}

function Set-TrainingTestEnvironment([string]$Key, [string]$Value) {
    $previous[$Key] = [Environment]::GetEnvironmentVariable($Key, 'Process')
    [Environment]::SetEnvironmentVariable($Key, $Value, 'Process')
}

function Wait-TrainingTestContainer([string]$Name, [string[]]$Probe) {
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        docker exec $Name @Probe *> $null
        if ($LASTEXITCODE -eq 0) { return }
        Start-Sleep -Seconds 1
    }
    throw "El contenedor de prueba $Name no quedó disponible."
}

try {
    docker run --rm -d --name $pg --label "level.training-outbox-test=$id" -p '127.0.0.1::5432' -e POSTGRES_DB=training_test -e POSTGRES_USER=training_test -e "POSTGRES_PASSWORD=$password" postgres:15-alpine | Out-Null
    Assert-TrainingTestCommand 'PostgreSQL de prueba'
    $containers += $pg

    docker run --rm -d --name $rabbit --label "level.training-outbox-test=$id" -p '127.0.0.1::5672' -e RABBITMQ_DEFAULT_USER=training_test -e "RABBITMQ_DEFAULT_PASS=$password" -e RABBITMQ_DEFAULT_VHOST=levelandlift rabbitmq:4-management@sha256:55a4d0c7057da93a9888eaba861745a673c863b6fd161e2bb01f0de4802c1df5 | Out-Null
    Assert-TrainingTestCommand 'RabbitMQ de prueba'
    $containers += $rabbit

    Wait-TrainingTestContainer $pg @('pg_isready','-h','127.0.0.1','-U','training_test','-d','training_test')
    Wait-TrainingTestContainer $rabbit @('rabbitmq-diagnostics','-q','check_port_listener','5672')
    $pgAddress = docker port $pg 5432/tcp
    Assert-TrainingTestCommand 'Puerto PostgreSQL de prueba'
    $rabbitAddress = docker port $rabbit 5672/tcp
    Assert-TrainingTestCommand 'Puerto RabbitMQ de prueba'
    $pgPort = ($pgAddress -split ':')[-1]
    $rabbitPort = ($rabbitAddress -split ':')[-1]

    Set-TrainingTestEnvironment TRAINING_IT_DB_URL "jdbc:postgresql://127.0.0.1:$pgPort/training_test?connectTimeout=3"
    Set-TrainingTestEnvironment TRAINING_IT_USER training_test
    Set-TrainingTestEnvironment TRAINING_IT_PASSWORD $password
    Set-TrainingTestEnvironment TRAINING_IT_RABBIT_PORT $rabbitPort
    Set-TrainingTestEnvironment TRAINING_IT_RABBIT_CONTAINER $rabbit

    & $MavenCommand -f (Join-Path $module 'pom.xml') -B -ntp @MavenOptions -P integration verify
    Assert-TrainingTestCommand 'Pruebas de Entrenamientos y recuperación del outbox'
} finally {
    foreach ($container in $containers) {
        $owner = docker inspect --format '{{index .Config.Labels "level.training-outbox-test"}}' $container 2>$null
        if ($LASTEXITCODE -eq 0 -and $owner -eq $id) {
            docker stop $container | Out-Null
        }
    }
    foreach ($key in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($key, $previous[$key], 'Process')
    }
}
