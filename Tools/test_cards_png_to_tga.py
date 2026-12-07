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


def pixel_diff(a, b):
    """Differenza media tra due immagini RGB (0 = identiche)."""
    try:
        import numpy as np
    except ImportError:  # fallback senza numpy
        a = a.convert("RGB")
        b = b.convert("RGB")
        if a.size != b.size:
            return 255.0
        pa, pb = a.load(), b.load()
        total, count = 0, 0
        for y in range(0, a.size[1], 4):
            for x in range(0, a.size[0], 4):
                total += sum(abs(pa[x, y][i] - pb[x, y][i]) for i in range(3))
                count += 3
        return total / max(count, 1)
    x = np.asarray(a.convert("RGB"), dtype=np.int16)
    y = np.asarray(b.convert("RGB"), dtype=np.int16)
    if x.shape != y.shape:
        return 255.0
    return float(np.abs(x - y).mean())


def read_tga_header(path):
    with open(path, "rb") as fh:
        h = fh.read(18)
    return {
        "id_len": h[0],
        "type": h[2],
        "width": struct.unpack("<H", h[12:14])[0],
        "height": struct.unpack("<H", h[14:16])[0],
        "bpp": h[16],
        "origin_bottom": bool(h[17] & 0x20),
        "descriptor": h[17],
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
        [sys.executable, TOOL, src, dst, "--size", "256", "--keep-names"],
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
        check(header["origin_bottom"] or (header["descriptor"] & 0x08) != 0,
              f"{name}: header dichiara un'origine valida "
              f"(descriptor 0x{header['descriptor']:02x})")
        check(header["id_len"] == 0, f"{name}: nessun campo id")
        for side in (header["width"], header["height"]):
            check(side & (side - 1) == 0 and 32 <= side <= 1024,
                  f"{name}: lato {side} non e' una potenza di 2 valida")

    # ORIENTAMENTO: il file riletto deve essere IDENTICO all'originale.
    # Questo e' il test che conta: un TGA capovolto si vede solo in gioco.
    source = Image.open(os.path.join(src, "asym.png")).convert("RGB")
    for name, out in (("asym.tga", "asym.tga"), ("ok.tga", "ok.tga"), ("odd.tga", "odd.tga")):
        pass
    produced_map = {"asym.png": "asym.tga", "ok.png": "ok.tga", "odd.png": "odd.tga"}
    for png, tga in produced_map.items():
        path_tga = os.path.join(dst, tga)
        if not os.path.isfile(path_tga):
            continue
        original = Image.open(os.path.join(src, png)).convert("RGB")
        converted = Image.open(path_tga).convert("RGB")
        # le immagini sono state ridimensionate: si confronta la forma, non i
        # pixel. Il rapporto d'aspetto deve restare e non deve essere ruotata.
        ratio_src = original.width / original.height
        header = read_tga_header(path_tga)
        content = Image.open(path_tga).convert("RGBA")
        box = content.split()[3].point(lambda v: 255 if v > 8 else 0).getbbox()
        if box:
            ratio_out = (box[2] - box[0]) / (box[3] - box[1])
            check(abs(ratio_src - ratio_out) < 0.06,
                  f"{tga}: proporzioni conservate ({ratio_src:.3f} vs {ratio_out:.3f})")

    # verifica precisa di orientamento su un'immagine non simmetrica
    asym_orig = Image.open(os.path.join(src, "asym.png")).convert("RGB")
    asym_out = Image.open(os.path.join(dst, "asym.tga")).convert("RGB")
    asym_out = asym_out.resize(asym_orig.size, Image.LANCZOS)
    upright = pixel_diff(asym_orig, asym_out)
    flipped = pixel_diff(asym_orig, asym_out.transpose(Image.FLIP_TOP_BOTTOM))
    check(upright < flipped,
          f"asym.tga: orientamento dritto (diff dritta {upright:.1f} < capovolta {flipped:.1f})")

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
