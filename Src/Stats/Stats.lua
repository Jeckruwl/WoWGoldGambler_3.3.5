--[[----------------------------------------------------------------------------
    WoWGoldGambler - Statistiche

    - statistiche di sessione e storiche (per giocatore, con alias)
    - taglio del banco per giocatore
    - comandi di correzione manuale delle statistiche
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

-- ---------------------------------------------------------------------------
-- Comandi
-- ---------------------------------------------------------------------------

function WGG:JoinStats(main, alt)
    if not main or not alt then
        self:Print("Usage: /wgg joinstats <main> <alt>")
        return
    end
    local aliases = self.db.stats.aliases

    for existingMain, list in pairs(aliases) do
        for index = #list, 1, -1 do
            if U.normalizeName(list[index]) == U.normalizeName(alt) then
                self:Print("Unjoining " .. list[index] .. " from " .. existingMain .. " first.")
                table.remove(list, index)
            elseif U.normalizeName(list[index]) == U.normalizeName(main) then
                main = existingMain
            end
        end
    end

    aliases[main] = aliases[main] or {}
    aliases[main][#aliases[main] + 1] = alt

    if aliases[alt] then
        for _, subAlias in ipairs(aliases[alt]) do
            aliases[main][#aliases[main] + 1] = subAlias
        end
        aliases[alt] = nil
    end

    self:Print("Joined [main] " .. main .. " and [alt] " .. alt .. ".")
    self:SaveDB()
end

function WGG:UnjoinStats(player)
    if not player then
        self:Print("Usage: /wgg unjoinstats <alt>")
        return
    end
    local aliases = self.db.stats.aliases
    for main, list in pairs(aliases) do
        if U.normalizeName(main) == U.normalizeName(player) then
            aliases[main] = nil
            self:Print("Unjoined " .. player .. " from all aliases.")
        else
            for index = #list, 1, -1 do
                if U.normalizeName(list[index]) == U.normalizeName(player) then
                    table.remove(list, index)
                    self:Print("Unjoined " .. player .. " from " .. main .. ".")
                    if #list == 0 then aliases[main] = nil end
                end
            end
        end
    end
    self:SaveDB()
end

function WGG:ListAliases()
    local count = 0
    for main, list in pairs(self.db.stats.aliases) do
        count = count + 1
        self:Print("[main] " .. main .. " is merged with [alts] " .. table.concat(list or {}, ", "))
    end
    if count == 0 then self:Print("No aliases defined.") end
end

function WGG:UpdateStat(player, amount)
    if not player or tonumber(amount) == nil then
        self:Print("Usage: /wgg updatestat <player> <amount>")
        return
    end
    local before = self.db.stats.player[player] or 0
    self:UpdatePlayerStat(player, tonumber(amount))
    self:Print("Updated " .. player .. ": " .. U.formatNumber(before) .. " -> " ..
        U.formatNumber(self.db.stats.player[player] or 0))
    self:SaveDB()
end

function WGG:DeleteStat(player)
    if not player then
        self:Print("Usage: /wgg deletestat <player>")
        return
    end
    self.db.stats.player[player] = nil
    if self.session then self.session.stats.player[player] = nil end
    self:Print("Removed stats for " .. player .. ".")
    self:SaveDB()
end

function WGG:ResetStats()
    self.db.stats = { player = {}, aliases = {}, records = {}, house = 0 }
    if self.session then self.session.stats = { player = {}, house = {} } end
    self:Print("Stats have been reset!")
    self:SaveDB()
end

-- ---------------------------------------------------------------------------
-- Ban
-- ---------------------------------------------------------------------------

function WGG:BanPlayer(name)
    if not name or name == "" then
        self:Print("Usage: /wgg ban <name>")
        return
    end
    for _, banned in ipairs(self.db.bannedPlayers) do
        if U.normalizeName(banned) == U.normalizeName(name) then
            self:Print(name .. " is already banned!")
            return
        end
    end
    self.db.bannedPlayers[#self.db.bannedPlayers + 1] = name
    self:Print(name .. " has been added to the ban list.")
    self:SaveDB()
end

function WGG:UnbanPlayer(name)
    if not name or name == "" then
        self:Print("Usage: /wgg unban <name>")
        return
    end
    local list = self.db.bannedPlayers
    for index = #list, 1, -1 do
        if U.normalizeName(list[index]) == U.normalizeName(name) then
            table.remove(list, index)
            self:Print(name .. " has been removed from the ban list.")
            self:SaveDB()
            return
        end
    end
    self:Print(name .. " is not on the ban list.")
end

function WGG:ListBans()
    local list = self.db.bannedPlayers
    if #list == 0 then
        self:Print("The ban list is empty.")
        return
    end
    self:Print("Banned players:")
    for _, name in ipairs(list) do self:Print(" - " .. name) end
end

-- ---------------------------------------------------------------------------
-- Report
-- ---------------------------------------------------------------------------

--- Unisce le statistiche degli alias nel main.
local function mergeAliases(stats, aliases)
    for main, list in pairs(aliases) do
        if stats[main] ~= nil then
            for _, alt in ipairs(list) do
                if stats[alt] ~= nil then
                    stats[main] = stats[main] + stats[alt]
                    stats[alt] = nil
                end
            end
        end
    end
end

function WGG:ReportStats(sessionOnly)
    local source, houseSource, houseTotal
    if sessionOnly then
        source = self.session.stats.player
        houseSource = self.session.stats.house
        houseTotal = 0
        for _, amount in pairs(houseSource) do houseTotal = houseTotal + amount end
        C:Send(L("STATS_SESSION"))
        C:Send(L("STATS_HOUSE", U.formatNumber(houseTotal)))
    else
        source = self.db.stats.player
        houseSource = {}
        houseTotal = self.db.stats.house
        C:Send(L("STATS_ALL"))
        C:Send(L("STATS_HOUSE", U.formatNumber(houseTotal)))
    end

    local stats = {}
    for player, amount in pairs(source) do stats[player] = amount end
    mergeAliases(stats, self.db.stats.aliases)

    local players = {}
    for player in pairs(stats) do players[#players + 1] = player end
    if #players == 0 then
        C:Send(L("STATS_EMPTY"))
        return
    end

    table.sort(players, function(a, b) return stats[a] > stats[b] end)
    for index, player in ipairs(players) do
        local amount = stats[player]
        local verb = amount >= 0 and L("STATS_WON") or L("STATS_LOST")
        local suffix = ""
        if houseSource[player] then
            suffix = L("STATS_HOUSE_OWED", U.formatNumber(houseSource[player]))
        end
        C:Send(string.format("%d. %s has %s %s%s", index, player, verb,
            U.formatNumber(math.abs(amount)) .. "g", suffix))
    end
end
