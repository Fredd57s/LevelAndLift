param([string]$MavenCommand,[string]$PythonCommand='python')
$ErrorActionPreference='Stop'
$windowsHost=[Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
$repoRoot=(Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
if (-not $MavenCommand) { $MavenCommand=Join-Path $repoRoot $(if ($windowsHost) {'backend/mvnw.cmd'} else {'backend/mvnw'}) }
$runId=[guid]::NewGuid().ToString('N')
$runDirectory=Join-Path $PSScriptRoot "target/$runId"
New-Item -ItemType Directory -Force -Path $runDirectory | Out-Null
$previous=@{}
foreach ($name in @('T23_ENABLED','T23_REPORT_DIR','T23_RUN_ID','T23_TEST_PYTHON')) { $previous[$name]=[Environment]::GetEnvironmentVariable($name,'Process') }
function Assert-Exit([string]$step) { if ($LASTEXITCODE -ne 0) { throw "$step failed with exit code $LASTEXITCODE. Evidence: $runDirectory" } }
try {
    $env:T23_ENABLED='true';$env:T23_REPORT_DIR=$runDirectory;$env:T23_RUN_ID=$runId
    & $PythonCommand -m venv (Join-Path $PSScriptRoot 'target/venv'); Assert-Exit 'T23 Python environment'
    $python=Join-Path $PSScriptRoot $(if ($windowsHost) {'target/venv/Scripts/python.exe'} else {'target/venv/bin/python'})
    $env:T23_TEST_PYTHON=$python
    & $python -m pip install --disable-pip-version-check -r (Join-Path $PSScriptRoot 'requirements-test.txt') -r (Join-Path $repoRoot 'backend/services/progress-service/requirements.txt'); Assert-Exit 'Pinned Python dependencies'
    # Reuse T17's real-consumer crash/replay checks and the four-service T16 fixture.
    & (Join-Path $repoRoot 'backend/infrastructure/rabbitmq/scripts/verify.ps1') -MavenCommand $MavenCommand -PythonCommand $python -SkipImage
    Assert-Exit 'T23 real-service workflow and T17 regression'
    & node --test (Join-Path $PSScriptRoot 'shared-payloads.test.mjs'); Assert-Exit 'Node payload interpretation'
    & $python -m pytest (Join-Path $PSScriptRoot 'test_contracts.py') -q "--junitxml=$runDirectory/pytest.xml"; Assert-Exit 'Python payloads and persisted evidence'
    @{runId=$runId;status='PASS';completedAt=[DateTime]::UtcNow.ToString('o');reports=@('java.json','node.json','services.json','live-pytest.xml','pytest.xml')} |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $runDirectory 'summary.json') -Encoding utf8
    Write-Host "PASS: #23 real-service state, revocation, daily recovery, replay/restart and cross-language payloads. Evidence: $runDirectory"
} finally {
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name,$previous[$name],'Process') }
}
