-- Scenario: Classic - partita completa con un vincitore e un perdente.
T.start()

local wgg = T.addon()
wgg.db.game.mode = "CLASSIC"
wgg.db.game.wager = 1000
wgg.db.game.debug = false
wgg.session.state = wgg.STATE.IDLE

-- il test gira "in gruppo": le API del mock dicono che siamo in party
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }
T.clear_chat()
wgg:StartGame()
T.contains(T.chat_text(), "CLASSIC", "la registrazione annuncia la modalita'")

-- iscrizioni
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")
T.equal(#wgg.session.players, 3, "tre giocatori iscritti")

-- chiusura iscrizioni
T.clear_chat()
wgg:StartRolls()
T.contains(T.chat_text(), "roll", "viene chiesto il tiro")

-- tiri
T.roll_range("Alice", 900, 1, 1000)
T.roll_range("Bob", 300, 1, 1000)
T.roll_range("Carlo", 750, 1, 1000)

-- i valori sono registrati
T.equal(wgg.session.players[1].roll, 900, "Alice ha tirato 900")
T.equal(wgg.session.players[2].roll, 300, "Bob ha tirato 300")
T.equal(wgg.session.players[3].roll, 750, "Carlo ha tirato 750")

-- lo stato e' tornato IDLE con il risultato
T.equal(wgg.session.state, wgg.STATE.IDLE, "la sessione e' chiusa")
local result = wgg.session.result
T.check(result ~= nil, "il risultato esiste")
T.equal(result.winners[1].name, "Alice", "Alice vince")
T.equal(result.losers[1].name, "Bob", "Bob perde")
T.equal(result.amountOwed, 600, "differenza 900-300 = 600")

T.equal(wgg.session.stats.player["Alice"], 600, "Alice guadagna 600")
T.equal(wgg.session.stats.player["Bob"], -600, "Bob perde 600")
T.equal(wgg.db.stats.player["Carlo"], nil, "Carlo non ha debiti")

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
