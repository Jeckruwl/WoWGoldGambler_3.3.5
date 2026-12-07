#!/usr/bin/env python3
"""
Converte le carte .png in .tga leggibili dal client WoW 3.3.5a.

Regole che il client 3.3.5 impone (e che qui sono applicate tutte):

  1. PNG non e' supportato: le texture devono essere .blp oppure .tga.
  2. Il TGA deve essere NON compresso (RLE disattivato: la 3.3.5 non lo legge
     in modo affidabile) e a 32 bit RGBA.
  3. Le dimensioni devono essere potenze di 2 (32, 64, 128, 256, 512, 1024):
     una texture con dimensioni arbitrarie viene mostrata bianca.
  4. L'origine del TGA deve stare in BASSO a sinistra (origin = bottom-left),
     altrimenti l'immagine appare capovolta.
  5. Meglio avere proporzioni quadrate per le texture piatte; per le carte
     (rettangolari) basta che ENTRAMBE le dimensioni siano potenze di 2.

La conversione non deforma l'immagine: la ridimensiona mantenendo le
proporzioni dentro un quadrato/rettangolo con lati potenza di 2 e riempie il
resto con un colore di sfondo trasparente (o opaco, vedi --background).

Uso:
    python3 Tools/cards_png_to_tga.py CARTELLA_SORGENTE CARTELLA_DESTINAZIONE
    python3 Tools/cards_png_to_tga.py png/ Interface/AddOns/WoWGoldGambler_3.3.5/Cards
    python3 Tools/cards_png_to_tga.py png/ Cards --size 128 --prefix Card_
"""

from __future__ import annotations

import argparse
import os
import struct
import sys

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    sys.exit("Serve Pillow:  python3 -m pip install Pillow")

# Lati accettati dal client 3.3.5 (potenze di 2).
POT = (32, 64, 128, 256, 512, 1024)


def next_power_of_two(value: int) -> int:
    """Arrotonda alla potenza di 2 piu' vicina (minimo 32, massimo 1024)."""
    for size in POT:
        if value <= size:
            return size
    return POT[-1]


def fit_size(src_w: int, src_h: int, target: int | None) -> tuple[int, int]:
    """Calcola i lati potenza di 2 che contengono l'immagine senza deformarla.

    Se [target] e' indicato, il lato piu' lungo diventa [target] (potenza di 2)
    e l'altro lato scala in proporzione alla potenza di 2 successiva.
    """
    if target:
        factor = target / max(src_w, src_h)
        return next_power_of_two(max(1, round(src_w * factor))), \
               next_power_of_two(max(1, round(src_h * factor)))
    return next_power_of_two(src_w), next_power_of_two(src_h)


def to_tga_bottom_left(image: "Image.Image", path: str) -> None:
    """Scrive un TGA 32 bit non compresso con origine in basso a sinistra.

    Pillow salva i TGA con origine in alto a sinistra: il client 3.3.5 li
    mostrerebbe capovolti. Qui invertiamo le righe e scriviamo l'header a mano
    con l'attributo `origin` impostato a bottom-left.
    """
    if image.mode != "RGBA":
        image = image.convert("RGBA")
    width, height = image.size
    raw = image.tobytes()                        # RGBA, riga 0 = alto

    row_bytes = width * 4
    # TGA con origine in basso: le righe vanno scritte dalla piu' bassa
    rows = [raw[i * row_bytes:(i + 1) * row_bytes] for i in range(height)]
    pixel_data = b"".join(reversed(rows))

    # Header TGA di 18 byte, campo per campo (evita errori di allineamento)
    header = b"".join([
        struct.pack("<B", 0),          # 0  id length
        struct.pack("<B", 0),          # 1  color map type
        struct.pack("<B", 2),          # 2  image type: 2 = RGB(A) non compresso
        struct.pack("<H", 0),          # 3  color map origin
        struct.pack("<H", 0),          # 5  color map length
        struct.pack("<B", 0),          # 7  color map depth
        struct.pack("<H", 0),          # 8  x origin
        struct.pack("<H", 0),          # 10 y origin
        struct.pack("<H", width),      # 12 width
        struct.pack("<H", height),     # 14 height
        struct.pack("<B", 32),         # 16 bits per pixel
        # 17 descriptor: 8 bit di alpha (bit 0-3) + origine in BASSO (bit 5)
        struct.pack("<B", 0x28),
    ])

    with open(path, "wb") as handle:
        handle.write(header)
        handle.write(pixel_data)


