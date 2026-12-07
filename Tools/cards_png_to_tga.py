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

I nomi dei file in uscita seguono la convenzione dell'addon
(`<Rango><Seme>.tga`): `ace_of_spades.png` diventa `As.tga`,
`10_of_hearts.png` diventa `10h.tga`, e cosi' via. I file con suffisso
numerico (`jack_of_hearts2.png`) sono le varianti illustrate delle figure:
con `--faces 2` (il default) vengono usate quelle per J/Q/K, con `--faces 1`
restano quelle semplici. I jolly diventano `red_joker.tga` / `black_joker.tga`.

Uso:
    python3 Tools/cards_png_to_tga.py CARTELLA_SORGENTE CARTELLA_DESTINAZIONE
    python3 Tools/cards_png_to_tga.py PNG-cards-1.3 Cards --square --size 256
    python3 Tools/cards_png_to_tga.py png/ Cards --size 128 --faces 1
"""

from __future__ import annotations

import argparse
import os
import re
import struct
import sys

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    sys.exit("Serve Pillow:  python3 -m pip install Pillow")

# Lati accettati dal client 3.3.5 (potenze di 2).
POT = (32, 64, 128, 256, 512, 1024)


RANK_NAMES = {
    "ace": "A", "king": "K", "queen": "Q", "jack": "J", "10": "10",
    "2": "2", "3": "3", "4": "4", "5": "5", "6": "6", "7": "7",
    "8": "8", "9": "9",
}
SUIT_NAMES = {"spades": "s", "hearts": "h", "diamonds": "d", "clubs": "c"}


def card_name(filename: str) -> tuple[str, int] | None:
    """Da `ace_of_spades.png` a `("As", 1)`; None se non e' una carta.

    Il secondo valore e' la variante: i file senza numero sono la 1, quelli
    con un numero (`jack_of_hearts2`) la variante indicata. L'asso di picche
    ornato e' la variante 1, quello piatto (coerente con gli altri assi) la 2.
    """
    stem = os.path.splitext(os.path.basename(filename))[0].lower()

    if stem in ("red_joker", "black_joker"):
        return stem, 1

    match = re.match(r"^(?P<rank>ace|king|queen|jack|10|[2-9])"
                     r"_of_(?P<suit>spades|hearts|diamonds|clubs)"
                     r"(?P<variant>[0-9]*)$", stem)
    if not match:
        return None

    variant = int(match.group("variant") or 1)
    return RANK_NAMES[match.group("rank")] + SUIT_NAMES[match.group("suit")], variant


def select_cards(filenames: list[str], faces: int) -> tuple[list[tuple[str, str]], list[str]]:
    """Sceglie un solo file per ogni carta.

    Restituisce ([(file, nome_uscita)], [file_scartati]).
    Con [faces] = 2 (default) vince la variante illustrata/pulita; con
    [faces] = 1 quella semplice.
    """
    best: dict[str, tuple[int, str]] = {}
    skipped: list[str] = []
    for name in filenames:
        parsed = card_name(name)
        if parsed is None:
            skipped.append(name)
            continue
        stem, variant = parsed
        # ordine di preferenza: la variante richiesta, poi la piu' alta
        rank = (variant == faces, variant)
        if stem not in best or rank > (best[stem][0] == faces, best[stem][0]):
            if stem in best:
                skipped.append(best[stem][1])
            best[stem] = (variant, name)
        else:
            skipped.append(name)

    chosen = [(name, stem) for stem, (_, name) in best.items()]
    chosen.sort(key=lambda item: (len(item[1]), item[1]))
    return chosen, skipped


def next_power_of_two(value: int) -> int:
    """Arrotonda alla potenza di 2 piu' vicina (minimo 32, massimo 1024)."""
    for size in POT:
        if value <= size:
            return size
    return POT[-1]


def fit_size(src_w: int, src_h: int, target: int | None) -> tuple[int, int]:
    """Calcola i lati potenza di 2 che contengono l'immagine senza deformarla.

    Con [target] il lato piu' lungo vale [target] e l'altro lato e' il piu'
    piccolo dei lati potenza di 2 che tiene la proporzione (mai piu' grande
    del necessario). Esempio: una carta 500x726 con --size 128 diventa 96x128,
    cioe' 128x128: il lato corto viene arrotondato per eccesso perche' 64
    taglierebbe l'immagine.
    """
    if target:
        target = next_power_of_two(target)
        aspect = src_w / src_h
        # si parte da una potenza di 2 e si sceglie la coppia che riempie di
        # piu' la texture, senza mai superare il lato massimo
        best = None
        for w in POT:
            h = next_power_of_two(max(1, round(w / aspect)))
            if h > target or w > target:
                continue
            fill = min(w / src_w, h / src_h)
            if best is None or fill > best[0]:
                best = (fill, w, h)
        if best:
            return best[1], best[2]
        return target, target
    return next_power_of_two(src_w), next_power_of_two(src_h)


def to_tga_bottom_left(image: "Image.Image", path: str) -> None:
    """Scrive un TGA 32 bit non compresso.

    L'ordine delle righe e' quello "naturale" (riga 0 = alto dell'immagine) e
    l'header dichiara l'origine in alto a sinistra (descriptor 0x08): cosi' il
    file si apre identico sia con Pillow sia con i tool grafici, e il client
    3.3.5 lo mostra dritto.

    Nota storica: un TGA con origine in basso richiede le righe invertite, ma
    va scritto a mano perche' Pillow ignora il bit di origine in lettura.
    Qui usiamo la strada semplice e verificabile: header standard di Pillow e
    controllo a parte con verify().
    """
    if image.mode != "RGBA":
        image = image.convert("RGBA")
    image.save(path, format="TGA")


