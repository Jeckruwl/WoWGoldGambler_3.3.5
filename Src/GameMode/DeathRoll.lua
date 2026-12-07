--[[----------------------------------------------------------------------------
    1v1 Death Roll
    Due giocatori. Il dealer tira /roll 2 per decidere chi inizia.
    Il giocatore di turno tira /roll <importo corrente>: se fa 1 perde,
    altrimenti il turno passa all'altro con il nuovo limite.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG["1v1 DEATH ROLL"] = {}

WGG["1v1 DEATH ROLL"].MaxPlayers = function(self)
    return 2
end

WGG["1v1 DEATH ROLL"].OnGameStart = function(self)
    C:Send("1v1 Death Roll! The first two players to type 1 are in. Type -1 to withdraw.")
end

WGG["1v1 DEATH ROLL"].OnFull = function(self, name)
    C:Send("Sorry " .. tostring(name) .. ", both spots are already taken!")
end

WGG["1v1 DEATH ROLL"].OnPlayerLeft = function(self, player)
    if self.session.state == self.STATE.REGISTER and player then
        C:Send(player.name .. " left - a spot is free again!")
    end
end

WGG["1v1 DEATH ROLL"].OnStartRolls = function(self)
    local players = self.session.players
    local modeData = self.session.modeData
    modeData.currentRoll = self.db.game.wager
    modeData.roundNumber = 1
    modeData.currentPlayerIndex = nil
    modeData.currentPlayerName = nil

    players[1].roll = nil
    players[2].roll = nil

    C:Send("Registration closed. " .. players[1].name .. " (1) vs " .. players[2].name ..
        " (2) - rolling to see who goes first...")
    -- il dealer decide chi inizia con un /roll 2
    C:Roll(1, 2)
end

WGG["1v1 DEATH ROLL"].RecordRoll = function(self, name, value, minValue, maxValue)
    local modeData = self.session.modeData
    local players = self.session.players

    -- 1) tiro di sorteggio del dealer
    if modeData.currentPlayerIndex == nil then
        if not self:IsDealer(name) then return nil end
        if tonumber(minValue) ~= 1 or tonumber(maxValue) ~= 2 then return nil end

        local index = tonumber(value)
        modeData.currentPlayerIndex = index
        modeData.currentPlayerName = players[index].name
        modeData.currentRoll = self.db.game.wager

        C:Send((players[index] and players[index].name or "?") .. " goes first! /roll " ..
            U.formatNumber(modeData.currentRoll) .. " now!")
        return true
    end

    -- 2) tiro del giocatore di turno
    if modeData.currentPlayerName ~= name then return nil end
    if tonumber(maxValue) ~= modeData.currentRoll then return nil end

    local player = self:FindPlayer(name)
    if not player then return nil end
    player.roll = tonumber(value)

    if player.roll == 1 then
        C:Send("May you rest in peace, " .. name .. "!")
        modeData.loserIndex = modeData.currentPlayerIndex
        return true
    end

    -- passa il turno
    local nextIndex = modeData.currentPlayerIndex == 1 and 2 or 1
    local nextPlayer = players[nextIndex]
    modeData.currentPlayerIndex = nextIndex
    modeData.currentPlayerName = nextPlayer.name
    modeData.currentRoll = player.roll
    modeData.roundNumber = modeData.roundNumber + 1

    nextPlayer.roll = nil
    player.roll = nil  -- il valore del turno e' "passato": non conta piu'

    C:Send(name .. " rolled " .. U.formatNumber(modeData.currentRoll) .. " and survived! " ..
        nextPlayer.name .. ", /roll " .. U.formatNumber(modeData.currentRoll) .. " now!")
    return true
end

WGG["1v1 DEATH ROLL"].IsComplete = function(self)
    return self.session.modeData.loserIndex ~= nil
end

WGG["1v1 DEATH ROLL"].CalculateResult = function(self)
    local modeData = self.session.modeData
    local players = self.session.players
    local loserIndex = modeData.loserIndex
    if not loserIndex then
        return { winners = {}, losers = {}, amountOwed = 0 }
    end
    local winnerIndex = loserIndex == 1 and 2 or 1
    return {
        winners = { players[winnerIndex] },
        losers = { players[loserIndex] },
        amountOwed = self.db.game.wager,
        rounds = modeData.roundNumber,
    }
end

WGG["1v1 DEATH ROLL"].setRecords = function(self, result)
    self:MostRoundsRecord(result)
end
