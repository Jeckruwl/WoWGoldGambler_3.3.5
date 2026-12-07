--[[----------------------------------------------------------------------------
    WoWGoldGambler - Chat

    - Invio dei messaggi nel canale di gioco scelto (PARTY/RAID/GUILD).
    - Emissione dei /roll "di sistema" per l'auto-roll del dealer.
    - Parsing dei messaggi CHAT_MSG_SYSTEM che contengono i risultati dei /roll.

    In 3.3.5a i messaggi di /roll arrivano come testo gia' formattato dal server
    usando RANDOM_ROLL_RESULT ("%s rolls %d (%d-%d)" in enUS, "%s tira %d (%d-%d)"
    in itIT). NON c'e' nessun evento strutturato: qui costruiamo il pattern Lua
    dalla stringa localizzata del client, come fanno gli addon WotLK moderni.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local C = {}
WGG.Chat = C
local L = WGG.L

C.CHAT_TYPES = { PARTY = true, RAID = true, GUILD = true }

-- Canali realmente disponibili per il giocatore in questo momento.
local function channelAvailable(channel)
    if channel == "GUILD" then
        return IsInGuild and IsInGuild() and true or false
    elseif channel == "PARTY" then
        return (GetNumPartyMembers and GetNumPartyMembers() or 0) > 0
    elseif channel == "RAID" then
        return (GetNumRaidMembers and GetNumRaidMembers() or 0) > 0
    end
    return false
end

C.channelAvailable = channelAvailable

--- Restituisce il canale attivo: quello scelto se disponibile, altrimenti il
--- migliore disponibile, altrimenti nil.
function C:activeChannel()
    local chosen = self.db and self.db.game and self.db.game.chatChannel
    if chosen and channelAvailable(chosen) then
        return chosen
    end
    local players = GetNumPartyMembers and GetNumPartyMembers() or 0
    local raiders = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raiders > 0 then return "RAID" end
    if players > 0 then return "PARTY" end
    if IsInGuild and IsInGuild() then return "GUILD" end
    return nil
end

--- Invia [message] sul canale attivo. In modalita' test (dealer da solo) il
--- messaggio viene mostrato solo in locale cosi' si puo' provare tutto in solo.
function C:Send(message, forceLocal)
    local W = WGG
    if message == nil or message == "" then return false end
    if forceLocal or W.isTestMode then
        W:Print(message)
        return true
    end
    local channel = self:activeChannel()
    if not channel then
        W:Print(L("ERR_CHANNEL"))
        return false
    end
    SendChatMessage(message, channel)
    return true
end

--- Invia un messaggio solo a un giocatore (usato dal poker per le carte private).
--- Con i giocatori finti i sussurri non hanno senso: si ignorano.
function C:Whisper(target, message)
    if not target or message == nil or message == "" then return end
    -- in test mode i giocatori finti non hanno una casella di posta: i
    -- sussurri resterebbero appesi. I veri giocatori li ricevono sempre.
    if WGG.Util.isTestName(target) then return end
    SendChatMessage(message, "WHISPER", nil, target)
end

--- Esegue un /roll tramite RandomRoll (API 3.3.5a) o, se assente, invia il
--- comando di chat. [min]/[max] devono essere 1..1000000.
function C:Roll(minValue, maxValue)
    minValue = math.max(tonumber(minValue) or 1, 1)
    maxValue = math.min(tonumber(maxValue) or 100, 1000000)
    if maxValue < minValue then
        maxValue = minValue
    end
    if RandomRoll then
        RandomRoll(minValue, maxValue)
    else
        self:Send("/roll " .. minValue .. "-" .. maxValue)
    end
end

-- ---------------------------------------------------------------------------
-- Parsing dei messaggi di roll
-- ---------------------------------------------------------------------------

local cachePattern, cacheFormat

--- Trasforma RANDOM_ROLL_RESULT ("%s rolls %d (%d-%d)") in un pattern Lua.
--- Gestisce anche i formati posizionali (%1$s / %2$d) usati da alcune
--- localizzazioni, e la cache si invalida se il formato cambia (cambio lingua).
function C:BuildRollPattern()
    local fmt = type(_G.RANDOM_ROLL_RESULT) == "string" and _G.RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    if cachePattern and cacheFormat == fmt then
        return cachePattern
    end

    -- Capiamo le posizioni degli argomenti. Nei formati posizionali
    -- (%1$s, %2$d, ...) il nome puo' non essere il primo capture: senza
    -- questa mappa "Alice rolls 77" verrebbe letto come nome=77.
    local kinds = {}          -- ordine di comparsa: "s" o "d"
    local positional = {}     -- posizione esplicita -> kind
    local scan = 1
    while scan <= #fmt do
        local ps, pe, pos, pspec = string.find(fmt, "^%%(%d+)%$([sd])", scan)
        if ps then
            positional[tonumber(pos)] = pspec
            kinds[#kinds + 1] = pspec
            scan = pe + 1
        else
            local s2, e2, spec = string.find(fmt, "^%%([sd])", scan)
            if s2 then
                kinds[#kinds + 1] = spec
                scan = e2 + 1
            else
                scan = scan + 1
            end
        end
    end
    -- in un formato posizionale completo le posizioni sono la verita';
    -- altrimenti vale l'ordine di comparsa
    if positional[1] then
        local count = 0
        for _ in pairs(positional) do count = count + 1 end
        if count == #kinds then
            kinds = {}
            for index = 1, count do kinds[index] = positional[index] end
        end
    end

    local magic = "[%^%$%(%)%%%.%[%]%*%+%-%?]"
    local parts = { "^" }
    local argIndex = 0
    local i = 1
    while i <= #fmt do
        local s, e, spec = string.find(fmt, "^%%%d+%$([sd])", i)
        if not s then
            s, e, spec = string.find(fmt, "^%%([sd])", i)
        end
        if s then
            argIndex = argIndex + 1
            local kind = kinds[argIndex] or spec
            parts[#parts + 1] = kind == "s" and "(.+)" or "(-?%d+)"
            i = e + 1
        elseif string.sub(fmt, i, i + 1) == "%%" then
            parts[#parts + 1] = "%%"
            i = i + 2
        else
            parts[#parts + 1] = (string.gsub(string.sub(fmt, i, i), magic, "%%%0"))
            i = i + 1
        end
    end
    parts[#parts + 1] = "$"

    cachePattern = table.concat(parts)
    cacheFormat = fmt
    return cachePattern
end

--- Forza il ricalcolo del pattern (usato da WGG:SetLocale).
function C:ResetRollPattern()
    cachePattern = nil
    cacheFormat = nil
end

--- Legge un messaggio di roll. Restituisce name, roll, min, max oppure nil.
--- Il nome viene riportato senza realm (il client lo include per i cross-realm).
function C:ParseRollMessage(message)
    if type(message) ~= "string" then return nil end
    local name, roll, minValue, maxValue = string.match(message, self:BuildRollPattern())
    if not name or not roll then
        -- Fallback: il client di alcune localizzazioni non espone RANDOM_ROLL_RESULT
        name, roll, minValue, maxValue = string.match(message, "^(.-) .- (%-?%d+) %((%-?%d+)%-(%-?%d+)%)")
    end
    if not name or not roll then return nil end
    local shortName = WGG.Util.stripRealm(WGG.Util.trim(name))
    return shortName, tonumber(roll), tonumber(minValue), tonumber(maxValue)
end

-- ---------------------------------------------------------------------------
-- Auto lettura: la UI mostra il log delle mani di poker
-- ---------------------------------------------------------------------------

C.history = {}
C.historyMax = 120

--- Aggiunge una riga al log visibile nella UI (non va in chat).
function C:Log(text)
    if type(text) ~= "string" then return end
    local history = self.history
    history[#history + 1] = text
    while #history > self.historyMax do
        table.remove(history, 1)
    end
    if WGG.OnLogUpdated then
        WGG:OnLogUpdated(text)
    end
end

--- Svuota il log (a ogni nuova sessione).
function C:ClearLog()
    for i = #self.history, 1, -1 do
        self.history[i] = nil
    end
    if WGG.OnLogUpdated then WGG:OnLogUpdated() end
end
