param(
    [string]$DeviceId,
    [switch]$PrepareOnly,
    [ValidateRange(1, 65535)]
    [int]$BackendPort = 8080,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$FlutterArguments
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$localProperties = Join-Path $projectRoot 'android/local.properties'
$sdkPath = $env:ANDROID_HOME
if (Test-Path -LiteralPath $localProperties) {
    $sdkLine = Get-Content -LiteralPath $localProperties | Where-Object { $_.StartsWith('sdk.dir=') } | Select-Object -First 1
    if ($sdkLine) { $sdkPath = $sdkLine.Substring(8).Replace('\\', '\').Replace('\:', ':') }
}
if (-not $sdkPath) { $sdkPath = Join-Path $env:LOCALAPPDATA 'Android/sdk' }
$adbPath = Join-Path $sdkPath 'platform-tools/adb.exe'
if (-not (Test-Path -LiteralPath $adbPath)) { throw 'No se encuentra adb. Revisa android/local.properties o ANDROID_HOME.' }
$deviceLines = & $adbPath devices
if ($LASTEXITCODE -ne 0) { throw 'No se pudo consultar el telefono mediante adb.' }
$connectedDevices = @($deviceLines | ForEach-Object {
    if ($_ -match '^(\S+)\s+device$') { $Matches[1] }
})
if (-not $DeviceId) {
    if ($connectedDevices.Count -eq 0) { throw 'Conecta y autoriza el telefono por USB antes de ejecutar este comando.' }
    if ($connectedDevices.Count -gt 1) { throw 'Hay varios dispositivos. Indica -DeviceId con el identificador de tu telefono.' }
    $DeviceId = $connectedDevices[0]
}
if ($DeviceId -notin $connectedDevices) { throw 'El dispositivo indicado no esta conectado o no esta autorizado.' }
$probe = [System.Net.Sockets.TcpClient]::new()
try {
    $connection = $probe.ConnectAsync('127.0.0.1', $BackendPort)
    if (-not $connection.Wait(3000)) { throw 'Tiempo de conexión agotado.' }
    $null = $connection.GetAwaiter().GetResult()
} catch {
    throw "El Gateway o backend local no responde en $BackendPort."
} finally { $probe.Dispose() }
& $adbPath -s $DeviceId reverse tcp:8080 "tcp:$BackendPort"
if ($LASTEXITCODE -ne 0) { throw 'No se pudo preparar la conexion USB.' }
Write-Host "Conexión USB preparada del puerto 8080 del teléfono al puerto $BackendPort de la PC."
if ($PrepareOnly) { return }
$flutterCommand = Get-Command flutter -ErrorAction Stop
# Prefer a complete local JDK when available. Keep changes scoped to this process;
# the Android Studio bundled runtime on this machine lacks Windows-ROOT support.
$savedGradleOptions = $env:GRADLE_OPTS
$savedJavaOptions = $env:JAVA_TOOL_OPTIONS
$jdkRoot = Join-Path $env:USERPROFILE '.jdks'
$jdk = Get-ChildItem -LiteralPath $jdkRoot -Directory -Filter 'jbr-21*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
if ($jdk -and (Test-Path -LiteralPath (Join-Path $jdk.FullName 'bin/java.exe'))) {
    $env:GRADLE_OPTS = "$savedGradleOptions `"-Dorg.gradle.java.home=$($jdk.FullName)`""
    $env:JAVA_TOOL_OPTIONS = "$savedJavaOptions -Djavax.net.ssl.trustStoreType=Windows-ROOT -Djavax.net.ssl.trustStore=NONE"
}
Push-Location $projectRoot
try {
    & $flutterCommand.Source run --device-id $DeviceId --dart-define=API_BASE_URL=http://127.0.0.1:8080/api @FlutterArguments
    if ($LASTEXITCODE -ne 0) { throw "Flutter termino con codigo $LASTEXITCODE." }
} finally {
    Pop-Location
    $env:GRADLE_OPTS = $savedGradleOptions
    $env:JAVA_TOOL_OPTIONS = $savedJavaOptions
}
