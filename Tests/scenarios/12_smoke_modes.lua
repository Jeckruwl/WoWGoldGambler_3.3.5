-- Scenario: tutte le modalita' si avviano, accettano iscrizioni e si annullano
-- senza errori. Serve da rete di sicurezza per regressioni.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }

local modes = {
    "CLASSIC", "COINFLIP", "LOTTERY", "PRICE IS RIGHT",
    "POKER", "CHICKEN", "1v1 DEATH ROLL", "EXCHANGE",
}

for _, mode in ipairs(modes) do
    wgg.db.game.mode = mode
    wgg.db.game.wager = 500
    wgg.db.game.pokerHands = 1
    wgg.db.game.debug = false
    wgg:CancelGame()   -- sicurezza se una sessione e' rimasta aperta
    wgg.session.state = wgg.STATE.IDLE

    local ok, err = pcall(wgg.StartGame, wgg)
    T.check(ok, "avvio modalita' " .. mode .. ": " .. tostring(err))
    T.equal(wgg.session.state, wgg.STATE.REGISTER, mode .. " entra in registrazione")

    -- due iscrizioni (per la Death Roll bastano)
    T.say("Alice", "1")
    T.say("Bob", "1")
    T.check(#wgg.session.players >= 2, mode .. " accetta almeno due giocatori")

    -- chiusura e immediato annullamento
    local ok2, err2 = pcall(wgg.StartRolls, wgg)
    T.check(ok2, "chiusura iscrizioni " .. mode .. ": " .. tostring(err2))

    local ok3, err3 = pcall(wgg.CancelGame, wgg)
    T.check(ok3, "annullamento " .. mode .. ": " .. tostring(err3))
    T.equal(wgg.session.state, wgg.STATE.IDLE, mode .. " torna IDLE")
    T.clear_chat()
end

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
