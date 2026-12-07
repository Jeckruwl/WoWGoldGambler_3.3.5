-- Scenario: Poker - valutatore di mani e mano completa con i bot.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }
wgg.db.game.mode = "POKER"
wgg.db.game.wager = 1000
wgg.db.game.pokerHands = 1
wgg.db.game.pokerSmallBlind = 10
wgg.db.game.debug = false

local function card(rank, suit)
    local names = { [2]="2",[3]="3",[4]="4",[5]="5",[6]="6",[7]="7",[8]="8",[9]="9",
                    [10]="10",[11]="J",[12]="Q",[13]="K",[14]="A" }
    return { rank = rank, suit = suit, rankName = names[rank] }
end

T.check(type(wgg.PokerBestHand) == "function", "esiste il valutatore")

-- Scala reale (con 7 carte)
local s1, n1 = wgg.PokerBestHand({
    card(14,"s"), card(13,"s"), card(12,"s"), card(11,"s"), card(10,"s"),
    card(2,"c"), card(2,"d"),
})
T.equal(n1, "Royal Flush", "scala reale")

-- Poker
local s2, n2 = wgg.PokerBestHand({
    card(9,"s"), card(9,"h"), card(9,"d"), card(9,"c"), card(13,"s"),
    card(13,"h"), card(2,"d"),
})
T.equal(n2, "Four of a Kind", "poker")
T.check(s1 > s2, "scala reale > poker")

-- Full house
local s3, n3 = wgg.PokerBestHand({
    card(8,"s"), card(8,"h"), card(8,"d"), card(4,"c"), card(4,"s"),
    card(13,"h"), card(2,"d"),
})
T.equal(n3, "Full House", "full house")
T.check(s2 > s3, "poker > full house")

-- Colore
local s4, n4 = wgg.PokerBestHand({
    card(14,"s"), card(9,"s"), card(7,"s"), card(4,"s"), card(2,"s"),
    card(13,"h"), card(13,"d"),
})
T.equal(n4, "Flush", "colore")
T.check(s3 > s4, "full house > colore")

-- Scala
local s5, n5 = wgg.PokerBestHand({
    card(9,"s"), card(8,"h"), card(7,"d"), card(6,"c"), card(5,"s"),
    card(13,"h"), card(2,"d"),
})
T.equal(n5, "Straight", "scala")
T.check(s4 > s5, "colore > scala")

-- Scala A-5 (ruota)
local s6, n6 = wgg.PokerBestHand({
    card(14,"s"), card(2,"h"), card(3,"d"), card(4,"c"), card(5,"s"),
    card(13,"h"), card(9,"d"),
})
T.equal(n6, "Straight", "scala con l'asso basso")
T.check(s5 > s6, "la scala alta batte la ruota")

-- Doppia coppia
local _, n7 = wgg.PokerBestHand({
    card(14,"s"), card(14,"h"), card(9,"d"), card(9,"c"), card(5,"s"),
    card(13,"h"), card(2,"d"),
})
T.equal(n7, "Two Pair", "doppia coppia")

-- Coppia
local _, n8 = wgg.PokerBestHand({
    card(14,"s"), card(14,"h"), card(9,"d"), card(7,"c"), card(5,"s"),
    card(13,"h"), card(2,"d"),
})
T.equal(n8, "Pair", "coppia")

-- Carta alta
local _, n9 = wgg.PokerBestHand({
    card(14,"s"), card(9,"h"), card(7,"d"), card(5,"c"), card(3,"s"),
    card(13,"h"), card(2,"d"),
})
T.equal(n9, "High Card", "carta alta")

-- ---------------------------------------------------------------------------
-- Mano completa con i bot: 3 giocatori, il dealer e' "Dealer" (personaggio
-- locale) e gli altri due sono bot.
-- ---------------------------------------------------------------------------

wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")

-- in test mode il dealer si considera parte della partita: entriamo anche noi
wgg.isTestMode = true
wgg:RegisterPlayer("Dealer")

wgg:StartRolls()
T.equal(#wgg.session.modeData.seats, 3, "tre seduti al tavolo")

-- avanza i timer finche' la mano non finisce
local guard = 0
while wgg.session.state ~= wgg.STATE.IDLE and guard < 500 do
    guard = guard + 1
    local d = wgg.session.modeData
    if d and d.myTurn and d.awaiting then
        -- il dealer gioca la sua mano (call se possibile, altrimenti check)
        local toCall = d.currentBet - (d.current.betStreet or 0)
        local ok = wgg:PokerAction(toCall > 0 and "call" or "check")
        if not ok then wgg:PokerAction("fold") end
    end
    wgg.Util.advanceTimers(3.0)
end

T.equal(wgg.session.state, wgg.STATE.IDLE, "il torneo di una mano termina")
T.check(wgg.session.result ~= nil, "esiste un risultato finale")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
