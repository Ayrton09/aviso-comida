' =====================================================================
'  Arranca AvisoComida.ps1 sin mostrar ninguna ventana de consola.
'  Lo usa el acceso directo de Inicio que crea Instalar.ps1.
'
'  Se usa un .vbs porque "powershell -WindowStyle Hidden" igual muestra
'  la ventana un instante al arrancar; wscript con estilo 0 no muestra
'  nada, asi no le roba el foco a un juego en pantalla completa.
'
'  Archivo en ASCII puro a proposito (ver la nota en AvisoComida.ps1).
' =====================================================================

Option Explicit

Dim fso, shell, carpeta, script, comando

Set fso   = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

' La carpeta donde esta este .vbs (funciona aunque tenga espacios).
carpeta = fso.GetParentFolderName(WScript.ScriptFullName)
script  = fso.BuildPath(carpeta, "AvisoComida.ps1")

If Not fso.FileExists(script) Then
    ' Sin consola no hay donde avisar, y no queremos carteles: se sale.
    WScript.Quit 1
End If

shell.CurrentDirectory = carpeta

comando = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden " & _
          "-File """ & script & """"

' 0 = ventana oculta, False = no esperar a que termine.
shell.Run comando, 0, False
