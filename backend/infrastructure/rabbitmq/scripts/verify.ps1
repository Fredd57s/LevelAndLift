param([string]$MavenCommand,[string]$PythonCommand='python',[switch]$SkipImage)
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
$ops=Split-Path -Parent $PSScriptRoot
$npmCommand=if ($IsWindows -or [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) { 'npm.cmd' } else { 'npm' }
$previous=[Environment]::GetEnvironmentVariable('EVENTS17_ENABLED','Process')
$oldCa=[Environment]::GetEnvironmentVariable('NODE_USE_SYSTEM_CA','Process')
Push-Location $ops
try {
    $env:EVENTS17_ENABLED='true';$env:NODE_USE_SYSTEM_CA='1'
    & $npmCommand ci --no-audit --no-fund; if($LASTEXITCODE -ne 0){throw 'Operations dependencies failed'}
    & node events.mjs copies check; if($LASTEXITCODE -ne 0){throw 'Consumer contracts are not synchronized'}
    & $npmCommand test; if($LASTEXITCODE -ne 0){throw 'Event operations tests failed'}
    $arguments=@{PythonCommand=$PythonCommand;SkipImage=$SkipImage}
    if($MavenCommand){$arguments.MavenCommand=$MavenCommand}
    & (Join-Path $root 'backend/services/notification-service/scripts/verify.ps1') @arguments
    Write-Host 'PASS: #17 shared event contract, three real consumers, commit/ack recovery and single-consumer replay verified.'
} finally {
    [Environment]::SetEnvironmentVariable('EVENTS17_ENABLED',$previous,'Process')
    [Environment]::SetEnvironmentVariable('NODE_USE_SYSTEM_CA',$oldCa,'Process')
    Pop-Location
}
