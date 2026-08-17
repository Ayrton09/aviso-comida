# =====================================================================
#  Diagnostico de "Aviso Comida"
#  Correr en la PC de la oficina cuando funciona desde la propia PC
#  pero el celular no puede entrar.
#  Solo mira y reporta: no cambia nada.
# =====================================================================

param(
    [int]$Puerto = 8080
)

$ErrorActionPreference = 'Continue'
$problemas = @()

function Titulo($t) {
    Write-Host ''
    Write-Host "  $t" -ForegroundColor Cyan
    Write-Host '  ---------------------------------------------------'
}

Write-Host ''
Write-Host '  DIAGNOSTICO - Aviso Comida' -ForegroundColor White

# --- 1. Esta corriendo el servidor? ---------------------------------
Titulo '1. El programa'
$proc = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
          Where-Object { $_.CommandLine -like '*AvisoComida.ps1*' -and $_.ProcessId -ne $PID })
if ($proc.Count -gt 0) {
    Write-Host "  [ok] Corriendo (PID $($proc[0].ProcessId))" -ForegroundColor Green
} else {
    Write-Host '  [XX] NO esta corriendo' -ForegroundColor Red
    $problemas += 'El programa no esta corriendo. Corre Instalar.bat como administrador.'
}

# --- 2. Esta escuchando en toda la red, o solo en la propia PC? -----
Titulo '2. La escucha de red'
$lis = @(Get-NetTCPConnection -State Listen -LocalPort $Puerto -ErrorAction SilentlyContinue)
if ($lis.Count -eq 0) {
    Write-Host "  [XX] Nadie escucha en el puerto $Puerto" -ForegroundColor Red
    $problemas += "Nadie escucha en el puerto $Puerto."
} else {
    foreach ($l in $lis) { Write-Host "  escuchando en: $($l.LocalAddress):$($l.LocalPort)" }
    if ($lis.LocalAddress -contains '0.0.0.0' -or $lis.LocalAddress -contains '::') {
        Write-Host '  [ok] Escucha en toda la red, no solo en esta PC' -ForegroundColor Green
    } else {
        Write-Host '  [XX] Escucha SOLO en esta PC' -ForegroundColor Red
        $problemas += 'El servidor escucha solo en localhost.'
    }
}

# --- 3. Perfil de red: Publica o Privada? ---------------------------
Titulo '3. Tipo de red'
try {
    $perfiles = @(Get-NetConnectionProfile -ErrorAction Stop)
    foreach ($p in $perfiles) {
        $color = if ($p.NetworkCategory -eq 'Public') { 'Red' } else { 'Green' }
        Write-Host "  $($p.Name)  ->  $($p.NetworkCategory)" -ForegroundColor $color
    }
    if ($perfiles | Where-Object { $_.NetworkCategory -eq 'Public' }) {
        Write-Host '  [XX] Hay una red marcada como Publica' -ForegroundColor Red
        $problemas += 'Red marcada como PUBLICA. Cambiala a Privada en: Configuracion > Red e Internet > WiFi > (tu red) > Perfil de red > Privada'
    } else {
        Write-Host '  [ok] Ninguna red esta como Publica' -ForegroundColor Green
    }
} catch {
    Write-Host '  [??] No pude leer el perfil de red' -ForegroundColor Yellow
}

# --- 4. La regla del Firewall de Windows ----------------------------
Titulo '4. Firewall de Windows'
try {
    $regla = Get-NetFirewallRule -DisplayName 'Aviso Comida' -ErrorAction Stop
    Write-Host "  Existe. Habilitada: $($regla.Enabled)  Accion: $($regla.Action)  Perfil: $($regla.Profile)"
    if ($regla.Enabled -ne 'True') {
        Write-Host '  [XX] La regla existe pero esta deshabilitada' -ForegroundColor Red
        $problemas += 'La regla del Firewall esta deshabilitada.'
    } else {
        Write-Host '  [ok] Regla activa' -ForegroundColor Green
    }
} catch {
    Write-Host '  [XX] No existe la regla "Aviso Comida"' -ForegroundColor Red
    $problemas += 'Falta la regla del Firewall. Corre Instalar.bat como administrador.'
}

# --- 5. Antivirus con firewall propio -------------------------------
Titulo '5. Antivirus'
$av = @(Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessName -match '^(avp|avpui|kavfs|avgui|avastui|nortonsecurity|ns|mbam)' })
if ($av.Count -gt 0) {
    $nombres = ($av | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
    Write-Host "  Detectado: $nombres" -ForegroundColor Yellow
    Write-Host '  Estos antivirus traen su PROPIO firewall, aparte del de Windows.' -ForegroundColor Yellow
    Write-Host '  Aunque el de Windows este bien, este puede seguir bloqueando.' -ForegroundColor Yellow
    $problemas += "Antivirus con firewall propio ($nombres). Permiti la entrada TCP $Puerto en su firewall, y marca la red de casa como 'de confianza'."
} else {
    Write-Host '  [ok] No detecte antivirus de terceros corriendo' -ForegroundColor Green
}

# --- 6. Direcciones -------------------------------------------------
Titulo '6. Direcciones de esta PC'
try {
    Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
        Where-Object { $_.IPAddress -ne '127.0.0.1' -and $_.IPAddress -notlike '169.254.*' -and $_.InterfaceAlias -notlike '*Loopback*' } |
        ForEach-Object { Write-Host "  http://$($_.IPAddress):$Puerto   ($($_.InterfaceAlias))" }
} catch { }

# --- Resumen ---------------------------------------------------------
Titulo 'RESUMEN'
if ($problemas.Count -eq 0) {
    Write-Host '  No encontre nada mal de este lado.' -ForegroundColor Green
    Write-Host ''
    Write-Host '  Si el celular igual no entra, revisa en el celular:'
    Write-Host '   - Que este en la WiFi de casa y NO en datos moviles'
    Write-Host '   - Que no este en una red de INVITADOS del router (esas'
    Write-Host '     redes aislan los dispositivos entre si a proposito)'
    Write-Host '   - Que el router no tenga activado "aislamiento de clientes"'
    Write-Host '     o "AP isolation"'
} else {
    $i = 1
    foreach ($p in $problemas) {
        Write-Host ''
        Write-Host "  $i) $p" -ForegroundColor Yellow
        $i++
    }
}
Write-Host ''
Read-Host '  Enter para cerrar'
