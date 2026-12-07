--[[----------------------------------------------------------------------------
    WoWGoldGambler - Comportamento di default delle modalita'

    Ogni modalita' e' una tabella in WGG["NOME MODALITA'"] con i metodi:
      OnGameStart        (chiamato dopo il messaggio di registrazione)
      OnStartRolls       (chiamato quando il dealer chiude le iscrizioni)
      RecordRoll         (nome, valore, min, max) -> true se il tiro e' valido
      OnChat             (testo, nome)             -> true se gestito
      IsComplete         () -> true quando si puo' calcolare il risultato
      CalculateResult    () -> { winners, losers, amountOwed }
      DetectTie          (result) -> true se serve un altro turno
      OnGameEnd          (result)
      OnCancel           ()
      MinPlayers / MaxPlayers -> numeri o nil
      OnPlayerJoined / OnPlayerLeft
      setRecords         () (chiamato da Stats/Records.lua)

    I metodi mancanti vengono presi da questo DEFAULT.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

WGG.DEFAULT = {}

function WGG.DEFAULT:MaxPlayers()
    return nil
end

function WGG.DEFAULT:MinPlayers()
    return 2
end

function WGG.DEFAULT:OnGameStart()
    -- niente di specifico: il messaggio di registrazione e' gia' stato inviato
end

function WGG.DEFAULT:OnStartRolls()
    C:Send(L("MSG_START_ROLLS", U.formatNumber(WGG.db.game.wager)))
end

function WGG.DEFAULT:RecordRoll()
    return nil
end

function WGG.DEFAULT:OnChat()
    return nil
end

function WGG.DEFAULT:OnPlayerJoined()
end

function WGG.DEFAULT:OnPlayerLeft()
end

function WGG.DEFAULT:OnTieRound()
    -- le modalita' con spareggi personalizzati possono sovrascrivere
end

function WGG.DEFAULT:OnCancel()
    -- libera il timer ed eventuali dati della modalita'
    if WGG.session and WGG.session.modeData then
        U.wipe(WGG.session.modeData)
    end
end

function WGG.DEFAULT:IsComplete()
    -- di default la partita finisce quando tutti hanno un valore di roll
    for _, player in ipairs(WGG.session.players) do
        if player.roll == nil then
            return false
        end
    end
    return true
end

function WGG.DEFAULT:CalculateResult()
    return { winners = {}, losers = {}, amountOwed = 0 }
end

function WGG.DEFAULT:DetectTie()
    return false
end

function WGG.DEFAULT:OnGameEnd(result)
end

-- ---------------------------------------------------------------------------
-- Helper comuni a tutte le modalita'
-- ---------------------------------------------------------------------------

--- Restituisce i giocatori ancora "in attesa" di un valore di roll.
function WGG:PendingRollers()
    local pending = {}
    for _, player in ipairs(self.session.players) do
        if player.roll == nil then
            pending[#pending + 1] = player
        end
    end
    return pending
end

--- Segna un tiro valido per il giocatore con quel nome.
--- Restituisce il player se il tiro era valido e non gia' registrato.
function WGG:AcceptRoll(name, value, minValue, maxValue, expectedMin, expectedMax)
    local player = self:FindPlayer(name)
    if not player then return nil end
    if player.roll ~= nil then return nil end
    if expectedMin and tonumber(minValue) ~= expectedMin then return nil end
    if expectedMax and tonumber(maxValue) ~= expectedMax then return nil end
    player.roll = value
    player.rollMin = minValue
    player.rollMax = maxValue
    return player
end

--- Elenco ordinato di valori di roll per i giocatori.
function WGG:SortedByRoll(players)
    local copy = {}
    for _, player in ipairs(players) do copy[#copy + 1] = player end
    table.sort(copy, function(a, b)
        return (a.roll or 0) > (b.roll or 0)
    end)
    return copy
end

--- Trova pareggi di valore tra i giocatori, restituisce la lista dei gruppi.
function WGG:GroupByRoll(players)
    local groups = {}
    for _, player in ipairs(players) do
        local key = player.roll
        if key ~= nil then
            local group = groups[key]
            if not group then
                group = {}
                groups[key] = group
            end
            group[#group + 1] = player
        end
    end
    local sortedKeys = {}
    for key in pairs(groups) do sortedKeys[#sortedKeys + 1] = key end
    table.sort(sortedKeys, function(a, b) return a > b end)
    local list = {}
    for _, key in ipairs(sortedKeys) do
        list[#list + 1] = groups[key]
    end
    return list
end

--- Ripulisce un turno (per i tie-breaker): azzera i roll e torna a ROLLING.
function WGG:RestartRound(players)
    self.session.result = self.session.result
    self.session.players = {}
    for _, player in ipairs(players) do
        player.roll = nil
        player.rollMin = nil
        player.rollMax = nil
        self.session.players[#self.session.players + 1] = player
    end
    self.session.state = self.STATE.ROLLING
end
