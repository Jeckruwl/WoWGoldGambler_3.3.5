-- Scenario: visualizzatore delle carte in Poker.
-- La finestra appare solo in poker, mostra la propria mano e le 5 carte del
-- tavolo, si aggiorna flop/turn/river, e disegna la texture giusta per ogni
-- carta (percorso Cards/<Rango><Seme>, es. Cards/As.tga).
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }
wgg.db.game.mode = "POKER"
wgg.db.game.wager = 1000
wgg.db.game.pokerHands = 2
wgg.db.game.pokerSmallBlind = 10
wgg.db.game.debug = false
wgg:Show()
wgg:InitCardPanel()

local panel = wgg.cardPanel
T.check(panel ~= nil, "il modulo del pannello carte esiste")
T.check(panel.frame ~= nil, "la finestra delle carte e' stata creata")

-- a riposo resta nascosta
T.check(not panel.frame:IsShown(), "la finestra carte e' nascosta a riposo")

-- ------------------------------------------------------------------ partita
wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
wgg.isTestMode = true
wgg:RegisterPlayer("Dealer")
wgg:StartRolls()

T.check(panel.frame:IsShown(), "la finestra carte appare in partita")
T.check(wgg.ui.pokerPanel:IsShown(), "il pannello poker resta visibile")

local d = wgg.session.modeData

-- trova la mia sedia
local hero
for _, seat in ipairs(d.seats) do
    if seat.name == MOCK.player then hero = seat end
