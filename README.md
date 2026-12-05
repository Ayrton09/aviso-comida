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
| `Generar-Voces.py` | Genera las frases con las voces de Google (se corre en otra PC) |
| `frases-comida.txt` | Texto, voz y estilo de cada frase |
| `LEEME.txt` | Instructivo completo, en castellano |

## Instalación

1. Copiar la carpeta a `C:\AvisoComida` en la PC de la oficina
2. Clic derecho en `Instalar.bat` → Ejecutar como administrador
3. Anotar la dirección que muestra (`http://IP:8080`)
4. Abrirla en el celular y "Agregar a pantalla principal"

Los detalles y la solución de problemas están en `LEEME.txt`.

## Los sonidos

Las siete frases se generaron con Gemini TTS (voces Sulafat, Algieba
y Achird, con estilo rioplatense), con un pitido de dos tonos
adelante, silencio recortado en ambas puntas y normalización de
volumen. Las versiones anteriores, hechas con `edge-tts`, quedan en el
historial de git.

### Generarlas con las voces de Google

`Generar-Voces.py` las rehace con Gemini TTS (`gemini-3.8-flash-tts`).
Se corre en **otra** computadora: la PC de la oficina sigue sin usar
internet y solo reproduce los `.wav` resultantes.

1. Sacar una clave en <https://aistudio.google.com/apikey> y ponerla en
   un `.env` en esta carpeta: `GEMINI_API_KEY=...` (está en el
   `.gitignore`).
2. Editar las frases en `frases-comida.txt` (`voz | estilo | texto`).
3. `python Generar-Voces.py`: genera en `voces-nuevas/` las que falten.
4. Escucharlas y, si gustan, `python Generar-Voces.py --instalar`.

El plan gratis da pocas voces por día (alrededor de 10, y 3 por
minuto). El script guarda cada audio apenas llega, nunca repite un
pedido ya hecho y, si se acaba el cupo, se detiene: al día siguiente se
vuelve a correr y sigue donde quedó. Otras opciones: `--max N`,
`--rehacer N`, `--solo-procesar` (rearma pitido y volumen sin pedir
nada) y `--listar-voces` (voces con acento argentino de la biblioteca
extendida). Necesita Python y ffmpeg, sin paquetes extra.

Para cambiarlas a mano no hace falta tocar código: el script levanta todos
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
