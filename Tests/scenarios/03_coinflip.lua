-- Scenario: Coinflip - torneo a eliminazione con /roll 2.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }
wgg.db.game.mode = "COINFLIP"
wgg.db.game.wager = 500
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")
wgg:StartRolls()

T.contains(T.chat_text(), "2", "viene chiesto /roll 2")

-- Giro 1: Alice fa 2 (resta), Bob fa 2 (resta), Carlo fa 1 (va al tabellone perdenti)
T.roll_range("Alice", 2, 1, 2)
T.roll_range("Bob", 2, 1, 2)
T.roll_range("Carlo", 1, 1, 2)
T.equal(wgg.session.state, wgg.STATE.ROLLING, "il torneo continua")

-- Giro 2: Alice fa 2 (campione), Bob fa 1 (perdente in corsa)
T.roll_range("Alice", 2, 1, 2)
T.roll_range("Bob", 1, 1, 2)
T.equal(wgg.session.state, wgg.STATE.ROLLING, "c'e' ancora il tabellone perdenti")

-- Il tabellone perdenti si gioca tra Bob e Carlo: vince chi fa 1
T.roll_range("Bob", 1, 1, 2)
T.roll_range("Carlo", 2, 1, 2)

T.equal(wgg.session.state, wgg.STATE.IDLE, "il torneo e' finito")
local result = wgg.session.result
T.check(result ~= nil, "esiste un risultato")
T.equal(result.winners[1].name, "Alice", "Alice e' la campionessa")
T.equal(result.losers[1].name, "Bob", "Bob e' il perdente")
T.equal(result.amountOwed, 500, "si paga la puntata intera")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
