# Immagini delle carte

Metti qui i file `.tga` delle carte. I nomi **devono** essere:

    <Rango><Seme>.tga

* Rango: `2 3 4 5 6 7 8 9 10 J Q K A`
* Seme:  `s` (picche) `h` (cuori) `d` (quadri) `c` (fiori)

Esempi: `As.tga`, `10h.tga`, `Kd.tga`, `2c.tga`.
Per il dorso della carta (non ancora usato dal pannello): `back.tga`.

## Come convertirle dai PNG

Il client 3.3.5a **non legge i PNG**: servono TGA non compressi, 32 bit,
con lati potenza di 2 e origine in basso a sinistra.

    python3 Tools/cards_png_to_tga.py <cartella_png> Cards

Opzioni utili:

    --size 256        lato di destinazione (64/128/256/512, default 256)
    --background white  riempie di bianco invece che trasparente
    --prefix Card_    antepone un prefisso ai nomi
    --dry-run         mostra cosa farebbe senza scrivere nulla

Se i tuoi PNG si chiamano diversamente dalle regole sopra, rinominali prima
della conversione (es. `ace_of_spades.png` -> `As.png`).

## Senza immagini

L'addon funziona lo stesso: il pannello mostra rango e seme scritti a
colori. Le immagini si possono spegnere con `/wgg options`.
