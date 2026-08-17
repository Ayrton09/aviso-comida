# Aviso Comida

Mi mamá toca un botón en el celular y suena la computadora de mi papá
en la oficina, para no tener que gritarle desde la cocina.

Un servidor mínimo en PowerShell que corre en la PC de la oficina y
sirve una página con un botón. Al tocarlo, la PC reproduce una de
siete frases grabadas con voz, elegida al azar.

**Solo audio.** No abre ventanas, ni carteles, ni notificaciones: una
ventana `TopMost` le robaría el foco al juego y podría minimizarlo.

No usa internet, ni cuentas, ni apps. Todo pasa por la WiFi de casa
entre el celular y la PC.

## Cómo funciona

```
Celular (Chrome)  ──HTTP──>  PC de la oficina
   un botón                  AvisoComida.ps1
                             reproduce un .wav
```

El servidor es un `TcpListener` de .NET con un parser HTTP mínimo
hecho a mano. Se usa `TcpListener` en vez de `HttpListener` a
propósito: `HttpListener` necesita una reserva de URL (`netsh http
add urlacl`) y por lo tanto permisos de administrador cada vez,
mientras que `TcpListener` puede escuchar en cualquier interfaz sin
privilegios.

El audio se reproduce en un runspace aparte, así una frase de cinco
segundos no bloquea el bucle que atiende las peticiones.

## Archivos

| Archivo | Qué hace |
|---|---|
| `AvisoComida.ps1` | El servidor |
| `Iniciar-Oculto.vbs` | Lo arranca sin ventana de consola |
| `Instalar.bat` / `.ps1` | Regla de firewall + arranque automático |
| `Desinstalar.bat` / `.ps1` | Revierte todo |
| `Diagnostico.bat` / `.ps1` | Revisa por qué no anda |
| `sonido-comida-N.wav` | Las 7 frases |
| `LEEME.txt` | Instructivo completo, en castellano |

## Instalación

1. Copiar la carpeta a `C:\AvisoComida` en la PC de la oficina
2. Clic derecho en `Instalar.bat` → Ejecutar como administrador
3. Anotar la dirección que muestra (`http://IP:8080`)
4. Abrirla en el celular y "Agregar a pantalla principal"

Los detalles y la solución de problemas están en `LEEME.txt`.

## Los sonidos

Las siete frases se generaron con `edge-tts` usando las voces
neuronales argentinas `es-AR-ElenaNeural` y `es-AR-TomasNeural`, con
un pitido de dos tonos adelante, silencio recortado en ambas puntas y
normalización de volumen.

Para cambiarlas no hace falta tocar código: el script levanta todos
los `sonido-comida-*.wav` que encuentre en la carpeta y elige uno al
azar, evitando repetir el de la vez anterior. Agregar una frase es
poner un archivo más; sacarla, borrarlo.

## Notas

`AvisoComida.ps1` está escrito **sin acentos ni emojis**, y los
acentos de la página web van como entidades HTML. PowerShell 5.1
interpreta el archivo como ANSI si no tiene BOM, y el BOM se pierde
con facilidad al copiar entre máquinas o al editar con el Bloc de
notas. Manteniéndolo en ASCII, funciona siempre.

Los antivirus con firewall propio (Kaspersky, Norton) suelen bloquear
esto: un script de PowerShell que abre un puerto es el perfil exacto
de lo que buscan. Hay que agregar una exclusión para la carpeta y
revisar que la red figure como *de confianza* dentro del antivirus,
que es una clasificación distinta de la de Windows.