end
T.check(hero ~= nil, "la mia sedia esiste")
T.check(hero and hero.hand and #hero.hand == 2, "ho 2 carte in mano")

-- le carte sono a meta' dimensione e vivono nella stessa finestra dei tasti
local slot1 = panel.slots.hand1
-- carte grandi e leggibili, con la proporzione reale delle immagini (500:726)
T.equal(slot1:GetWidth(), 60, "la carta e' larga 60")
T.equal(slot1:GetHeight(), 87, "la carta e' alta 87")
local ratio = slot1:GetWidth() / slot1:GetHeight()
T.check(math.abs(ratio - 500/726) < 0.03,
    "la carta ha la proporzione delle immagini (" .. string.format("%.3f", ratio) .. ")")

-- LA TESSERA NON DEVE SBORDARE: ogni angolo della texture deve avere
-- offset ESATTAMENTE 0 rispetto al riquadro. Con il vecchio codice lo zoom
-- dava offset +-8, cioe' la texture usciva fuori dal placeholder.
local art = slot1.art
local points = art.__points or {}
T.equal(#points, 2, "la texture e' ancorata con due angoli")
local maxOffset = 0
for _, p in ipairs(points) do
    maxOffset = math.max(maxOffset, math.abs(p.x or 0), math.abs(p.y or 0))
end
T.equal(maxOffset, 0, "la texture non sborda: offset massimo " .. tostring(maxOffset) .. " (deve essere 0)")
local parent = slot1:GetParent()
T.equal(parent, panel.frame, "le carte stanno nella finestra delle carte")

-- i tasti di azione sono nella finestra delle carte, non in quella principale
for _, key in ipairs({ "Fold", "Check", "Call", "All-in", "Raise", "Next hand" }) do
    local button = wgg.ui.buttons[key]
    T.check(button ~= nil, "esiste il pulsante " .. key)
    if button then
        T.equal(button:GetParent(), panel.frame,
            "il pulsante " .. key .. " sta nella finestra delle carte")
    end
end
T.check(wgg.ui.raiseBox ~= nil and wgg.ui.raiseBox:GetParent() == panel.frame,
    "il campo della puntata sta nella finestra delle carte")
T.check(wgg.ui.turnText ~= nil and wgg.ui.turnText:GetParent() == panel.frame,
    "la riga del turno sta nella finestra delle carte")

-- le due carte della mano sono mostrate
for i = 1, 2 do
    local slot = panel.slots["hand" .. i]
    T.check(slot ~= nil, "esiste lo slot mano " .. i)
    T.check(slot.rankText:GetText() ~= "", "la carta in mano " .. i .. " ha il rango di riserva")
    -- con l'immagine visibile il testo sovrapposto va nascosto
    T.check(not slot.rankText:IsShown(), "il rango non copre l'immagine della carta " .. i)
    T.check(not slot.suitText:IsShown(), "il seme non copre l'immagine della carta " .. i)
    T.check(slot.art:IsShown(), "l'immagine della carta " .. i .. " e' visibile")
end

-- la texture punta a Cards/<nome>.tga
local expected = "Interface\\AddOns\\" .. wgg.ADDON_NAME .. "\\Cards\\" ..
    hero.hand[1].rankName .. hero.hand[1].suit
local actual = panel.slots.hand1.art:GetTexture()
T.check(actual == expected, "la texture della carta e' " .. expected .. " (trovato: " .. tostring(actual) .. ")")

-- la texture e' quadrata: il pannello deve ritagliarla sulla carta centrale,
-- altrimenti la carta apparirebbe piccola in mezzo al riquadro
local u0 = select(1, panel.slots.hand1.art:GetTexCoord())
local u1 = select(2, panel.slots.hand1.art:GetTexCoord())
T.check(u0 and u1 and u1 - u0 > 0.6 and u1 - u0 < 0.75,
    "la texture e' ritagliata sulla fascia della carta (u da " ..
    tostring(u0) .. " a " .. tostring(u1) .. ")")

-- nessuna carta del tavolo ancora
for i = 1, 5 do
    T.check(panel.slots["board" .. i].rankText:GetText() == "",
        "la carta del tavolo " .. i .. " e' vuota prima del flop")
end

-- ---------------------------------------------------------------- gioca fino al river
local seenFlop, seenTurn, seenRiver = false, false, false
local guard = 0
while wgg.session.state ~= wgg.STATE.IDLE and guard < 500 do
    guard = guard + 1
    -- se siamo arrivati al flop/turn/river, controlliamo il pannello
    local boardCount = wgg.session.modeData and #wgg.session.modeData.board or 0
    if boardCount == 3 then
        seenFlop = seenFlop or true
        for i = 1, 3 do
            T.check(panel.slots["board" .. i].rankText:GetText() ~= "",
                "dopo il flop la carta " .. i .. " del tavolo e' visibile")
        end
        T.check(panel.slots.board4.rankText:GetText() == "",
            "dopo il flop la quarta carta e' ancora vuota")
    elseif boardCount == 4 then
        seenTurn = seenTurn or true
        T.check(panel.slots.board4.rankText:GetText() ~= "",
            "dopo il turn la quarta carta e' visibile")
    elseif boardCount == 5 then
        seenRiver = seenRiver or true
        for i = 1, 5 do
            T.check(panel.slots["board" .. i].rankText:GetText() ~= "",
                "dopo il river la carta " .. i .. " del tavolo e' visibile")
        end
    end

    local dd = wgg.session.modeData
    if dd and dd.myTurn and dd.awaiting then
        local toCall = dd.currentBet - (dd.current.betStreet or 0)
        if toCall > 0 then wgg:PokerAction("call") else wgg:PokerAction("check") end
    elseif dd and dd.street == "idle" and dd.handNumber < dd.hands then
        wgg:PokerNextHand()
    end
    wgg.Util.advanceTimers(3)
end

T.check(seenRiver or seenFlop, "abbiamo giocato almeno fino al flop")
T.check(type(panel.handName:GetText()) == "string", "la riga della mano migliore ha un testo")

-- ---------------------------------------------------------------- fine partita
T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita e' finita")
T.check(not panel.frame:IsShown(), "a fine partita la finestra carte si nasconde")

-- ---------------------------------------------------------------- opzioni
wgg.db.game.cardArt = false
wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
wgg:RegisterPlayer("Dealer")
wgg:StartRolls()
T.check(wgg.cardPanel.frame:IsShown(), "con le immagini spente la finestra si vede comunque")
local slot = wgg.cardPanel.slots.hand1
T.check(slot.rankText:GetText() ~= "", "senza immagini resta il rango scritto")
T.check(slot.rankText:IsShown(), "senza immagini il rango e' visibile")
T.check(slot.suitText:IsShown(), "senza immagini il seme e' visibile")
T.check(slot.art:GetTexture() == nil, "con le immagini spente la texture viene staccata")
T.check(not slot.art:IsShown(), "con le immagini spente la texture e' nascosta")
wgg:EndGame()

-- il comando /wgg cards apre e chiude a mano
wgg.db.game.cardArt = true
wgg:ToggleCardPanel()
T.check(wgg.cardPanel.frame:IsShown(), "/wgg cards apre la finestra")
wgg:ToggleCardPanel()
T.check(not wgg.cardPanel.frame:IsShown(), "/wgg cards richiude la finestra")
