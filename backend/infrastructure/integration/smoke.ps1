param(
    [switch]$SkipOllama,
    [ValidateRange(1, 65535)][int]$BackendPort = 18080,
    [hashtable]$DeploymentChecks
)
$ErrorActionPreference = 'Stop'
$origin = "http://127.0.0.1:$BackendPort"

function Invoke-LocalApi {
    param([string]$Method, [string]$Path, [int]$Expected = 200, $Body, [string]$Token, [int]$Timeout = 12)
    $params = @{ Method = $Method; Uri = "$origin$Path"; TimeoutSec = $Timeout; SkipHttpErrorCheck = $true }
    if ($Token) { $params.Headers = @{ Authorization = "Bearer $Token" } }
    if ($null -ne $Body) {
        $params.ContentType = 'application/json; charset=utf-8'
        $params.Body = ConvertTo-Json -InputObject $Body -Depth 15 -Compress
    }
    try {
        $response = Invoke-WebRequest @params
    } catch {
        throw "$Method $Path no respondió."
    }
    if ($response.StatusCode -ne $Expected) {
        throw "$Method $Path devolvió $($response.StatusCode), se esperaba $Expected. $($response.Content)"
    }
    if ($response.Content) { return ($response.Content | ConvertFrom-Json -NoEnumerate) }
}

function Wait-LocalResult {
    param([scriptblock]$Poll, [scriptblock]$Ready, [string]$Description)
    for ($attempt = 0; $attempt -lt 45; $attempt++) {
        $value = & $Poll
        if (& $Ready $value) { return $value }
        Start-Sleep 1
    }
    throw "No se confirmó $Description"
}

Invoke-LocalApi GET '/health' | Out-Null
Invoke-LocalApi GET '/api/quests' 401 | Out-Null
Invoke-LocalApi GET '/internal/auth/validate' 404 | Out-Null
Invoke-LocalApi GET '/internal/progress/metrics/00000000-0000-0000-0000-000000000001' 404 | Out-Null

$id = [guid]::NewGuid().ToString('N').Substring(0, 10)
$credentials = @{ username = "local_$id"; password = ('Local!' + [guid]::NewGuid().ToString('N')) }
$registered = Invoke-LocalApi POST '/api/auth/register' 201 $credentials
$login = Invoke-LocalApi POST '/api/auth/login' 200 $credentials
$token = $login.token
if (!$token -or $login.id -ne $registered.id) { throw 'Login y registro devolvieron usuarios distintos' }

$initial = Wait-LocalResult -Description 'la creación del jugador' -Poll {
    try { Invoke-LocalApi GET '/api/player/stats' -Token $token } catch { $null }
} -Ready { param($x) $x -and $x.hp -gt 0 }
Write-Output 'OK Registro, login y creación del jugador mediante RabbitMQ'

$localNow = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTimeOffset]::UtcNow,'SA Pacific Standard Time')
$today = $localNow.ToString('yyyy-MM-dd')
$tomorrow = $localNow.AddDays(1).ToString('yyyy-MM-dd')
$targets = 1..5 | ForEach-Object { @{ name = "Press $_"; sets = 2; reps = 8; weightKg = 10 } }
$scheduled = Invoke-LocalApi POST '/api/planning/schedule' 200 @{
    requestKey = "integration-$id"; title = 'Entrenamiento de prueba'; dates = @($today,$tomorrow); exercises = @($targets)
} $token
if ($scheduled.Count -ne 2) { throw 'No se crearon las dos fechas' }
$quest = $scheduled[0]
Invoke-LocalApi POST '/api/planning/pause' 200 @{ end = $today; reason = 'AGENDA' } $token | Out-Null
$rows = Invoke-LocalApi GET '/api/quests' -Token $token
$paused = $rows | Where-Object { $_.questId -eq $quest.questId }
if ($paused.status -ne 'PAUSED') { throw 'La misión de hoy no cambió a PAUSED' }
Invoke-LocalApi POST '/api/planning/resume' 200 $null $token | Out-Null
Write-Output 'OK Planificación en dos fechas, pausa y reanudación'

$record = @{ sets = 2; reps = 8; weightKg = 10 }
foreach ($exercise in $quest.exercises[0..2]) {
    Invoke-LocalApi PUT "/api/quests/$($quest.questId)/exercises/$($exercise.id)" 204 $record $token | Out-Null
}
Invoke-LocalApi POST '/api/quests/complete' 409 @{ questId = $quest.questId } $token | Out-Null
Invoke-LocalApi PUT "/api/quests/$($quest.questId)/exercises/$($quest.exercises[3].id)" 204 $record $token | Out-Null
$notificationRoute = '/api/notifications'
if ($DeploymentChecks) { & $DeploymentChecks.StopNotification }
try {
    Invoke-LocalApi POST '/api/quests/complete' 200 @{ questId = $quest.questId } $token | Out-Null
    if ($DeploymentChecks) { & $DeploymentChecks.CheckQueued $quest.questId }
} finally {
    if ($DeploymentChecks) { & $DeploymentChecks.StartNotification }
}
Invoke-LocalApi POST '/api/quests/complete' 409 @{ questId = $quest.questId } $token | Out-Null

