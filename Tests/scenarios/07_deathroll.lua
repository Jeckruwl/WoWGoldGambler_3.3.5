-- Scenario: 1v1 Death Roll - due giocatori, chi fa 1 perde.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }
wgg.db.game.mode = "1v1 DEATH ROLL"
wgg.db.game.wager = 1000
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")

-- un terzo giocatore non deve entrare
T.say("Carlo", "1")
T.equal(#wgg.session.players, 2, "massimo due giocatori")
T.contains(T.chat_text(), "taken", "il terzo viene rifiutato")
T.check(wgg:FindPlayer("Carlo") == nil, "Carlo non e' stato aggiunto")

-- alla chiusura il dealer decide chi inizia: 2 -> Bob
MOCK.QueueRoll(2)
wgg:StartRolls()
T.equal(wgg.session.modeData.currentPlayerName, "Bob", "inizia Bob")

-- Bob tira 500, poi tocca ad Alice
T.roll_range("Bob", 500, 1, 1000)
T.equal(wgg.session.modeData.currentPlayerName, "Alice", "tocca ad Alice")
T.equal(wgg.session.modeData.currentRoll, 500, "il nuovo limite e' 500")

-- Alice tira 250, poi di nuovo Bob
T.roll_range("Alice", 250, 1, 500)
T.equal(wgg.session.modeData.currentPlayerName, "Bob", "tocca di nuovo a Bob")

-- Bob tira 1: perde
T.roll_range("Bob", 1, 1, 250)

T.equal(wgg.session.state, wgg.STATE.IDLE, "la sfida termina")
local result = wgg.session.result
T.equal(result.winners[1].name, "Alice", "Alice vince")
T.equal(result.losers[1].name, "Bob", "Bob perde")
T.equal(result.amountOwed, 1000, "si paga la puntata")
T.contains(T.chat_text(), "rest in peace", "viene annunciato il perdente")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
