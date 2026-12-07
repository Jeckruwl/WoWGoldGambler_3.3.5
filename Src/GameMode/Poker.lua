--[[----------------------------------------------------------------------------
    Poker - Texas Hold'em per WotLK 3.3.5a

    Perche' e' stato riscritto:
      * su 3.3.5a il client accetta /roll fino a 1000000, ma il vecchio
        "5 cifre = mano" era limitato e confuso. Qui le carte vengono
        distribuite dall'addon (mazzo da 52) e le mani sono vere.
      * nessuno puo' barare: le carte non dipendono da un /roll pubblico.

    Struttura:
      * ogni giocatore parte con un buy-in (la puntata) in fiches
      * 2 carte private a testa (sussurrate), poi flop, turn, river in chat
      * a turno i giocatori usano in chat:  call | check | raise <n> | fold | allin
        oppure i pulsanti della UI
      * i "bot" (Test Mode o giocatori senza addon) giocano da soli
      * lo showdown usa un valutatore per 7 carte (migliore mano da 5)
      * a fine torneo il risultato entra nelle statistiche come gli altri modi
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

local P = {}
WGG.POKER = P

-- ---------------------------------------------------------------------------
-- Carte
-- ---------------------------------------------------------------------------

local SUITS = { "s", "h", "d", "c" }
local RANKS = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 }

local RANK_NAMES = {
    [2] = "2", [3] = "3", [4] = "4", [5] = "5", [6] = "6", [7] = "7", [8] = "8",
    [9] = "9", [10] = "10", [11] = "J", [12] = "Q", [13] = "K", [14] = "A",
}

local SUIT_COLORS = {
    s = "|cff9fbfff",   -- picche
    h = "|cffff4040",   -- cuori
    d = "|cffff8000",   -- quadri
    c = "|cff40d040",   -- fiori
}

local function makeCard(rank, suit)
    return { rank = rank, suit = suit, rankName = RANK_NAMES[rank] }
end

--- Nome colorato di una carta (es. As, 10h).
local function cardChat(card)
    return SUIT_COLORS[card.suit] .. card.rankName .. card.suit .. "|r"
end

local function describeCards(cards)
    local names = {}
    for _, card in ipairs(cards or {}) do names[#names + 1] = cardChat(card) end
    return table.concat(names, " ")
end

WGG.PokerDescribeCards = describeCards

--- Mazzo completo mescolato (Fisher-Yates).
local function newDeck()
    local deck = {}
    for _, suit in ipairs(SUITS) do
        for _, rank in ipairs(RANKS) do
            deck[#deck + 1] = makeCard(rank, suit)
        end
    end
    for index = #deck, 2, -1 do
        local other = math.random(index)
        deck[index], deck[other] = deck[other], deck[index]
    end
    return deck
end

-- ---------------------------------------------------------------------------
-- Valutatore di mani (5 carte)
-- Punteggio = categoria * 15^5 + kickers, in ordine di importanza.
-- ---------------------------------------------------------------------------

local function score5(cards)
    local ranks = {}
    for _, card in ipairs(cards) do ranks[#ranks + 1] = card.rank end
    table.sort(ranks, function(a, b) return a > b end)

    local isFlush = true
    for index = 2, #cards do
        if cards[index].suit ~= cards[1].suit then isFlush = false end
    end

    -- rank unici (servono per la scala)
    local unique = { ranks[1] }
    for index = 2, #ranks do
        if ranks[index] ~= unique[#unique] then unique[#unique + 1] = ranks[index] end
    end

    local isStraight, straightHigh = false, 0
    if #unique == 5 then
        if unique[1] - unique[5] == 4 then
            isStraight, straightHigh = true, unique[1]
        elseif unique[1] == 14 and unique[2] == 5 and unique[5] == 2 then
            -- A-2-3-4-5
            isStraight, straightHigh = true, 5
        end
    end

    local counts = {}
    for _, rank in ipairs(ranks) do counts[rank] = (counts[rank] or 0) + 1 end
    local groups = {}
    for rank, count in pairs(counts) do groups[#groups + 1] = { rank = rank, count = count } end
    table.sort(groups, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.rank > b.rank
    end)

    local function pack(category, order)
        local score = category
        for index = 1, 5 do
            score = score * 15 + (order[index] or 0)
        end
        return score
    end

    if isStraight and isFlush then
        if straightHigh == 14 then return pack(9, { 14 }), "Royal Flush" end
        return pack(8, { straightHigh }), "Straight Flush"
    end
    if groups[1] and groups[1].count == 4 then
        return pack(7, { groups[1].rank, groups[2] and groups[2].rank or 0 }), "Four of a Kind"
    end
    if groups[1] and groups[1].count == 3 and groups[2] and groups[2].count == 2 then
        return pack(6, { groups[1].rank, groups[2].rank }), "Full House"
    end
    if isFlush then return pack(5, ranks), "Flush" end
    if isStraight then return pack(4, { straightHigh }), "Straight" end
    if groups[1] and groups[1].count == 3 then
        local kickers = {}
        for _, group in ipairs(groups) do
            if group.count == 1 then kickers[#kickers + 1] = group.rank end
        end
        return pack(3, { groups[1].rank, kickers[1], kickers[2] }), "Three of a Kind"
    end
    if groups[1] and groups[1].count == 2 and groups[2] and groups[2].count == 2 then
        return pack(2, { groups[1].rank, groups[2].rank, groups[3] and groups[3].rank or 0 }), "Two Pair"
    end
    if groups[1] and groups[1].count == 2 then
        local kickers = {}
        for _, group in ipairs(groups) do
            if group.count == 1 then kickers[#kickers + 1] = group.rank end
        end
        return pack(1, { groups[1].rank, kickers[1], kickers[2], kickers[3] }), "Pair"
    end
    return pack(0, ranks), "High Card"
end

--- Migliore mano da 5 tra le carte date (5-7).
local function bestHand(cards)
    local n = #cards
    local bestScore, bestName, bestCards = -1, "High Card", nil
    for a = 1, n - 4 do
        for b = a + 1, n - 3 do
            for c = b + 1, n - 2 do
                for d = c + 1, n - 1 do
                    for e = d + 1, n do
                        local combo = { cards[a], cards[b], cards[c], cards[d], cards[e] }
                        local score, name = score5(combo)
                        if score > bestScore then
                            bestScore, bestName, bestCards = score, name, combo
                        end
                    end
                end
            end
        end
    end
    return bestScore, bestName, bestCards
end

WGG.PokerBestHand = bestHand

-- ---------------------------------------------------------------------------
-- Stato
-- ---------------------------------------------------------------------------

local function data()
    return WGG.session.modeData
end

local function inHand(dataRef)
    local list = {}
    for _, player in ipairs(dataRef.seats) do
        if not player.folded then list[#list + 1] = player end
    end
    return list
end

local function canAct(player)
    return player and not player.folded and not player.allIn and (player.chips or 0) > 0
end

local function potOf(dataRef)
    local total = 0
    for _, player in ipairs(dataRef.seats) do
        total = total + (player.betHand or 0)
    end
    return total
end

-- ---------------------------------------------------------------------------
-- Avvio
-- ---------------------------------------------------------------------------

function P:OnGameStart()
    C:Send(L("POKER_START", U.formatNumber(self.db.game.wager)))
    C:Send("Real cards, no /roll needed. On your turn type: call, check, raise <n>, fold, allin.")
end

function P:MaxPlayers() return 8 end
function P:MinPlayers() return 2 end

function P:OnStartRolls()
    local d = data()
    local wager = math.max(self.db.game.wager, 1)
    local smallBlind = self.db.game.pokerSmallBlind
    if not smallBlind or smallBlind <= 0 then
        smallBlind = math.max(1, math.floor(wager / 100))
    end

    d.wager = wager
    d.smallBlind = smallBlind
    d.bigBlind = smallBlind * 2
    d.hands = math.min(math.max(self.db.game.pokerHands or 5, 1), 50)
    d.handNumber = 0
    d.seats = {}
    d.board = {}
    d.pot = 0
    d.street = "idle"
    d.awaiting = false
    d.myTurn = false
    d.current = nil
    d.button = 0

    for _, player in ipairs(self.session.players) do
        player.chips = wager
        player.buyIn = wager
        player.folded = false
        player.allIn = false
        player.betHand = 0
        player.betStreet = 0
        player.hand = {}
        player.acted = false
        player.eliminated = false
        -- in test mode (o con i giocatori finti) tutti tranne il dealer locale
        -- sono bot: cosi' si puo' provare il poker anche da soli
        player.isBot = player.isTest or (self.isTestMode and not U.isSelf(player.name)) or false
        d.seats[#d.seats + 1] = player
    end

    C:Send(string.format("Poker: %d players, %d hands, buy-in %sg. Blinds %s/%sg.",
        #d.seats, d.hands, U.formatNumber(wager), U.formatNumber(smallBlind), U.formatNumber(d.bigBlind)))

    self:PokerStartHand()
end

-- ---------------------------------------------------------------------------
-- Mani
-- ---------------------------------------------------------------------------

function WGG:PokerStartHand()
    local d = data()
    if not d or not d.seats then return end

    -- togli chi e' rimasto senza fiches
    local seats = {}
    for _, player in ipairs(d.seats) do
        if (player.chips or 0) > 0 then
            seats[#seats + 1] = player
        elseif not player.eliminated then
            player.eliminated = true
            C:Send(L("POKER_ELIMINATED", player.name))
        end
    end
    d.seats = seats

    if #seats < 2 or d.handNumber >= d.hands then
        self:PokerFinishTournament()
        return
    end

    d.handNumber = d.handNumber + 1
    d.deck = newDeck()
    d.board = {}
    d.pot = 0
    d.currentBet = 0
    d.minRaise = d.bigBlind
    d.awaiting = false
    d.myTurn = false
    d.current = nil
    d.street = "preflop"

    for _, player in ipairs(seats) do
        player.folded = false
        player.allIn = false
        player.betHand = 0
        player.betStreet = 0
        player.hand = {}
        player.acted = false
    end

    -- il bottone avanza a ogni mano
    d.button = (d.button % #seats) + 1
    local sbIndex = (d.button % #seats) + 1
    local bbIndex = (sbIndex % #seats) + 1
    if #seats == 2 then
        -- testa a testa: il bottone e' il piccolo buio
        sbIndex = d.button
        bbIndex = (d.button % #seats) + 1
    end
    d.sbIndex, d.bbIndex = sbIndex, bbIndex

    -- 2 carte a testa
    for _ = 1, 2 do
        for offset = 0, #seats - 1 do
            local index = ((sbIndex - 1 + offset) % #seats) + 1
            local player = seats[index]
            player.hand[#player.hand + 1] = table.remove(d.deck)
        end
    end

    C:Send(L("POKER_HAND_START", d.handNumber, d.hands,
        U.formatNumber(d.smallBlind), U.formatNumber(d.bigBlind)))

    for _, player in ipairs(seats) do
        local cards = describeCards(player.hand)
        if U.isSelf(player.name) then
            self:Print(L("POKER_YOUR_CARDS", cards))
        elseif not player.isBot then
            C:Whisper(player.name, L("POKER_YOUR_CARDS", cards))
        end
    end

    self:PokerBlind(seats[sbIndex], d.smallBlind, "small")
    self:PokerBlind(seats[bbIndex], d.bigBlind, "big")
    d.currentBet = d.bigBlind
    C:Send(L("POKER_POT", U.formatNumber(d.pot)))

    -- primo a parlare: dopo il grande buio
    d.turnIndex = (bbIndex % #seats) + 1
    self:PokerRequestAction()
end

function WGG:PokerBlind(player, amount, kind)
    local d = data()
    local paid = math.min(amount, player.chips or 0)
    player.chips = (player.chips or 0) - paid
    player.betHand = (player.betHand or 0) + paid
    player.betStreet = paid
    d.pot = d.pot + paid
    if player.chips == 0 then player.allIn = true end
    C:Send(L("POKER_BLIND_POST", player.name, kind, U.formatNumber(paid)))
end

-- ---------------------------------------------------------------------------
-- Turni
-- ---------------------------------------------------------------------------

--- True quando tutti gli avversari attivi hanno pareggiato e agito.
local function bettingRoundDone(d)
    local active = inHand(d)
    if #active <= 1 then return true end
    for _, player in ipairs(active) do
        if canAct(player) then
            if not player.acted then return false end
            if (player.betStreet or 0) < d.currentBet then return false end
        end
    end
    return true
end

--- Passa la parola al prossimo giocatore che puo' agire.
function WGG:PokerRequestAction()
    local d = data()
    if not d or d.street == "idle" or d.street == "finished" then return end

    local active = inHand(d)
    if #active <= 1 then
        self:PokerAwardFold(active[1])
        return
    end

    if bettingRoundDone(d) then
        self:PokerNextStreet()
        return
    end

    -- trova il prossimo giocatore in grado di agire
    local players = d.seats
    local start = d.turnIndex or 1
    local found
    for step = 0, #players - 1 do
        local index = ((start - 1 + step) % #players) + 1
        local player = players[index]
        if canAct(player) and (not player.acted or (player.betStreet or 0) < d.currentBet) then
            found = player
            d.turnIndex = index
            break
        end
    end

    if not found then
        self:PokerNextStreet()
        return
    end

    d.current = found
    d.awaiting = true
    d.myTurn = U.isSelf(found.name)

    local toCall = math.max(0, d.currentBet - (found.betStreet or 0))
    if d.myTurn then
        self:Print(L("POKER_ACTION_PROMPT_UI") .. " | " .. L("POKER_POT", U.formatNumber(d.pot)) ..
            " | " .. L("POKER_YOUR_CHIPS", U.formatNumber(found.chips)))
    else
        C:Send(L("POKER_ACTION_PROMPT", found.name,
            toCall > 0 and ("call " .. U.formatNumber(toCall) .. "g") or "check"))
    end

    if found.isBot then
        U.after(1.2, function()
            local dd = WGG.session and WGG.session.modeData
            if not dd or not dd.awaiting then return end
            if dd.current ~= found then return end
            WGG:PokerBotAct(found)
        end)
    end

    if WGG.RefreshUI then WGG:RefreshUI() end
end

function WGG:PokerAdvanceTurn()
    local d = data()
    if not d then return end
    d.turnIndex = ((d.turnIndex or 1) % #d.seats) + 1
    d.awaiting = false
    d.myTurn = false
    self:PokerRequestAction()
end

function WGG:PokerNextStreet()
    local d = data()
    local order = { "preflop", "flop", "turn", "river", "showdown" }
    local index = 1
    for i, street in ipairs(order) do
        if street == d.street then index = i end
    end
    local nextStreet = order[index + 1] or "showdown"

    d.street = nextStreet
    for _, player in ipairs(d.seats) do
        player.betStreet = 0
        player.acted = false
    end
    d.currentBet = 0
    d.minRaise = d.bigBlind

    if nextStreet == "flop" then
        for _ = 1, 3 do d.board[#d.board + 1] = table.remove(d.deck) end
        C:Send(L("POKER_FLOP", describeCards(d.board)))
    elseif nextStreet == "turn" then
        d.board[#d.board + 1] = table.remove(d.deck)
        C:Send(L("POKER_TURN", describeCards(d.board)))
    elseif nextStreet == "river" then
        d.board[#d.board + 1] = table.remove(d.deck)
        C:Send(L("POKER_RIVER", describeCards(d.board)))
    elseif nextStreet == "showdown" then
        self:PokerShowdown()
        return
    end

    C:Send(L("POKER_POT", U.formatNumber(d.pot)))
    -- dopo il flop parla il primo a sinistra del bottone
    d.turnIndex = (d.bbIndex % #d.seats) + 1
    self:PokerRequestAction()
end

-- ---------------------------------------------------------------------------
-- Azioni
-- ---------------------------------------------------------------------------

--- Azione del giocatore di turno.
--- [actorName] opzionale: se presente deve corrispondere al giocatore di turno.
function WGG:PokerAct(action, amount, actorName)
    local d = data()
    if not d or not d.awaiting or not d.current then
        return false, L("POKER_INVALID_ACTION")
    end

    local player = d.current
    if actorName and U.normalizeName(actorName) ~= U.normalizeName(player.name) then
        return false, L("POKER_NOT_YOUR_TURN")
    end

    action = string.lower(tostring(action or ""))
    local toCall = math.max(0, d.currentBet - (player.betStreet or 0))
    local chips = player.chips or 0

    if action == "fold" then
        player.folded = true
        player.acted = true
        C:Send(L("POKER_FOLD", player.name))

    elseif action == "check" then
        if toCall > 0 then return false, L("POKER_INVALID_ACTION") end
        player.acted = true
        C:Send(L("POKER_CHECK", player.name))

    elseif action == "call" then
        local paid = math.min(toCall, chips)
        player.chips = chips - paid
        player.betHand = (player.betHand or 0) + paid
        player.betStreet = (player.betStreet or 0) + paid
        d.pot = d.pot + paid
        player.acted = true
        if player.chips == 0 then player.allIn = true end
        C:Send(L("POKER_CALL", player.name, U.formatNumber(paid)))

    elseif action == "allin" or action == "all-in" then
        local paid = chips
        player.chips = 0
        player.betHand = (player.betHand or 0) + paid
        player.betStreet = (player.betStreet or 0) + paid
        d.pot = d.pot + paid
        player.acted = true
        player.allIn = true
        if (player.betStreet or 0) > d.currentBet then
            d.minRaise = math.max(d.bigBlind, (player.betStreet or 0) - d.currentBet)
            d.currentBet = player.betStreet
            self:PokerResetActed(player)
        end
        C:Send(L("POKER_ALLIN", player.name, U.formatNumber(paid)))

    elseif action == "raise" then
        local raiseTo = U.toInt(amount, 0)
        local minimum = d.currentBet + d.minRaise
        if raiseTo < minimum then
            -- se il rilancio minimo supera le fiches, consenti l'all-in
            if raiseTo < chips + (player.betStreet or 0) then
                return false, L("POKER_RAISE_TOO_SMALL", U.formatNumber(minimum) .. "g")
            end
            raiseTo = chips + (player.betStreet or 0)
        end
        if raiseTo > chips + (player.betStreet or 0) then
            raiseTo = chips + (player.betStreet or 0)
        end
        local paid = raiseTo - (player.betStreet or 0)
        player.chips = chips - paid
        player.betHand = (player.betHand or 0) + paid
        player.betStreet = raiseTo
        d.pot = d.pot + paid
        d.minRaise = math.max(d.bigBlind, raiseTo - d.currentBet)
        d.currentBet = raiseTo
        player.acted = true
        if player.chips == 0 then player.allIn = true end
        self:PokerResetActed(player)
        C:Send(L("POKER_RAISE", player.name, U.formatNumber(raiseTo)))
        if player.allIn then C:Send(L("POKER_ALLIN", player.name, U.formatNumber(paid))) end

    else
        return false, L("POKER_INVALID_ACTION")
    end

    d.awaiting = false
    d.myTurn = false
    if WGG.RefreshUI then WGG:RefreshUI() end

    -- il turno passa in un istante separato: evita ricorsioni profonde
    U.after(0.05, function()
        local dd = WGG.session and WGG.session.modeData
        if not dd or dd.street == "idle" or dd.street == "finished" then return end
        WGG:PokerAdvanceTurn()
    end)
    return true
end

--- Dopo un rilancio gli altri devono riparlare.
function WGG:PokerResetActed(raiser)
    local d = data()
    for _, other in ipairs(d.seats) do
        if other ~= raiser and not other.folded and not other.allIn then
            other.acted = false
        end
    end
end

--- Azione richiesta dal giocatore locale (UI).
function WGG:PokerAction(action, amount)
    local d = data()
    if not d or not d.awaiting then
        self:Print(L("POKER_INVALID_ACTION"))
        return false
    end
    if not d.myTurn then
        self:Print(L("POKER_NOT_YOUR_TURN"))
        return false
    end
    local ok, err = self:PokerAct(action, amount)
    if not ok and err then self:Print(err) end
    return ok or false
end

-- ---------------------------------------------------------------------------
-- Bot
-- ---------------------------------------------------------------------------

local function handStrength(player, board)
    local cards = { player.hand[1], player.hand[2] }
    for _, card in ipairs(board or {}) do cards[#cards + 1] = card end

    if #cards >= 5 then
        local score = bestHand(cards)
        local category = math.floor(score / (15 ^ 5))
        return math.min(1, (category + 0.6) / 9.6)
    end

    local high = math.max(player.hand[1].rank, player.hand[2].rank)
    local low = math.min(player.hand[1].rank, player.hand[2].rank)
    local strength = (high + low) / 28
    if high == low then strength = strength + 0.28 end
    if player.hand[1].suit == player.hand[2].suit then strength = strength + 0.06 end
    if high == 14 then strength = strength + 0.04 end
    return math.min(1, strength)
end

function WGG:PokerBotAct(player)
    local d = data()
    if not d or d.current ~= player or not d.awaiting then return end

    local strength = handStrength(player, d.board)
    local toCall = math.max(0, d.currentBet - (player.betStreet or 0))
    local chips = player.chips or 0

    if toCall >= chips and toCall > 0 then
        if strength > 0.6 then self:PokerAct("call") else self:PokerAct("fold") end
        return
    end

    if strength > 0.75 then
        local raiseTo = math.min(chips + (player.betStreet or 0), d.currentBet + d.minRaise * 2)
        local ok = self:PokerAct("raise", raiseTo)
        if not ok then self:PokerAct("call") end
    elseif strength > 0.45 then
        self:PokerAct(toCall > 0 and "call" or "check")
    else
        if toCall > 0 and toCall > chips * 0.2 then
            self:PokerAct("fold")
        else
            self:PokerAct(toCall > 0 and "call" or "check")
        end
    end
end

-- ---------------------------------------------------------------------------
-- Fine mano / showdown
-- ---------------------------------------------------------------------------

function WGG:PokerAwardFold(winner)
    local d = data()
    if not winner then
        self:PokerEndHand()
        return
    end
    local pot = d.pot
    winner.chips = (winner.chips or 0) + pot
    d.pot = 0
    d.awaiting = false
    d.myTurn = false
    d.current = nil
    C:Send(L("POKER_FOLDED_OUT", winner.name))
    C:Send(L("POKER_WINNER", winner.name, U.formatNumber(pot)))
    C:Log(L("POKER_WINNER", winner.name, U.formatNumber(pot)))
    if U.isSelf(winner.name) then self:Print(L("POKER_HAND_WON", U.formatNumber(pot))) end
    self:PokerEndHand()
end

function WGG:PokerShowdown()
    local d = data()
    local active = inHand(d)
    local pot = d.pot

    local bestScore, winners = -1, {}
    for _, player in ipairs(active) do
        local cards = { player.hand[1], player.hand[2] }
        for _, card in ipairs(d.board) do cards[#cards + 1] = card end
        local score, name, combo = bestHand(cards)
        player.handScore = score
        player.handName = name
        C:Send(L("POKER_SHOWDOWN", player.name .. ": " .. name .. " (" .. describeCards(combo) .. ")"))
        if score > bestScore then
            bestScore = score
            winners = { player }
        elseif score == bestScore then
            winners[#winners + 1] = player
        end
    end

    d.awaiting = false
    d.myTurn = false
    d.current = nil
    d.pot = 0

    if #winners == 0 then
        self:PokerEndHand()
        return
    end

    if #winners == 1 then
        winners[1].chips = (winners[1].chips or 0) + pot
        C:Send(L("POKER_WINNER", winners[1].name, U.formatNumber(pot)))
        C:Log(L("POKER_WINNER", winners[1].name, U.formatNumber(pot)))
        if U.isSelf(winners[1].name) then self:Print(L("POKER_HAND_WON", U.formatNumber(pot))) end
    else
        local share = math.floor(pot / #winners)
        local names = {}
        for _, player in ipairs(winners) do
            player.chips = (player.chips or 0) + share
            names[#names + 1] = player.name
        end
        C:Send(L("POKER_SPLIT", U.nameList(names)))
        C:Log(L("POKER_SPLIT", U.nameList(names)))
    end

    self:PokerEndHand()
end

function WGG:PokerEndHand()
    local d = data()
    d.street = "idle"
    d.awaiting = false
    d.myTurn = false
    d.current = nil
    if WGG.RefreshUI then WGG:RefreshUI() end

    local alive = 0
    for _, player in ipairs(d.seats) do
        if (player.chips or 0) > 0 then
            alive = alive + 1
        elseif not player.eliminated then
            player.eliminated = true
            C:Send(L("POKER_ELIMINATED", player.name))
        end
    end

    if alive <= 1 or d.handNumber >= d.hands then
        self:PokerFinishTournament()
        return
    end

    self:Print(L("POKER_NEXT_HAND"))
    U.after(2.0, function()
        local dd = WGG.session and WGG.session.modeData
        if dd and dd.street == "idle" then
            WGG:PokerStartHand()
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Fine torneo
-- ---------------------------------------------------------------------------

function WGG:PokerFinishTournament()
    local d = data()
    if not d or d.finished then return end
    d.finished = true
    d.awaiting = false
    d.myTurn = false
    d.current = nil
    d.street = "finished"

    local seats = d.seats or {}
    for _, player in ipairs(seats) do
        player.chips = player.chips or 0
    end

    -- vincitore: chi ha piu' fiches. Perdenti: chi ha chiuso sotto il buy-in
    local best = -1
    for _, player in ipairs(seats) do
        if player.chips > best then best = player.chips end
    end

    local winners, losers = {}, {}
    for _, player in ipairs(seats) do
        if player.chips == best and best > 0 then
            winners[#winners + 1] = player
        elseif player.chips < (player.buyIn or d.wager) then
            losers[#losers + 1] = player
        end
    end

    if #winners == 0 then
        if #seats > 0 then winners = { seats[1] } else return end
    end
    if #losers == 0 then
        for _, player in ipairs(seats) do
            if player ~= winners[1] then losers[#losers + 1] = player end
        end
    end

    -- payout esatto: ogni giocatore guadagna/perde la differenza tra le fiches
    -- finali e il buy-in. Cosi' i conti del tavolo quadrano sempre, anche con
    -- piu' vincitori o perdite diverse.
    local payouts = {}
    local totalDelta = 0
    for _, player in ipairs(seats) do
        local delta = (player.chips or 0) - (player.buyIn or d.wager)
        if delta ~= 0 then
            payouts[player.name] = delta
            totalDelta = totalDelta + delta
        end
    end

    if totalDelta ~= 0 then
        -- gli arrotondamenti (divisioni tra piu' vincitori) devono quadrare:
        -- aggiusta il primo vincitore
        payouts[winners[1].name] = (payouts[winners[1].name] or 0) - totalDelta
    end

    local amountOwed = 0
    for _, delta in pairs(payouts) do
        if delta > 0 then amountOwed = amountOwed + delta end
    end
    if amountOwed <= 0 then amountOwed = d.wager end

    C:Send(L("POKER_TOURNAMENT_OVER", U.nameList(self:NamesOf(winners)), U.formatNumber(best)))

    self.session.result = {
        winners = winners,
        losers = losers,
        amountOwed = math.floor(amountOwed / math.max(#winners, 1)),
        payouts = payouts,
    }

    if WGG.RefreshUI then WGG:RefreshUI() end
    self:EndGame(self.session.result)
end

-- ---------------------------------------------------------------------------
-- Integrazione con il core
-- ---------------------------------------------------------------------------

--- Il poker non usa /roll.
function P:RecordRoll()
    return nil
end

function P:IsComplete()
    return false
end

function P:OnChat(text, name)
    local d = data()
    if not d or not d.awaiting or not d.current then return nil end
    if U.normalizeName(d.current.name) ~= U.normalizeName(name) then
        -- non e' il suo turno: ignora i comandi per non confondere l'ordine
        local command = string.lower((string.match(U.trim(text), "^(%S*)") or ""))
        if command == "call" or command == "check" or command == "fold" or
            command == "allin" or command == "raise" then
            return true
        end
        return nil
    end

    local command, rest = string.match(U.trim(text), "^(%S*)%s*(.*)$")
    command = string.lower(command or "")

    if command == "call" then
        self:PokerAct("call")
    elseif command == "check" then
        self:PokerAct("check")
    elseif command == "fold" or command == "-1" then
        self:PokerAct("fold")
    elseif command == "allin" or command == "all-in" then
        self:PokerAct("allin")
    elseif command == "raise" then
        local amount = tonumber(rest)
        if amount then
            self:PokerAct("raise", amount)
        else
            C:Send("Usage: raise <amount>")
        end
    else
        return nil
    end
    return true
end

function P:CalculateResult()
    return self.session.result or { winners = {}, losers = {}, amountOwed = 0 }
end

function P:OnCancel()
    U.cancelAll()
    local d = data()
    if d then
        d.awaiting = false
        d.myTurn = false
        d.street = "finished"
    end
end

function P:OnTieRound()
    -- il poker non usa i turni di spareggio
end

function P.setRecords(self, result)
    local d = WGG.session.modeData
    if not d then return end
    local records = WGG.db.stats.records
    records["POKER"] = records["POKER"] or {}
    local best = records["POKER"]["Best Hand"]
    for _, player in ipairs(d.seats or {}) do
        if player.handScore and player.handName then
            if not best or not best.recordData or player.handScore > best.recordData then
                best = {
                    record = player.handName,
                    holders = player.name,
                    recordData = player.handScore,
                }
                records["POKER"]["Best Hand"] = best
            end
        end
    end
end