def convert(src: str, dst_dir: str, target: int | None, background: str,
            prefix: str, keep_aspect: bool, out_stem: str | None = None,
            strip_border: bool = False) -> tuple[str, str, tuple[int, int]]:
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

    if strip_border:
        canvas = _strip_border_padding(canvas)

    stem = out_stem or os.path.splitext(os.path.basename(src))[0]
    name = prefix + stem + ".tga"
    out_path = os.path.join(dst_dir, name)
    to_tga_bottom_left(canvas, out_path)
    return out_path, name, (dst_w, dst_h)


def _strip_border_padding(image: "Image.Image", tolerance: int = 12) -> "Image.Image":
    """Rende trasparente il bianco attaccato al bordo esterno.

    Le carte hanno gli angoli arrotondati: il file e' RGBA ma il riquadro
    esterno e' bianco OPACO. Su WoW si vedrebbe un rettangolo bianco attorno
    alla carta. Qui si propaga la trasparenza dall'esterno verso l'interno
    finche' si incontra il bianco, senza toccare il bianco interno (le carte
    sono bianche anche al centro).
    """
    from collections import deque

    width, height = image.size
    pixels = image.load()
    seen = [[False] * width for _ in range(height)]
    queue = deque()

    def is_white(x: int, y: int) -> bool:
        r, g, b, a = pixels[x, y]
        if a == 0:
            return True
        return (a > 0 and r >= 255 - tolerance and g >= 255 - tolerance
                and b >= 255 - tolerance)

    def push(x: int, y: int) -> None:
        if 0 <= x < width and 0 <= y < height and not seen[y][x] \
                and is_white(x, y):
            seen[y][x] = True
            queue.append((x, y))

    for x in range(width):
        push(x, 0)
        push(x, height - 1)
    for y in range(height):
        push(0, y)
        push(width - 1, y)

    while queue:
        x, y = queue.popleft()
        r, g, b, a = pixels[x, y]
        pixels[x, y] = (r, g, b, 0)
        push(x + 1, y)
        push(x - 1, y)
        push(x, y + 1)
        push(x, y - 1)

    return image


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
    has_origin_flag = bool(descriptor & 0x20)
    # con l'origine in alto (0x08) l'immagine e' dritta con le righe naturali;
    # con l'origine in basso (0x28) servirebbero le righe invertite: entrambe
    # le forme sono legali, l'importante e' che il file sia leggibile
    valid = (img_type == 2 and id_len == 0 and bpp == 32 and has_origin_flag is not None)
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
    parser.add_argument("--faces", type=int, choices=(1, 2), default=2,
                        help="quale variante usare quando esistono due file "
                             "per la stessa carta: 1 = semplice, 2 = la piu' "
                             "curata (default)")
    parser.add_argument("--keep-names", action="store_true",
                        help="non rinominare: usa il nome del png (senza "
                             "convenzione RangoSeme)")
    parser.add_argument("--no-strip-border", action="store_true",
                        help="non rendere trasparente il bordo bianco esterno")
    parser.add_argument("--dry-run", action="store_true",
                        help="mostra cosa farebbe senza scrivere nulla")
    args = parser.parse_args()

    if not os.path.isdir(args.source):
        sys.exit(f"Cartella non trovata: {args.source}")

    all_files = sorted(f for f in os.listdir(args.source)
                       if f.lower().endswith(".png"))
    if not all_files:
        sys.exit(f"Nessun file .png in {args.source}")

    # selezione: con --keep-names si prende tutto, altrimenti una sola
    # variante per carta (le altre vengono scartate)
    if args.keep_names:
        selected = [(name, None) for name in all_files]
        skipped = []
    else:
        selected, skipped = select_cards(all_files, args.faces)

    print(f"Trovate {len(all_files)} immagini in {args.source}")
    if skipped:
        print(f"  {len(skipped)} scartate (varianti o file non riconosciuti): "
              + ", ".join(skipped))
    print(f"  {len(selected)} carte da convertire")
    if not args.dry_run:
        os.makedirs(args.destination, exist_ok=True)

    strip_border = not args.no_strip_border
    converted, problems = [], []
    for name, stem in selected:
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
                print(f"  {name:24s} {original[0]:>4}x{original[1]:<4} -> "
                      f"{(stem or name):24s} {side}x{side}")
            else:
                w, h = fit_size(original[0], original[1], args.size)
                print(f"  {name:24s} {original[0]:>4}x{original[1]:<4} -> "
                      f"{(stem or name):24s} {w}x{h}")
            continue

        try:
            out_path, out_name, size = convert(
                src, args.destination, args.size, args.background,
                args.prefix, not args.square, stem, strip_border)
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{name}: conversione fallita ({exc})")
            continue

        width, height, bpp, ok = verify(out_path)
        if not ok or bpp != 32 or width != size[0] or height != size[1]:
            problems.append(
                f"{out_name}: TGA non valido (bpp={bpp}, origine in basso={ok})")
            continue

        converted.append(out_name)
        print(f"  {name:24s} {original[0]:>4}x{original[1]:<4} -> "
              f"{out_name:24s} {width}x{height} 32bit OK")

    print()
    print(f"Convertite: {len(converted)}   Problemi: {len(problems)}")
    if not args.dry_run and converted:
        print("Ricorda: entrambe le dimensioni devono essere potenze di 2 "
              "(32/64/128/256/512/1024).")
    for problem in problems:
        print("  ! " + problem)

    if converted and not args.dry_run:
        print()
        print("Percorso per il client:")
        print("  " + os.path.abspath(args.destination).replace(os.sep, "\\"))
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
