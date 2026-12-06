# Aviso Comida

**Español** · [English](README.en.md)

Un botón en el celular hace que la PC de otra habitación diga en voz
alta que la comida está lista. Así no hay que gritar desde la cocina.

Lo hice para mi casa: mi mamá lo toca y suena la computadora de mi
papá, en la oficina, aunque esté con auriculares o en medio de un
juego.

- **Un solo botón**, grande, que se toca sin mirar.
- **Solo audio en la PC:** un pitido y una frase con voz, elegida al
  azar y sin repetir la anterior. No abre ventanas ni notificaciones,
  así no saca a nadie de un juego en pantalla completa.
- **Sin internet, sin cuentas, sin apps.** El celular y la PC se
  hablan por la WiFi de casa.
- **Nada que instalar:** usa PowerShell, que ya viene con Windows.

```
Celular (navegador)  ──WiFi──>  PC  ──>  pitido + "¡Ya está la comida!"
```

> [!NOTE]
> **Las frases que trae son genéricas.** Las de mi casa dicen el
> nombre de mi papá y no están en el repo. Si querés que digan un
> nombre, ver [Personalizar](#personalizar).

## Instalación

Requiere **Windows 10 u 11** en la PC que avisa, y un celular en la
misma WiFi.

1. Bajar `AvisoComida-v1.0.0.zip` de la [última versión](https://github.com/Ayrton09/aviso-comida/releases/latest).
2. Clic derecho en el zip → **Propiedades** → tildar **Desbloquear**.
   Si no, Windows puede preguntar cada vez que arranca el aviso.
3. Descomprimir la carpeta en un lugar donde no se borre, por ejemplo
   `C:\AvisoComida`.
4. Clic derecho en `Instalar.bat` → **Ejecutar como administrador**.
   Abre el puerto 8080 en el firewall (solo en redes privadas), deja
   el aviso arrancando con Windows y lo prende.
5. Abrir en el celular la dirección que muestra al final (por ejemplo
   `http://192.168.1.50:8080`) y, desde el menú del navegador,
   **Agregar a pantalla principal**: queda como una app.

Conviene reservarle la IP a la PC en el router, así la dirección no
cambia. El paso a paso está en `LEEME.txt`.

Para sacarlo: `Desinstalar.bat` como administrador. Lo apaga y borra
la regla del firewall y el arranque automático.

## Si no anda

Correr `Diagnostico.bat` en la PC. Solo revisa, no cambia nada: si el
programa está corriendo y escuchando en la red, la regla del firewall,
si la red está como *Pública*, si hay un antivirus con firewall propio
y las IP de la PC. Al final resume qué arreglar.

Lo más común:

- **La red de Windows está como Pública.** El firewall bloquea el
  aviso. Cambiarla a *Privada* en Configuración → Red e Internet.
- **Un antivirus con firewall propio** (Kaspersky, Norton...). Un
  script de PowerShell que abre un puerto es justo lo que buscan.
  Agregar una exclusión para la carpeta y marcar la red como *de
  confianza* dentro del antivirus, que es una opción distinta de la de
  Windows.
- **Cambió la IP de la PC.** La dirección actual siempre está en
  `Direccion.txt`, dentro de la carpeta.

## Personalizar

### El nombre en la página

Crear un `nombre.txt` al lado de `AvisoComida.ps1`, con solo el nombre
(por ejemplo `Ana`), y la página dice "Avisar a Ana". Sin ese archivo
dice "Aviso de comida". Se lee al arrancar: reiniciar la PC o correr
`Instalar.bat` de nuevo.

### Las frases

Son los `sonido-comida-N.wav` de la carpeta. El programa usa todos los
que encuentre: para agregar una frase se pone otro archivo y para
sacarla se borra, sin tocar código. Si cambia la cantidad, hay que
reiniciar el aviso; si solo se reemplazan, no.

Sirve cualquier `.wav`, incluso uno grabado con el celular. Pero lo
más cómodo es generarlas con las voces de Google.

### Generar frases con las voces de Google

`Generar-Voces.py` crea las frases con Gemini TTS
(`gemini-3.8-flash-tts`). Se corre en **otra** computadora, con Python
3.8+ y ffmpeg: la PC que avisa sigue sin usar internet.

1. Sacar una clave gratis en <https://aistudio.google.com/apikey> y
   dejarla en la variable de entorno `GEMINI_API_KEY`, o en un `.env`
   en la carpeta (`GEMINI_API_KEY=...`; está en el `.gitignore`).
2. Copiar `frases-comida.txt` como `frases-comida.ana.txt` (los
   `frases-comida.*.txt` no se suben a git) y escribir las frases, una
   por línea: `voz | estilo | texto`. El estilo dice cómo tiene que
   sonar y no se lee en voz alta.
3. `python Generar-Voces.py --frases frases-comida.ana.txt`. Deja las
   frases en `voces-nuevas/frases-comida.ana/` para escucharlas.
4. Si gustan, agregar `--instalar` para reemplazar las de la carpeta,
   y copiarlas a la PC que avisa.

Cada frase sale con un pitido de dos tonos adelante, sin silencios en
las puntas y con el mismo volumen que las demás.

El plan gratis da **10 voces por día**. El script guarda cada audio
apenas llega, nunca vuelve a pedir una frase que ya tiene y, si Google
corta, se detiene: al otro día se corre de nuevo y sigue donde quedó.

| Opción | Qué hace |
|---|---|
| `--frases X` | Usa otra lista; cada una tiene su carpeta en `voces-nuevas/` |
| `--max N` | Como mucho N pedidos en esta corrida |
| `--rehacer N` | Vuelve a pedir la frase N (gasta cupo) |
| `--solo-procesar` | Rearma pitido y volumen sin pedir nada a Google |
| `--listar-voces` | Busca voces con acento argentino |
| `--modelo X` | Otro modelo, por ejemplo `gemini-3.8-flash-lite-tts` |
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
| `nombre.txt` | Opcional, no viene: el nombre para la página |
| `Generar-Voces.py` | Genera frases con las voces de Google |
| `frases-comida.txt` | Texto, voz y estilo de cada frase |
| `LEEME.txt` | Instructivo completo, pensado para la familia |

## Cómo está hecho

- **Servidor:** un `TcpListener` de .NET con un parser HTTP mínimo
  hecho a mano. `HttpListener` necesitaría una reserva de URL (`netsh
  http add urlacl`) y permisos de administrador; `TcpListener` escucha
  en la red sin privilegios.
- **Rutas:** `/` es la página, `/avisar?m=comida` hace sonar el aviso
  y `/salud` responde `ok` (la usan el instalador y el diagnóstico).
- **Audio:** suena en un runspace aparte, así una frase de cinco
  segundos no frena el servidor. Si llega otro toque mientras suena,
  se ignora en vez de encimarse.
- **Arranque oculto:** con `wscript` y un `.vbs`, porque `powershell
  -WindowStyle Hidden` igual muestra la consola un instante, y eso
  alcanza para sacar a un juego de pantalla completa.
- **ASCII puro:** `AvisoComida.ps1` no tiene acentos ni emojis; los de
  la página van como entidades HTML. PowerShell 5.1 lee como ANSI un
  archivo sin BOM, y el BOM se pierde fácil al copiar o editar.
- **Seguridad:** no hay contraseña. Cualquiera en la WiFi de casa
  puede hacer sonar el aviso, y nada más. El firewall abre el puerto
  solo en redes privadas.
