"""
Generar-Voces.py - genera las frases del aviso con las voces de Google (Gemini TTS).

Se corre en TU computadora, no en la de la oficina: el aviso sigue sin usar
internet, solo reproduce los .wav que salen de aca.

El plan gratis de Gemini da pocas voces por dia (alrededor de 10, y como
mucho unas 3 por minuto). Por eso el script:
  - guarda cada audio apenas lo recibe (en voces-nuevas/<lista>/crudo/),
  - nunca vuelve a pedir una frase que ya tiene,
  - si se acaba el cupo, se detiene y avisa: al otro dia lo corres de nuevo
    y sigue donde quedo.

Uso:
  python Generar-Voces.py                  genera las frases que falten
  python Generar-Voces.py --max 3          como mucho 3 pedidos hoy
  python Generar-Voces.py --rehacer 4      vuelve a pedir la frase 4 (gasta cupo)
  python Generar-Voces.py --solo-procesar  rearma los .wav sin pedir nada
  python Generar-Voces.py --listar-voces   voces con acento argentino (no gasta cupo de voz)
  python Generar-Voces.py --instalar       pone las frases nuevas en lugar de las viejas
  python Generar-Voces.py --frases otra.txt  usa otra lista de frases (con cualquier opcion)

La clave se saca de https://aistudio.google.com/apikey y va en un archivo
.env al lado de este script (no se sube a GitHub):
  GEMINI_API_KEY=tu-clave

Necesita Python 3.8+ y ffmpeg en el PATH. No usa paquetes extra.
"""

import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import wave
from pathlib import Path

CARPETA = Path(__file__).resolve().parent
# Se ajustan en main() segun --frases: cada lista tiene su propia carpeta
# en voces-nuevas/, asi los audios de una lista no se mezclan con otra.
FRASES = CARPETA / "frases-comida.txt"
SALIDA = CARPETA / "voces-nuevas" / FRASES.stem
CRUDO = SALIDA / "crudo"
API = "https://generativelanguage.googleapis.com/v1beta"
MODELO = "gemini-3.8-flash-tts"


class CupoAgotado(Exception):
    pass


# ---------------------------------------------------------------------------
# Frases y clave
# ---------------------------------------------------------------------------
def leer_frases():
    frases = []
    for linea in FRASES.read_text(encoding="utf-8").splitlines():
        linea = linea.strip()
        if not linea or linea.startswith("#"):
            continue
        partes = [p.strip() for p in linea.split("|", 2)]
        if len(partes) != 3 or not all(partes):
            sys.exit(f"Linea mal armada en {FRASES.name} (tiene que ser voz | estilo | texto):\n  {linea}")
        voz, estilo, texto = partes
        frases.append({"n": len(frases) + 1, "voz": voz, "estilo": estilo, "texto": texto})
    if not frases:
        sys.exit(f"No hay frases en {FRASES.name}.")
    return frases


def leer_clave():
    clave = os.environ.get("GEMINI_API_KEY", "").strip()
    env = CARPETA / ".env"
    if not clave and env.exists():
        for linea in env.read_text(encoding="utf-8").splitlines():
            nombre, _, valor = linea.partition("=")
            if nombre.strip() == "GEMINI_API_KEY":
                clave = valor.strip().strip('"').strip("'")
    if not clave:
        sys.exit("Falta la clave. Crea un archivo .env al lado de este script con:\n"
                 "  GEMINI_API_KEY=tu-clave\n"
                 "(se saca de https://aistudio.google.com/apikey)")
    return clave


# ---------------------------------------------------------------------------
# Gemini
# ---------------------------------------------------------------------------
def llamar(clave, metodo, ruta, cuerpo=None):
    datos = json.dumps(cuerpo).encode("utf-8") if cuerpo is not None else None
    pedido = urllib.request.Request(f"{API}/{ruta}", data=datos, method=metodo, headers={
        "x-goog-api-key": clave,
        "Content-Type": "application/json",
    })
    try:
        with urllib.request.urlopen(pedido, timeout=120) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        detalle = e.read().decode("utf-8", "replace")
        try:
            error = json.loads(detalle)
            if isinstance(error, list):
                error = error[0]
            detalle = error["error"]["message"]
        except Exception:
            pass
        if e.code == 429:
            raise CupoAgotado(detalle)
        sys.exit(f"Google respondio {e.code}: {detalle}")
    except urllib.error.URLError as e:
        sys.exit(f"No se pudo conectar con Google: {e.reason}")


