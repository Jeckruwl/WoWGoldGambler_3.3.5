# WoWGoldGambler per WotLK 3.3.5a (Interface 30300)

Gioco d'azzardo "in-world" per party, raid e gilda: il **Dealer** apre la finestra,
lancia una sessione e i partecipanti si iscrivono scrivendo `1` in chat.
L'addon lancia i `/roll` per loro, legge i risultati e calcola vincitori, perdenti e debiti.

Questa versione è una riscrittura completa, pensata **solo** per il client 3.3.5a (WotLK):

* niente API post-3.3.5 (`C_Timer`, `C_ChatInfo`, `BackdropTemplate`, `SetColorTexture`,
  `GetNormalizedRealmName`, `Settings`, ...)
* **niente Ace3 e niente librerie esterne**: la cartella `Libs/` non esiste più
* niente XML: tutta la UI è in Lua, con i template nativi del 3.3.5 (backdrop manuale)
* il **Poker** è stato riscritto da zero: Texas Hold'em con mazzo da 52 carte,
  bui, puntate, showdown e mani valutate dall'addon

## Installazione

1. Copia la cartella `WoWGoldGambler_3.3.5` in `World of Warcraft/Interface/AddOns/`
2. Riavvia il client (o `/reload`)
3. La gilda/party vede il messaggio di benvenuto; apri la UI con `/wgg show` o l'icona sul minimapa

### Se l'addon non compare nella lista

Il client 3.3.5 accetta **solo** un `.toc` che si chiama esattamente come la cartella.
La struttura deve essere:

```
Interface/AddOns/WoWGoldGambler_3.3.5/
├── WoWGoldGambler_3.3.5.toc      <-- stesso nome della cartella
├── Src/
│   ├── Core/  UI/  GameMode/  Stats/
└── README.md
```

Cause tipiche, in ordine di frequenza:

* **il `.toc` ha un nome diverso dalla cartella** (es. cartella `WoWGoldGambler_3.3.5`,
  file `WoWGoldGambler.toc`): il client ignora l'addon in silenzio. Rinomina il file.
* **cartella dentro un'altra cartella**: dopo aver estratto lo zip ti ritrovi
  `AddOns/WoWGoldGambler_3.3.5/WoWGoldGambler_3.3.5/...`. Sposta il contenuto
  interno un livello sopra.
* **`.toc` non presente o rinominato dal download** (es. `...toc.txt`): disattiva
  l'opzione "nascondi le estensioni" di Windows e controlla.
* **client diverso da 3.3.5a**: su un client retail/Classic l'addon non compare
  (Interface 30300) — è voluto, usa solo API del 3.3.5.

Per capire cosa succede in gioco, dopo `/reload` prova:

```
/wggdiag      (funziona anche se l'addon non e' partito: spiega cosa manca)
/wgg diag     (stato completo: DB, modalita', UI, ultimi errori)
```

Se l'addon si carica ma la finestra non appare, `/wgg show` la riporta al centro
dello schermo; l'icona sul minimapa si trascina e la posizione viene salvata.

## Comandi

| Comando | Cosa fa |
|---|---|
| `/wgg` o `/wgg show` | apre la finestra principale |
| `/wgg hide` | chiude la finestra |
| `/wgg options` | apre le opzioni (wager, canale, taglio del banco, modalità) |
| `/wgg stats` | statistiche della sessione in chat |
| `/wgg allstats` | statistiche storiche in chat |
| `/wgg records` | record storici in chat |
| `/wgg ban Nome` / `/wgg unban Nome` / `/wgg listbans` | gestione ban |
| `/wgg joinstats Main Alt` / `/wgg unjoinstats Alt` / `/wgg listaliases` | alias statistiche |
| `/wgg updatestat Nome Importo` / `/wgg deletestat Nome` / `/wgg resetstats` | correzioni statistiche |
| `/wgg realmfilter` / `/wgg announceRecords` / `/wgg test` | toggle (realm, annunci record, modalità test) |
| `/wgg pokertopup Importo` | aggiunge fiches al tavolo del poker |
| `/wgg cards` | apre/chiude il visualizzatore delle carte |

## Modalità di gioco

* **Classic** — tutti `/roll <wager>`; vince il più alto, perde il più basso
* **Coinflip** — torneo a eliminazione su `/roll 2`
* **Lottery** — il dealer estrae un numero; chi non è estratto paga
* **Price Is Right** — vince chi si avvicina di più al prezzo senza superarlo
* **Poker** — una vera partita a più mani (vedi sotto)
* **Chicken** — accumula tiri senza sforare il limite
* **1v1 Death Roll** — testa a testa, chi tira 1 perde
* **Exchange** — due giocatori sorteggiati, icone raid per l'esito

### Poker (WotLK 3.3.5)

