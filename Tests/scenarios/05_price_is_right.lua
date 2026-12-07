-- Scenario: Price Is Right - vince chi si avvicina di piu' senza superare.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }
wgg.db.game.mode = "PRICE IS RIGHT"
wgg.db.game.wager = 1000
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")
wgg:StartRolls()

-- prezzo 1000: Alice 950 (diff 50), Bob 1000 (diff 0), Carlo 600 (diff 400)
T.roll_range("Alice", 950, 1, 5000)
T.roll_range("Bob", 1000, 1, 5000)
T.roll_range("Carlo", 600, 1, 5000)

T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita termina")
local result = wgg.session.result
T.equal(result.winners[1].name, "Bob", "Bob vince (prezzo esatto)")
T.equal(result.losers[1].name, "Carlo", "Carlo perde (piu' lontano)")
T.equal(result.amountOwed, 400, "paga la distanza (400)")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
