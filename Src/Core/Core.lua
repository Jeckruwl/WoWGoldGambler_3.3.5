--[[----------------------------------------------------------------------------
    WoWGoldGambler - Cuore

    Il file piu' importante: crea l'addon, gestisce il DB, gli eventi del
    client, il ciclo di vita di una sessione e i comandi slash.

    Tutto e' scritto per WoW 3.3.5a:
      * niente AceAddon / AceEvent: gli eventi sono su un frame
      * niente C_Timer: i timer sono in Util.lua
      * un solo SavedVariables globale + uno per personaggio
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...
WGG.ADDON_NAME = ADDON_NAME

WGG.version = "3.0.0-wotlk"
WGG.displayName = "WoWGoldGambler"

local L = WGG.L
local U = WGG.Util
local C = WGG.Chat

-- stati della sessione
WGG.STATE = {
    IDLE = "IDLE",
    REGISTER = "REGISTER",
    ROLLING = "ROLLING",
}

-- Elenco modalita'. L'ordine e' quello in cui appaiono nella UI.
WGG.modes = {
    "CLASSIC",
    "COINFLIP",
    "LOTTERY",
    "PRICE IS RIGHT",
    "POKER",
    "CHICKEN",
    "1v1 DEATH ROLL",
    "EXCHANGE",
}

-- Le chiavi dei moduli di gioco (GameMode/*.lua) sono WGG.modes[key].
WGG.channels = { "PARTY", "RAID", "GUILD" }

-- ---------------------------------------------------------------------------
-- DEBUG / utilità di stampa
-- ---------------------------------------------------------------------------

--- Stampa un messaggio nella chat di sistema del giocatore locale.
function WGG:Print(...)
    local text = ""
    for i = 1, select("#", ...) do
        if i > 1 then text = text .. " " end
        text = text .. tostring(select(i, ...))
    end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99WoWGoldGambler|r: " .. text)
    end
    if self.Log then self:Log("> " .. text) end
end

--- Errore interno: non deve MAI mandare in crash la partita.
function WGG:PrintError(context, err)
    local text = tostring(err)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff2020WoWGoldGambler error|r (" .. tostring(context) .. "): " .. text)
    end
    self.errors = self.errors or {}
    self.errors[#self.errors + 1] = tostring(context) .. ": " .. text
    while #self.errors > 40 do table.remove(self.errors, 1) end
end

--- Riporta l'errore di una modalita' (protetto: un bug di una modalita' non
--- deve corrompere lo stato della sessione ne' crashare l'addon).
local function prepareMode(modeName, mode)
    -- Il metatable __index = WGG permette alle modalita' di usare sia i propri
    -- metodi (self:AmountOwed(...)) sia le funzioni del core (self:AcceptRoll,
    -- self.db, self.session...). Cosi' il codice delle modalita' resta naturale.
    if not mode.__wggPrepared then
        mode.modeName = modeName
        setmetatable(mode, { __index = WGG })
        mode.__wggPrepared = true
    end
end

WGG.prepareMode = prepareMode

local function modeCall(modeName, method, ...)
    local mode = WGG[modeName]
    if type(mode) ~= "table" then return nil end
    prepareMode(modeName, mode)
    local fn = rawget(mode, method)
    if type(fn) ~= "function" and WGG.DEFAULT then
        fn = WGG.DEFAULT[method]
    end
    -- se il metodo non esiste proprio (es. OnFull) non e' un errore: la
    -- modalita' semplicemente non lo gestisce
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, mode, ...)
    if not ok then
        WGG:PrintError(modeName .. "." .. method, a)
        return nil
    end
    return a, b, c, d
end

WGG.modeCall = modeCall

--- Chiama un metodo della modalita' corrente.
function WGG:Mode(method, ...)
    return modeCall(self.modeName or self.db.game.mode, method, ...)
end

-- ---------------------------------------------------------------------------
-- Database
-- ---------------------------------------------------------------------------

local defaults = {
    game = {
        mode = "CLASSIC",
        wager = 1000,
        chatChannel = "PARTY",
        houseCut = 0,
        realmFilter = true,
        announceRecords = true,
        pokerHands = 5,
        pokerSmallBlind = 0,
        cardArt = true,
        debug = false,
    },
    minimap = { hide = false },
    stats = {
        player = {},
        aliases = {},
        records = {},
        house = 0,
    },
    bannedPlayers = {},
}

WGG.defaults = defaults

local charDefaults = {
    chips = {},
}

local function deepMerge(target, source)
    for key, value in pairs(source) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then target[key] = {} end
            deepMerge(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

WGG.deepMerge = deepMerge

--- Inizializza il DB. Se il SavedVariables non esiste (primo avvio), lo crea.
function WGG:InitDB()
    WoWGoldGamblerDB = WoWGoldGamblerDB or {}
    WoWGoldGamblerCharDB = WoWGoldGamblerCharDB or {}
    self.db = deepMerge(WoWGoldGamblerDB, defaults)
    self.charDB = deepMerge(WoWGoldGamblerCharDB, charDefaults)

    -- migrazione: vecchio addon salvava un globale con struttura diversa
    self:SanitizeDB()
end

--- Riallinea i valori del DB a quelli validi (un DB vecchio/corrotto non deve
--- rompere l'addon).
function WGG:SanitizeDB()
    local game = self.db.game
    if not game.wager or tonumber(game.wager) == nil or tonumber(game.wager) <= 0 then
        game.wager = defaults.game.wager
    else
        game.wager = math.floor(tonumber(game.wager))
    end
    game.houseCut = U.clamp(U.toInt(game.houseCut, 0), 0, 100)
    game.pokerHands = U.clamp(U.toInt(game.pokerHands, 5), 1, 50)
    game.pokerSmallBlind = math.max(U.toInt(game.pokerSmallBlind, 0), 0)
    if type(game.cardArt) ~= "boolean" then game.cardArt = true end
    game.debug = game.debug == true

    local validChannel = false
    for _, channel in ipairs(self.channels) do
        if game.chatChannel == channel then validChannel = true end
    end
    if not validChannel then game.chatChannel = "PARTY" end

    local validMode = false
    for _, mode in ipairs(self.modes) do
        if game.mode == mode then validMode = true end
    end
    if not validMode then game.mode = self.modes[1] end

    self.db.bannedPlayers = type(self.db.bannedPlayers) == "table" and self.db.bannedPlayers or {}
    self.db.stats = type(self.db.stats) == "table" and self.db.stats or {}
    self.db.stats.player = type(self.db.stats.player) == "table" and self.db.stats.player or {}
    self.db.stats.aliases = type(self.db.stats.aliases) == "table" and self.db.stats.aliases or {}
    self.db.stats.records = type(self.db.stats.records) == "table" and self.db.stats.records or {}
    self.db.stats.house = tonumber(self.db.stats.house) or 0
    if type(self.charDB.chips) ~= "table" then self.charDB.chips = {} end
end

--- Salva il DB: in 3.3.5a i SavedVariables vengono scritti dal client a logout;
--- qui non serve altro che assicurarsi che il riferimento globale sia quello giusto.
function WGG:SaveDB()
    WoWGoldGamblerDB = self.db
    WoWGoldGamblerCharDB = self.charDB
end

-- ---------------------------------------------------------------------------
-- Ciclo di vita
-- ---------------------------------------------------------------------------

--- Chiamato da ADDON_LOADED / PLAYER_LOGIN (gestiamo entrambi per essere
--- compatibili con /reload e con addon che caricano in ritardo).
--- Crea subito il frame degli eventi: DEVE esistere gia' al caricamento del
--- file, altrimenti non riceveremmo mai ADDON_LOADED (uovo e gallina).
function WGG:CreateEventFrame()
    if self.frame then return self.frame end
    self.frame = CreateFrame("Frame", "WoWGoldGamblerEventFrame", UIParent)
    self.frame:RegisterEvent("ADDON_LOADED")
    self.frame:RegisterEvent("PLAYER_LOGIN")
    self.frame:RegisterEvent("CHAT_MSG_SYSTEM")
    self.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    self.frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    self.frame:RegisterEvent("PARTY_MEMBERS_CHANGED")
    self.frame:RegisterEvent("RAID_ROSTER_UPDATE")
    self.frame:SetScript("OnEvent", function(frame, event, ...)
        WGG:OnEvent(event, ...)
    end)
    return self.frame
end

function WGG:OnInitialize()
    if self.initialized then return end
    self.initialized = true

    self:CreateEventFrame()
    self:InitDB()
    self.isTestMode = false
    self.session = self:NewSession()

    -- slice command (disponibili gia' al caricamento)
    self:RegisterCommands()

    -- UI
    if WGG.InitUI then WGG:InitUI() end

    self:Print(L("WELCOME", WGG.version))
end

--- Crea una sessione pulita (mai riusa tabelle: evita stato sporco).
function WGG:NewSession()
    return {
        state = self.STATE.IDLE,
        modeName = self.db and self.db.game.mode or "CLASSIC",
        dealer = (UnitName and UnitName("player")) or "Dealer",
        players = {},
        originalPlayers = {},
        result = nil,
        pendingTie = nil,
        modeData = {},
        stats = { player = {}, house = {} },
        bets = {},
        startedAt = 0,
        lastActivity = 0,
    }
end

--- Restituisce il giocatore registrato con quel nome, oppure nil.
function WGG:FindPlayer(name)
    local wanted = U.normalizeName(name)
    for index = 1, #self.session.players do
        local player = self.session.players[index]
        if U.normalizeName(player.name) == wanted then
            return player, index
        end
    end
    return nil
end

--- Restituisce true se il nome appartiene al dealer locale.
function WGG:IsDealer(name)
    if name == nil then return true end
    return U.normalizeName(name) == U.normalizeName(self.session.dealer)
end

-- ---------------------------------------------------------------------------
-- Eventi
-- ---------------------------------------------------------------------------

function WGG:OnEvent(event, ...)
    local handler = self.EVENT_HANDLERS and self.EVENT_HANDLERS[event]
    if handler then
        local ok, err = pcall(handler, self, ...)
        if not ok then self:PrintError(event, err) end
    end
end

function WGG:OnAddonLoaded(name)
    if name == ADDON_NAME or name == WGG.displayName then
        self:OnInitialize()
    end
end

function WGG:OnPlayerLogin()
    -- alcuni client mandano PLAYER_LOGIN molto dopo ADDON_LOADED
    self:OnInitialize()
    if WGG.RefreshUI then WGG:RefreshUI() end
end

function WGG:OnSystemMessage(text, _, _, _, _, sender)
    -- CHAT_MSG_SYSTEM contiene anche i risultati dei /roll.
    if self.session.state ~= self.STATE.ROLLING then return end

    local name, roll, rollMin, rollMax = C:ParseRollMessage(text)
    if not name then return end

    self:OnRoll(name, roll, rollMin, rollMax, sender)
end

--- Un giocatore ha tirato: lo deleghiamo alla modalita' corrente, che decide
--- se il tiro e' valido. [sender] e' il campo legacy del client (arg 5).
function WGG:OnRoll(name, roll, rollMin, rollMax, sender)
    if not name then return end
    -- Alcuni risultati possono arrivare con il nome del realm in coda.
    if sender and type(sender) == "string" and sender ~= "" then
        name = U.stripRealm(sender)
    end
    local handled = self:Mode("RecordRoll", name, roll, rollMin, rollMax)
    if handled == nil then return end
    self:CheckSessionComplete()
end

function WGG:OnGroupRosterUpdate()
    if WGG.RefreshUI then WGG:RefreshUI() end
end

-- Tabella dei gestori. Nome MAIUSCOLO di proposito: una chiave come
-- "eventHandlers" verrebbe sovrascritta da un eventuale metodo omonimo.
WGG.EVENT_HANDLERS = {
    ADDON_LOADED = function(self, name) self:OnAddonLoaded(name) end,
    PLAYER_LOGIN = function(self) self:OnPlayerLogin() end,
    PLAYER_ENTERING_WORLD = function(self) self:OnPlayerLogin() end,
    CHAT_MSG_SYSTEM = function(self, text, ...) self:OnSystemMessage(text, ...) end,
    CHAT_MSG_PARTY = function(self, text, sender, ...) self:OnChatMessage("CHAT_MSG_PARTY", text, sender, ...) end,
    CHAT_MSG_PARTY_LEADER = function(self, text, sender, ...) self:OnChatMessage("CHAT_MSG_PARTY_LEADER", text, sender, ...) end,
    CHAT_MSG_RAID = function(self, text, sender, ...) self:OnChatMessage("CHAT_MSG_RAID", text, sender, ...) end,
    CHAT_MSG_RAID_LEADER = function(self, text, sender, ...) self:OnChatMessage("CHAT_MSG_RAID_LEADER", text, sender, ...) end,
    CHAT_MSG_GUILD = function(self, text, sender, ...) self:OnChatMessage("CHAT_MSG_GUILD", text, sender, ...) end,
    GROUP_ROSTER_UPDATE = function(self) self:OnGroupRosterUpdate() end,
    PARTY_MEMBERS_CHANGED = function(self) self:OnGroupRosterUpdate() end,
    RAID_ROSTER_UPDATE = function(self) self:OnGroupRosterUpdate() end,
}

-- ---------------------------------------------------------------------------
-- Chat in ingresso (registrazione e comandi di modalita')
-- ---------------------------------------------------------------------------

local CHAT_EVENTS = {
    CHAT_MSG_PARTY = true,
    CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_RAID = true,
    CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_GUILD = true,
}

--- Registra gli eventi di chat del canale scelto (solo quelli del canale
--- della sessione: raid+party insieme generano doppioni).
function WGG:RegisterChatEvents()
    for event in pairs(CHAT_EVENTS) do
        self.frame:UnregisterEvent(event)
        self.frame:RegisterEvent(event)
    end
    self.chatListening = true
end

function WGG:UnregisterChatEvents()
    for event in pairs(CHAT_EVENTS) do
        self.frame:UnregisterEvent(event)
    end
    self.chatListening = false
end

--- Gestisce un messaggio di chat in arrivo dal canale di gioco.
--- [sender] arriva come "Nome" o "Nome-Reame".
function WGG:OnChatMessage(event, text, sender)
    if not CHAT_EVENTS[event] then return end
    if self.session.state == self.STATE.IDLE then return end
    if type(text) ~= "string" then return end

    local name = U.stripRealm(sender or "")
    if name == "" then return end

    local handled = self:Mode("OnChat", text, name, sender)
    if handled == nil then
        -- default: 1 = iscrizione, -1 = ritiro
        local command = U.trim(text)
        if command == "1" then
            self:RegisterPlayer(name)
        elseif command == "-1" then
            self:UnregisterPlayer(name)
        end
    end
end

function WGG:RegisterPlayer(name, options)
    if not name or name == "" then return end
    if self.session.state ~= self.STATE.REGISTER then return end

    -- filtro reame
    if not options or not options.ignoreRealm then
        local _, realm = U.stripRealm(name)
        if self.db.game.realmFilter and realm ~= "" and
            U.normalizedRealm(realm) ~= U.normalizedRealm() then
            C:Send(L("ERR_REALM", name, self.session.dealer, U.normalizedRealm()))
            return false
        end
    end

    -- ban
    for _, banned in ipairs(self.db.bannedPlayers) do
        if U.normalizeName(banned) == U.normalizeName(name) then
            C:Send(L("ERR_BANNED", name))
            return false
        end
    end

    -- limite di giocatori della modalita' (nil = nessun limite): il limite e'
    -- del motore, la modalita' viene solo avvisata per poterlo annunciare.
    local limit = self:Mode("MaxPlayers")
    if limit and #self.session.players >= limit then
        self:Mode("OnFull", name)
        return false
    end

    if self:FindPlayer(name) then return false end

    local _, realm = U.stripRealm(name)
    local player = { name = name, realm = realm }
    self.session.players[#self.session.players + 1] = player
    self.session.lastActivity = GetTime and GetTime() or 0
    C:Send(L("MSG_JOINED", name))
    self:Mode("OnPlayerJoined", player)
    if WGG.RefreshUI then WGG:RefreshUI() end
    return true
end

function WGG:UnregisterPlayer(name)
    local player, index = self:FindPlayer(name)
    if not player then
        if self.session.state == self.STATE.REGISTER then
            C:Send(L("MSG_NO_REGISTRATION"))
        end
        return false
    end
    table.remove(self.session.players, index)
    C:Send(L("MSG_LEFT", player.name))
    self:Mode("OnPlayerLeft", player)
    if WGG.RefreshUI then WGG:RefreshUI() end
    return true
end

-- ---------------------------------------------------------------------------
-- Comandi di partita (usati dalla UI e dalla chat)
-- ---------------------------------------------------------------------------

--- Avvia la registrazione per la modalita' corrente.
function WGG:StartGame()
    if self.session.state ~= self.STATE.IDLE then
        self:Print(L("ERR_NO_SESSION"))
        return false
    end
    local modeName = self.db.game.mode
    if not WGG[modeName] then
        self:Print("Mode not implemented: " .. tostring(modeName))
        return false
    end

    self.session = self:NewSession()
    self.session.modeName = modeName
    self.session.state = self.STATE.REGISTER
    self.session.startedAt = GetTime and GetTime() or 0
    self.session.lastActivity = self.session.startedAt
    C:ClearLog()

    -- la modalita' test va attivata PRIMA di annunciare la registrazione,
    -- altrimenti i messaggi tentano di uscire su un canale inesistente
    if self.db.game.debug then
        self.isTestMode = true
    end

    self:RegisterChatEvents()

    local houseCut = self.db.game.houseCut
    local houseText = houseCut > 0 and L("MSG_HOUSE_CUT", houseCut) or ""
    C:Send(L("MSG_REGISTRATION", modeName, U.formatNumber(self.db.game.wager), houseText))
    C:Log(L("MSG_REGISTRATION", modeName, U.formatNumber(self.db.game.wager), houseText))

    if self.isTestMode then
        self:AddTestPlayers()
    end

    self:Mode("OnGameStart")
    if WGG.RefreshUI then WGG:RefreshUI() end
    return true
end

--- Chiude la registrazione e passa alla fase di tiri/azione.
function WGG:StartRolls()
    if self.session.state ~= self.STATE.REGISTER then
        return false
    end
    if #self.session.players < (self:Mode("MinPlayers") or 2) then
        C:Send(L("ERR_NOT_ENOUGH_PLAYERS"))
        return false
    end

    -- la modalita' puo' richiedere la chat anche in fase di gioco (poker, chicken)
    self.session.originalPlayers = {}
    for index, player in ipairs(self.session.players) do
        self.session.originalPlayers[index] = player
    end

    self.session.state = self.STATE.ROLLING
    self:Mode("OnStartRolls")
    if WGG.RefreshUI then WGG:RefreshUI() end
    return true
end

--- Un turno/partita e' finito? Delega alla modalita'.
function WGG:CheckSessionComplete()
    if self.session.state ~= self.STATE.ROLLING then return end
    local done = self:Mode("IsComplete")
    if done then
        self:CalculateResult()
    end
end

--- Ogni modalita' fornisce winners/losers/amountOwed. Se un lato e' in
--- parita' la modalita' aggiunge al risultato:
---     tie = "winners" | "losers"
---     tiePlayers = { ... giocatori in parita' ... }
--- Il core prepara allora un turno di spareggio con i soli giocatori in
--- parita'; quando lo spareggio produce un lato unico, il risultato viene
--- fuso con quello originale e l'importo ricalcolato.
function WGG:CalculateResult()
    if self.session.state ~= self.STATE.ROLLING then return end

    local result = self:Mode("CalculateResult")
    if type(result) ~= "table" then
        self:PrintError("CalculateResult", "modalita' " .. tostring(self.session.modeName) .. " non ha restituito un risultato")
        return
    end

    -- la modalita' chiede esplicitamente un altro giro (tornei, round multipli)
    if result.repeatRound then
        if result.message then
            C:Send(result.message)
            C:Log(result.message)
        end
        if WGG.RefreshUI then WGG:RefreshUI() end
        return
    end

    -- turno di spareggio in corso?
    local pending = self.session.pendingTie
    if pending then
        if result.tie == "winners" or result.tie == "losers" then
            -- ancora in parita' tra i giocatori dello spareggio: si ripete
            self:StartTieRound(result.tiePlayers)
            return
        end
        result = self:ResolveTie(pending, result)
        self.session.pendingTie = nil
    elseif result.tie then
        self.session.pendingTie = {
            side = result.tie,
            winners = result.winners,
            losers = result.losers,
        }
        self:StartTieRound(result.tiePlayers)
        return
    end

    self.session.result = result
    self:EndGame(result)
end

--- Prepara il turno di spareggio con [players]: azzera i loro tiri, li rende
--- gli unici giocatori della sessione e riparte con la modalita'.
function WGG:StartTieRound(players)
    -- ferma i tiri precedenti: il turno di spareggio deve essere pulito
    if self.session.state ~= self.STATE.ROLLING then
        self.session.state = self.STATE.ROLLING
    end
    local fresh = {}
    for _, player in ipairs(players or {}) do
        player.roll = nil
        player.rollMin = nil
        player.rollMax = nil
        fresh[#fresh + 1] = player
    end
    self.session.players = fresh
    self.session.state = self.STATE.ROLLING
    self:Mode("OnTieRound")
    if WGG.RefreshUI then WGG:RefreshUI() end
end

--- Fonde il risultato dello spareggio con quello originale.
function WGG:ResolveTie(pending, tieResult)
    local winners = pending.winners
    local losers = pending.losers

    if pending.side == "winners" then
        local newWinners = tieResult.winners
        if #newWinners == 0 then newWinners = tieResult.losers end
        winners = newWinners
    else
        local newLosers = tieResult.losers
        if #newLosers == 0 then newLosers = tieResult.winners end
        losers = newLosers
    end

    local amountOwed = self:Mode("AmountOwed", winners, losers) or 0

    return {
        winners = winners,
        losers = losers,
        amountOwed = amountOwed,
        resolvedTie = pending.side,
    }
end

--- Termina la sessione, annuncia i risultati, aggiorna statistiche e record.
function WGG:EndGame(result)
    result = result or self.session.result or { winners = {}, losers = {}, amountOwed = 0 }

    local winners = result.winners or {}
    local losers = result.losers or {}
    local amountOwed = tonumber(result.amountOwed) or 0

    if result.payouts then
        self:ApplyCustomPayout(result)
    elseif #winners > 0 and #losers > 0 and amountOwed > 0 then
        self:ApplyHouseCutAndPayout(result, winners, losers, amountOwed)
    elseif amountOwed == 0 and #winners > 0 and #losers > 0 then
        C:Send(L("MSG_DRAW"))
    else
        C:Send(L("MSG_NOTHING"))
    end

    self:SetRecords(result)
    self:Mode("OnGameEnd", result)

    -- chiudi la sessione
    self:UnregisterChatEvents()
    U.cancelAll()
    self.session.state = self.STATE.IDLE
    self.session.result = result
    self.isTestMode = false
    if WGG.RefreshUI then WGG:RefreshUI() end
end

--- Applica il taglio del banco, annuncia i debiti e aggiorna le statistiche.
function WGG:ApplyHouseCutAndPayout(result, winners, losers, amountOwed)
    local winnerNames = {}
    for _, winner in ipairs(winners) do winnerNames[#winnerNames + 1] = winner.name end
    local loserNames = {}
    for _, loser in ipairs(losers) do loserNames[#loserNames + 1] = loser.name end

    local winnerText = U.nameList(winnerNames)
    local loserText = U.nameList(loserNames)

    local houseAmount = 0
    if self.db.game.houseCut > 0 then
        houseAmount = math.floor(amountOwed * (self.db.game.houseCut / 100))
    end
    local netAmount = amountOwed - houseAmount

    for _, winner in ipairs(winners) do
        self:UpdatePlayerStat(winner.name, netAmount * #losers)
    end
    for _, loser in ipairs(losers) do
        self:UpdatePlayerStat(loser.name, -netAmount)
    end

    C:Send(L("MSG_OWES", loserText, winnerText, U.formatNumber(netAmount)))
    C:Log(L("MSG_OWES", loserText, winnerText, U.formatNumber(netAmount)))

    if houseAmount > 0 then
        self.db.stats.house = self.db.stats.house + houseAmount * #losers
        for _, loser in ipairs(losers) do
            self.session.stats.house[loser.name] = (self.session.stats.house[loser.name] or 0) + houseAmount
        end
        C:Send(L("MSG_HOUSE_OWES", loserText, U.formatNumber(houseAmount)))
        C:Log(L("MSG_HOUSE_OWES", loserText, U.formatNumber(houseAmount)))
    end
    self:SaveDB()
end

--- Payout con importi diversi per ogni giocatore (poker: ognuno ha il suo
--- debito, non c'e' una cifra unica). [result.payouts] e' una mappa
--- nome -> delta (positivo se vince, negativo se perde).
function WGG:ApplyCustomPayout(result)
    local names = {}
    for name in pairs(result.payouts) do names[#names + 1] = name end
    table.sort(names)

    local lines = {}
    for _, name in ipairs(names) do
        local delta = result.payouts[name] or 0
        if delta ~= 0 then
            self:UpdatePlayerStat(name, delta)
            lines[#lines + 1] = string.format("%s %s %sg", name,
                delta > 0 and L("PAYOUT_WON") or L("PAYOUT_LOST"),
                U.formatNumber(math.abs(delta)))
        end
    end
    if #lines > 0 then
        C:Send(table.concat(lines, ", "))
        C:Log(table.concat(lines, ", "))
    end
    self:SaveDB()
end

--- Registra una statistica (DB globale + sessione).
function WGG:UpdatePlayerStat(name, amount)
    if not name or name == "" or not amount or amount == 0 then return end
    local stats = self.db.stats.player
    stats[name] = (stats[name] or 0) + amount
    local sessionStats = self.session.stats.player
    sessionStats[name] = (sessionStats[name] or 0) + amount
end

-- ---------------------------------------------------------------------------
-- Annullamento
-- ---------------------------------------------------------------------------

function WGG:CancelGame()
    if self.session.state == self.STATE.IDLE then
        self:Print(L("ERR_NO_SESSION"))
        return false
    end
    C:Send(L("MSG_CANCELLED", self.session.dealer))
    self:Mode("OnCancel")
    self:UnregisterChatEvents()
    U.cancelAll()
    self.session.state = self.STATE.IDLE
    self.session.result = nil
    self.isTestMode = false
    if WGG.RefreshUI then WGG:RefreshUI() end
    return true
end

-- ---------------------------------------------------------------------------
-- Giocatori di test (per provare da soli)
-- ---------------------------------------------------------------------------

function WGG:AddTestPlayers()
    local testers = { "Tester", "Tester2" }
    local added = {}
    for _, name in ipairs(testers) do
        if not self:FindPlayer(name) and #self.session.players < (self:Mode("MaxPlayers") or 99) then
            self.session.players[#self.session.players + 1] = { name = name, realm = "", isTest = true }
            added[#added + 1] = name
        end
    end
    if #added > 0 then
        C:Send(L("MSG_JOINED", table.concat(added, ", ")))
    end
end

--- Tira per un giocatore di test (o per il dealer) generando un vero /roll
--- via RandomRoll: il risultato passa dallo stesso parser usato in gioco.
function WGG:TestRoll(name, minValue, maxValue)
    if not name then return end
    local previous = self.testRollName
    self.testRollName = name
    C:Roll(minValue, maxValue)
    self.testRollName = previous
end

-- ---------------------------------------------------------------------------
-- Comandi slash
-- ---------------------------------------------------------------------------

local function usage()
    return table.concat({
        "|cffffd200/wgg show|r, |cffffd200/wgg hide|r, |cffffd200/wgg options|r",
        "|cffffd200/wgg stats|r, |cffffd200/wgg allstats|r, |cffffd200/wgg records|r",
        "|cffffd200/wgg ban <name>|r, |cffffd200/wgg unban <name>|r, |cffffd200/wgg listbans|r",
        "|cffffd200/wgg joinstats <main> <alt>|r, |cffffd200/wgg unjoinstats <alt>|r, |cffffd200/wgg listaliases|r",
        "|cffffd200/wgg updatestat <name> <amount>|r, |cffffd200/wgg deletestat <name>|r, |cffffd200/wgg resetstats|r",
        "|cffffd200/wgg realmfilter|r, |cffffd200/wgg announceRecords|r",
        "|cffffd200/wgg cards|r, |cffffd200/wgg test|r, |cffffd200/wgg diag|r, |cffffd200/wgg help|r",
    }, "\n")
end

--- Comandi che i giocatori possono usare via chat normale: nel poker (e non
--- solo) i giocatori scrivono in chat "call", "raise 100", ecc.
function WGG:RegisterCommands()
    SLASH_WOWGOLDGAMBLER1 = "/wgg"
    SLASH_WOWGOLDGAMBLER2 = "/wowgoldgambler"
    SlashCmdList["WOWGOLDGAMBLER"] = function(message)
        WGG:HandleSlash(message or "")
    end
end

function WGG:HandleSlash(message)
    local command, rest = string.match(message, "^(%S*)%s*(.*)$")
    command = string.lower(command or "")
    rest = U.trim(rest or "")

    if command == "" or command == "show" then
        if WGG.Show then WGG:Show() end
    elseif command == "hide" then
        if WGG.Hide then WGG:Hide() end
    elseif command == "options" or command == "opt" then
        if WGG.Show then WGG:Show() end
        if WGG.ShowOptions then WGG:ShowOptions() end
    elseif command == "help" then
        self:Print(usage())
    elseif command == "stats" then
        self:ReportStats(true)
    elseif command == "allstats" then
        self:ReportStats(false)
    elseif command == "records" then
        self:ReportRecords()
    elseif command == "ban" then
        self:BanPlayer(rest)
    elseif command == "unban" then
        self:UnbanPlayer(rest)
    elseif command == "listbans" then
        self:ListBans()
    elseif command == "joinstats" then
        local main, alt = string.match(rest, "^(%S+)%s+(%S+)")
        self:JoinStats(main, alt)
    elseif command == "unjoinstats" then
        self:UnjoinStats(rest)
    elseif command == "listaliases" then
        self:ListAliases()
    elseif command == "updatestat" then
        local name, amount = string.match(rest, "^(%S+)%s+(-?%d+)")
        self:UpdateStat(name, amount)
    elseif command == "deletestat" then
        self:DeleteStat(rest)
    elseif command == "resetstats" then
        self:ResetStats()
    elseif command == "realmfilter" then
        self.db.game.realmFilter = not self.db.game.realmFilter
        self:Print("Realm filter " .. (self.db.game.realmFilter and "ON" or "OFF"))
        if WGG.RefreshUI then WGG:RefreshUI() end
    elseif command == "announcerecords" then
        self.db.game.announceRecords = not self.db.game.announceRecords
        self:Print("Record announcements " .. (self.db.game.announceRecords and "ON" or "OFF"))
        if WGG.RefreshUI then WGG:RefreshUI() end
    elseif command == "test" then
        self.db.game.debug = not self.db.game.debug
        self:Print("Test mode " .. (self.db.game.debug and "ON" or "OFF"))
        if WGG.RefreshUI then WGG:RefreshUI() end
    elseif command == "diag" or command == "diagnose" then
        self:Diagnose()
    elseif command == "pokertopup" then
        self:PokerTopUp(rest)
    elseif command == "cards" then
        self:ToggleCardPanel()
    else
        self:Print("Unknown command '" .. command .. "'.")
        self:Print(usage())
    end
    self:SaveDB()
end

-- ---------------------------------------------------------------------------
-- Bootstrap: crea il frame eventi e registra i comandi appena il file viene
-- caricato. Le SavedVariables sono gia' disponibili in questo momento.
-- ---------------------------------------------------------------------------

WGG:CreateEventFrame()
WGG:RegisterCommands()

-- Se ADDON_LOADED e' gia' passato (caricamento tardivo via LoadAddOn), ci
-- inizializziamo subito; altrimenti aspettiamo l'evento.
if IsLoggedIn and IsLoggedIn() then
    WGG:OnInitialize()
end

-- ---------------------------------------------------------------------------
-- Diagnostica: se qualcosa va storto nel caricamento, l'utente deve vederlo
-- in chat invece di restare con un addon "invisibile".
-- ---------------------------------------------------------------------------

--- Stampa lo stato del caricamento (utile quando "non vedo l'addon").
function WGG:Diagnose()
    local ok, err = pcall(function()
        self:Print("=== WoWGoldGambler " .. tostring(self.version) .. " ===")
        self:Print("Gia' inizializzato: " .. tostring(self.initialized == true))
        self:Print("File .toc: WoWGoldGambler_3.3.5.toc (Interface 30300)")
        self:Print("DB: " .. (self.db and "ok" or "NON caricato"))
        self:Print("Sessione: " .. (self.session and tostring(self.session.state) or "assente"))
        self:Print("Modalita' disponibili: " .. table.concat(self.modes or {}, ", "))
        self:Print("UI: " .. ((WGG.ui and WGG.ui.frame) and "creata" or "non creata"))
        if self.errors and #self.errors > 0 then
            self:Print("Ultimi errori:")
            for index = math.max(1, #self.errors - 4), #self.errors do
                self:Print("  - " .. tostring(self.errors[index]))
            end
        else
            self:Print("Nessun errore registrato.")
        end
        if self.frame then
            self:Print("Eventi registrati: " ..
                (self.frame.IsEventRegistered and tostring(self.frame:IsEventRegistered("CHAT_MSG_SYSTEM")) or "?") ..
                " (CHAT_MSG_SYSTEM)")
        end
    end)
    if not ok then
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff2020WoWGoldGambler non e' inizializzato:|r " .. tostring(err))
        end
    end
end

--- Comando di emergenza: disponibile anche se l'addon non si e' inizializzato.
SLASH_WOWGOLDGAMBLERDIAG1 = "/wggdiag"
SlashCmdList["WOWGOLDGAMBLERDIAG"] = function()
    if WoWGoldGambler and WoWGoldGambler.Diagnose then
        WoWGoldGambler:Diagnose()
    elseif DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff2020WoWGoldGambler:|r il file Src\\Core\\Core.lua non e' stato caricato. " ..
            "Controlla che la cartella in Interface\\AddOns si chiami WoWGoldGambler_3.3.5 e contenga WoWGoldGambler_3.3.5.toc.")
    end
end
