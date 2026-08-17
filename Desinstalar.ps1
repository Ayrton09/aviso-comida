# Saca todo lo que dejo el instalador.
# Archivo en ASCII puro a proposito (ver la nota en AvisoComida.ps1).

$ErrorActionPreference = 'Continue'
$regla = 'Aviso Comida'

# --- Pedir permisos de administrador si hace falta -------------------
$identidad = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identidad)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host ''
    Write-Host '  Pidiendo permisos de administrador...' -ForegroundColor Yellow
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`""
        )
    } catch {
        Write-Host '  No se aceptaron los permisos. No se desinstalo nada.' -ForegroundColor Red
        Read-Host '  Enter para salir'
    }
    exit
}

Write-Host ''
Write-Host '  Desinstalando Aviso Comida' -ForegroundColor Cyan
Write-Host '  ---------------------------------------------------'

Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*AvisoComida.ps1*' -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Write-Host '  [ok] Aviso detenido' -ForegroundColor Green

try {
    Get-NetFirewallRule -DisplayName $regla -ErrorAction SilentlyContinue |
        Remove-NetFirewallRule -ErrorAction SilentlyContinue
} catch { }
netsh advfirewall firewall delete rule "name=$regla" | Out-Null
Write-Host '  [ok] Regla de Firewall eliminada' -ForegroundColor Green

$acceso = Join-Path ([Environment]::GetFolderPath('Startup')) 'Aviso Comida.lnk'
if (Test-Path $acceso) { Remove-Item $acceso -Force -ErrorAction SilentlyContinue }
Write-Host '  [ok] Arranque automatico eliminado' -ForegroundColor Green

Write-Host ''
Write-Host '  Listo. Ya podes borrar esta carpeta si queres.'
Write-Host ''
Read-Host '  Enter para cerrar'