Il client 3.3.5 permette `/roll` fino a **1.000.000** (verificato sul codice di
TrinityCore 3.3.5 e AzerothCore: `packet.Max > 1000000` viene rifiutato), quindi
il Poker non usa più le "carte numeriche" 11111-99999 ma un vero mazzo di 52 carte.
Ogni mano i giocatori ricevono 2 carte private e 5 carte comuni (Texas Hold'em style),
puntano con `/p` o con i pulsanti, e il dealer (o un bot se si gioca da soli)
risolve lo showdown. I dettagli sono nella sezione *Poker* della UI.

### Pannello delle carte

Durante una partita di Poker si apre da solo un pannello che mostra **la tua mano**
(2 carte) e **le 5 carte del tavolo** (flop, turn, river), con il nome della mano
migliore che puoi comporre.

Sotto le carte ci sono **i tasti di azione** (Fold, Check, Call, All-in, Raise con
il suo campo, Next hand) e la riga del turno: si gioca guardando la propria mano.
Nella finestra principale resta solo la riga di stato con fiches, piatto e turno.

Il pannello è spostabile, si chiude col bottone **Close** e si riapre con
`/wgg cards`.

Le immagini delle carte sono opzionali: se non ci sono, il pannello mostra comunque
rango e seme scritti e colorati, quindi si legge tutto lo stesso.

#### Mettere le immagini delle carte

Il client 3.3.5a **non legge i PNG**: servono file `.tga` non compressi, 32 bit,
con i lati potenza di 2. Il convertitore incluso fa tutto da solo:

    python3 Tools/cards_png_to_tga.py <cartella_png> Cards --square --size 256

**Le 54 carte sono già convertite e incluse nel repository**: non serve eseguire
niente. I PNG di partenza non sono versionati (sono in `.gitignore`): il comando
serve solo se vuoi rigenerare le texture da una cartella locale.

I file devono chiamarsi `<Rango><Seme>.tga`, per esempio `As.tga` (asso di picche),
`10h.tga` (dieci di cuori), `Kd.tga`, `2c.tga`. Nella cartella `Cards/` c'è un
`README.md` con tutti i dettagli.

Opzioni del convertitore:

| Opzione | Effetto |
|---|---|
| `--square` | texture quadrata con la carta centrata (consigliato per le carte) |
| `--size 128` | lato di arrivo (32/64/128/256/512/1024) |
| `--faces 1` | usa le figure semplici invece di quelle illustrate |
| `--background white` | riempie i margini di bianco invece che di trasparente |
| `--prefix Card_` | antepone un prefisso ai nomi dei file |
| `--keep-names` | non rinominare: tiene il nome del PNG |
| `--dry-run` | mostra le conversioni senza scrivere nulla |

Il convertitore verifica da solo l'header di ogni file prodotto e si ferma con
errore se qualcosa non rispetta le regole del client. Il suo test è in
`Tools/test_cards_png_to_tga.py`.

Con le immagini installate, per spegnerle basta togliere la spunta a *card art*
nelle opzioni (o impostare `cardArt = false` nel database).

## Come si gioca

1. apri la UI, scegli **modalità**, **puntata**, **canale** (party/raid/guild)
2. premi **Start Game**: i giocatori scrivono `1` in chat per iscriversi (`-1` per uscire)
3. premi **Start Rolling**: per le modalità a tiro l'addon chiede i `/roll` e legge i risultati
4. a fine mano l'addon annuncia debiti/crediti, aggiorna le statistiche e i record

### Poker in pratica

Il dealer distribuisce 2 carte private a testa (sussurrate), poi flop/turn/river in chat.
Al proprio turno si scrive in chat `call`, `check`, `raise <importo>`, `fold` o `allin`,
oppure si usano i pulsanti del pannello Poker della UI. I giocatori senza addon o in
modalità test giocano come **bot**. Ogni giocatore parte con un buy-in pari alla puntata:
a fine torneo i conti sono esatti (fiche finali − buy-in), quindi la somma dei
guadagni è sempre uguale alla somma delle perdite.

## Test automatici

La cartella `Tests/` contiene un emulatore **del client 3.3.5a** (API + widget +
eventi, con le API moderne volutamente esplose come errori) e una suite di test
Lua 5.1 che carica l'addon e simula partite complete.

```bash
python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
/tmp/luaenv/bin/python Tests/run_tests.py
```

I test coprono: caricamento di tutti i file del `.toc`, UI (creazione, show/hide,
pulsanti, minimappa, help), registrazione e ban, ogni modalità con tiri reali
(simulati dal server mock), tie-breaker del Classic, Chicken con bust, Death Roll
1v1, Exchange con icone raid, il Poker completo (valutatore di mani + mano giocata
con i bot) e statistiche/alias/record.

Tutti gli scenari stanno in `Tests/scenarios/` e partono da un client pulito; il mock
espone volutamente come **errori** le API che non esistono in 3.3.5a, così una
svista di compatibilità fa fallire i test invece di rompere l'addon in gioco.
