--[[----------------------------------------------------------------------------
    Price Is Right
    Ogni giocatore puo' /roll liberamente. Il "prezzo" e' la puntata.
      - vince chi si avvicina di piu' al prezzo senza superarlo
      - perde chi e' piu' lontano dal prezzo (sotto o sopra)
      - pagamento: distanza del perdente dal prezzo, al massimo la puntata
    In caso di pareggio si rifa' il giro tra i pari merito.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG["PRICE IS RIGHT"] = {}

WGG["PRICE IS RIGHT"].OnGameStart = function(self)
    C:Send("Price Is Right: roll any amount. The price is " ..
        U.formatNumber(self.db.game.wager) .. "g. Don't go over!")
end

WGG["PRICE IS RIGHT"].OnStartRolls = function(self)
    C:Send("All players /roll any amount now! The price is " ..
        U.formatNumber(self.db.game.wager) .. "g. Be careful not to go over!")
end

WGG["PRICE IS RIGHT"].RecordRoll = function(self, name, value, minValue, maxValue)
    return self:AcceptRoll(name, value, minValue, maxValue, 1, nil)
end

WGG["PRICE IS RIGHT"].AmountOwed = function(self, winners, losers)
    local price = self.db.game.wager
    local loser = losers[1]
    if not loser then return 0 end
    return math.min(math.abs((loser.roll or price) - price), price)
end

WGG["PRICE IS RIGHT"].OnTieRound = function(self)
    C:Send("Tie breaker! " .. U.nameList(self:NamesOf(self.session.players)) ..
        " /roll any amount now! The price is still " .. U.formatNumber(self.db.game.wager) .. "g!")
end

WGG["PRICE IS RIGHT"].CalculateResult = function(self)
    local price = self.db.game.wager
    local players = self.session.players
    if #players < 2 then
        return { winners = {}, losers = {}, amountOwed = 0 }
    end

    local bestDiff, worstDiff = nil, nil
    local winners, losers = {}, {}

    for _, player in ipairs(players) do
        local roll = player.roll or 0
        local diff = math.abs(roll - price)

        -- vincitori: solo chi non supera il prezzo
        if roll <= price then
            if bestDiff == nil or diff < bestDiff then
                bestDiff = diff
                winners = { player }
            elseif diff == bestDiff then
                winners[#winners + 1] = player
            end
        end

        if worstDiff == nil or diff > worstDiff then
            worstDiff = diff
            losers = { player }
        elseif diff == worstDiff then
            losers[#losers + 1] = player
        end
    end

    local result = {
        winners = winners,
        losers = losers,
        amountOwed = math.min(worstDiff or 0, price),
    }

    if not self.session.pendingTie then
        if #winners == 0 then
            -- tutti sopra il prezzo: nessun vincitore, resta solo il perdente
            result.amountOwed = math.min(worstDiff or 0, price)
        elseif #winners > 1 then
            result.tie = "winners"
            result.tiePlayers = winners
        elseif #losers > 1 then
            result.tie = "losers"
            result.tiePlayers = losers
        end
    end

    return result
end

WGG["PRICE IS RIGHT"].setRecords = function(self, result)
    self:BiggestPriceDiff(result)
end