def buscar_audio(nodo):
    """Devuelve el audio en base64 del JSON de respuesta, este donde este."""
    if isinstance(nodo, dict):
        if nodo.get("type") == "audio" and isinstance(nodo.get("data"), str):
            return nodo["data"]
        inline = nodo.get("inlineData") or nodo.get("inline_data")
        if isinstance(inline, dict) and isinstance(inline.get("data"), str):
            return inline["data"]
        hijos = nodo.values()
    elif isinstance(nodo, list):
        hijos = nodo
    else:
        return None
    for hijo in hijos:
        encontrado = buscar_audio(hijo)
        if encontrado:
            return encontrado
    return None


def pedir_voz(clave, modelo, frase, destino):
    respuesta = llamar(clave, "POST", "interactions", {
        "model": modelo,
        "input": [{
            "type": "user_input",
            "content": [{
                "type": "text",
                "text": frase["texto"],
                "annotations": [{"type": "speech_metadata", "style": frase["estilo"]}],
            }],
        }],
        "response_format": {"type": "audio"},
        "generation_config": {"speech_config": [{"voice": frase["voz"]}]},
    })
    audio = buscar_audio(respuesta)
    if not audio:
        sys.exit("La respuesta de Google no trajo audio:\n" + json.dumps(respuesta, ensure_ascii=False)[:800])

    datos = base64.b64decode(audio)
    temporal = destino.with_suffix(".tmp")
    if datos[:4] == b"RIFF":
        temporal.write_bytes(datos)
    else:
        # PCM crudo: 24 kHz, mono, 16 bits (lo que documenta Google).
        with wave.open(str(temporal), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(24000)
            w.writeframes(datos)
    temporal.replace(destino)


def listar_voces(clave):
    consulta = urllib.parse.urlencode({"language_code": "es", "region_code": "AR"})
    respuesta = llamar(clave, "GET", f"voices?{consulta}")
    voces = respuesta.get("voices") or next((v for v in respuesta.values() if isinstance(v, list)), [])
    if not voces:
        print("Google no devolvio voces con acento argentino. Respuesta:")
        print(json.dumps(respuesta, ensure_ascii=False, indent=2)[:2000])
        return
    print("Voces con acento argentino (usa el nombre en frases-comida.txt):\n")
    for v in voces:
        nombre = v.get("name") or v.get("voice") or "?"
        extra = ", ".join(str(v[k]) for k in ("gender", "persona", "accent", "description") if v.get(k))
        print(f"  {nombre:<28} {extra}")


# ---------------------------------------------------------------------------
# Procesado con ffmpeg: pitido + voz recortada + volumen parejo
# ---------------------------------------------------------------------------
def procesar(crudo, final):
    """Arma el .wav final igual que los originales: dos tonos de pitido,
    una pausa, y la voz sin silencios en las puntas y con volumen normalizado.
    Sale en 44.1 kHz, mono, 16 bits."""
    filtro = (
        "sine=f=880:d=0.14,volume=0.35[t1];"
        "anullsrc=r=44100:cl=mono,atrim=0:0.04[g1];"
        "sine=f=1175:d=0.18,volume=0.35[t2];"
        "anullsrc=r=44100:cl=mono,atrim=0:0.30[g2];"
        "[t1]aformat=sample_rates=44100:channel_layouts=mono,afade=t=out:st=0.12:d=0.02[a1];"
        "[t2]aformat=sample_rates=44100:channel_layouts=mono,afade=t=out:st=0.15:d=0.03[a2];"
        "[0:a]aformat=sample_rates=44100:channel_layouts=mono,"
        "silenceremove=start_periods=1:start_threshold=-45dB,"
        "areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse,"
        "loudnorm=I=-16:TP=-1:LRA=11,aresample=44100[voz];"
        "[a1][g1][a2][g2][voz]concat=n=5:v=0:a=1[salida]"
    )
    temporal = final.with_suffix(".tmp.wav")
    r = subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(crudo),
         "-filter_complex", filtro, "-map", "[salida]",
         "-ar", "44100", "-ac", "1", "-c:a", "pcm_s16le", str(temporal)],
        capture_output=True, text=True)
    if r.returncode != 0:
        temporal.unlink(missing_ok=True)
        sys.exit(f"ffmpeg fallo con {crudo.name}:\n{r.stderr.strip()}")
    temporal.replace(final)


def nombre_final(n):
    return SALIDA / f"sonido-comida-{n}.wav"


def nombre_crudo(n):
    return CRUDO / f"frase-{n}.wav"


