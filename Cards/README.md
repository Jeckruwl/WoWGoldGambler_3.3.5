# Immagini delle carte

Metti qui i file `.tga` delle carte. I nomi **devono** essere:

    <Rango><Seme>.tga

* Rango: `2 3 4 5 6 7 8 9 10 J Q K A`
* Seme:  `s` (picche) `h` (cuori) `d` (quadri) `c` (fiori)

Esempi: `As.tga`, `10h.tga`, `Kd.tga`, `2c.tga`.
Per il dorso della carta (non ancora usato dal pannello): `back.tga`.

## Carte gia' incluse

Le 54 texture sono gia' state generate dalle carte in `PNG-cards-1.3/` e sono
pronte all'uso. Non devi fare niente: il pannello le trova da solo.

Le figure (J/Q/K) usano le versioni illustrate (i file `*2.png`) e l'asso di
picche quello piatto, coerente con gli altri assi.

## Rigenerarle (o convertirne altre)

Il client 3.3.5a **non legge i PNG**: servono TGA 32 bit, con lati potenza di 2.

    python3 Tools/cards_png_to_tga.py PNG-cards-1.3 Cards --square --size 256

Il tool riconosce i nomi tipo `ace_of_spades.png`, `10_of_hearts.png` e li
rinomina secondo la convenzione dell'addon (`As.tga`, `10h.tga`). Quando per
una carta esistono due file (`jack_of_hearts.png` e `jack_of_hearts2.png`)
tiene il piu' curato; con `--faces 1` tiene quello semplice.

Opzioni utili:

    --square            texture quadrata con la carta centrata (consigliato)
    --size 256          lato della texture (64/128/256/512)
    --faces 1|2         quale variante tenere quando ce ne sono due
    --keep-names        non rinominare, usa il nome del png
    --no-strip-border   non rendere trasparente il bordo bianco esterno
    --dry-run           mostra cosa farebbe senza scrivere nulla

Il tool verifica da solo ogni file prodotto (header, dimensioni, orientamento)
e termina con errore se qualcosa non va bene. Il suo test:

    python3 Tools/test_cards_png_to_tga.py

## Senza immagini

L'addon funziona lo stesso: il pannello mostra rango e seme scritti a
colori. Le immagini si possono spegnere con `/wgg options`.
