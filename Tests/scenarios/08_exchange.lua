-- Scenario: Exchange - due giocatori estratti, esito dalle icone raid.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }
wgg.db.game.mode = "EXCHANGE"
wgg.db.game.wager = 1000
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")

-- il dealer estrae il primo giocatore (1 = Alice)
MOCK.QueueRoll(1)
wgg:StartRolls()
T.equal(wgg.session.modeData.firstIndex, 1, "Alice e' il primo estratto")
T.equal(wgg.session.modeData.phase, "second", "tocca al primo estratto scegliere l'avversario")

-- Alice deve tirare: sceglie Bob (2)
T.roll_range("Alice", 2, 1, 3)
T.equal(wgg.session.modeData.secondIndex, 2, "Bob e' il secondo estratto")
T.equal(wgg.session.modeData.phase, "icons", "partono le icone")

-- fermiamo le icone su 7 (croce -> Alice deve un importo a Bob)
wgg.session.modeData.currentIcon = 7
T.say("Alice", "STOP")
T.equal(wgg.session.modeData.outcome, "cross", "esito croce")
T.equal(wgg.session.modeData.debtorName, "Alice", "Alice e' la debitrice")

-- Alice tira l'importo dovuto
T.roll_range("Alice", 400, 1, 1000)
T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita termina")

local result = wgg.session.result
T.check(result ~= nil, "esiste un risultato")
T.equal(result.losers[1].name, "Alice", "Alice perde")
T.equal(result.winners[1].name, "Bob", "Bob vince")
T.equal(result.amountOwed, 400, "l'importo e' quello tirato")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
