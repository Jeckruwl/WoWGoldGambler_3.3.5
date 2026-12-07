--[[----------------------------------------------------------------------------
    Coinflip
    Torneo a eliminazione con /roll 2.
      - chi tira 2 resta in corsa per la vittoria, chi tira 1 finisce nel
        tabellone dei perdenti
      - il tabellone dei vincenti si restringe a ogni giro finche' ne resta 1
      - poi il tabellone dei perdenti si restringe finche' ne resta 1
    Pagamento = wager.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG.COINFLIP = {}

function WGG.COINFLIP:OnGameStart()
    C:Send("Coinflip tournament: everyone /roll 2, a 2 keeps you alive, a 1 drops you to the loser bracket.")
end

function WGG.COINFLIP:OnStartRolls()
    self.session.modeData.roundNumber = 1
    self.session.modeData.phase = "winners"   -- "winners" | "losers"
    self.session.modeData.bracket = {}
    self.session.modeData.loserPool = {}

    for _, player in ipairs(self.session.players) do
        player.roll = nil
        self.session.modeData.bracket[#self.session.modeData.bracket + 1] = player
    end
    C:Send(L("MSG_START_ROLLS", 2))
end

function WGG.COINFLIP:RecordRoll(name, value, minValue, maxValue)
    return self:AcceptRoll(name, value, minValue, maxValue, 1, 2)
end

function WGG.COINFLIP:CalculateResult()
    local modeData = self.session.modeData
    local round = modeData.roundNumber or 1

    if modeData.phase == "winners" then
        local alive, dropped = {}, {}
        for _, player in ipairs(self.session.players) do
            if player.roll == 2 then
                alive[#alive + 1] = player
            else
                dropped[#dropped + 1] = player
            end
        end

        for _, player in ipairs(dropped) do
            modeData.loserPool[#modeData.loserPool + 1] = player
        end

        if #alive == 1 then
            -- campione trovato: si passa al tabellone dei perdenti
            modeData.champion = alive[1]
            if #modeData.loserPool <= 1 then
                return self:BuildResult()
            end
            return self:StartLoserBracket()
        elseif #alive == 0 then
            -- nessuno ha tirato 2: tutti restano in corsa (si ripete)
            return self:RepeatRound(self.session.players, "Nobody rolled a 2 - roll again!")
        end

        return self:RepeatRound(alive, "Winner's bracket round " .. (round + 1) .. ": " ..
            U.nameList(self:NamesOf(alive)) .. " /roll 2 now!")
    else
        -- fase perdenti: chi tira 2 e' eliminato dalla corsa "perdente", chi tira 1 resta
        local stillLosing, removed = {}, {}
        for _, player in ipairs(self.session.players) do
            if player.roll == 1 then
                stillLosing[#stillLosing + 1] = player
            else
                removed[#removed + 1] = player
            end
        end

        if #stillLosing == 1 and #modeData.loserPool == 1 then
            modeData.loser = stillLosing[1]
            return self:BuildResult()
        elseif #stillLosing == 1 then
            -- lo spareggio del tabellone perdenti ha un solo "peggiore":
            -- gli altri perdenti restano nel tabellone ma non tirano piu'
            modeData.loser = stillLosing[1]
            return self:BuildResult()
        elseif #stillLosing == 0 then
            return self:RepeatRound(self.session.players, "Nobody rolled a 1 - roll again!")
        end

        return self:RepeatRound(stillLosing, "Loser's bracket round " .. (round + 1) .. ": " ..
            U.nameList(self:NamesOf(stillLosing)) .. " /roll 2 now!")
    end
end

--- Restituisce un risultato "finto" che chiede un altro giro ai giocatori dati.
function WGG.COINFLIP:RepeatRound(players, message)
    local modeData = self.session.modeData
    modeData.roundNumber = (modeData.roundNumber or 1) + 1

    local fresh = {}
    for _, player in ipairs(players) do
        player.roll = nil
        fresh[#fresh + 1] = player
    end
    self.session.players = fresh

    return { winners = {}, losers = {}, amountOwed = 0, repeatRound = true, message = message }
end

function WGG.COINFLIP:StartLoserBracket()
    local modeData = self.session.modeData
    modeData.phase = "losers"
    modeData.roundNumber = (modeData.roundNumber or 1) + 1
    local pool = {}
    for _, player in ipairs(modeData.loserPool) do
        if player ~= modeData.champion then
            player.roll = nil
            pool[#pool + 1] = player
        end
    end
    self.session.players = pool
    return {
        winners = {}, losers = {}, amountOwed = 0, repeatRound = true,
        message = "Loser's bracket: " .. U.nameList(self:NamesOf(pool)) .. " /roll 2 now!",
    }
end

function WGG.COINFLIP:BuildResult()
    local modeData = self.session.modeData
    local champion = modeData.champion
    local loser = modeData.loser
    if not champion or not loser then
        return { winners = {}, losers = {}, amountOwed = 0 }
    end
    return {
        winners = { champion },
        losers = { loser },
        amountOwed = self.db.game.wager,
    }
end

--- Il giro/round e' completo quando tutti i giocatori rimasti in corsa hanno
--- tirato. Il core chiama poi CalculateResult che decide se andare avanti.
function WGG.COINFLIP:IsComplete()
    local players = self.session.players
    if #players == 0 then return false end
    for _, player in ipairs(players) do
        if player.roll == nil then return false end
    end
    return true
end

WGG.COINFLIP.setRecords = function(self, result)
    self:MostRoundsRecord(result)
end
