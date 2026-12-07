#!/usr/bin/env python3
"""Controlla che le texture in Cards/ siano complete e valide per il 3.3.5a.

Verifica che:
  * ci sia una .tga per ognuna delle 52 carte, con il nome che l'addon
    costruisce davvero (rango + seme: As, 10h, Kd, 2c);
  * i file siano TGA non compressi a 32 bit con lati potenza di 2;
  * il contenuto (bounding box dell'alpha) rispetti la proporzione della carta.

    python3 Tools/check_cards.py
"""
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CARDS = os.path.join(ROOT, "Cards")

RANKS = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
SUITS = ["s", "h", "d", "c"]
# rapporto larghezza/altezza della carta disegnata (500x726)
CARD_RATIO = 500 / 726

failures = []


def check(cond, msg):
    if not cond:
        failures.append(msg)
        print("  [FAIL] " + msg)


def main():
    if not os.path.isdir(CARDS):
        print(f"Cartella non trovata: {CARDS}")
        return 1

    present = {os.path.splitext(f)[0].lower(): f
               for f in os.listdir(CARDS) if f.lower().endswith(".tga")}

    print(f"Trovate {len(present)} texture in Cards/")

    expected = [rank + suit for rank in RANKS for suit in SUITS]
    missing = [name for name in expected if name.lower() not in present]
    check(not missing, f"mancano le texture: {', '.join(missing)}")

    extras = sorted(set(present) - {n.lower() for n in expected})
    print("  extra (jolly o simili):", ", ".join(extras) or "nessuno")

    for name in expected:
        path = os.path.join(CARDS, present.get(name.lower(), name + ".tga"))
        if not os.path.isfile(path):
            continue
        with open(path, "rb") as fh:
            header = fh.read(18)
        if len(header) < 18:
            check(False, f"{name}: file troppo corto")
            continue
        img_type = header[2]
        width, height = struct.unpack("<HH", header[12:16])
        bpp = header[16]
        check(img_type == 2, f"{name}: non compresso (type {img_type})")
        check(bpp == 32, f"{name}: {bpp} bit (attesi 32)")
        for side in (width, height):
            check(side & (side - 1) == 0 and 32 <= side <= 1024,
                  f"{name}: lato {side} non potenza di 2")

    # proporzione del contenuto: la carta deve riempire in altezza
    try:
        from PIL import Image
    except ImportError:
        print("  (PIL non disponibile: salto il controllo delle proporzioni)")
        Image = None

    if Image:
        for name in expected:
            path = os.path.join(CARDS, present.get(name.lower(), name + ".tga"))
            if not os.path.isfile(path):
                continue
            with Image.open(path) as im:
                im = im.convert("RGBA")
                box = im.split()[3].point(lambda v: 255 if v > 8 else 0).getbbox()
                if not box:
                    check(False, f"{name}: texture vuota (tutta trasparente)")
                    continue
                w, h = box[2] - box[0], box[3] - box[1]
                ratio = w / h
                check(abs(ratio - CARD_RATIO) < 0.06,
                      f"{name}: proporzione {ratio:.3f} (attesa {CARD_RATIO:.3f})")

    print()
    if failures:
        print(f"FALLITI: {len(failures)}")
        return 1
    print("TUTTI I CONTROLLI PASSANO")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
