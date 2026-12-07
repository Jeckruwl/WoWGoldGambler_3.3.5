-- Scenario: il parser dei /roll deve capire le stringhe localizzate del
-- client 3.3.5a (enUS, itIT) e i formati posizionali.
T.start()
local wgg = T.addon()
local C = wgg.Chat

local function parse(fmt, message)
    RANDOM_ROLL_RESULT = fmt
    C:ResetRollPattern()
    return C:ParseRollMessage(message)
end

-- enUS
local n, r, lo, hi = parse("%s rolls %d (%d-%d)", "Bob rolls 1234 (1-10000)")
T.equal(n, "Bob", "enUS: nome")
T.equal(r, 1234, "enUS: valore")
T.equal(lo, 1, "enUS: minimo")
T.equal(hi, 10000, "enUS: massimo")

-- itIT
n, r = parse("%s tira %d (%d-%d)", "Bob tira 1234 (1-10000)")
T.equal(n, "Bob", "itIT: nome")
T.equal(r, 1234, "itIT: valore")

-- nome con reame (cross-realm)
n, r = parse("%s tira %d (%d-%d)", "Bob-Realm tira 55 (1-100)")
T.equal(n, "Bob", "il reame viene rimosso")
T.equal(r, 55, "valore corretto")

-- percentuale letterale nel formato
n, r = parse("%s rolls %d%% (%d-%d)", "Bob rolls 100% (1-100)")
T.equal(n, "Bob", "percentuale: nome")
T.equal(r, 100, "percentuale: valore")

-- formato posizionale
n, r, lo, hi = parse("%1$s rolls %2$d (%3$d-%4$d)", "Alice rolls 77 (1-100)")
T.equal(n, "Alice", "posizionale: nome")
T.equal(r, 77, "posizionale: valore")
T.equal(lo, 1, "posizionale: minimo")
T.equal(hi, 100, "posizionale: massimo")

-- messaggio che non e' un roll
n = parse("%s rolls %d (%d-%d)", "Bob has come online.")
T.check(n == nil, "un messaggio qualsiasi non viene scambiato per un roll")

-- tiro negativo non deve esistere ma non deve rompere il parser
n, r = parse("%s rolls %d (%d-%d)", "Bob rolls 5 (1-10)")
T.equal(r, 5, "valore semplice")

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
