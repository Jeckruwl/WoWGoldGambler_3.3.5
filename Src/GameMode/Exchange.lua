--[[----------------------------------------------------------------------------
    Exchange
    Due giocatori vengono estratti dal dealer; poi l'esito e' deciso da un
    "ciclone" di icone raid sopra il dealer che il primo giocatore ferma
    scrivendo STOP in chat (oppure, se le icone non sono disponibili, con un
    /roll 5 del dealer).

    Risultati:
      1 (stella)   : il secondo deve la puntata al primo
      2 (cerchio)  : i due si abbracciano (nessun debito)
      3 (diamante) : il secondo deve un importo tirato al primo
      7 (croce)    : il primo deve un importo tirato al secondo
      8 (teschio)  : il primo deve la puntata al secondo
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG.EXCHANGE = {}

local ICONS = { 1, 2, 3, 7, 8 }

function WGG.EXCHANGE:OnGameStart()
    C:Send("Exchange! Two random players will be drawn and raid icons will decide their fate.")
end

function WGG.EXCHANGE:OnStartRolls()
    local players = self.session.players
    local modeData = self.session.modeData
    modeData.firstIndex = nil
    modeData.secondIndex = nil
    modeData.outcome = nil
    modeData.amountOwed = nil
    modeData.phase = "first"

    for _, player in ipairs(players) do
        player.roll = nil
    end

    C:Send("Registration closed. Drawing the two players...")
    C:Roll(1, #players)
end

function WGG.EXCHANGE:RecordRoll(name, value, minValue, maxValue)
    local players = self.session.players
    local modeData = self.session.modeData

    -- 1) il dealer estrae il primo giocatore
    if modeData.phase == "first" then
        if not self:IsDealer(name) then return nil end
        if tonumber(maxValue) ~= #players then return nil end
        local index = tonumber(value)
        modeData.firstIndex = index
        modeData.phase = "second"
        C:Send(players[index].name .. ", you have been selected! /roll " .. #players ..
            " to determine your opponent. (Not yourself!)")
        -- sistema il primo tiro per evitare doppioni e richieste impossibili
        return true
    end

    -- 2) il primo giocatore estrae il secondo
    if modeData.phase == "second" then
        if name ~= players[modeData.firstIndex].name then return nil end
        if tonumber(maxValue) ~= #players then return nil end
        local index = tonumber(value)
        if index == modeData.firstIndex then
            C:Send("You can't play against yourself! Roll again.")
            return nil
        end
        modeData.secondIndex = index
        modeData.phase = "icons"
        local first = players[modeData.firstIndex]
        local second = players[index]
        local wager = U.formatNumber(self.db.game.wager)

        C:Send(first.name .. " and " .. second.name .. " are making an exchange! Outcomes:")
        C:Send("{Skull} " .. first.name .. " owes " .. second.name .. " " .. wager .. "g")
        C:Send("{Cross} " .. first.name .. " owes " .. second.name .. " a rolled amount")
        C:Send("{Circle} " .. first.name .. " and " .. second.name .. " must /hug")
        C:Send("{Diamond} " .. second.name .. " owes " .. first.name .. " a rolled amount")
        C:Send("{Star} " .. second.name .. " owes " .. first.name .. " " .. wager .. "g")
        C:Send(first.name .. ", type STOP in chat to stop the raid icons!")
        self:StartExchangeIcons()
        return true
    end

    -- 3) importo dell'esito 3/7
    if modeData.phase == "amount" then
        if name ~= modeData.debtorName then return nil end
        if tonumber(maxValue) ~= self.db.game.wager then return nil end
        modeData.amountOwed = tonumber(value)
        modeData.phase = "done"
        for index, player in ipairs(players) do
            player.roll = index
        end
        return true
    end
    return nil
end

function WGG.EXCHANGE:StartExchangeIcons()
    local modeData = self.session.modeData
    modeData.iconIndex = 1
    self:CycleExchangeIcon()
end

