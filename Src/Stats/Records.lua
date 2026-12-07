--[[----------------------------------------------------------------------------
    WoWGoldGambler - Record

    Record generali (per sessione) e specifici per modalita'. Ogni record e'
    una tabella { record = valore, holders = "nomi", recordData = ... }.
    Il report viene stampato in chat con /wgg records.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local C = WGG.Chat
local U = WGG.Util

local function category(records, name)
    records[name] = records[name] or {}
    return records[name]
end

--- Registra un record "numerico" (piu' alto = meglio).
local function setNumericRecord(self, categoryName, name, value, holders, message)
    local records = self.db.stats.records
    local list = category(records, categoryName)
    local current = list[name]
    if current and current.recordData and current.recordData >= value then
        return
    end
    list[name] = { record = value, holders = holders, recordData = value }
    if message and self.db.game.announceRecords then
        C:Send(message)
    end
end

WGG.setNumericRecord = setNumericRecord

--- Setup e aggiornamento record a fine partita.
function WGG:SetRecords(result)
    result = result or self.session.result or {}
    local records = self.db.stats.records
    category(records, "OVERALL")

    self:GamesPlayedRecord("OVERALL")
    self:GamesPlayedRecord(self.session.modeName)
    self:GoldTradedRecord(result)
    self:BiggestWagerRecord(result)
    self:BiggestWinRecord(result)

    local mode = WGG[self.session.modeName]
    if mode and type(mode.setRecords) == "function" then
        local ok, err = pcall(mode.setRecords, self, result)
        if not ok then self:PrintError("setRecords", err) end
    end
end

-- ---------------------------------------------------------------------------
-- Record generici
-- ---------------------------------------------------------------------------

function WGG:GamesPlayedRecord(categoryName)
    local list = category(self.db.stats.records, categoryName)
    list["Games Played"] = list["Games Played"] or { record = 0, recordData = 0 }
    list["Games Played"].record = (list["Games Played"].record or 0) + 1
    list["Games Played"].recordData = list["Games Played"].record
end

function WGG:GoldTradedRecord(result)
    local losers = result.losers or {}
    local amount = tonumber(result.amountOwed) or 0
    if #losers == 0 or amount <= 0 then return end
    local total = amount * #losers
    local list = category(self.db.stats.records, "OVERALL")
    list["Gold Traded"] = list["Gold Traded"] or { record = 0, recordData = 0 }
    list["Gold Traded"].record = (list["Gold Traded"].record or 0) + total
    list["Gold Traded"].recordData = list["Gold Traded"].record
end

function WGG:BiggestWagerRecord(result)
    local wager = self.db.game.wager
    local holders = #self.session.originalPlayers > 0 and
        U.nameList(self:NamesOf(self.session.originalPlayers)) or self.session.dealer
    setNumericRecord(self, "OVERALL", "Biggest Wager", wager, holders,
        "New record! " .. U.formatNumber(wager) .. "g is the biggest wager I have ever seen!")
end

function WGG:BiggestWinRecord(result)
    local winners = result.winners or {}
    local losers = result.losers or {}
    local amount = tonumber(result.amountOwed) or 0
    if #winners == 0 or #losers == 0 or amount <= 0 then return end
    local perWinner = math.floor((amount * #losers) / #winners)
    setNumericRecord(self, "OVERALL", "Biggest Win", perWinner,
        U.nameList(self:NamesOf(winners)),
        "New record! " .. U.formatNumber(perWinner) .. "g is the biggest single win I have ever seen!")
end

function WGG:MostRoundsRecord(result)
    local rounds = (result and result.rounds) or self.session.modeData.roundNumber
    if not rounds then return end
    setNumericRecord(self, self.session.modeName, "Most Rounds", rounds,
        U.nameList(self:NamesOf(self.session.originalPlayers)),
        "New record! The longest " .. U.capitalize(self.session.modeName) ..
        " I have ever seen, " .. rounds .. " rounds!")
end

-- ---------------------------------------------------------------------------
-- Record specifici (chiamati dalle modalita')
-- ---------------------------------------------------------------------------

function WGG:LuckiestRollRecord(result)
    local winners = (result and result.winners) or {}
    if #winners == 0 then return end
    local wager = self.db.game.wager
    local percentile = (wager - winners[1].roll + 1) / wager * 100
    local list = category(self.db.stats.records, "CLASSIC")
    local current = list["Luckiest Roll"]
    if current and current.recordData and current.recordData <= percentile then return end
    list["Luckiest Roll"] = {
        record = "Top " .. U.formatFloat(percentile) .. "% of rolls",
        holders = U.nameList(self:NamesOf(winners)),
        recordData = percentile,
    }
    if self.db.game.announceRecords then
        C:Send("New record! Luckiest Classic roll ever: top " .. U.formatFloat(percentile) .. "%!")
    end
end

function WGG:UnluckiestRollRecord(result)
    local losers = (result and result.losers) or {}
    if #losers == 0 then return end
    local wager = self.db.game.wager
    local percentile = (losers[1].roll / wager) * 100
    local list = category(self.db.stats.records, "CLASSIC")
    local current = list["Unluckiest Roll"]
    if current and current.recordData and current.recordData <= percentile then return end
    list["Unluckiest Roll"] = {
        record = "Bottom " .. U.formatFloat(percentile) .. "% of rolls",
        holders = U.nameList(self:NamesOf(losers)),
        recordData = percentile,
    }
    if self.db.game.announceRecords then
        C:Send("New record! Unluckiest Classic roll ever: bottom " .. U.formatFloat(percentile) .. "%!")
    end
end

function WGG:BiggestPriceDiff(result)
    local losers = (result and result.losers) or {}
    if #losers == 0 then return end
    local price = self.db.game.wager
    local diff = math.abs((losers[1].roll or 0) - price)
    setNumericRecord(self, "PRICE IS RIGHT", "Furthest From Price", diff,
        U.nameList(self:NamesOf(losers)),
        "New record! Furthest from the price: " .. U.formatNumber(diff) .. "g off!")
end

function WGG:BiggestBustRecord(result)
    local losers = (result and result.losers) or {}
    if #losers == 0 or not result.anyBust then return end
    local bust = self.session.modeData.bustAmount or self.db.game.wager
    local worst, names = 0, {}
    for _, player in ipairs(losers) do
        local diff = (player.roll or 0) - bust
        if diff > worst then worst = diff end
    end
    for _, player in ipairs(losers) do
        if (player.roll or 0) - bust == worst then names[#names + 1] = player.name end
    end
    if worst <= 0 then return end
    setNumericRecord(self, "CHICKEN", "Biggest Bust", worst, U.nameList(names),
        "New record! Biggest Chicken bust: " .. U.formatNumber(worst) .. "g over the limit!")
end

function WGG:MostRollsRecord(result)
    local players = self.session.originalPlayers
    if not players or #players == 0 then return end
    local most, names = 0, {}
    for _, player in ipairs(players) do
        local rolls = player.numRolls or 0
        if rolls > most then most = rolls end
    end
    if most == 0 then return end
    for _, player in ipairs(players) do
        if (player.numRolls or 0) == most then names[#names + 1] = player.name end
    end
    setNumericRecord(self, "CHICKEN", "Most Rolls", most, U.nameList(names),
        "New record! Most rolls in a Chicken game: " .. most .. " by " .. U.nameList(names) .. "!")
end

function WGG:LuckiestLotteryNumber(result)
    local draw = self.session.modeData.draw
    if not draw then return end
    local list = category(self.db.stats.records, "LOTTERY")
    local counts = list["Luckiest Ticket"]
    if not counts then
        counts = { record = "", recordData = { counts = {}, best = 0 } }
        list["Luckiest Ticket"] = counts
    end
    local data = counts.recordData
    data.counts = data.counts or {}
    data.counts[draw] = (data.counts[draw] or 0) + 1
    if data.counts[draw] > (data.best or 0) then
        data.best = data.counts[draw]
        counts.record = "Ticket " .. draw .. " (drawn " .. data.best .. " times)"
    end
end

function WGG:MostFrequentExchangeIcon(result)
    local icon = (result and result.icon) or self.session.modeData.icon
    if not icon then return end
    local list = category(self.db.stats.records, "EXCHANGE")
    local data = list["Most Frequent Result"]
    if not data then
        data = { record = "", recordData = { counts = {}, best = 0, icon = nil } }
        list["Most Frequent Result"] = data
    end
    local store = data.recordData
    store.counts = store.counts or {}
    store.counts[icon] = (store.counts[icon] or 0) + 1
    if store.counts[icon] > (store.best or 0) then
        store.best = store.counts[icon]
        store.icon = icon
        data.record = "Icon " .. icon .. " (drawn " .. store.best .. " times)"
    end
end

-- ---------------------------------------------------------------------------
-- Report
-- ---------------------------------------------------------------------------

function WGG:ReportRecords()
    local records = self.db.stats.records
    C:Send(L("RECORDS_HEADER"))
    if not records.OVERALL then
        C:Send(L("RECORDS_NONE"))
        return
    end

    local function dump(categoryName)
        local list = records[categoryName]
        if not list then return end
        C:Send("-" .. categoryName .. "-")
        local keys = {}
        for key in pairs(list) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local entry = list[key]
            local value = entry.record
            if type(value) == "number" then value = U.formatNumber(value) end
            local holder = entry.holders and (" by " .. entry.holders) or ""
            C:Send(key .. ": " .. tostring(value) .. holder)
        end
    end

    dump("OVERALL")
    for _, modeName in ipairs(self.modes) do
        if records[modeName] then dump(modeName) end
    end
end
