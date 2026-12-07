-- Scenario: Chicken - chi sfora la puntata busta e perde.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }
wgg.db.game.mode = "CHICKEN"
wgg.db.game.wager = 1000
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
wgg:StartRolls()

-- ogni giro il dealer annuncia un importo fisso; forziamo il valore del tiro
-- leggendo l'importo annunciato
local amount = wgg.session.modeData.currentRoll
T.check(type(amount) == "number" and amount > 0, "il dealer annuncia un importo da tirare")

-- Alice tira e resta sotto (totale = amount)
T.roll_range("Alice", amount, 1, amount)
T.check((wgg.session.players[1].rollTotal or 0) <= 1000, "Alice resta sotto la puntata")
T.equal(wgg.session.players[1].locked, false, "Alice non ha ancora bloccato")

-- Bob vuole bloccarsi: scrive -1
T.say("Bob", "-1")
T.equal(wgg.session.players[2].locked, true, "Bob ha bloccato")
T.equal(wgg.session.players[2].roll, 0, "Bob si ferma a 0")

-- Alice continua a tirare finche' non supera il limite (o si arrende)
local guard = 0
while wgg.session.state == wgg.STATE.ROLLING and guard < 20 do
    guard = guard + 1
    local before = wgg.session.players[1].rollTotal or 0
    T.roll_range("Alice", amount, 1, amount)
    if wgg.session.state == wgg.STATE.ROLLING then
        T.check((wgg.session.players[1].rollTotal or 0) > before, "i tiri si sommano")
    end
end

T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita termina quando Alice busta")
T.check(wgg.session.players[1].bust == true, "Alice ha bustato")
T.equal(wgg.session.result.losers[1].name, "Alice", "Alice perde")
T.equal(wgg.session.result.winners[1].name, "Bob", "Bob vince")
T.equal(wgg.session.result.amountOwed, 1000, "Alice paga la puntata")

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
