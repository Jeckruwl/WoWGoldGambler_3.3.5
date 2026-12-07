-- Scenario: Classic con pareggio sul lato vincente -> spareggio.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }

wgg.db.game.mode = "CLASSIC"
wgg.db.game.wager = 1000
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")
wgg:StartRolls()

-- Alice e Bob pareggiano in cima, Carlo e' sotto
T.roll_range("Alice", 800, 1, 1000)
T.roll_range("Bob", 800, 1, 1000)
T.roll_range("Carlo", 100, 1, 1000)

T.equal(wgg.session.state, wgg.STATE.ROLLING, "la sessione resta aperta per lo spareggio")
T.check(wgg.session.pendingTie ~= nil, "esiste uno spareggio pendente")
T.equal(wgg.session.pendingTie.side, "winners", "lo spareggio e' sul lato vincente")
T.equal(#wgg.session.players, 2, "restano solo i due giocatori in parita'")
T.contains(T.chat_text(), "tie breaker", "viene annunciato il tie breaker")

-- nel frattempo il tiro di Carlo viene ignorato (non e' in parita')
T.roll_range("Carlo", 950, 1, 1000)
T.equal(wgg.session.state, wgg.STATE.ROLLING, "il tiro di chi non e' in parita' non chiude nulla")

T.roll_range("Alice", 700, 1, 1000)
T.roll_range("Bob", 400, 1, 1000)

T.equal(wgg.session.state, wgg.STATE.IDLE, "la sessione si e' chiusa dopo lo spareggio")
T.equal(wgg.session.result.winners[1].name, "Alice", "Alice vince lo spareggio")
T.equal(wgg.session.result.losers[1].name, "Carlo", "Carlo resta il perdente")
T.equal(wgg.session.result.amountOwed, 600, "il debito usa il tiro dello spareggio (700-100)")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
