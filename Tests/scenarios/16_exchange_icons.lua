-- Scenario: Exchange - il ciclo delle icone usa i timer del core, si ferma
-- con STOP e non lascia timer attivi dopo l'annullamento.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob", "Carlo" }
wgg.db.game.mode = "EXCHANGE"
wgg.db.game.wager = 200
wgg.db.game.debug = false

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
T.say("Carlo", "1")

MOCK.QueueRoll(1)
wgg:StartRolls()
T.roll_range("Alice", 2, 1, 3)
T.equal(wgg.session.modeData.phase, "icons", "le icone stanno girando")

-- il ciclo avanza con i timer
local firstIcon = wgg.session.modeData.currentIcon
wgg.Util.advanceTimers(0.25)
local secondIcon = wgg.session.modeData.currentIcon
T.check(firstIcon ~= nil, "un'icona e' attiva: " .. tostring(firstIcon))
T.check(secondIcon ~= nil, "dopo il tick c'e' ancora un'icona")
T.check(MOCK.raidTarget ~= nil and MOCK.raidTarget > 0, "il raid target e' impostato sul player")

-- STOP: il ciclo si ferma e il raid target viene tolto
T.say("Alice", "STOP")
T.check(wgg.session.modeData.phase ~= "icons", "le icone si fermano")
T.equal(MOCK.raidTarget, 0, "il raid target viene rimosso")

-- annullare durante il ciclo non deve lasciare timer appesi
wgg:CancelGame()
wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
MOCK.QueueRoll(1)
wgg:StartRolls()
T.roll_range("Alice", 2, 1, 2)
T.equal(wgg.session.modeData.phase, "icons", "icone di nuovo attive")
wgg:CancelGame()
T.equal(wgg.session.state, wgg.STATE.IDLE, "sessione annullata")

-- far avanzare i timer non deve generare errori ne' riattivare icone
wgg.Util.advanceTimers(5)
T.check(#T.errors_text() == 0, "nessun errore dopo l'annullamento: " .. T.errors_text())
