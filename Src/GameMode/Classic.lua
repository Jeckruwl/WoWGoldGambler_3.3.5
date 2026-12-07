--[[----------------------------------------------------------------------------
    Classic
    Tutti fanno /roll <wager>. Vince il piu' alto, perde il piu' basso.
    Pagamento = differenza tra i due tiri.
    Pareggi: il core rifa' il tiro solo tra i giocatori in parita'.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG.CLASSIC = {}

function WGG.CLASSIC:OnStartRolls()
    C:Send(L("MSG_START_ROLLS", U.formatNumber(self.db.game.wager)))
end

function WGG.CLASSIC:RecordRoll(name, value, minValue, maxValue)
    return self:AcceptRoll(name, value, minValue, maxValue, 1, self.db.game.wager)
end

--- Importo dovuto tra i due lati (usato anche dallo spareggio).
function WGG.CLASSIC:AmountOwed(winners, losers)
    local best = winners[1] and winners[1].roll or 0
    local worst = losers[1] and losers[1].roll or 0
    return math.max(best - worst, 0)
end

--- Chiamato dal core all'inizio di un turno di spareggio.
function WGG.CLASSIC:OnTieRound()
    local side = self.session.pendingTie and self.session.pendingTie.side or "winners"
    C:Send(string.format("%s tie breaker! %s /roll %s now!",
        side == "winners" and "High end" or "Low end",
        U.nameList(self:NamesOf(self.session.players)),
        U.formatNumber(self.db.game.wager)))
end

function WGG.CLASSIC:CalculateResult()
    local players = self.session.players
    if #players < 2 then
        return { winners = {}, losers = {}, amountOwed = 0 }
    end

    local sorted = {}
    for _, player in ipairs(players) do sorted[#sorted + 1] = player end
    table.sort(sorted, function(a, b) return (a.roll or 0) > (b.roll or 0) end)

    local best = sorted[1].roll
    local worst = sorted[#sorted].roll

    if best == worst then
        return { winners = {}, losers = {}, amountOwed = 0, draw = true }
    end

    local winners, losers = {}, {}
    for _, player in ipairs(sorted) do
        if player.roll == best then winners[#winners + 1] = player end
        if player.roll == worst then losers[#losers + 1] = player end
    end

    local result = {
        winners = winners,
        losers = losers,
        amountOwed = self:AmountOwed(winners, losers),
        sorted = sorted,
    }

    -- al primo turno risolviamo prima il lato vincente, poi il perdente
    if not self.session.pendingTie then
        if #winners > 1 then
            result.tie = "winners"
            result.tiePlayers = winners
        elseif #losers > 1 then
            result.tie = "losers"
            result.tiePlayers = losers
        end
    end

    return result
end

function WGG:NamesOf(players)
    local names = {}
    for _, player in ipairs(players or {}) do names[#names + 1] = player.name end
    return names
end

WGG.CLASSIC.setRecords = function(self, result)
    self:LuckiestRollRecord(result)
    self:UnluckiestRollRecord(result)
end