$stats = Wait-LocalResult -Description 'la recompensa del cierre' -Poll {
    Invoke-LocalApi GET '/api/player/stats' -Token $token
} -Ready { param($x) $x.level -gt $initial.level -or $x.xp -gt $initial.xp }
$summary = Wait-LocalResult -Description 'la proyección de la misión en Progreso' -Poll {
    Invoke-LocalApi GET '/api/progression' -Token $token
} -Ready { param($x) $x.compliance.completedDaysThisWeek -ge 1 }
if ($summary.compliance.currentDays -ne 1) { throw 'La racha no refleja el día completado.' }
Write-Output ("OK Cierre al 80%, recompensa y racha de 1 día. Nivel {0} a {1}, XP {2} a {3}" -f $initial.level,$stats.level,$initial.xp,$stats.xp)

if ($DeploymentChecks) {
    $missionNotice = Wait-LocalResult -Description 'el aviso tras reiniciar Notificaciones' -Poll {
        $received = Invoke-LocalApi GET $notificationRoute -Token $token
        $received | Where-Object { $_.type -eq 'MISSION' -and $_.questId -eq $quest.questId }
    } -Ready { param($value) $null -ne $value -and @($value).Count -eq 1 }
    if ((Invoke-LocalApi GET "$notificationRoute/unread-count" -Token $token).unreadCount -lt 1) {
        throw 'El contador no refleja el aviso pendiente.'
    }
    $noticePath = "$notificationRoute/$($missionNotice.id)/read"
    Invoke-LocalApi PUT $noticePath 204 -Token $token | Out-Null
    $received = Invoke-LocalApi GET $notificationRoute -Token $token
    $readNotice = $received | Where-Object id -eq $missionNotice.id
    if (!$readNotice.read) { throw 'El aviso no quedó marcado como leído.' }

    & $DeploymentChecks.Republish $quest.questId $registered.id
    $afterReplay = Invoke-LocalApi GET '/api/player/stats' -Token $token
    if ($afterReplay.xp -ne $stats.xp -or $afterReplay.level -ne $stats.level) {
        throw 'Republicar el evento modificó la recompensa.'
    }
    $received = Invoke-LocalApi GET $notificationRoute -Token $token
    $notices = @($received | Where-Object {
        $_.type -eq 'MISSION' -and $_.questId -eq $quest.questId
    })
    if ($notices.Count -ne 1) { throw 'Republicar el evento duplicó el aviso.' }
    Write-Output 'OK El aviso llegó tras reiniciar el consumidor. Republicar el cierre dejó una sola recompensa y un solo aviso.'
}

if (!$SkipOllama) {
    $chat = Invoke-LocalApi POST '/api/ai/chat' 200 @{
        messages = @(@{role = 'user'; content = 'Da un consejo general de ejercicio en diez palabras.'})
    } $token -Timeout 110
    if (!$chat.answer -or !$chat.conversationId) { throw 'Respuesta de chat incompleta' }
    $history = Invoke-LocalApi GET "/api/ai/conversations/$($chat.conversationId)" -Token $token
    if ($history.messages.Count -ne 2) { throw 'Conversación sin historial' }
    Invoke-LocalApi DELETE "/api/ai/conversations/$($chat.conversationId)" -Expected 204 -Token $token | Out-Null
    $rec = Invoke-LocalApi POST '/api/progression/recommendation' 200 @{ questId = $quest.questId } $token -Timeout 36
    if (!$rec.recommendation) { throw 'Sugerencia vacía' }
    $updated = Invoke-LocalApi GET '/api/progression' -Token $token
    if (!$updated.aiAvailable -or !($updated.suggestions | Where-Object { $_.id -eq $rec.id })) {
        throw 'Progreso no pudo recuperar la sugerencia'
    }
    Write-Output 'OK Chat con Ollama, historial, borrado y sugerencia visible en Progreso'
}

if ($DeploymentChecks) {
    & $DeploymentChecks.CheckOllamaOutage $token
    Invoke-LocalApi GET '/api/quests' -Token $token | Out-Null
    Write-Output 'OK IA devolvió 503 durante la caída de Ollama y Entrenamientos siguió disponible.'
}

Invoke-LocalApi POST '/api/auth/logout' 204 $null $token | Out-Null
Invoke-LocalApi GET '/api/quests' 401 -Token $token | Out-Null
Write-Output 'OK Sesión revocada después del cierre de sesión'
