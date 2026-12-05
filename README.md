# Aviso Comida

Mi mamá toca un botón en el celular y la computadora de mi papá, en la
oficina, dice en voz alta que la comida está lista. Así no hay que
gritarle desde la cocina.

- **Un solo botón** grande en el celular, que se toca sin mirar.
- **Solo audio** en la PC: un pitido y una de 7 frases con voz, elegida
  al azar y sin repetir la anterior. No abre ventanas ni
  notificaciones, para no sacarlo del juego.
- **Sin internet, sin cuentas, sin apps.** Todo pasa por la WiFi de
  casa entre el celular y la PC.

```
Celular (navegador)  ──HTTP──>  PC de la oficina
   un botón                     AvisoComida.ps1 ──> pitido + frase .wav
```

## Requisitos

- **PC que avisa:** Windows 10 u 11 con PowerShell 5.1, el que viene
  con Windows. No hace falta instalar nada más.
- **Celular:** cualquier navegador, conectado a la misma WiFi.
- **Solo para generar voces nuevas:** otra PC con Python 3.8+ y
  ffmpeg, y una clave gratis de Google AI Studio.

## Instalación

1. Copiar la carpeta en la PC de la oficina, en un lugar donde no se
   borre (por ejemplo `C:\AvisoComida` o el Escritorio).
2. Clic derecho en `Instalar.bat` → **Ejecutar como administrador**.
   Abre el puerto 8080 en el firewall (solo en redes privadas), deja
   el aviso arrancando solo con Windows y lo prende.
3. Anotar la dirección que muestra al final, por ejemplo
   `http://192.168.0.49:8080`.
4. Abrirla en el celular y, desde el menú del navegador, **Agregar a
   pantalla principal**: queda como una app.

Conviene reservarle la IP a la PC en el router para que la dirección
no cambie. Está explicado, paso a paso, en `LEEME.txt`.

Para sacarlo: `Desinstalar.bat` como administrador. Borra la regla del
firewall y el arranque automático, y lo apaga.

## Si no anda

Correr `Diagnostico.bat` en la PC de la oficina. Solo revisa, no
cambia nada: si el programa está corriendo, si escucha en la red, la
regla del firewall, si la red está marcada como *Pública*, si hay un
antivirus con firewall propio y las IP de la PC. Al final resume qué
arreglar.

Los problemas más comunes:

- **La red de Windows está como Pública.** El firewall bloquea el
  aviso. Cambiarla a *Privada* en Configuración → Red e Internet.
- **Antivirus con firewall propio** (Kaspersky, Norton, etc.). Un
  script de PowerShell que abre un puerto es justo lo que buscan.
  Agregar una exclusión para la carpeta y marcar la red como *de
  confianza* dentro del antivirus, que es una opción distinta de la de
  Windows.
- **Cambió la IP de la PC.** La dirección nueva queda escrita en
  `Direccion.txt`, dentro de la carpeta.

## Las frases

Son los `sonido-comida-N.wav` de la carpeta. El programa usa todos los
que encuentre al arrancar: para agregar una frase se pone un archivo
más y para sacarla se borra, sin tocar código. Si se cambia la
cantidad, hay que reiniciar el aviso (o la PC). Si solo se reemplazan
los archivos con los mismos nombres, no hace falta.

Las 7 actuales están hechas con las voces de Google (Gemini TTS:
Sulafat, Algieba y Achird, con estilo rioplatense). Las anteriores,
hechas con `edge-tts`, siguen en el historial de git.

### Generar frases nuevas con las voces de Google

`Generar-Voces.py` crea las frases con `gemini-3.8-flash-tts`. Se
corre en **otra** computadora: la PC de la oficina sigue sin usar
internet y solo reproduce los `.wav`.

1. Sacar una clave en <https://aistudio.google.com/apikey>. Dejarla en
   la variable de entorno `GEMINI_API_KEY` o en un archivo `.env` en
   esta carpeta (`GEMINI_API_KEY=...`; está en el `.gitignore`).
2. Escribir las frases en `frases-comida.txt`, una por línea:
   `voz | estilo | texto`. El estilo dice cómo tiene que sonar, no se
   lee en voz alta.
3. Correr `python Generar-Voces.py`. Deja las frases en
   `voces-nuevas/` para escucharlas antes de usarlas.
4. Si gustan: `python Generar-Voces.py --instalar` reemplaza las de la
   carpeta. Después se copian a la PC de la oficina.

Cada frase arranca con un pitido de dos tonos, tiene los silencios de
las puntas recortados y el mismo volumen que las demás.

El plan gratis da pocas voces por día (alrededor de 10, y unas 3 por
minuto). Por eso el script guarda cada audio apenas llega, nunca
vuelve a pedir una frase que ya tiene y, si Google corta por cupo, se
detiene: al día siguiente se vuelve a correr y sigue donde quedó.

| Opción | Qué hace |
|---|---|
| `--max N` | Como mucho N pedidos en esta corrida |
| `--rehacer N` | Vuelve a pedir la frase N (gasta cupo) |
| `--solo-procesar` | Rearma pitido y volumen sin pedir nada a Google |
| `--listar-voces` | Busca voces con acento argentino en la biblioteca extendida |
| `--modelo X` | Usa otro modelo, por ejemplo `gemini-3.8-flash-lite-tts` |
| `--instalar` | Reemplaza las frases de la carpeta por las nuevas |

## Archivos

| Archivo | Qué hace |
|---|---|
| `AvisoComida.ps1` | El servidor |
| `Iniciar-Oculto.vbs` | Lo arranca sin ventana de consola |
| `Instalar.bat` / `.ps1` | Firewall, arranque automático y primer arranque |
| `Desinstalar.bat` / `.ps1` | Revierte todo |
| `Diagnostico.bat` / `.ps1` | Revisa por qué no anda, sin cambiar nada |
| `sonido-comida-N.wav` | Las frases |
| `Generar-Voces.py` | Genera las frases con las voces de Google (se corre en otra PC) |
| `frases-comida.txt` | Texto, voz y estilo de cada frase |
| `LEEME.txt` | Instructivo completo para la familia, en castellano |

## Cómo está hecho

- **Servidor:** un `TcpListener` de .NET con un parser HTTP mínimo
  hecho a mano. No usa `HttpListener` porque necesita una reserva de
  URL (`netsh http add urlacl`) y permisos de administrador cada vez
  que arranca. `TcpListener` escucha en cualquier interfaz sin
  privilegios.
- **Rutas:** `/` devuelve la página, `/avisar?m=comida` hace sonar el
  aviso y `/salud` responde `ok` (la usan el instalador y el
  diagnóstico).
- **Audio:** se reproduce en un runspace aparte, así una frase de
  cinco segundos no frena el servidor. Si llega otro toque mientras
  suena, se ignora en vez de encimarse.
- **Arranque oculto:** se hace con `wscript` + `.vbs`, porque
  `powershell -WindowStyle Hidden` igual muestra la consola un
  instante, y eso alcanza para sacar a un juego de pantalla completa.
- **Todo en ASCII:** `AvisoComida.ps1` está escrito sin acentos ni
  emojis, y los acentos de la página van como entidades HTML.
  PowerShell 5.1 lee el archivo como ANSI si no tiene BOM, y el BOM se
  pierde fácil al copiar o al editar con el Bloc de notas.
- **Seguridad:** no hay contraseña. Cualquiera conectado a la WiFi de
  casa puede hacer sonar el aviso, y no puede hacer nada más. El
  firewall solo abre el puerto en redes privadas, así que la PC no
  queda expuesta en una red pública.
