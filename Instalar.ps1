# =====================================================================
#  Instalador de "Aviso Comida"
#  - Abre el puerto en el Firewall de Windows
#  - Hace que el aviso arranque solo cuando prende la PC
#  - Lo deja andando y muestra la direccion para el celular
#
#  Archivo en ASCII puro a proposito (ver la nota en AvisoComida.ps1).
# =====================================================================

param(
    [int]$Puerto = 8080
)

$ErrorActionPreference = 'Stop'

# --- Pedir permisos de administrador si hace falta -------------------
$identidad = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identidad)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host ''
    Write-Host '  Pidiendo permisos de administrador...' -ForegroundColor Yellow
    Write-Host '  (aceptar el cartel azul de Windows)'
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass',
            '-File', "`"$PSCommandPath`"",
            '-Puerto', "$Puerto"
        )
    } catch {
        Write-Host '  No se aceptaron los permisos. No se instalo nada.' -ForegroundColor Red
        Read-Host '  Enter para salir'
    }
    exit
}

$carpeta  = $PSScriptRoot
$script   = Join-Path $carpeta 'AvisoComida.ps1'
$lanzador = Join-Path $carpeta 'Iniciar-Oculto.vbs'
$regla    = 'Aviso Comida'

try {
    Write-Host ''
    Write-Host '  Instalando Aviso Comida' -ForegroundColor Cyan
    Write-Host '  ---------------------------------------------------'

    foreach ($archivo in @($script, $lanzador)) {
        if (-not (Test-Path $archivo)) {
            throw "Falta el archivo $(Split-Path -Leaf $archivo) en $carpeta"
        }
    }

    # --- 1. Regla de Firewall ---------------------------------------
    try {
        Get-NetFirewallRule -DisplayName $regla -ErrorAction SilentlyContinue |
            Remove-NetFirewallRule -ErrorAction SilentlyContinue

        New-NetFirewallRule -DisplayName $regla `
                            -Description 'Permite que el celular avise a esta PC desde la red de casa' `
                            -Direction Inbound -Protocol TCP -LocalPort $Puerto `
                            -Action Allow -Profile Private, Domain | Out-Null
    } catch {
        # Windows viejo o sin el modulo NetSecurity: se hace con netsh.
        # Ojo: cada parametro va entre comillas COMPLETO, porque el nombre
        # de la regla lleva un espacio y si no netsh lo parte en dos.
        netsh advfirewall firewall delete rule "name=$regla" | Out-Null
        netsh advfirewall firewall add rule "name=$regla" dir=in action=allow protocol=TCP "localport=$Puerto" profile=private,domain | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "netsh no pudo crear la regla de Firewall (codigo $LASTEXITCODE)" }
    }
    Write-Host "  [ok] Firewall: puerto $Puerto abierto en la red privada" -ForegroundColor Green

    # --- 2. Arranque automatico -------------------------------------
    $inicio = [Environment]::GetFolderPath('Startup')
    $acceso = Join-Path $inicio 'Aviso Comida.lnk'

    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($acceso)
    $lnk.TargetPath       = "$env:windir\System32\wscript.exe"
    $lnk.Arguments        = "`"$lanzador`""
    $lnk.WorkingDirectory = $carpeta
    $lnk.Description      = 'Aviso de comida desde el celular'
    $lnk.Save()
    Write-Host '  [ok] Arranque automatico configurado' -ForegroundColor Green

    # --- 3. Arrancarlo ahora (cerrando una copia previa) ------------
    # El -ne $PID evita que nos matemos a nosotros mismos si la linea de
    # comandos de este propio proceso menciona el nombre del script.
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*AvisoComida.ps1*' -and $_.ProcessId -ne $PID } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

    Start-Process -FilePath "$env:windir\System32\wscript.exe" `
                  -ArgumentList "`"$lanzador`"" `
                  -WorkingDirectory $carpeta
    Start-Sleep -Seconds 3

    $andando = $false
    try {
        $prueba = Invoke-WebRequest -Uri "http://localhost:$Puerto/salud" -UseBasicParsing -TimeoutSec 5
        $andando = ($prueba.Content -eq 'ok')
    } catch { }

    if ($andando) {
        Write-Host '  [ok] Aviso Comida esta corriendo y responde' -ForegroundColor Green
    } else {
        Write-Host '  [!!] Arranco pero no responde en localhost.' -ForegroundColor Yellow
        Write-Host "       Puede que otro programa este usando el puerto $Puerto," -ForegroundColor Yellow
        Write-Host '       o que el antivirus haya bloqueado el script.'           -ForegroundColor Yellow
    }

    # --- 4. Avisar si la red esta marcada como Publica ---------------
    $publicas = @()
    try {
        $publicas = @(Get-NetConnectionProfile -ErrorAction Stop |
                      Where-Object { $_.NetworkCategory -eq 'Public' })
    } catch { }

    if ($publicas.Count -gt 0) {
        Write-Host ''
        Write-Host '  [ATENCION] La red de esta PC esta marcada como "Publica", y'  -ForegroundColor Yellow
        Write-Host '  con esa configuracion el Firewall va a bloquear el aviso.'    -ForegroundColor Yellow
        Write-Host '  Cambiala a "Privada" en:'                                     -ForegroundColor Yellow
        Write-Host '     Configuracion > Red e Internet > WiFi > (tu red) >'        -ForegroundColor Yellow
        Write-Host '     Perfil de red > Privado'                                   -ForegroundColor Yellow
        foreach ($p in $publicas) { Write-Host "     Red afectada: $($p.Name)"      -ForegroundColor Yellow }
    }

    # --- 5. Mostrar la direccion -------------------------------------
    $ips = @()
    try {
        $ips = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
            Where-Object {
                $_.IPAddress -ne '127.0.0.1' -and
                $_.IPAddress -notlike '169.254.*' -and
                $_.InterfaceAlias -notlike '*Loopback*'
            } | Select-Object -ExpandProperty IPAddress)
    } catch { }

    Write-Host ''
    Write-Host '  Listo' -ForegroundColor Cyan
    Write-Host '  ---------------------------------------------------'
    Write-Host ''
    Write-Host '  En el celular, conectado a la MISMA WiFi, abrir:' -ForegroundColor White
    if ($ips.Count -eq 0) {
        Write-Host '     (no pude detectar la IP; mirar Direccion.txt en esta carpeta)' -ForegroundColor Yellow
    }
    foreach ($ip in $ips) {
        Write-Host "     http://$($ip):$Puerto" -ForegroundColor Cyan
    }
    Write-Host ''
    Write-Host '  Despues, en el menu del navegador (los 3 puntitos):'
    Write-Host '     "Agregar a pantalla principal"  ->  queda como una app.'
    Write-Host ''
    Write-Host '  Para que la direccion no cambie sola, conviene reservarle la IP'
    Write-Host '  a esta PC en el router. Esta explicado en LEEME.txt.'
    Write-Host ''
}
catch {
    Write-Host ''
    Write-Host "  ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host '  No se completo la instalacion.' -ForegroundColor Red
    Write-Host ''
}

Read-Host '  Enter para cerrar'