def convert(src: str, dst_dir: str, target: int | None, background: str,
            prefix: str, keep_aspect: bool) -> tuple[str, str, tuple[int, int]]:
    image = Image.open(src)
    had_alpha = image.mode in ("RGBA", "LA") or (
        image.mode == "P" and "transparency" in image.info)

    if image.mode != "RGBA":
        image = image.convert("RGBA")

    src_w, src_h = image.size

    if keep_aspect:
        dst_w, dst_h = fit_size(src_w, src_h, target)
    else:
        size = target or max(src_w, src_h)
        dst_w = dst_h = next_power_of_two(size)

    # ridimensionamento di qualita' con Lanczos
    scale = min(dst_w / src_w, dst_h / src_h)
    new_w = max(1, int(round(src_w * scale)))
    new_h = max(1, int(round(src_h * scale)))
    resized = image.resize((new_w, new_h), Image.LANCZOS)

    canvas = Image.new("RGBA", (dst_w, dst_h), (0, 0, 0, 0))
    offset = ((dst_w - new_w) // 2, (dst_h - new_h) // 2)
    canvas.paste(resized, offset, resized)

    if not had_alpha and background:
        # le carte "piene" spesso hanno uno sfondo bianco che nel client
        # appare come un riquadro: lo rendiamo trasparente
        canvas = _make_background_transparent(canvas, background)

    name = prefix + os.path.splitext(os.path.basename(src))[0] + ".tga"
    out_path = os.path.join(dst_dir, name)
    to_tga_bottom_left(canvas, out_path)
    return out_path, name, (dst_w, dst_h)


def _make_background_transparent(image: "Image.Image", color: str) -> "Image.Image":
    """Rende trasparente un colore di sfondo uniforme (es. il bianco)."""
    try:
        from PIL import ImageColor
        rgb = ImageColor.getrgb(color)[:3]
    except Exception:
        return image
    data = image.load()
    width, height = image.size
    for y in range(height):
        for x in range(width):
            r, g, b, a = data[x, y]
            if (r, g, b) == rgb:
                data[x, y] = (r, g, b, 0)
    return image


def verify(path: str) -> tuple[int, int, int, bool]:
    """Rilegge il TGA scritto e ne verifica header e dimensioni."""
    with open(path, "rb") as handle:
        header = handle.read(18)
    if len(header) < 18:
        return 0, 0, 0, False
    id_len = header[0]
    img_type = header[2]
    width = struct.unpack("<H", header[12:14])[0]
    height = struct.unpack("<H", header[14:16])[0]
    bpp = header[16]
    descriptor = header[17]
    bottom_left = bool(descriptor & 0x20)
    valid = (img_type == 2 and id_len == 0 and bpp == 32 and bottom_left)
    return width, height, bpp, valid


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Converte le carte .png in .tga compatibili con WoW 3.3.5a")
    parser.add_argument("source", help="cartella con i .png")
    parser.add_argument("destination", help="cartella di uscita per i .tga")
    parser.add_argument("--size", type=int, default=None,
                        help="lato massimo in pixel (potenza di 2: 64/128/256/512)")
    parser.add_argument("--background", default="",
                        help="colore di sfondo da rendere trasparente (es. 'white')")
    parser.add_argument("--prefix", default="",
                        help="prefisso per i file di uscita (es. 'Card_')")
    parser.add_argument("--square", action="store_true",
                        help="forza texture quadrate (utile per icone)")
    parser.add_argument("--dry-run", action="store_true",
                        help="mostra cosa farebbe senza scrivere nulla")
    args = parser.parse_args()

    if not os.path.isdir(args.source):
        sys.exit(f"Cartella non trovata: {args.source}")

    files = sorted(f for f in os.listdir(args.source)
                   if f.lower().endswith(".png"))
    if not files:
        sys.exit(f"Nessun file .png in {args.source}")

    print(f"Trovate {len(files)} immagini in {args.source}")
    if not args.dry_run:
        os.makedirs(args.destination, exist_ok=True)

    converted, problems = [], []
    for name in files:
        src = os.path.join(args.source, name)
        try:
            with Image.open(src) as probe:
                original = probe.size
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{name}: non e' un'immagine valida ({exc})")
            continue

        if args.dry_run:
            if args.square:
                side = next_power_of_two(args.size or max(original))
                print(f"  {name}: {original[0]}x{original[1]} -> {side}x{side}")
            else:
                w, h = fit_size(original[0], original[1], args.size)
                print(f"  {name}: {original[0]}x{original[1]} -> {w}x{h}")
            continue

        try:
            out_path, out_name, size = convert(
                src, args.destination, args.size, args.background,
                args.prefix, not args.square)
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{name}: conversione fallita ({exc})")
            continue

        width, height, bpp, ok = verify(out_path)
        if not ok or bpp != 32 or width != size[0] or height != size[1]:
            problems.append(
                f"{out_name}: TGA non valido (bpp={bpp}, origine in basso={ok})")
            continue

        converted.append(out_name)
        print(f"  {name:28s} {original[0]:>4}x{original[1]:<4} -> "
              f"{out_name:28s} {width}x{height} 32bit OK")

    print()
    print(f"Convertite: {len(converted)}   Problemi: {len(problems)}")
    if not args.dry_run:
        print("Ricorda: entrambe le dimensioni devono essere potenze di 2 (32/64/128/256/512/1024).")
    for problem in problems:
        print("  ! " + problem)

    if converted and not args.dry_run:
        print()
        print("Percorso per il client:")
        print("  " + os.path.abspath(args.destination).replace(os.sep, "\\"))
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