function WGG.EXCHANGE:CycleExchangeIcon()
    local modeData = self.session.modeData
    if not modeData or modeData.phase ~= "icons" then return end
    local icon = ICONS[modeData.iconIndex] or ICONS[1]
    if SetRaidTarget then
        SetRaidTarget("player", icon)
    end
    modeData.currentIcon = icon
    -- cicla ogni 0.2s; il timer del core viene fermato con Cancel
    U.after(0.2, function()
        local data = WGG.session and WGG.session.modeData
        -- la sessione potrebbe essere stata annullata nel frattempo
        if not data or data.phase ~= "icons" then return end
        data.iconIndex = (data.iconIndex % #ICONS) + 1
        WGG.EXCHANGE:CycleExchangeIcon()
    end)
end

function WGG.EXCHANGE:StopExchangeIcons(icon)
    local modeData = self.session.modeData
    modeData.phase = "resolving"
    U.cancelAll()
    if SetRaidTarget then
        SetRaidTarget("player", 0)
    end
    if GetRaidTargetIndex then
        local current = GetRaidTargetIndex("player")
        if current and current > 0 then icon = current end
    end
    icon = icon or modeData.currentIcon or 1
    modeData.icon = icon

    local players = self.session.players
    local first = players[modeData.firstIndex]
    local second = players[modeData.secondIndex]
    local wager = self.db.game.wager

    if icon == 1 then
        modeData.outcome = "star"
        modeData.debtor = second
        modeData.amountOwed = wager
        C:Send("{Star} How lucky! " .. second.name .. " owes " .. first.name .. " " .. U.formatNumber(wager) .. "g!")
    elseif icon == 2 then
        modeData.outcome = "circle"
        C:Send("{Circle} Aww! " .. first.name .. " and " .. second.name .. " must /hug. Nobody owes anything!")
    elseif icon == 3 then
        modeData.outcome = "diamond"
        modeData.debtor = second
        modeData.phase = "amount"
        C:Send("{Diamond} " .. second.name .. " owes " .. first.name .. " a rolled amount: /roll " ..
            U.formatNumber(wager) .. " now!")
    elseif icon == 7 then
        modeData.outcome = "cross"
        modeData.debtor = first
        modeData.phase = "amount"
        C:Send("{Cross} " .. first.name .. " owes " .. second.name .. " a rolled amount: /roll " ..
            U.formatNumber(wager) .. " now!")
    else
        modeData.outcome = "skull"
        modeData.debtor = first
        modeData.amountOwed = wager
        C:Send("{Skull} Ouch! " .. first.name .. " owes " .. second.name .. " " .. U.formatNumber(wager) .. "g!")
    end

    if modeData.phase == "resolving" then
        -- esiti che non richiedono un tiro: chiudi subito
        self:FinishExchange()
    else
        modeData.debtorName = modeData.debtor and modeData.debtor.name or nil
        modeData.phase = "amount"
        for index, player in ipairs(players) do player.roll = nil end
    end
end

function WGG.EXCHANGE:FinishExchange()
    local players = self.session.players
    for index, player in ipairs(players) do
        player.roll = index
    end
    self.session.modeData.phase = "done"
    WGG:CheckSessionComplete()
end

function WGG.EXCHANGE:OnChat(text, name)
    local modeData = self.session.modeData
    local players = self.session.players
    if modeData.phase ~= "icons" then return nil end
    local first = modeData.firstIndex and players[modeData.firstIndex]
    if not first or first.name ~= name then return nil end
    if string.upper(U.trim(text)) == "STOP" then
        self:StopExchangeIcons()
        return true
    end
    return nil
end

function WGG.EXCHANGE:IsComplete()
    return self.session.modeData.phase == "done"
end

function WGG.EXCHANGE:CalculateResult()
    local modeData = self.session.modeData
    local players = self.session.players
    local first = modeData.firstIndex and players[modeData.firstIndex]
    local second = modeData.secondIndex and players[modeData.secondIndex]
    if not first or not second then
        return { winners = {}, losers = {}, amountOwed = 0 }
    end

    if modeData.outcome == "circle" then
        return { winners = {}, losers = {}, amountOwed = 0, draw = true }
    end

    local debtor = modeData.debtor
    local amount = modeData.amountOwed or 0
    if not debtor or amount <= 0 then
        return { winners = {}, losers = {}, amountOwed = 0 }
    end

    local winner = (debtor == first) and second or first
    return {
        winners = { winner },
        losers = { debtor },
        amountOwed = amount,
        icon = modeData.icon,
    }
end

WGG.EXCHANGE.setRecords = function(self, result)
    self:MostFrequentExchangeIcon(result)
end
