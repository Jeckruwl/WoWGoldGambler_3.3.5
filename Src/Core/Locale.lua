--[[----------------------------------------------------------------------------
    WoWGoldGambler - Localizzazione

    Tutte le stringhe visibili sono in inglese (lingua di default del progetto),
    con traduzioni italiane. Il locale viene letto da GetLocale() (API 3.3.5a).

    I nomi delle modalita' e dei comandi restano in inglese: sono chiavi usate
    anche per la persistenza e i record, e tutti i giocatori devono poterli
    digitare anche se il loro client e' in un'altra lingua.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

WGG.L = {}
local L = WGG.L

local locale = GetLocale and GetLocale() or "enUS"
WGG.locale = locale

local enUS = {
    -- nome addon / chat
    COMM_PREFIX = "WGG",
    WELCOME = "WoWGoldGambler %s loaded. Type /wgg for the menu.",
    CHAT_HEADER = "--- WoWGoldGambler ---",

    -- stati
    STATE_IDLE = "Idle",
    STATE_REGISTER = "Registration",
    STATE_ROLLING = "Rolling",

    -- errori generici
    ERR_NO_SESSION = "There is no game in progress.",
    ERR_NOT_ENOUGH_PLAYERS = "Not enough players have registered to play!",
    ERR_REALM = "Sorry %s, you need to be on %s's realm (%s) to play.",
    ERR_BANNED = "Sorry %s, you've been banned from playing.",
    ERR_WRONG_REALM = "This game is being played on %s's realm.",
    ERR_DEALER_ONLY = "Only the dealer can do that.",
    ERR_CHANNEL = "You must be in a group to play in party/raid chat.",
    ERR_NOT_YOUR_TURN = "It's not your turn.",
    ERR_ALREADY_ROLLED = "You have already rolled.",

    -- registrazione
    MSG_REGISTRATION = "A new game has been started! Type |cff20ff201|r to join, |cffff2020-1|r to leave. Mode: |cffffd200%s|r - Wager: |cffffd200%sg|r%s",
    MSG_HOUSE_CUT = " - House Cut: %s%%",
    MSG_JOINED = "%s has joined the game!",
    MSG_LEFT = "%s has left the game.",
    MSG_ENOUGH_PLAYERS = "Registration has ended. %d players are in!",
    MSG_NO_REGISTRATION = "You are not registered for the current game.",
    MSG_START_ROLLS = "All players /roll %s now!",
    MSG_LAST_CALL = "Last call to join!",
    MSG_CANCELLED = "The game has been cancelled by %s.",
    MSG_NEED_ROLL = "%s still needs to roll!",

    -- risultati
    MSG_OWES = "%s owes %s %s gold!",
    MSG_HOUSE_OWES = "%s owes the guild bank %s gold!",
    MSG_WINNERS = "Winner: %s",
    MSG_LOSERS = "Loser: %s",
    MSG_NOTHING = "This round has no winner.",
    MSG_DRAW = "It's a draw! Nobody wins this round.",

    -- modalita'
    MODE_CLASSIC_BRIEF = "Roll high to win.",
    MODE_COINFLIP_BRIEF = "Tournament of /roll 2.",
    MODE_LOTTERY_BRIEF = "One ticket is drawn.",
    MODE_PRICE_BRIEF = "Closest to the price without going over.",
    MODE_CHICKEN_BRIEF = "Keep rolling, don't bust, type -1 to lock in.",
    MODE_DEATH_BRIEF = "1v1 deathroll, first to roll 1 loses.",
    MODE_EXCHANGE_BRIEF = "Raid icons decide the outcome.",
    MODE_POKER_BRIEF = "Texas Hold'em, hands dealt by the addon.",

    -- poker
    POKER_START = "Poker night! The buy-in is %sg. Type |cff20ff201|r to be dealt in.",
    POKER_HAND_START = "--- Hand %d/%d --- Blinds: %s/%s.",
    POKER_BLINDS = "Small blind %s, big blind %s.",
    POKER_DEALING = "Dealing private cards...",
    POKER_YOUR_CARDS = "Your cards: %s",
    POKER_FLOP = "Flop: %s",
    POKER_TURN = "Turn: %s",
    POKER_RIVER = "River: %s",
    POKER_SHOWDOWN = "Showdown: %s",
    POKER_WINNER = "%s wins %sg!",
    POKER_SPLIT = "Split pot: %s",
    POKER_FOLD = "%s folds.",
    POKER_CHECK = "%s checks.",
    POKER_CALL = "%s calls %sg.",
    POKER_RAISE = "%s raises to %sg.",
    POKER_ALLIN = "%s is all-in for %sg!",
    POKER_BLIND_POST = "%s posts %s blind: %sg.",
    POKER_ACTION_PROMPT = "%s, it's your turn (%s).",
    POKER_ACTION_PROMPT_SELF = "Your turn: /p call | /p raise <n> | /p fold | /p check",
    POKER_ACTION_PROMPT_UI = "Your turn - use the buttons or type call / raise <n> / fold / check in chat.",
    POKER_ACTION_ALREADY = "You have already acted this round.",
    POKER_NOT_YOUR_TURN = "Wait for your turn.",
    POKER_INVALID_ACTION = "You can't do that right now.",
    POKER_RAISE_TOO_SMALL = "The minimum raise is %s.",
    POKER_FOLDED_OUT = "%s wins the pot without a showdown!",
    POKER_OUT_OF_CHIPS = "%s is out of chips!",
    POKER_ELIMINATED = "%s is out of the tournament.",
    POKER_BEST_HAND = "Best hand: %s",
    POKER_POT = "Pot: %sg",
    POKER_YOUR_CHIPS = "Your chips: %sg",
    POKER_HAND_WON = "You won %sg!",
    POKER_HAND_LOST = "You lost %sg.",
    POKER_HAND_RESULT = "%s %sg",
    POKER_TOURNAMENT_OVER = "Tournament over! %s wins the pot of %sg!",
    POKER_POT_FINAL = "Poker results:",
    POKER_NEXT_HAND = "Next hand coming up in a moment...",
    PAYOUT_WON = "wins",
    PAYOUT_LOST = "loses",
    POKER_BOTS = "%s is playing as a bot.",
    POKER_NO_CHIPS = "You don't have enough chips to play. The dealer can /wgg pokertopup to give you more.",
    POKER_TOPUP = "%s has been given %sg by the dealer.",
    POKER_NEED_TWO = "Poker needs at least two players. Type 1 in chat to be dealt in.",

    -- stat / record
    STATS_SESSION = "-- WoWGoldGambler Session Stats --",
    STATS_ALL = "-- WoWGoldGambler All Time Stats --",
    STATS_HOUSE = "The house has taken %s gold!",
    STATS_ENTRY = "%d. %s has %s %s gold!",
    STATS_WON = "won",
    STATS_LOST = "lost",
    STATS_HOUSE_OWED = " and owes the guild bank %s gold!",
    STATS_EMPTY = "No stats to report yet.",

    RECORDS_HEADER = "-- WoWGoldGambler All Time Records --",
    RECORDS_NONE = "No records to report!",
    RECORDS_LINE = "%s: %s%s",

    -- opzioni
    OPT_TITLE = "Options",
    OPT_WAGER = "Wager",
    OPT_MODE = "Game Mode",
    OPT_CHANNEL = "Channel",
    OPT_HOUSE = "House Cut",
    OPT_HOUSE_TIP = "Percentage (0-100) owed to the guild bank.",
    OPT_POKER_HANDS = "Poker Hands",
    OPT_POKER_HANDS_TIP = "How many hands a Poker game lasts (1-50).",
    OPT_POKER_SB = "Poker Small Blind",
    OPT_POKER_SB_TIP = "Small blind, the big blind is twice this (0 = 1%% of the wager).",
    OPT_DEBUG = "Test Mode",
    OPT_DEBUG_TIP = "Adds two fake players so you can test alone.",
    OPT_OK = "OK",

    -- UI
    UI_TITLE = "WoWGoldGambler",
    UI_WAGER_LABEL = "Wager Amount",
    UI_START = "Start Game",
    UI_JOIN = "Join Game",
    UI_LEAVE = "Leave Game",
    UI_LAST_CALL = "Last Call",
    UI_START_ROLLS = "Start Rolling",
    UI_CANCEL = "Cancel Game",
    UI_ROLL_FOR_ME = "Roll For Me",
    UI_OPTIONS = "Options",
    UI_HELP = "Help",
    UI_STATUS = "Status",
    UI_PLAYERS = "Players",
    UI_NO_PLAYERS = "Nobody joined yet.",
    UI_MODE = "Mode",
    UI_SESSION = "Session",
    UI_DEBUG_ON = "TEST",
    UI_POKER_FOLD = "Fold",
    UI_POKER_CHECK = "Check",
    UI_POKER_CALL = "Call",
    UI_POKER_RAISE = "Raise",
    UI_POKER_ALLIN = "All-in",
    UI_POKER_NEXT = "Next hand",
    UI_POKER_SHOW = "Show cards",
    UI_POKER_POT = "Pot",
    UI_POKER_YOURTURN = "Your turn",
    UI_POKER_CHIPS = "Chips",
    UI_POKER_YOUR_TURN = "Your turn",
    UI_CARDS_TITLE = "Table cards",
    UI_CARDS_HAND = "Your hand",
    UI_CARDS_TABLE = "Table",
    UI_CARDS_YOURS = "Your best hand",
    UI_CARDS_WAITING = "Waiting for the flop...",
    UI_CARDS_NOT_SEATED = "You are not at the table",
    UI_CARDS_ART_OFF = "(images off)",
    UI_CARDS_NOT_IN_GAME = "No poker game in progress",
    UI_POKER_ACTIONS = "Actions",
    UI_POKER_TO_CALL = "to call",
    UI_POKER_WAITING = "Waiting for %s",
    UI_POKER_NO_TABLE = "There is no poker table open.",
    UI_POKER_TOPUP = "%s buys %sg more chips.",
    UI_READY = "Ready",
    UI_WAITING = "Waiting",
    UI_BANNED = "Banned",
}

local itIT = {
    WELCOME = "WoWGoldGambler %s caricato. Digita /wgg per il menu.",
    CHAT_HEADER = "--- WoWGoldGambler ---",

    STATE_IDLE = "In attesa",
    STATE_REGISTER = "Registrazione",
    STATE_ROLLING = "Tiri in corso",

    ERR_NO_SESSION = "Non c'e' nessuna partita in corso.",
    ERR_NOT_ENOUGH_PLAYERS = "Non ci sono abbastanza giocatori registrati!",
    ERR_REALM = "Mi dispiace %s, devi essere sul reame di %s (%s) per giocare.",
    ERR_BANNED = "Mi dispiace %s, sei stato bannato dal gioco.",
    ERR_WRONG_REALM = "Questa partita si gioca sul reame di %s.",
    ERR_DEALER_ONLY = "Solo il dealer puo' farlo.",
    ERR_CHANNEL = "Devi essere in un gruppo per giocare in chat party/raid.",
    ERR_NOT_YOUR_TURN = "Non e' il tuo turno.",
    ERR_ALREADY_ROLLED = "Hai gia' tirato.",

    MSG_REGISTRATION = "Nuova partita! Scrivi |cff20ff201|r per entrare, |cffff2020-1|r per uscire. Modalita': |cffffd200%s|r - Puntata: |cffffd200%sg|r%s",
    MSG_HOUSE_CUT = " - Taglio del banco: %s%%",
    MSG_JOINED = "%s e' entrato in partita!",
    MSG_LEFT = "%s ha lasciato la partita.",
    MSG_ENOUGH_PLAYERS = "Registrazione chiusa. %d giocatori in partita!",
    MSG_NO_REGISTRATION = "Non sei registrato per la partita corrente.",
    MSG_START_ROLLS = "Tutti i giocatori devono fare /roll %s ora!",
    MSG_LAST_CALL = "Ultima chiamata per entrare!",
    MSG_CANCELLED = "La partita e' stata annullata da %s.",
    MSG_NEED_ROLL = "%s deve ancora tirare!",

    MSG_OWES = "%s deve %s %s oro!",
    MSG_HOUSE_OWES = "%s deve alla banca di gilda %s oro!",
    MSG_WINNERS = "Vincitore: %s",
    MSG_LOSERS = "Perdente: %s",
    MSG_NOTHING = "Questo turno non ha vincitori.",
    MSG_DRAW = "Pareggio! Nessun vincitore per questo turno.",

    MODE_CLASSIC_BRIEF = "Tira alto per vincere.",
    MODE_COINFLIP_BRIEF = "Torneo di /roll 2.",
    MODE_LOTTERY_BRIEF = "Viene estratto un biglietto.",
    MODE_PRICE_BRIEF = "Il piu' vicino al prezzo senza superarlo.",
    MODE_CHICKEN_BRIEF = "Continua a tirare, non sforare, scrivi -1 per fermarti.",
    MODE_DEATH_BRIEF = "Duello 1v1, chi tira 1 perde.",
    MODE_EXCHANGE_BRIEF = "Le icone raid decidono l'esito.",
    MODE_POKER_BRIEF = "Texas Hold'em, carte distribuite dall'addon.",

    POKER_START = "Serata poker! Buy-in %sg. Scrivi |cff20ff201|r per ricevere le carte.",
    POKER_HAND_START = "--- Mano %d/%d --- Bui: %s/%s.",
    POKER_BLINDS = "Piccolo buio %s, grande buio %s.",
    POKER_DEALING = "Distribuzione delle carte private...",
    POKER_YOUR_CARDS = "Le tue carte: %s",
    POKER_FLOP = "Flop: %s",
    POKER_TURN = "Turn: %s",
    POKER_RIVER = "River: %s",
    POKER_SHOWDOWN = "Showdown: %s",
    POKER_WINNER = "%s vince %sg!",
    POKER_SPLIT = "Piatto diviso: %s",
    POKER_FOLD = "%s passa.",
    POKER_CHECK = "%s check.",
    POKER_CALL = "%s chiama %sg.",
    POKER_RAISE = "%s rilancia a %sg.",
    POKER_ALLIN = "%s va all-in per %sg!",
    POKER_BLIND_POST = "%s paga il buio %s: %sg.",
    POKER_ACTION_PROMPT = "Tocca a %s (%s).",
    POKER_ACTION_PROMPT_SELF = "Tocca a te: /p call | /p raise <n> | /p fold | /p check",
    POKER_ACTION_PROMPT_UI = "Tocca a te - usa i pulsanti o scrivi call / raise <n> / fold / check in chat.",
    POKER_ACTION_ALREADY = "Hai gia' agito in questo giro.",
    POKER_NOT_YOUR_TURN = "Aspetta il tuo turno.",
    POKER_INVALID_ACTION = "Non puoi farlo adesso.",
    POKER_RAISE_TOO_SMALL = "Il rilancio minimo e' %s.",
    POKER_FOLDED_OUT = "%s prende il piatto senza showdown!",
    POKER_OUT_OF_CHIPS = "%s non ha piu' fiches!",
    POKER_ELIMINATED = "%s e' fuori dal torneo.",
    POKER_BEST_HAND = "Mano migliore: %s",
    POKER_POT = "Piatto: %sg",
    POKER_YOUR_CHIPS = "Le tue fiches: %sg",
    POKER_HAND_WON = "Hai vinto %sg!",
    POKER_HAND_LOST = "Hai perso %sg.",
    POKER_HAND_RESULT = "%s %sg",
    POKER_TOURNAMENT_OVER = "Torneo finito! %s vince il piatto di %sg!",
    POKER_POT_FINAL = "Risultati del poker:",
    POKER_NEXT_HAND = "Prossima mano in arrivo...",
    PAYOUT_WON = "vince",
    PAYOUT_LOST = "perde",
    POKER_BOTS = "%s gioca come bot.",
    POKER_NO_CHIPS = "Non hai abbastanza fiches per giocare. Il dealer puo' usare /wgg pokertopup per dartene altre.",
    POKER_TOPUP = "Il dealer ha dato %sg a %s.",
    POKER_NEED_TWO = "Il poker richiede almeno due giocatori. Scrivi 1 in chat per ricevere le carte.",

    STATS_SESSION = "-- Statistiche di sessione WoWGoldGambler --",
    STATS_ALL = "-- Statistiche storiche WoWGoldGambler --",
    STATS_HOUSE = "Il banco ha incassato %s oro!",
    STATS_ENTRY = "%d. %s ha %s %s oro!",
    STATS_WON = "vinto",
    STATS_LOST = "perso",
    STATS_HOUSE_OWED = " e deve alla banca di gilda %s oro!",
    STATS_EMPTY = "Nessuna statistica da mostrare.",

    RECORDS_HEADER = "-- Record storici WoWGoldGambler --",
    RECORDS_NONE = "Nessun record da mostrare!",
    RECORDS_LINE = "%s: %s%s",

    OPT_TITLE = "Opzioni",
    OPT_WAGER = "Puntata",
    OPT_MODE = "Modalita'",
    OPT_CHANNEL = "Canale",
    OPT_HOUSE = "Taglio del banco",
    OPT_HOUSE_TIP = "Percentuale (0-100) dovuta alla banca di gilda.",
    OPT_POKER_HANDS = "Mani di poker",
    OPT_POKER_HANDS_TIP = "Quante mani dura una partita di poker (1-50).",
    OPT_POKER_SB = "Buio piccolo poker",
    OPT_POKER_SB_TIP = "Piccolo buio, il grande buio e' il doppio (0 = 1%% della puntata).",
    OPT_DEBUG = "Modalita' test",
    OPT_DEBUG_TIP = "Aggiunge due giocatori finti per provare da soli.",
    OPT_OK = "OK",

    UI_TITLE = "WoWGoldGambler",
    UI_WAGER_LABEL = "Puntata",
    UI_START = "Avvia partita",
    UI_JOIN = "Entra",
    UI_LEAVE = "Esci",
    UI_LAST_CALL = "Ultima chiamata",
    UI_START_ROLLS = "Inizia i tiri",
    UI_CANCEL = "Annulla",
    UI_ROLL_FOR_ME = "Tira per me",
    UI_OPTIONS = "Opzioni",
    UI_HELP = "Aiuto",
    UI_STATUS = "Stato",
    UI_PLAYERS = "Giocatori",
    UI_NO_PLAYERS = "Nessuno si e' ancora iscritto.",
    UI_MODE = "Modalita'",
    UI_SESSION = "Sessione",
    UI_DEBUG_ON = "TEST",
    UI_POKER_FOLD = "Passa",
    UI_POKER_CHECK = "Check",
    UI_POKER_CALL = "Chiama",
    UI_POKER_RAISE = "Rilancia",
    UI_POKER_ALLIN = "All-in",
    UI_POKER_NEXT = "Prossima mano",
    UI_POKER_SHOW = "Mostra carte",
    UI_POKER_POT = "Piatto",
    UI_POKER_YOURTURN = "Tocca a te",
    UI_POKER_CHIPS = "Fiches",
    UI_POKER_YOUR_TURN = "Tocca a te",
    UI_CARDS_TITLE = "Carte del tavolo",
    UI_CARDS_HAND = "La tua mano",
    UI_CARDS_TABLE = "Tavolo",
    UI_CARDS_YOURS = "La tua mano migliore",
    UI_CARDS_WAITING = "In attesa del flop...",
    UI_CARDS_NOT_SEATED = "Non sei seduto al tavolo",
    UI_CARDS_ART_OFF = "(immagini disattivate)",
    UI_CARDS_NOT_IN_GAME = "Nessuna partita a poker in corso",
    UI_POKER_ACTIONS = "Azioni",
    UI_POKER_TO_CALL = "da chiamare",
    UI_POKER_WAITING = "In attesa di %s",
    UI_POKER_NO_TABLE = "Non c'e' un tavolo di poker aperto.",
    UI_POKER_TOPUP = "%s compra altre %sg di fiches.",

    UI_READY = "Pronto",
    UI_WAITING = "In attesa",
    UI_BANNED = "Bannato",
}

local strings
if locale == "itIT" then
    strings = setmetatable(itIT, { __index = enUS })
    if WGG.Chat and WGG.Chat.ResetRollPattern then WGG.Chat:ResetRollPattern() end
else
    strings = setmetatable({}, { __index = enUS })
end

-- Settaggi indipendenti dalla lingua (comandi e nomi)
WGG.rawStrings = WGG.rawStrings or {}
WGG.rawStrings.COMM_PREFIX = "WGG"

--- Traduce una chiave. Accetta argomenti di formato (string.format).
function L:Get(key, ...)
    local value = strings[key]
    if value == nil then
        return "[" .. tostring(key) .. "]"
    end
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, value, ...)
        if ok then
            return formatted
        end
        return value
    end
    return value
end

setmetatable(L, {
    __call = function(self, key, ...)
        return self:Get(key, ...)
    end,
})

--- Imposta le stringhe per una lingua (utile per i test).
function WGG:SetLocale(newLocale)
    if newLocale == "itIT" then
        strings = setmetatable(itIT, { __index = enUS })
    if WGG.Chat and WGG.Chat.ResetRollPattern then WGG.Chat:ResetRollPattern() end
    else
        strings = setmetatable({}, { __index = enUS })
    end
    self.locale = newLocale
end
