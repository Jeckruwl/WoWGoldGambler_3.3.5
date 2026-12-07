--[[----------------------------------------------------------------------------
    WoWGoldGambler - Utility

    Funzioni di supporto compatibili con Lua 5.1 / WoW 3.3.5a. Nessuna API
    moderna. Attenzione: in 3.3.5a NON esistono:
        string.split, string.trim, GetNormalizedRealmName, C_Timer,
        SetColorTexture, BackdropTemplate, CreateLine, ...
    Quindi qui tutto e' scritto a mano.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local U = {}
WGG.Util = U

local floor, abs, min, max, huge = math.floor, math.abs, math.min, math.max, math.huge

--- Divide una stringa su un separatore (equivalente a strsplit del client).
function U.split(separator, text, maxTokens)
    local out = {}
    if type(text) ~= "string" then return out end
    if separator == "" then
        out[1] = text
        return out
    end
    local start = 1
    local count = 0
    while true do
        local from, to = string.find(text, separator, start, true)
        if not from then
            out[#out + 1] = string.sub(text, start)
            break
        end
        count = count + 1
        if maxTokens and count >= maxTokens then
            out[#out + 1] = string.sub(text, start)
            break
        end
        out[#out + 1] = string.sub(text, start, from - 1)
        start = to + 1
    end
    return out
end

--- Rimuove spazi iniziali/finali.
function U.trim(text)
    if type(text) ~= "string" then return "" end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Restituisce true se la stringa e' vuota o solo spazi.
function U.isBlank(text)
    return U.trim(text) == ""
end

--- Scarta il realm da "Nome-Reame".
function U.stripRealm(name)
    if type(name) ~= "string" then return "", "" end
    local dash = string.find(name, "-", 1, true)
    if not dash then return name, "" end
    return string.sub(name, 1, dash - 1), string.sub(name, dash + 1)
end

--- Normalizza un nome per confronti (minuscolo, senza accenti/realm).
function U.normalizeName(name)
    if type(name) ~= "string" then return "" end
    local base = U.stripRealm(name)
    return string.lower(base)
end

--- Nomina il realm normalizzato come lo fa il client (GetNormalizedRealmName
--- non esiste su 3.3.5a: usiamo GetRealmName e togliamo gli spazi).
function U.normalizedRealm(realm)
    local name = realm
    if name == nil or name == "" then
        name = GetRealmName and GetRealmName() or ""
    end
    return string.gsub(string.gsub(name, "%s+", ""), "-", "")
end

--- Restituisce true quando "who" e' il giocatore locale.
function U.isSelf(name)
    local playerName = UnitName and UnitName("player") or ""
    return U.normalizeName(name) == string.lower(playerName)
end

--- Restituisce true quando "who" e' un nome di test (giocatori finti).
function U.isTestName(name)
    return string.sub(tostring(name), 1, 6) == "Tester"
end

--- Formatta un intero con separatori delle migliaia (1234567 -> 1,234,567).
function U.formatNumber(value)
    local n = tonumber(value) or 0
    local sign = ""
    if n < 0 then
        sign = "-"
        n = -n
    end
    local int = tostring(floor(n + 0.5))
    while true do
        local replaced
        int, replaced = int:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if replaced == 0 then break end
    end
    return sign .. int
end

--- Formatta un numero con "g" finale (es. 1,500g).
function U.gold(value)
    return U.formatNumber(value) .. "g"
end

--- Formatta un float con al massimo [decimals] decimali, senza zeri in coda.
function U.formatFloat(value, decimals)
    decimals = decimals or 2
    local text = string.format("%." .. decimals .. "f", tonumber(value) or 0)
    if string.find(text, ".", 1, true) then
        text = string.gsub(text, "0+$", "")
        text = string.gsub(text, "%.$", "")
    end
    return text
end

--- Capitalizza la prima lettera di ogni parola ("price is right" -> "Price Is Right").
function U.capitalize(text)
    if type(text) ~= "string" then return "" end
    local out = string.lower(text):gsub("%a[%w']*", function(word)
        return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
    end)
    return out
end

--- Clamp di un numero.
function U.clamp(value, low, high)
    return min(max(value, low), high)
end

--- Converte in intero, con fallback.
function U.toInt(value, fallback)
    local n = tonumber(value)
    if n == nil then return fallback end
    return floor(n + 0.5)
end

--- Copia superficiale/profonda di tabelle (come CopyTable del client).
function U.copy(tbl)
    if type(tbl) ~= "table" then return tbl end
    local out = {}
    for k, v in pairs(tbl) do
        out[k] = U.copy(v)
    end
    return out
end

--- Svuota una tabella mantenendo i riferimenti.
function U.wipe(tbl)
    for k in pairs(tbl) do tbl[k] = nil end
    return tbl
end

--- Concatena una lista di nomi in "A, B and C".
function U.nameList(names)
    if type(names) ~= "table" then return "" end
    local n = #names
    if n == 0 then return "" end
    if n == 1 then return tostring(names[1]) end
    local out = tostring(names[1])
    for i = 2, n do
        if i == n then
            out = out .. " and " .. tostring(names[i])
        else
            out = out .. ", " .. tostring(names[i])
        end
    end
    return out
end

--- Restituisce una lista di numeri da 1 a n.
function U.sequence(n)
    local out = {}
    for i = 1, n do out[i] = i end
    return out
end

--- Esegue [fn] con gli argomenti, restituendo nil invece di propagare l'errore.
function U.safecall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    return nil
end

--- Ritarda l'esecuzione di [fn] senza C_Timer (non esiste in 3.3.5a).
--- Usa un frame nascosto con OnUpdate: e' la tecnica classica di WotLK.
local timers = {}
local timerFrame
local timerClock = 0
local timerSerial = 0

local function startTimerFrame()
    if timerFrame then return end
    timerFrame = CreateFrame("Frame")
    timerFrame:SetScript("OnUpdate", function(self, elapsed)
        timerClock = timerClock + elapsed
        -- prima raccogliamo i timer scaduti, poi li eseguiamo: un callback
        -- che crea un nuovo timer (o riprogramma se stesso) non deve essere
        -- rieseguito infinite volte nello stesso frame
        local ready = nil
        for handle, timer in pairs(timers) do
            if timerClock >= timer.due then
                ready = ready or {}
                ready[#ready + 1] = handle
            end
        end
        if ready then
            for _, handle in ipairs(ready) do
                local timer = timers[handle]
                timers[handle] = nil
                if timer then
                    local ok, err = pcall(timer.fn)
                    if not ok then
                        WGG:PrintError("timer", err)
                    end
                end
            end
        end
        if next(timers) == nil then
            self:Hide()
        end
    end)
    timerFrame:Hide()
end

--- Esegue [fn] dopo [delay] secondi. Restituisce un handle per cancellarla.
function U.after(delay, fn)
    startTimerFrame()
    timerSerial = timerSerial + 1
    local handle = timerSerial
    timers[handle] = { due = timerClock + (tonumber(delay) or 0), fn = fn }
    timerFrame:Show()
    return handle
end

--- Cancella un timer creato con U.after.
function U.cancel(handle)
    if handle then timers[handle] = nil end
end

--- Cancella tutti i timer.
function U.cancelAll()
    U.wipe(timers)
    if timerFrame then timerFrame:Hide() end
end

--- Fa avanzare il clock dei timer (usato dai test; il client lo fa con OnUpdate).
function U.advanceTimers(seconds)
    timerClock = timerClock + (tonumber(seconds) or 0)
    local due = {}
    for handle, timer in pairs(timers) do
        if timerClock >= timer.due then due[#due + 1] = handle end
    end
    for _, handle in ipairs(due) do
        local timer = timers[handle]
        timers[handle] = nil
        if timer then U.safecall(timer.fn) end
    end
end

-- Finestra unica per il testo addon. In 3.3.5a i frame non hanno i backdrop
-- (BackdropTemplate non esiste): la UI usa texture e template nativi.
