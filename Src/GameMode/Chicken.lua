--[[----------------------------------------------------------------------------
    Chicken
    Ogni giocatore tira quanto vuole (somma dei tiri). Chi supera la puntata
    "busta" e perde automaticamente. Chi vuole fermarsi scrive -1 in chat.

    Vincitori: chi ha il totale piu' alto senza sforare.
    Perdenti : tutti quelli che hanno bustato. Se nessuno ha bustato, chi ha
               il totale piu' basso.
    Pagamento: puntata intera se qualcuno ha bustato, altrimenti la differenza
               tra il totale piu' basso e quello piu' alto.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG.CHICKEN = {}

function WGG.CHICKEN:OnGameStart()
    C:Send("Chicken: roll as much as you dare without going over the wager. Type -1 when you want to lock in.")
end

function WGG.CHICKEN:OnStartRolls()
    local wager = math.max(self.db.game.wager, 10)
    -- importo di ogni singolo tiro: 10%-40% della puntata, cosi' servono
    -- diversi tiri per avvicinarsi al limite
    local amount = math.floor(wager * (math.random(10, 40) / 100))
    if amount < 1 then amount = 1 end

    self.session.modeData.currentRoll = amount
    self.session.modeData.locked = self.session.modeData.locked or {}

    for _, player in ipairs(self.session.players) do
        player.roll = nil
        player.rollTotal = 0
        player.numRolls = 0
        player.bust = false
        player.locked = false
    end

    -- la puntata e' il limite di "bust"
    self.session.modeData.bustAmount = wager
    C:Send("Registration closed. The bust amount is " .. U.formatNumber(wager) ..
        "g. All players /roll " .. U.formatNumber(amount) .. " now! Don't bust!")
end

function WGG.CHICKEN:RecordRoll(name, value, minValue, maxValue)
    local amount = self.session.modeData.currentRoll
    if not amount then return nil end
    if tonumber(maxValue) ~= amount then return nil end

    local player = self:FindPlayer(name)
    if not player or player.locked then return nil end
    if player.bust then return nil end

    player.rollTotal = (player.rollTotal or 0) + tonumber(value)
    player.numRolls = (player.numRolls or 0) + 1
    player.roll = player.rollTotal

    if player.rollTotal > (self.session.modeData.bustAmount or self.db.game.wager) then
        player.bust = true
        player.locked = true
        C:Send("BUST! " .. player.name .. " went over the bust amount with " ..
            U.formatNumber(player.rollTotal) .. "g!")
    else
        C:Send(player.name .. ", your total is " .. U.formatNumber(player.rollTotal) ..
            "g. Keep rolling or type -1 to lock in.")
    end
    self:CheckChickenComplete()
    return true
end

function WGG.CHICKEN:OnChat(text, name)
    if U.trim(text) == "-1" then
        local player = self:FindPlayer(name)
        if not player then return nil end
        if player.locked then return true end
        player.locked = true
        player.roll = player.rollTotal or 0
        C:Send(player.name .. " locked in with " .. U.formatNumber(player.roll) .. "g!")
        self:CheckChickenComplete()
        return true
    end
    return nil
end

function WGG.CHICKEN:CheckChickenComplete()
    local allDone = true
    for _, player in ipairs(self.session.players) do
        if not player.locked then
            allDone = false
        end
    end
    if allDone and #self.session.players > 0 then
        -- attenzione: qui self e' la modalita'. Il flusso completo (verifica,
        -- calcolo, fine partita, statistiche) e' del core.
        WGG.CalculateResult(WGG)
    end
end

function WGG.CHICKEN:IsComplete()
    return false   -- la chiusura la decide CheckChickenComplete via chat/tiri
end

function WGG.CHICKEN:CalculateResult()
    local wager = self.db.game.wager
    local winners, losers = {}, {}
    local best, worst
    local anyBust = false

    for _, player in ipairs(self.session.players) do
        if player.bust then
            anyBust = true
            losers[#losers + 1] = player
        else
            local total = player.roll or 0
            if best == nil or total > best then
                best = total
                winners = { player }
            elseif total == best then
                winners[#winners + 1] = player
            end

            if worst == nil or total < worst then
                worst = total
                losers = { player }
            elseif total == worst then
                losers[#losers + 1] = player
            end
        end
    end

    -- se qualcuno ha bustato, i perdenti sono SOLO i bustati
    if anyBust then
        losers = {}
        for _, player in ipairs(self.session.players) do
            if player.bust then losers[#losers + 1] = player end
        end
    end
    self.session.modeData.anyBust = anyBust

    if #winners > 0 and #losers > 0 and winners[1] == losers[1]
        and winners[1].roll == losers[1].roll then
        -- tutti pari e nessuno ha bustato
        winners = {}
        losers = {}
    end

    local amountOwed = 0
    if #winners > 0 and #losers > 0 then
        if anyBust then
            amountOwed = math.floor((self.session.modeData.bustAmount or wager) / #winners)
        else
            amountOwed = math.floor(((winners[1].roll or 0) - (losers[1].roll or 0)) / #winners)
        end
    end

    return {
        winners = winners,
        losers = losers,
        amountOwed = amountOwed,
        anyBust = anyBust,
    }
end

WGG.CHICKEN.setRecords = function(self, result)
    self:BiggestBustRecord(result)
    self:MostRollsRecord(result)
end
