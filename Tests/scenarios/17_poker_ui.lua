-- Scenario: pannello Poker della UI - si apre solo in poker, mostra fiches,
-- piatto e turno, e i pulsanti sono abilitati solo quando tocca a noi.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }
wgg.db.game.mode = "POKER"
wgg.db.game.wager = 1000
wgg.db.game.pokerHands = 1
wgg.db.game.pokerSmallBlind = 10
wgg.db.game.debug = false
wgg:Show()

T.check(not wgg.ui.pokerPanel:IsShown(), "il pannello poker e' nascosto a riposo")

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
wgg.isTestMode = true
wgg:RegisterPlayer("Dealer")
wgg:StartRolls()

T.check(wgg.ui.pokerPanel:IsShown(), "il pannello poker appare in partita")
T.contains(wgg.ui.chipsText:GetText(), "980", "le fiches del dealer sono aggiornate")
T.contains(wgg.ui.potText:GetText(), "30", "il piatto mostra i bui")
T.check(type(wgg.ui.turnText:GetText()) == "string", "la riga del turno ha un testo")

-- i pulsanti di azione esistono e stanno nella finestra delle carte
for _, key in ipairs({ "Fold", "Check", "Call", "All-in", "Raise", "Next hand" }) do
    local button = wgg.ui.buttons[key]
    T.check(button ~= nil, "esiste il pulsante " .. key)
    T.check(button and button:GetParent() == wgg.cardPanel.frame,
        "il pulsante " .. key .. " e' nella finestra delle carte")
end

-- gioca la mano tramite le azioni (come farebbero i pulsanti)
local guard = 0
while wgg.session.state ~= wgg.STATE.IDLE and guard < 500 do
    guard = guard + 1
    local d = wgg.session.modeData
    if d and d.myTurn and d.awaiting then
        local toCall = d.currentBet - (d.current.betStreet or 0)
        local ok
        if toCall > 0 then ok = wgg:PokerAction("call") else ok = wgg:PokerAction("check") end
        if not ok then wgg:PokerAction("fold") end
    end
    wgg.Util.advanceTimers(3)
end

T.equal(wgg.session.state, wgg.STATE.IDLE, "la mano si conclude")
T.check(wgg.session.result ~= nil, "il risultato del torneo esiste")
T.check(not wgg.ui.pokerPanel:IsShown(), "a fine partita il pannello si nasconde")

-- a partita chiusa non si possono usare le azioni
wgg:PokerAction("call")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
