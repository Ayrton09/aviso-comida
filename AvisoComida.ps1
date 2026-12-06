# =====================================================================
#  Aviso Comida - servidor local
#  Corre en la PC de la oficina y queda escuchando en la red de casa.
#  Desde el celular se abre http://<IP-de-la-PC>:8080 y con un toque
#  suena una alarma en la PC.
#
#  SOLO AUDIO: no muestra ventanas, ni carteles, ni notificaciones,
#  para no interrumpir lo que este haciendo en pantalla (juegos, etc).
#
#  No usa internet, no usa cuentas, no manda nada afuera de la casa.
#
#  NOTA: este archivo se mantiene en ASCII puro a proposito. PowerShell
#  5.1 lee mal los acentos si el archivo no tiene BOM, y el BOM se
#  pierde facil al copiar o editar. Los acentos de la pagina web van
#  como entidades HTML (&aacute;, &eacute;, ...), que siempre funcionan.
# =====================================================================

param(
    [int]$Puerto = 8080
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms   # solo para el cartel de error al arrancar

$MediaWin = Join-Path $env:windir 'Media'

# ---------------------------------------------------------------------
# Arma la lista de sonidos posibles para un aviso.
#
# Prioridad 1: VARIOS .wav propios al lado de este script, numerados:
#                 sonido-comida-1.wav, sonido-comida-2.wav, ...
#              Si hay mas de uno, en cada aviso se elige uno al azar.
#              Para agregar o sacar frases, basta con poner o borrar
#              archivos: no hay que tocar nada de codigo.
# Prioridad 2: un unico .wav propio (sonido-comida.wav).
# Prioridad 3: los sonidos que ya vienen con Windows.
# ---------------------------------------------------------------------
function Elegir-Wavs {
    param([string]$Clave, [string[]]$DeWindows)

    if ($PSScriptRoot) {
        $varios = @(Get-ChildItem -Path $PSScriptRoot -Filter "sonido-$Clave-*.wav" -File -ErrorAction SilentlyContinue |
                    Sort-Object Name |
                    Select-Object -ExpandProperty FullName)
        if ($varios.Count -gt 0) { return $varios }

        $uno = Join-Path $PSScriptRoot "sonido-$Clave.wav"
        if (Test-Path $uno) { return @($uno) }
    }
    foreach ($n in $DeWindows) {
        $p = Join-Path $MediaWin $n
        if (Test-Path $p) { return @($p) }
    }
    return @()
}

# Elige uno al azar, evitando repetir el mismo que la vez anterior.
# Sin esto, con 7 frases el azar igual te repite la misma dos veces
# seguidas bastante seguido, y queda raro.
$script:UltimoElegido = @{}

function Elegir-Al-Azar {
    param([string]$Clave, [string[]]$Lista)

    if ($Lista.Count -eq 0) { return $null }
    if ($Lista.Count -eq 1) { return $Lista[0] }

    $anterior   = $script:UltimoElegido[$Clave]
    $candidatos = @($Lista | Where-Object { $_ -ne $anterior })
    if ($candidatos.Count -eq 0) { $candidatos = $Lista }

    $elegido = $candidatos | Get-Random
    $script:UltimoElegido[$Clave] = $elegido
    return $elegido
}

# ---------------------------------------------------------------------
# Mensajes que puede mandar el celular.
# Cada uno suena distinto para que se puedan diferenciar de oido.
# 'Veces' es cuantas veces se repite el sonido.
# ---------------------------------------------------------------------
$Mensajes = @{
    comida = @{
        Log   = 'la comida esta lista'
        # Este tiene las 7 frases grabadas con voces argentinas: elige
        # una distinta cada vez.
        # Veces = 1 a proposito: la frase se dice UNA sola vez. Repetida
        # se vuelve molesta, y el pitido del principio ya alcanza para
        # llamar la atencion antes de que arranque la voz.
        Wavs  = Elegir-Wavs 'comida'   @('Alarm03.wav', 'Alarm01.wav', 'Ring01.wav', 'chimes.wav')
        Veces = 1
        Beeps = @(880, 660, 880, 660)
    }
    cafe = @{
        Log   = 'cafe / merienda'
        Wavs  = Elegir-Wavs 'cafe'     @('chimes.wav', 'notify.wav', 'Alarm02.wav')
        Veces = 2
        Beeps = @(1046, 784)
    }
    telefono = @{
        Log   = 'te llaman por telefono'
        Wavs  = Elegir-Wavs 'telefono' @('Ring01.wav', 'Alarm08.wav', 'Alarm01.wav')
        Veces = 4
        Beeps = @(988, 988, 988, 988)
    }
    venir = @{
        Log   = 'te necesitan'
        Wavs  = Elegir-Wavs 'venir'    @('notify.wav', 'Windows Notify.wav', 'chimes.wav')
        Veces = 3
        Beeps = @(660, 880, 1046)
    }
}

# ---------------------------------------------------------------------
# Reproduccion en segundo plano, para no frenar el servidor.
# ---------------------------------------------------------------------
$script:Sonando = New-Object System.Collections.ArrayList

function Limpiar-Sonidos {
    $terminados = @($script:Sonando | Where-Object { $_.Handle.IsCompleted })
    foreach ($s in $terminados) {
        try { $s.Shell.EndInvoke($s.Handle) } catch { }
        try { $s.Shell.Dispose() }           catch { }
        try { $s.Runspace.Dispose() }        catch { }
        $script:Sonando.Remove($s)
    }
}

function Sonar-Aviso {
    param([string]$Wav, [int]$Veces, [int[]]$Beeps)

    Limpiar-Sonidos

    # Si ya hay un aviso sonando, no encimamos otro.
    if ($script:Sonando.Count -gt 0) { return }

    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('Wav',   $Wav)
    $rs.SessionStateProxy.SetVariable('Veces', $Veces)
    $rs.SessionStateProxy.SetVariable('Beeps', $Beeps)

    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript({
        $reproductor = $null
        if ($Wav -and (Test-Path $Wav)) {
            try {
                $reproductor = New-Object System.Media.SoundPlayer $Wav
                $reproductor.Load()
            } catch { $reproductor = $null }
        }

        for ($i = 0; $i -lt $Veces; $i++) {
            if ($reproductor) {
                # PlaySync frena solo este hilo, no el servidor.
                try { $reproductor.PlaySync() } catch { }
            } else {
                # Sin .wav disponible: pitidos. Corriendo oculto no hay
                # consola, asi que puede fallar; no pasa nada.
                $tono = if ($i -lt $Beeps.Count) { $Beeps[$i] } else { 880 }
                try { [console]::Beep($tono, 450) } catch { }
            }
            Start-Sleep -Milliseconds 450
        }
    })

    $handle = $ps.BeginInvoke()
    [void]$script:Sonando.Add([pscustomobject]@{ Shell = $ps; Runspace = $rs; Handle = $handle })
}

# ---------------------------------------------------------------------
# La pagina que ve el celular
# ---------------------------------------------------------------------
$Pagina = @'
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#12151c">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-capable" content="yes">
<title>__TITULO__</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'%3E%3Crect width='100' height='100' rx='22' fill='%23c62834'/%3E%3Ccircle cx='50' cy='50' r='27' fill='none' stroke='%23ffffff' stroke-width='7'/%3E%3Ccircle cx='50' cy='50' r='11' fill='%23ffffff'/%3E%3C/svg%3E">
<style>
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
  body {
    margin: 0; padding: 24px 18px 34px;
    background: #12151c; color: #eef1f6;
    font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
    min-height: 100vh;
    display: flex; flex-direction: column;
  }
  h1 { font-size: 22px; font-weight: 600; margin: 6px 0 4px; text-align: center; }
  .sub { text-align: center; color: #8d97a8; font-size: 14px; margin: 0 0 22px; }
  /* Un solo boton, que ocupa casi toda la pantalla: se toca sin mirar. */
  .b {
    display: flex; flex: 1; flex-direction: column;
    align-items: center; justify-content: center; gap: 18px;
    width: 100%; margin: 0; padding: 30px 24px;
    border: 0; border-radius: 26px;
    background: #c62834; color: #fff;
    font-size: 27px; font-weight: 700; line-height: 1.25; text-align: center;
    font-family: inherit;
    transition: transform .08s ease, background .15s ease;
  }
  .b:active { transform: scale(.97); background: #a81f2a; }
  .b:disabled { opacity: .45; }
  .em { font-size: 76px; line-height: 1; }
  .aviso {
    position: fixed; left: 18px; right: 18px; bottom: 22px;
    padding: 16px; border-radius: 14px; text-align: center;
    font-size: 17px; font-weight: 600;
    background: #1f8a4c; color: #fff;
    opacity: 0; transform: translateY(14px); pointer-events: none;
    transition: opacity .2s ease, transform .2s ease;
  }
  .aviso.visible { opacity: 1; transform: translateY(0); }
  .aviso.error { background: #b23c17; }
</style>
</head>
<body>
  <h1>__TITULO__</h1>
  <p class="sub">Toc&aacute; el bot&oacute;n y suena la computadora</p>

  <button class="b" data-m="comida">
    <span class="em">&#127869;&#65039;</span>
    <span>&iexcl;La comida est&aacute; lista!</span>
  </button>

  <!-- Los textos van aca como entidades HTML: el .ps1 se mantiene en ASCII. -->
  <div class="aviso" id="aviso"
       data-ok="Aviso enviado &#10003;"
       data-err="No se pudo avisar. &iquest;Est&aacute; prendida la compu?"></div>

<script>
  var aviso = document.getElementById("aviso");
  var TEXTO_OK    = aviso.getAttribute("data-ok");
  var TEXTO_ERROR = aviso.getAttribute("data-err");
  var reloj = null;

  function mostrar(texto, esError) {
    aviso.textContent = texto;
    aviso.className = esError ? "aviso visible error" : "aviso visible";
    clearTimeout(reloj);
    reloj = setTimeout(function () { aviso.className = "aviso"; }, 4000);
  }

  Array.prototype.forEach.call(document.querySelectorAll(".b"), function (boton) {
    boton.addEventListener("click", function () {
      boton.disabled = true;
      fetch("/avisar?m=" + boton.dataset.m, { cache: "no-store" })
        .then(function (r) {
          if (!r.ok) { throw new Error("respuesta " + r.status); }
          mostrar(TEXTO_OK, false);
          if (navigator.vibrate) { navigator.vibrate(60); }
        })
        .catch(function () {
          mostrar(TEXTO_ERROR, true);
        })
        .then(function () {
          setTimeout(function () { boton.disabled = false; }, 1200);
        });
    });
  });
</script>
</body>
</html>
'@

# ---------------------------------------------------------------------
# Titulo de la pagina. Si al lado del script hay un nombre.txt con un
# nombre (por ejemplo "Ana"), la pagina dice "Avisar a Ana"; si
# no, un titulo generico. Se lee como UTF-8 a proposito, asi un nombre
# con acentos sale bien, y se codifica para HTML.
# ---------------------------------------------------------------------
$Titulo = 'Aviso de comida'
if ($PSScriptRoot) {
    $archivoNombre = Join-Path $PSScriptRoot 'nombre.txt'
    if (Test-Path $archivoNombre) {
        try {
            $nombre = ([System.IO.File]::ReadAllText($archivoNombre, [System.Text.Encoding]::UTF8)).Trim()
            if ($nombre) { $Titulo = "Avisar a $nombre" }
        } catch { }
    }
}
$Pagina = $Pagina.Replace('__TITULO__', [System.Net.WebUtility]::HtmlEncode($Titulo))

# ---------------------------------------------------------------------
# Utilidades HTTP minimas
# ---------------------------------------------------------------------
function Enviar-Respuesta {
    param(
        [System.Net.Sockets.NetworkStream]$Flujo,
        [string]$Cuerpo,
        [string]$Tipo   = 'text/plain; charset=utf-8',
        [int]   $Codigo = 200,
        [string]$Texto  = 'OK'
    )
    $cuerpoBytes = [System.Text.Encoding]::UTF8.GetBytes($Cuerpo)
    $cabecera = "HTTP/1.1 $Codigo $Texto`r`n" +
                "Content-Type: $Tipo`r`n" +
                "Content-Length: $($cuerpoBytes.Length)`r`n" +
                "Cache-Control: no-store`r`n" +
                "Connection: close`r`n`r`n"
    $cabeceraBytes = [System.Text.Encoding]::ASCII.GetBytes($cabecera)
    $Flujo.Write($cabeceraBytes, 0, $cabeceraBytes.Length)
    $Flujo.Write($cuerpoBytes,   0, $cuerpoBytes.Length)
    $Flujo.Flush()
}

function Obtener-IPs {
    try {
        Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
            Where-Object {
                $_.IPAddress -ne '127.0.0.1' -and
                $_.IPAddress -notlike '169.254.*' -and
                $_.InterfaceAlias -notlike '*Loopback*'
            } |
            Sort-Object -Property SkipAsSource |
            Select-Object -ExpandProperty IPAddress
    } catch {
        @()
    }
}

# ---------------------------------------------------------------------
# Arranque
# ---------------------------------------------------------------------
$escucha = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Puerto)
try {
    $escucha.Start()
} catch {
    $texto = "No se pudo abrir el puerto $Puerto.`r`n`r`n" +
             "Lo mas probable es que el aviso ya este corriendo, o que otro programa use ese puerto.`r`n`r`n" +
             "Detalle: $($_.Exception.Message)"
    [System.Windows.Forms.MessageBox]::Show($texto, 'Aviso Comida', 'OK', 'Warning') | Out-Null
    exit 1
}

$direcciones = Obtener-IPs
$urls = $direcciones | ForEach-Object { "http://$($_):$Puerto" }

if ($PSScriptRoot) {
    $lineas = @(
        'Direccion para abrir desde el celular (la PC tiene que estar prendida',
        'y el celular en la misma WiFi de casa):',
        ''
    ) + $urls
    Set-Content -Path (Join-Path $PSScriptRoot 'Direccion.txt') -Value $lineas -Encoding ASCII
}

Write-Host ''
Write-Host '  AVISO COMIDA - andando (solo audio, sin ventanas)' -ForegroundColor Green
Write-Host '  ---------------------------------------------------'
foreach ($k in @('comida', 'cafe', 'telefono', 'venir')) {
    $c = $Mensajes[$k].Wavs.Count
    Write-Host ("  {0,-9}: {1} sonido(s)" -f $k, $c)
}
Write-Host '  ---------------------------------------------------'
Write-Host '  Abri esta direccion desde el celular (misma WiFi):'
foreach ($u in $urls) { Write-Host "     $u" -ForegroundColor Cyan }
Write-Host '  ---------------------------------------------------'
Write-Host '  Para cortar el aviso, cerra esta ventana.'
Write-Host ''

# ---------------------------------------------------------------------
# Bucle principal
# ---------------------------------------------------------------------
while ($true) {
    $cliente = $null
    try {
        $cliente = $escucha.AcceptTcpClient()
        $cliente.ReceiveTimeout = 3000
        $cliente.SendTimeout    = 3000
        $flujo = $cliente.GetStream()

        $buffer = New-Object byte[] 8192
        $leidos = $flujo.Read($buffer, 0, $buffer.Length)
        if ($leidos -le 0) { continue }

        $peticion = [System.Text.Encoding]::UTF8.GetString($buffer, 0, $leidos)
        $primera  = ($peticion -split "`r?`n")[0]
        $partes   = $primera -split ' '
        $destino  = if ($partes.Count -ge 2) { $partes[1] } else { '/' }

        $ruta     = ($destino -split '\?')[0]
        $consulta = if ($destino -match '\?(.*)$') { $Matches[1] } else { '' }

        switch -Regex ($ruta) {

            '^/$' {
                Enviar-Respuesta -Flujo $flujo -Cuerpo $Pagina -Tipo 'text/html; charset=utf-8'
                break
            }

            '^/avisar$' {
                $clave = 'comida'
                foreach ($par in ($consulta -split '&')) {
                    $kv = $par -split '=', 2
                    if ($kv.Count -eq 2 -and $kv[0] -eq 'm' -and $Mensajes.ContainsKey($kv[1])) {
                        $clave = $kv[1]
                    }
                }
                $m = $Mensajes[$clave]
                $wav = Elegir-Al-Azar -Clave $clave -Lista $m.Wavs
                Enviar-Respuesta -Flujo $flujo -Cuerpo 'ok'
                Sonar-Aviso -Wav $wav -Veces $m.Veces -Beeps $m.Beeps
                Write-Host ("[{0}] aviso: {1}  ({2})" -f (Get-Date -Format 'HH:mm:ss'),
                                                          $m.Log,
                                                          $(if ($wav) { Split-Path $wav -Leaf } else { 'pitidos' }))
                break
            }

            '^/salud$' {
                Enviar-Respuesta -Flujo $flujo -Cuerpo 'ok'
                break
            }

            default {
                Enviar-Respuesta -Flujo $flujo -Cuerpo 'No existe' -Codigo 404 -Texto 'Not Found'
            }
        }
    }
    catch {
        # Una peticion rota no debe tirar abajo el servidor.
    }
    finally {
        if ($cliente) { try { $cliente.Close() } catch { } }
    }
}
