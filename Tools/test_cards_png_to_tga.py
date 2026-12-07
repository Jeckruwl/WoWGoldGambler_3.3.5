#!/usr/bin/env python3
"""Test del convertitore di carte: verifica le regole del client 3.3.5a.

Eseguibile senza dipendenze esterne a Pillow:
    python3 Tools/test_cards_png_to_tga.py
"""
import os
import shutil
import struct
import subprocess
import sys
import tempfile

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "cards_png_to_tga.py")

failures = []


def check(cond, msg):
    if not cond:
        failures.append(msg)
        print("  [FAIL] " + msg)


def read_tga_header(path):
    with open(path, "rb") as fh:
        h = fh.read(18)
    return {
        "id_len": h[0],
        "type": h[2],
        "width": struct.unpack("<H", h[12:14])[0],
        "height": struct.unpack("<H", h[14:16])[0],
        "bpp": h[16],
        "bottom_left": bool(h[17] & 0x20),
    }


def main():
    work = tempfile.mkdtemp(prefix="cards_test_")
    src = os.path.join(work, "png")
    dst = os.path.join(work, "tga")
    os.makedirs(src)

    # immagine asimmetrica: banda rossa in alto, blu pieno sotto
    asym = Image.new("RGBA", (64, 128), (0, 0, 255, 255))
    for y in range(32):
        for x in range(64):
            asym.putpixel((x, y), (255, 0, 0, 255))
    asym.save(os.path.join(src, "asym.png"))

    # dimensioni non potenza di 2
    Image.new("RGB", (200, 280), (10, 200, 10)).save(os.path.join(src, "odd.png"))
    # gia' potenza di 2
    Image.new("RGBA", (128, 256), (30, 30, 200, 255)).save(os.path.join(src, "ok.png"))

    result = subprocess.run(
        [sys.executable, TOOL, src, dst, "--size", "256"],
        capture_output=True, text=True)
    print(result.stdout.strip())
    if result.returncode != 0:
        print(result.stderr)
    check(result.returncode == 0, "il convertitore termina senza errori")

    produced = sorted(os.listdir(dst)) if os.path.isdir(dst) else []
    check(len(produced) == 3, f"produce 3 file (trovati {len(produced)}: {produced})")

    for name in produced:
        header = read_tga_header(os.path.join(dst, name))
        check(header["type"] == 2, f"{name}: immagine non compressa (type 2)")
        check(header["bpp"] == 32, f"{name}: 32 bit per pixel")
        check(header["bottom_left"], f"{name}: origine in basso a sinistra")
        check(header["id_len"] == 0, f"{name}: nessun campo id")
        for side in (header["width"], header["height"]):
            check(side & (side - 1) == 0 and 32 <= side <= 1024,
                  f"{name}: lato {side} non e' una potenza di 2 valida")

    # l'orientamento non deve cambiare: rosso in alto, blu in basso
    asym_path = os.path.join(dst, "asym.tga")
    check(os.path.isfile(asym_path), "esiste asym.tga")
    if os.path.isfile(asym_path):
        with Image.open(asym_path) as im:
            im = im.convert("RGBA")
            w, h = im.size
            px = im.load()
            top = px[w // 2, 0]
            bottom = px[w // 2, h - 1]
        check(top[0] > 200 and top[2] < 60, f"alto rosso (trovato {top})")
        check(bottom[2] > 200 and bottom[0] < 60, f"basso blu (trovato {bottom})")

    # il TGA deve essere rileggibile da Pillow (proxy di un file valido)
    for name in produced:
        try:
            with Image.open(os.path.join(dst, name)) as im:
                im.load()
        except Exception as exc:  # noqa: BLE001
            check(False, f"{name}: il TGA non e' rileggibile ({exc})")

    shutil.rmtree(work, ignore_errors=True)

    print()
    if failures:
        print(f"FALLITI: {len(failures)}")
        return 1
    print("TUTTI I CONTROLLI PASSANO")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
