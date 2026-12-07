--[[----------------------------------------------------------------------------
    Lottery
    Il dealer estrae un numero (1..#giocatori). Chi ha quel numero di ticket
    vince, tutti gli altri pagano. Nessun /roll manuale richiesto.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG.LOTTERY = {}

function WGG.LOTTERY:OnGameStart()
    C:Send("Lottery! A numbered ticket will be drawn for every player who joined.")
end

function WGG.LOTTERY:OnStartRolls()
    local players = self.session.players
    local count = #players
    self.session.modeData.draw = nil
    for index, player in ipairs(players) do
        player.ticket = index
        player.roll = nil
    end
    C:Send("Registration closed: " .. count .. " tickets in the hat. Drawing...")

    -- L'estrazione la facciamo con una chiamata a RandomRoll del dealer cosi'
    -- il risultato e' visibile a tutti in chat (e non calcolato in locale).
    C:Roll(1, count)
end

function WGG.LOTTERY:RecordRoll(name, value, minValue, maxValue)
    local modeData = self.session.modeData
    if modeData.draw ~= nil then return nil end
    if not self:IsDealer(name) then return nil end
    if tonumber(maxValue) ~= #self.session.players then return nil end

    modeData.draw = tonumber(value)
    C:Send("The winning ticket is " .. modeData.draw .. "! Congratulations " ..
        (self.session.players[modeData.draw] and self.session.players[modeData.draw].name or "?") .. "!")

    -- tutti hanno "tirato" per permettere al motore di chiudere il round
    for index, player in ipairs(self.session.players) do
        player.roll = index
    end
    return true
end

function WGG.LOTTERY:IsComplete()
    return self.session.modeData.draw ~= nil
end

function WGG.LOTTERY:CalculateResult()
    local draw = self.session.modeData.draw
    local winners, losers = {}, {}
    for index, player in ipairs(self.session.players) do
        if index == draw then
            winners[#winners + 1] = player
        else
            losers[#losers + 1] = player
        end
    end
    return {
        winners = winners,
        losers = losers,
        amountOwed = self.db.game.wager,
    }
end

WGG.LOTTERY.setRecords = function(self, result)
    self:LuckiestLotteryNumber(result)
end