# ---------------------------------------------------------------------------
# Instalar: reemplaza las frases viejas por las nuevas
# ---------------------------------------------------------------------------
def instalar(frases):
    faltan = [f["n"] for f in frases if not nombre_final(f["n"]).exists()]
    if faltan:
        sys.exit(f"Todavia faltan las frases {faltan}. Termina de generarlas antes de instalar.")
    viejas = sorted(CARPETA.glob("sonido-comida-*.wav"))
    for v in viejas:
        v.unlink()
    for f in frases:
        shutil.copy2(nombre_final(f["n"]), CARPETA / f"sonido-comida-{f['n']}.wav")
    print(f"Listo: {len(viejas)} frases viejas reemplazadas por {len(frases)} nuevas.")
    print("Las viejas siguen en el historial de git por si queres volver atras.")


# ---------------------------------------------------------------------------
def main():
    global FRASES, SALIDA, CRUDO

    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except Exception:
        pass

    p = argparse.ArgumentParser(description="Genera las frases del aviso con Gemini TTS.")
    p.add_argument("--frases", type=Path, default=FRASES,
                   help="archivo con las frases (default frases-comida.txt)")
    p.add_argument("--max", type=int, default=0, help="como mucho N pedidos en esta corrida")
    p.add_argument("--pausa", type=float, default=21, help="segundos entre pedidos (default 21: 3 por minuto)")
    p.add_argument("--modelo", default=MODELO, help=f"modelo de Gemini (default {MODELO})")
    p.add_argument("--rehacer", type=int, action="append", default=[], metavar="N",
                   help="vuelve a pedir la frase N aunque ya exista (se puede repetir)")
    p.add_argument("--solo-procesar", action="store_true", help="rearma los .wav desde crudo/, sin pedir nada")
    p.add_argument("--listar-voces", action="store_true", help="muestra voces con acento argentino")
    p.add_argument("--instalar", action="store_true", help="reemplaza las frases viejas por las nuevas")
    a = p.parse_args()

    FRASES = a.frases if a.frases.is_absolute() else (Path.cwd() / a.frases)
    if not FRASES.exists():
        sys.exit(f"No existe el archivo de frases: {FRASES}")
    SALIDA = CARPETA / "voces-nuevas" / FRASES.stem
    CRUDO = SALIDA / "crudo"

    if not (a.listar_voces or a.instalar) and not shutil.which("ffmpeg"):
        sys.exit("No encuentro ffmpeg. Instalalo con:  winget install Gyan.FFmpeg")

    frases = leer_frases()

    if a.instalar:
        instalar(frases)
        return

    if a.listar_voces:
        listar_voces(leer_clave())
        return

    CRUDO.mkdir(parents=True, exist_ok=True)
    for n in a.rehacer:
        nombre_crudo(n).unlink(missing_ok=True)
        nombre_final(n).unlink(missing_ok=True)

    pendientes = [f for f in frases if not nombre_crudo(f["n"]).exists()]
    pedidos = 0

    if pendientes and not a.solo_procesar:
        clave = leer_clave()
        print(f"Faltan {len(pendientes)} de {len(frases)} frases. Modelo: {a.modelo}\n")
        try:
            for f in pendientes:
                if a.max and pedidos >= a.max:
                    print(f"\nLlegue al maximo de {a.max} pedidos para hoy.")
                    break
                if pedidos:
                    time.sleep(a.pausa)
                print(f"  [{f['n']}] {f['voz']:<10} {f['texto']}")
                pedir_voz(clave, a.modelo, f, nombre_crudo(f["n"]))
                pedidos += 1
        except CupoAgotado as e:
            print(f"\nSe acabo el cupo gratis de Google por ahora ({e}).")
            print("Lo que ya se genero quedo guardado. Corre el script de nuevo mas tarde")
            print("o manana (el cupo diario se renueva a medianoche de California).")

    # Procesa todo lo que tenga audio crudo y le falte (o haya que rehacer) el final.
    hechas = 0
    for f in frases:
        crudo, final = nombre_crudo(f["n"]), nombre_final(f["n"])
        if crudo.exists() and (a.solo_procesar or not final.exists()):
            procesar(crudo, final)
            hechas += 1

    listas = [f["n"] for f in frases if nombre_final(f["n"]).exists()]
    faltan = [f["n"] for f in frases if f["n"] not in listas]
    print(f"\nPedidos a Google en esta corrida: {pedidos}. Archivos armados: {hechas}.")
    print(f"Listas: {listas or 'ninguna'}   Faltan: {faltan or 'ninguna'}")
    if faltan:
        print("Volve a correr el script para seguir.")
    else:
        print(f"Estan todas en {SALIDA.relative_to(CARPETA)}. Escuchalas y, si te gustan:")
        extra = "" if FRASES.name == "frases-comida.txt" else f" --frases {FRASES.name}"
        print(f"  python Generar-Voces.py{extra} --instalar")


if __name__ == "__main__":
    main()
