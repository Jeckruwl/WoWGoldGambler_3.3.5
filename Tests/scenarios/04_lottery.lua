-- Scenario: Lottery - il dealer estrae un ticket vincente.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }
wgg.db.game.mode = "LOTTERY"
wgg.db.game.wager = 200
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")

-- il dealer tira per estrarre: 3 -> Carlo
MOCK.QueueRoll(3)
wgg:StartRolls()

T.equal(wgg.session.modeData.draw, 3, "il biglietto estratto e' il 3")
T.equal(wgg.session.state, wgg.STATE.IDLE, "la lotteria si chiude subito")

local result = wgg.session.result
T.check(result ~= nil, "esiste un risultato")
T.equal(result.winners[1].name, "Carlo", "Carlo vince con il biglietto 3")
T.equal(#result.losers, 2, "due perdenti pagano")
T.equal(result.amountOwed, 200, "ognuno paga la puntata")

T.equal(wgg.session.stats.player["Carlo"], 400, "Carlo incassa 2 x 200")
T.equal(wgg.session.stats.player["Alice"], -200, "Alice paga 200")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
