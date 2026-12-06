# Aviso Comida

[Español](README.md) · **English**

*"Aviso Comida"* means *"dinner call"*. Tap one button on your phone
and a PC in another room says out loud that dinner is ready. No more
shouting from the kitchen.

I made it for my family: my mom taps it and my dad's computer in the
home office speaks up, even if he is wearing headphones or in the
middle of a game.

- **One big button** you can hit without looking.
- **Audio only on the PC:** a short beep and a spoken phrase, picked at
  random and never the same one twice in a row. No windows, popups or
  notifications, so it never kicks anyone out of a fullscreen game.
- **No internet, no accounts, no apps.** The phone and the PC talk over
  the home Wi-Fi.
- **Nothing to install:** it runs on PowerShell, which ships with
  Windows.

```
Phone (browser)  ──Wi-Fi──>  PC  ──>  beep + "¡Ya está la comida!"
```

> [!NOTE]
> **Everything is in Spanish out of the box:** the phone page, the
> scripts' messages and the 7 bundled phrases (they are generic and
> don't use anyone's name). See [Using another language](#using-another-language).

## Install

You need **Windows 10 or 11** on the PC that speaks, and a phone on the
same Wi-Fi.

1. Download `AvisoComida-v1.0.0.zip` from the [latest release](https://github.com/Ayrton09/aviso-comida/releases/latest).
2. Right-click the zip → **Properties** → tick **Unblock**. Otherwise
   Windows may ask for confirmation every time the app starts.
3. Extract the folder somewhere permanent, for example
   `C:\AvisoComida`.
4. Right-click `Instalar.bat` (*install*) → **Run as administrator**.
   It opens port 8080 in the firewall (private networks only), makes
   the app start with Windows, and starts it.
5. On your phone, open the address it prints at the end (for example
   `http://192.168.1.50:8080`) and use **Add to Home screen** in the
   browser menu: it then works like an app.

Give the PC a reserved IP address in your router so the address never
changes.

To remove it, run `Desinstalar.bat` (*uninstall*) as administrator. It
stops the app and removes the firewall rule and the autostart entry.

## Troubleshooting

Run `Diagnostico.bat` on the PC. It only checks, it changes nothing:
whether the app is running and listening on the network, the firewall
rule, whether the network is set to *Public*, third-party antivirus
firewalls, and the PC's IP addresses. It ends with a summary of what to
fix.

Most common problems:

- **The Windows network is set to Public.** The firewall blocks the
  app. Switch it to *Private* in Settings → Network & Internet.
- **An antivirus with its own firewall** (Kaspersky, Norton...). A
  PowerShell script that opens a port is exactly what they look for.
  Add an exclusion for the folder, and mark the network as *trusted*
  inside the antivirus, which is a separate setting from Windows'.
- **The PC's IP changed.** The current address is always in
  `Direccion.txt` (*address*) inside the folder.

## Customizing

### The name on the page

Create a `nombre.txt` (*name*) file next to `AvisoComida.ps1`
containing just a name, for example `Ana`, and the page title becomes
"Avisar a Ana" (*"Call Ana"*). Without it, the title is "Aviso de
comida". It is read at startup: restart the PC or run `Instalar.bat`
again.

### The phrases

They are the `sonido-comida-N.wav` files in the folder. The app uses
every one it finds: add a file to add a phrase, delete it to remove
one, no code changes needed. If the number of files changes, restart
the app; if you only replace them, you don't have to.

Any `.wav` works, even one recorded on your phone. The easiest way,
though, is to generate them with Google's voices.

### Generating phrases with Google's voices

`Generar-Voces.py` (*generate voices*) creates the phrases with Gemini
TTS (`gemini-3.8-flash-tts`). Run it on **another** computer with
Python 3.8+ and ffmpeg: the PC that speaks still never touches the
internet.

1. Get a free key at <https://aistudio.google.com/apikey> and put it in
   the `GEMINI_API_KEY` environment variable, or in a `.env` file in
   the folder (`GEMINI_API_KEY=...`; it is git-ignored).
2. Copy `frases-comida.txt` to `frases-comida.ana.txt` (any
   `frases-comida.*.txt` is git-ignored) and write one phrase per line:
   `voice | style | text`. The style tells the model how to say it and
   is not read aloud.
3. Run `python Generar-Voces.py --frases frases-comida.ana.txt`. The
   phrases land in `voces-nuevas/frases-comida.ana/` so you can listen
   to them first.
4. If you like them, add `--instalar` (*install*) to replace the ones
   in the folder, then copy them to the PC that speaks.

Every phrase gets a two-tone beep in front, trimmed silence at both
ends, and the same loudness as the others.

The free tier allows **10 voices per day**. The script saves each clip
as soon as it arrives, never requests a phrase it already has, and
stops when Google says the quota is used up: run it again the next day
and it picks up where it left off.

| Option | What it does |
|---|---|
| `--frases X` | Use another phrase list; each list gets its own folder in `voces-nuevas/` |
| `--max N` | At most N requests in this run |
| `--rehacer N` | Request phrase N again (uses quota) |
| `--solo-procesar` | Rebuild beep and loudness without calling Google |
| `--listar-voces` | List voices with an Argentine accent |
| `--modelo X` | Another model, e.g. `gemini-3.8-flash-lite-tts` |
| `--instalar` | Replace the phrases in the folder with the new ones |

### Using another language

- **Phrases:** write them in your language in the phrase file and
  change the style (for example `warm and calm, British English`).
  Gemini detects the language from the text.
- **Phone page:** its text lives in the HTML inside `AvisoComida.ps1`,
  in the `$Pagina` block. Keep that file **pure ASCII** and write any
  accented letter as an HTML entity (`&eacute;` for é); see the last
  section for why.

## Files

| File | What it does |
|---|---|
| `AvisoComida.ps1` | The server |
| `Iniciar-Oculto.vbs` | Starts it without a console window |
| `Instalar.bat` / `.ps1` | Firewall rule, autostart and first start |
| `Desinstalar.bat` / `.ps1` | Undoes all of it |
| `Diagnostico.bat` / `.ps1` | Finds out why it isn't working, read-only |
| `sonido-comida-N.wav` | The phrases |
| `nombre.txt` | Optional, not included: the name shown on the page |
| `Generar-Voces.py` | Generates phrases with Google's voices |
| `frases-comida.txt` | Voice, style and text of each phrase |
| `LEEME.txt` | Full step-by-step guide for the family (Spanish) |

## How it works

- **Server:** a .NET `TcpListener` with a tiny hand-written HTTP
  parser. `HttpListener` would need a URL reservation (`netsh http add
  urlacl`) and admin rights; `TcpListener` listens on the network
  without privileges.
- **Routes:** `/` serves the page, `/avisar?m=comida` plays the call,
  and `/salud` answers `ok` (used by the installer and the
  diagnostics).
- **Audio:** plays in a separate runspace, so a five-second phrase
  doesn't block the server. A tap that arrives while one is playing is
  ignored instead of overlapping.
- **Hidden start:** through `wscript` and a `.vbs`, because
  `powershell -WindowStyle Hidden` still flashes a console for an
  instant, which is enough to minimize a fullscreen game.
- **Pure ASCII:** `AvisoComida.ps1` has no accents or emoji; the page's
  are HTML entities. Windows PowerShell 5.1 reads a file without a BOM
  as ANSI, and the BOM is easily lost when copying or editing.
- **Security:** there is no password. Anyone on the home Wi-Fi can make
  it speak, and nothing else. The firewall rule only opens the port on
  private networks.
