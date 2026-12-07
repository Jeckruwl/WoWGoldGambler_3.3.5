#!/usr/bin/env python3
"""
Mock del client WoW 3.3.5a (Interface 30300) per testare gli addon senza il gioco.

Usa un VERO interprete Lua 5.1 (via lupa) e implementa:
  * tutte le funzioni globali "pure Lua" del FrameXML 3.3.5a (strsplit, strtrim,
    format, hooksecurefunc, tinsert, CopyTable, ...)
  * un modello di widget (Frame, Texture, FontString, EditBox, Button, Slider,
    AnimationGroup) con solo i metodi che esistono DAVVERO nel client 3.3.5a
  * le API di gioco: UnitName, GetRealmName, RandomRoll, SendChatMessage,
    SetRaidTarget, GetRaidTargetIndex, RegisterEvent, SavedVariables, ...
  * un event bus (ADDON_LOADED, PLAYER_LOGIN, CHAT_MSG_*, ...) pilotabile dai test
  * il parsing dei messaggi di /roll fatto con RANDOM_ROLL_RESULT (localizzato)

Ogni chiamata a un metodo o funzione INESISTENTE in 3.3.5a produce un errore
esplicito: gli errori silenziosi in gioco diventano test rossi qui.
"""
from __future__ import annotations

import os

from lupa import lua51

# ---------------------------------------------------------------------------
# API rimosse/aggiunte dopo la 3.3.5a: se l'addon le usa vogliamo un errore
# ---------------------------------------------------------------------------
MODERN_ONLY_GLOBALS = {
    "C_AddOns", "C_Container", "C_CVar", "C_Map", "C_MountJournal", "C_PetJournal",
    "C_QuestLog", "C_Spell", "C_Timer", "C_TooltipInfo", "C_UnitAuras", "C_ChatInfo",
    "C_Item", "C_CampaignInfo", "C_DateAndTime", "C_Reputation", "C_Minimap",
    "C_System", "C_UI", "C_Texture", "C_ClassColor", "C_CurveUtil", "C_EditMode",
    "C_CoordinateFrame", "C_UIWidgetManager", "C_ScriptedAnimations",
    "Settings", "EditModeManagerFrame",
    "GetNormalizedRealmName", "GetNumGroupMembers", "IsInRaid", "IsInGroup",
    "GetBackdrop", "BackdropTemplate", "BackdropTemplateMixin",
    "SetColorTexture", "CreateColor",
    "GetBigNum", "AbbreviateNumbers", "AbbreviateLargeNumbers",
    "strjoin", "strconcat", "strsplittable", "strtrimall",
    "table.unpack", "table.pack", "selectn",
    "xpcall_with_error_handler", "securecallfunction",
    "GetItemInfoInstant", "GetMouseFocus", "GetCursorInfo", "C_Item",
    "GetSpellInfo", "GetBuildInfo",
    "CreateFramePool", "CreateFontStringPool", "CreateTexturePool",
    "Mixin", "CreateFromMixins", "issecure", "InCombatLockdown",
    "UnitGUID", "UnitClassBase", "UnitTokenFromGUID", "GetNumSubgroupMembers",
    "UnitNameUnmodified", "GetAutoCompleteResults", "GetTimePreciseSec",
    "ChatFrame_AddMessageEventFilter", "GetChatWindowInfo",
    "GetPlayerInfoByGUID", "GetQuestID", "GetTrackingTexture",
    "GetDefaultLanguage", "GetLanguageByIndex", "GetNumLanguages",
    "SecureCmdOptionParse", "GetItemCount", "GetContainerItemInfo",
    "C_LootHistory", "GetActiveLevel", "GetCategoryInfo",
    "ValidateFramePosition", "CopyTable", "wipe", "strmatch", "strsub",
}
# CopiaTable/wipe/strmatch/strsub esistono in 3.3.5: le togliamo dalla blacklist
MODERN_ONLY_GLOBALS -= {"CopyTable", "wipe", "strmatch", "strsub"}

# Metodi dei widget che NON esistono in 3.3.5a
MODERN_ONLY_METHODS = {
    "SetColorTexture", "SetTextureAtlas", "SetAtlas", "SetMask", "CreateLine",
    "CreateMaskTexture", "SetGradient", "GetBackdrop", "GetBackdropColor",
    "GetBackdropBorderColor", "SetBackdropTable", "SetShown",
    "SetFixedFrameStrata", "SetFixedFrameLevel", "GetRect", "IsRectValid",
    "SetPropagateMouseClicks", "SetPropagateMouseMotion", "SetMouseClickEnabled",
    "SetMouseMotionEnabled", "SetPassThroughButtons", "ShouldButtonPassThrough",
    "SetCollapsesLayout", "SetRoundLayoutToNearestPixel", "AdjustPointsOffset",
    "SetAnimation", "AddMaskTexture", "RemoveMaskTexture",
    "SetFillTexture", "SetTexSliceBorders", "SetTextureSliceMargins",
}

# I 14 slot di <roll> e <raidwarning> finti per SendChatMessage in test
CHAT_TYPES = [
    "SAY", "YELL", "PARTY", "RAID", "GUILD", "OFFICER", "WHISPER", "CHANNEL",
    "EMOTE", "AFK", "DND", "RAID_WARNING", "BATTLEGROUND", "INSTANCE_CHAT",
]


def build_lua(messages: list[str] | None = None, player: str = "Dealer",
              realm: str = "Realm"):
    """Crea un LuaRuntime con il mock del client 3.3.5a installato."""
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    G = L.globals()
    messages = messages if messages is not None else []
    state = {
        "player": player,
        "realm": realm,
        "roll_queue": [],      # risultati preimpostati per RandomRoll
        "cursor": 0,
        "time": 1000.0,
        "loggedIn": False,
        "roster": [player],
    }

    # ------------------------------------------------------------------
    # helper Python -> Lua
    # ------------------------------------------------------------------
    def py_read(path):
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        return text.replace("\r\n", "\n").replace("\r", "\n")

    G["__mock_readfile"] = py_read
    G["__mock_messages"] = L.table()
    G["__mock_state"] = L.table()

    prelude_src = r"""
-- =========================================================================
-- PRELUDIO: emulazione del client WoW 3.3.5a (Lua 5.1)
-- =========================================================================
local MOCK = {}
_G.__mock = MOCK

MOCK.errors = {}
MOCK.chat = {}
MOCK.roster = {}
MOCK.time = 1000
MOCK.loggedIn = false
MOCK.dealerName = nil
MOCK.rolls = {}
MOCK.events = {}

MOCK.messages = {}
do
    local n = 1
    while true do
        local v = _G["__mock_messages"][n]
        if v == nil then break end
        MOCK.messages[n] = v
        n = n + 1
    end
    _G["__mock_messages"] = nil
end

MOCK.state = {}
do
    for k, v in pairs(_G["__mock_state"]) do MOCK.state[k] = v end
    _G["__mock_state"] = nil
end
MOCK.player = MOCK.state.player or "Dealer"
MOCK.realm = MOCK.state.realm or "Realm"

function MOCK.Dump() end

-- ---------------------------------------------------------------- string
strsplit = function(delimiters, string, maxTokens)
    local result = {}
    local pattern = "[^" .. delimiters .. "]+"
    local count = 0
    for token in string.gmatch(string, pattern) do
        count = count + 1
        if maxTokens and count == maxTokens then
            break
        end
        result[count] = token
    end
    return unpack(result)
end

strtrim = function(s)
    if type(s) ~= "string" then return s end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

strlower = string.lower
strupper = string.upper
strsub = string.sub
strfind = string.find
strmatch = string.match
strlen = strlen or function(s) return #s end
gsub = string.gsub
format = string.format

function strlen(s) return #s end
function gsub(s, p, r) return string.gsub(s, p, r) end

-- ---------------------------------------------------------------- table
tinsert = table.insert
tremove = table.remove
tconcat = table.concat
tsort = table.sort
wipe = function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
table.wipe = wipe

function CopyTable(settings)
    local copy = {}
    for k, v in pairs(settings) do
        if type(v) == "table" then copy[k] = CopyTable(v) else copy[k] = v end
    end
    return copy
end

-- ---------------------------------------------------------------- misc util
-- Il client WoW (3.3.5a) usa una Lua 5.1 PATCHATA: xpcall() inoltra gli
-- argomenti extra alla funzione (come in Lua 5.2). Ace3 ci si affida.
do
    local xpcall_orig = xpcall
    function xpcall(func, handler, ...)
        local n = select("#", ...)
        if n == 0 then return xpcall_orig(func, handler) end
        local args = { ... }
        return xpcall_orig(function() return func(unpack(args, 1, n)) end, handler)
    end
end

function hooksecurefunc(tbl, func, hook)
    if type(tbl) == "string" then
        hook, func = func, tbl
        tbl = _G
    end
    local orig = tbl[func]
    tbl[func] = function(...)
        local r1, r2, r3, r4 = orig(...)
        hook(...)
        return r1, r2, r3, r4
    end
end

function geterrorhandler()
    return function(err)
        table.insert(MOCK.errors, { event = "ERROR", error = tostring(err) })
        return err
    end
end

function IsShiftKeyDown() return MOCK.shiftDown == true end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function GetLocale() return "enUS" end
function GetBuildInfo() return "3.3.5", "12340", "Aug 4 2010", 30300 end
function IsLoggedIn() return MOCK.loggedIn end
function GetTime() return MOCK.time end
function GetGameTime() return 12, 0 end
function GetServerTime() return 1700000000 end

-- ---------------------------------------------------------------- SavedVariables
-- Il client carica i file SavedVariables prima degli addon.
for k, v in pairs(MOCK.messages) do
    local name = k
    if name == "WoWGoldGamblerDB" then
        _G[name] = v
    end
end

function ReloadUI() end
function ConsoleExec() end

-- ---------------------------------------------------------------- unit / world API
function UnitName(unit)
    if unit == "player" then return MOCK.player, MOCK.realm end
    return nil
end
function UnitExists(unit) return unit == "player" end
function UnitIsUnit(a, b) return false end
function UnitLevel(unit) return 80 end
function UnitClass(unit) return "Warrior", "WARRIOR" end
function UnitRace(unit) return "Human", "Human" end
function GetCurrentRegion() return 3 end
function GetCurrentRegionName() return "Europe" end
function UnitFactionGroup(unit) return "Alliance", "Alliance" end
function UnitIsConnected(unit) return true end
function UnitIsDeadOrGhost(unit) return false end
function GetRealmName() return MOCK.realm end
function GetNormalizedRealmName() end -- NON esiste in 3.3.5a (errore intenzionale se chiamata)
GetNormalizedRealmName = nil

function GetNumPartyMembers() return math.max(0, #MOCK.group - 1) end
function GetNumRaidMembers() return MOCK.inRaid and #MOCK.group or 0 end
function IsPartyLeader() return true end
function IsRaidLeader() return true end
function IsRaidOfficer() return false end
function IsInGuild() return MOCK.inGuild == true end
function GetGuildInfo(unit) if MOCK.inGuild then return "Guild", "Guild" end end
MOCK.group = { MOCK.player }
MOCK.inRaid = false
MOCK.inGuild = false

function SendChatMessage(msg, chatType, language, target)
    local entry = { text = msg, chatType = chatType, language = language, target = target }
    table.insert(MOCK.chat, entry)
    if chatType == "WHISPER" and MOCK.mirrorWhispers then
        MOCK.systemEvent(nil, (RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"):format(MOCK.player, tonumber(msg), tonumber(msg), tonumber(msg)))
    end
end
function SendAddonMessage(prefix, msg, chatType, target) end
function RegisterAddonMessagePrefix(prefix) return true end

-- ---------------------------------------------------------------- rolling
-- La "scatola" server-side: i risultati vengono preimpostati dai test.
MOCK.rollQueue = {}
function RandomRoll(minRoll, maxRoll)
    minRoll = tonumber(minRoll) or 1
    maxRoll = tonumber(maxRoll) or 100
    if maxRoll > 1000000 then maxRoll = 1000000 end
    if maxRoll < minRoll then return end
    local name = MOCK.player
    if MOCK.nextRollName ~= nil then name = MOCK.nextRollName end

    local queued = table.remove(MOCK.rollQueue, 1)
    local value
    if type(queued) == "table" then
        value = tonumber(queued.value)
        if queued.name ~= nil then name = queued.name end
    else
        value = tonumber(queued)
    end
    if value == nil then
        value = minRoll + math.floor((maxRoll - minRoll + 1) * MOCK.rng_value)
    end
    value = math.max(minRoll, math.min(maxRoll, value))
    MOCK.nextRollName = nil
    MOCK.lastRoll = { name = name, value = value, min = minRoll, max = maxRoll }
    table.insert(MOCK.rolls, MOCK.lastRoll)
    MOCK.systemEvent(nil, (RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"):format(name, value, minRoll, maxRoll))
end

MOCK.rng_value = 0.5

function MOCK.QueueRoll(value, name)
    table.insert(MOCK.rollQueue, { value = value, name = name })
end

-- ---------------------------------------------------------------- raid markers
MOCK.raidTarget = nil
function SetRaidTarget(unit, icon)
    if unit == "player" then MOCK.raidTarget = icon end
end
function GetRaidTargetIndex(unit)
    if unit == "player" then return MOCK.raidTarget end
end

-- ---------------------------------------------------------------- UI object model
local methods = {}
local function fail(name)
    error("API inesistente in 3.3.5a: " .. name, 3)
end
local function AddMethods(tbl, list)
    for _, name in ipairs(list) do
        tbl[name] = tbl[name] or function(self, ...) return nil end
    end
end

MOCK.ModernOnlyMethods = {
    "SetColorTexture", "SetTextureAtlas", "SetAtlas", "SetMask", "CreateLine",
    "CreateMaskTexture", "SetGradient", "GetRect", "IsRectValid",
    "SetShown", "SetFixedFrameStrata", "SetFixedFrameLevel",
    "SetPropagateMouseClicks", "SetPropagateMouseMotion",
    "SetMouseClickEnabled", "SetMouseMotionEnabled", "SetPassThroughButtons",
    "ShouldButtonPassThrough", "SetCollapsesLayout", "SetRoundLayoutToNearestPixel",
    "AdjustPointsOffset", "AddMaskTexture", "RemoveMaskTexture",
    "SetFillTexture", "SetTexSliceBorders", "SetTextureSliceMargins",
}

local widgetMethods = {
    "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight",
    "GetWidth", "GetHeight", "GetLeft", "GetRight", "GetTop", "GetBottom",
    "GetCenter", "GetParent", "SetParent", "GetName", "SetName",
    "Show", "Hide", "IsShown", "IsVisible", "SetAlpha", "GetAlpha",
    "SetScale", "GetScale", "SetFrameStrata", "GetFrameStrata", "SetFrameLevel",
    "GetFrameLevel", "SetMovable", "IsMovable", "EnableMouse", "IsMouseEnabled",
    "SetUserPlaced", "IsUserPlaced", "RegisterForDrag", "StartMoving",
    "StopMovingOrSizing", "SetClampedToScreen", "SetScript", "GetScript",
    "HookScript", "SetHitRectInsets", "SetToplevel", "Raise", "SetID", "GetID",
    "Enable", "Disable", "IsEnabled", "LockHighlight", "UnlockHighlight",
    "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",
    "CreateTexture", "CreateFontString", "CreateAnimationGroup",
    "SetJustifyH", "SetJustifyV", "SetText", "GetText", "SetTextColor",
    "GetTextColor", "SetFont", "GetFont", "SetFontObject", "SetShadowColor",
    "SetShadowOffset", "SetNonSpaceWrap", "SetWordWrap", "SetMaxLines",
    "SetTexture", "SetTexCoord", "SetVertexColor", "GetVertexColor", "SetBlendMode",
    "SetDrawLayer", "SetGradientAlpha", "SetHorizTile", "SetVertTile",
    -- SetAutoFocus NON esiste in 3.3.5a: era solo l'attributo XML autoFocus.
    "SetNumeric", "SetMaxLetters", "SetMaxBytes",
    "SetMultiLine", "SetAltArrowKeyMode", "SetTextInsets", "Insert",
    "HighlightText", "SetCursorPosition", "GetCursorPosition", "ClearFocus",
    "AddHistoryLine", "SetHistoryLines", "ResetInputs", "SetFocus",
    "HasFocus", "GetInputLanguage", "SetTextModeEnabled", "IsTextModeEnabled",
    "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture",
    "SetDisabledTexture", "GetNormalTexture", "SetButtonState",
    "GetButtonState", "RegisterForClicks", "Click", "SetEnabled",
    "SetSliderEnabled", "SetMinMaxValues", "GetMinMaxValues", "SetValueStep",
    "GetValueStep", "SetValue", "GetValue", "SetOrientation", "SetThumbTexture",
    "GetThumbTexture", "SetObeyStepOnDrag", "GetObjectType", "IsObjectType",
    "GetRegionParent", "SetVertexColor", "SetRotation", "GetRotation",
    "SetFromAlpha", "SetToAlpha", "SetDuration", "SetOrder", "SetStartDelay",
    "SetSmoothing", "SetToFinalAlpha", "Play", "Stop", "Pause", "Finish",
    "IsPlaying", "SetLooping", "GetDuration", "SetLoopCount", "IsDone",
    "SetScript", "SetShadowOffset", "SetAlpha",
}

MOCK.widgets = {}
local widgetCount = 0
local function newWidget(kind)
    local w = {}
    widgetCount = widgetCount + 1
    w.__kind = kind
    w.__name = nil
    w.__shown = true
    w.__enabled = true
    w.__parent = nil
    w.__children = {}
    w.__scripts = {}
    w.__methods = widgetMethods
    w.__text = ""
    w.__exists = true
    for _, m in ipairs(widgetMethods) do
        w[m] = function(self, ...) return nil end
    end
    w.GetObjectType = function(self) return self.__kind end
    w.IsEnabled = function(self) return self.__enabled end
    w.Enable = function(self) self.__enabled = true end
    w.Disable = function(self) self.__enabled = false end
    w.Show = function(self) self.__shown = true end
    w.Hide = function(self) self.__shown = false end
    w.IsShown = function(self) return self.__shown end
    w.IsVisible = function(self)
        local p = self.__parent
        while p do
            if p.__shown == false then return false end
            p = p.__parent
        end
        return self.__shown
    end
    w.GetName = function(self) return self.__name end
    w.SetName = function(self, n) self.__name = n end
    w.GetParent = function(self) return self.__parent end
    w.SetParent = function(self, p) self.__parent = p end
    w.SetParent = w.SetParent
    w.SetScript = function(self, script, fn) self.__scripts[script] = fn end
    w.GetScript = function(self, script) return self.__scripts[script] end
    w.HookScript = function(self, script, fn)
        local old = self.__scripts[script]
        self.__scripts[script] = function(...)
            if old then old(...) end
            return fn(...)
        end
    end
    w.CreateTexture = function(self, name, layer, template)
        local t = newWidget("Texture")
        t.__parent = self
        table.insert(self.__children, t)
        return t
    end
    w.CreateFontString = function(self, name, layer, template)
        local f = newWidget("FontString")
        f.__parent = self
        table.insert(self.__children, f)
        return f
    end
    w.SetAutoFocus = function() fail("SetAutoFocus") end
    w.SetScrollChild = function(self, child) self.__scrollChild = child end
    w.GetScrollChild = function(self) return self.__scrollChild end
    w.GetText = function(self) return self.__text end
    w.SetText = function(self, t) self.__text = t end
    -- texture e fontstring ricordano cio' che gli viene impostato, cosi' i test
    -- possono verificare il percorso dell'immagine e i colori
    w.SetTexture = function(self, a, b, c, d)
        -- SetTexture(nil) toglie la texture, come nel client vero
        if a == nil then
            self.__texture = nil
        elseif type(a) == "string" then
            self.__texture = a
        else
            self.__texture = { a, b, c, d }
        end
    end
    w.GetTexture = function(self) return self.__texture end
    w.SetTextColor = function(self, r, g, b, a)
        self.__textColor = { r, g, b, a }
    end
    w.GetTextColor = function(self)
        local c = self.__textColor or { 1, 1, 1, 1 }
        return c[1], c[2], c[3], c[4]
    end
    w.SetTexCoord = function(self, a, b, c, d)
        self.__texCoord = { a, b, c, d }
    end
    w.GetTexCoord = function(self)
        local t = self.__texCoord or { 0, 1, 0, 1 }
        return t[1], t[2], t[3], t[4]
    end
    w.SetPoint = function(self, point, relTo, relPoint, x, y)
        self.__points = self.__points or {}
        self.__points[#self.__points + 1] = { point = point, x = x or 0, y = y or 0 }
        self.__point = { point = point, x = x or 0, y = y or 0 }
        -- secondo SetPoint in un angolo diverso: teniamo il massimo offset
        if x and self.__offset then
            self.__offset = math.max(self.__offset, math.abs(x), math.abs(y or 0))
        else
            self.__offset = math.max(math.abs(x or 0), math.abs(y or 0))
        end
    end
    w.GetLeft = function(self) return self.__point and self.__point.x or 0 end
    w.GetRight = function(self) return self.__point and self.__point.x or 0 end
    w.GetTop = function(self) return self.__point and self.__point.y or 0 end
    w.GetBottom = function(self) return self.__point and self.__point.y or 0 end
    w.SetWidth = function(self, v) self.__width = v end
    w.SetHeight = function(self, v) self.__height = v end
    w.GetWidth = function(self) return self.__width end
    w.GetHeight = function(self) return self.__height end
    w.GetStringWidth = function(self) return #tostring(self.__text or "") * 6 end
    w.GetStringHeight = function(self) return 12 end
    function w:IsShown()
        return self.__shown
    end

    w.RegisterEvent = function(self, event)
        self.__events = self.__events or {}
        self.__events[event] = true
        MOCK.eventHandlers[event] = MOCK.eventHandlers[event] or {}
        table.insert(MOCK.eventHandlers[event], { frame = self })
    end
    w.UnregisterEvent = function(self, event)
        if self.__events then self.__events[event] = nil end
        local list = MOCK.eventHandlers[event]
        if list then
            for i = #list, 1, -1 do
                if list[i].frame == self then table.remove(list, i) end
            end
        end
    end
    w.UnregisterAllEvents = function(self)
        for k in pairs(self.__events or {}) do
            self.__events[k] = nil
            local list = MOCK.eventHandlers[k]
            if list then
                for i = #list, 1, -1 do
                    if list[i].frame == self then table.remove(list, i) end
                end
            end
        end
    end
    w.IsEventRegistered = function(self, event)
        return self.__events ~= nil and self.__events[event] == true
    end
    w.GetObjectType = function(self) return self.__kind end
    w.CreateAnimationGroup = function(self)
        local ag = newWidget("AnimationGroup")
        ag.__parent = self
        ag.CreateAnimation = function(self2, kind)
            local a = newWidget("Animation")
            a.__kind = kind or "Alpha"
            return a
        end
        return ag
    end
    -- SetBackdrop accetta una tabella (3.3.5): ok. SetBackdropColor ecc. ok.
    -- Metodi inesistenti -> errore esplicito
    for _, bad in ipairs(MOCK.ModernOnlyMethods) do
        w[bad] = function() fail(bad) end
    end
    table.insert(MOCK.widgets, w)
    return w
end

function CreateFrame(frameType, name, parent, template)
    local w = newWidget(frameType)
    w.__name = name
    w.__parent = parent
    if parent then table.insert(parent.__children or {}, w) end
    if template == "BackdropTemplate" then
        error("Template 'BackdropTemplate' inesistente in 3.3.5a", 2)
    end
    if MOCK.onFrameCreated then MOCK.onFrameCreated(w, frameType, name, template) end
    return w
end

UIParent = newWidget("Frame")
UIParent.__name = "UIParent"
WorldFrame = newWidget("Frame")
WorldFrame.__name = "WorldFrame"
Minimap = newWidget("Frame")
Minimap.__name = "Minimap"
Minimap.GetWidth = function() return 140 end
Minimap.GetHeight = function() return 140 end
Minimap.GetLeft = function() return 0 end
Minimap.GetTop = function() return 0 end
Minimap.GetCenter = function() return 70, -70 end
Minimap.SetSize = function() end

DEFAULT_CHAT_FRAME = {
    AddMessage = function(self, msg)
        table.insert(MOCK.chat, { text = msg, chatType = "CONSOLE" })
    end,
}
SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME
ChatFrame1 = DEFAULT_CHAT_FRAME

GameTooltip = newWidget("GameTooltip")
GameTooltip.__name = "GameTooltip"
GameTooltip.AddLine = function() end
GameTooltip.AddDoubleLine = function() end
GameTooltip.SetOwner = function() end
GameTooltip.ClearLines = function() end

function GetCursorPosition() return 0, 0 end
function GetMouseFocus() return nil end
function GetScreenWidth() return 1920 end
function GetScreenHeight() return 1080 end

-- ---------------------------------------------------------------- events
MOCK.eventFrames = {}
MOCK.eventHandlers = {}  -- event -> { {frame=...} }


function MOCK.systemEvent(_, text)
    MOCK.Fire("CHAT_MSG_SYSTEM", text, "", "", "", MOCK.player, "", 0, 0, "", 0, 0, nil, false, nil)
end

function MOCK.Fire(event, ...)
    local list = MOCK.eventHandlers[event]
    if not list then return end
    local snapshot = {}
    for i = 1, #list do snapshot[i] = list[i] end
    for i = 1, #snapshot do
        local h = snapshot[i]
        if h.frame.__events and h.frame.__events[event] then
            local fn = h.frame.__scripts["OnEvent"]
            if fn then
                local ok, err = pcall(fn, h.frame, event, ...)
                if not ok then
                    table.insert(MOCK.errors, { event = event, error = tostring(err) })
                    if MOCK.verbose then print("EVENT ERROR", event, err) end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------- SlashCmdList
SlashCmdList = {}
hash_SlashCmdList = {}
function MOCK.Slash(cmd)
    local name, rest = cmd:match("^(%S+)%s*(.*)$")
    local key = name:gsub("^/", ""):upper()
    local fn = SlashCmdList[key]
    if not fn then
        -- il client vero costruisce hash_SlashCmdList da SLASH_<TOKEN><N>
        fn = hash_SlashCmdList and hash_SlashCmdList["/" .. key]
    end
    if not fn then
        for token, handler in pairs(SlashCmdList) do
            local n = 1
            while _G["SLASH_" .. token .. n] do
                if _G["SLASH_" .. token .. n] == name then return (function()
                    local ok, err = pcall(handler, rest, nil)
                    if not ok then table.insert(MOCK.errors, { command = cmd, error = tostring(err) }) end
                    return ok, err
                end)() end
                n = n + 1
            end
        end
    end
    if not fn then return false end
    local ok, err = pcall(fn, rest, nil)
    if not ok then table.insert(MOCK.errors, { command = cmd, error = tostring(err) }) end
    return ok, err
end

-- ---------------------------------------------------------------- strings
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
YES = "Yes"
NO = "No"
OKAY = "Okay"
CANCEL = "Cancel"
ACCEPT = "Accept"
DECLINE = "Decline"
DONE = "Done"
CLOSE = "Close"
CONFIRM_DELETE = "Delete"
UNKNOWN = "Unknown"
NONE = "None"

-- ---------------------------------------------------------------- StaticPopup
StaticPopupDialogs = {}
StaticPopup_DisplayedFrames = {}
MOCK.popups = {}
function StaticPopup_Show(which, arg1, arg2, data)
    if not StaticPopupDialogs[which] then return nil end
    local dlg = { which = which, text_arg1 = arg1, text_arg2 = arg2, data = data }
    table.insert(MOCK.popups, dlg)
    return dlg
end
function StaticPopup_Hide(which)
    for i = #MOCK.popups, 1, -1 do
        if MOCK.popups[i].which == which then table.remove(MOCK.popups, i) end
    end
end

-- ---------------------------------------------------------------- UISpecialFrames
UISpecialFrames = {}

-- ---------------------------------------------------------------- dropdown
function UIDropDownMenu_Initialize() end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton() end
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_SetSelectedValue() end
function UIDropDownMenu_SetSelectedID() end
function UIDropDownMenu_SetText() end
function UIDropDownMenu_GetSelectedValue() return nil end
function InterfaceOptions_AddCategory() end
function InterfaceOptionsFrame_OpenToCategory() end
function InterfaceOptionsFrame_OpenToCategory() end
function GetNumLanguages() return 1 end
function ChatFrame_AddMessageEventFilter() end
function ChatFrame_OpenChat() end

function print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    table.insert(MOCK.chat, { text = table.concat(parts, " "), chatType = "PRINT" })
end

_G.__mock_ready = true
"""

    L.execute(prelude_src)

    # Passa i messaggi di SavedVariables al preludio
    msg_table = L.table()
    for i, m in enumerate(messages, start=1):
        msg_table[i] = m
    G["__mock_messages"] = msg_table

    st = L.table()
    st["player"] = state["player"]
    st["realm"] = state["realm"]
    G["__mock_state"] = st

    # Esegue il preludio per creare MOCK; poi lo re-inizializza con i messaggi
    L.execute(r"""
MOCK = _G.__mock
do
    local n = 1
    while true do
        local v = _G["__mock_messages"][n]
        if v == nil then break end
        MOCK.messages[n] = v
        n = n + 1
    end
    _G["__mock_messages"] = nil
    for k, v in pairs(_G["__mock_state"]) do MOCK.state[k] = v end
    MOCK.player = MOCK.state.player
    MOCK.realm = MOCK.state.realm
end
""")
    return L


def addon_folder(path: str) -> str:
    """Nome della cartella dell'addon: il client lo passa come primo argomento
    a OGNI file (`local ADDON_NAME, WGG = ...`). Si risale dal file fino alla
    cartella che contiene il .toc."""
    current = os.path.dirname(os.path.abspath(path))
    while True:
        if any(n.lower().endswith(".toc") for n in os.listdir(current)):
            return os.path.basename(current)
        parent = os.path.dirname(current)
        if parent == current:
            return os.path.basename(os.path.dirname(os.path.abspath(path)))
        current = parent


def load_file(L, path: str):
    """Carica un file .lua come fanno gli addon (ambiente globale).

    Il client chiama ogni file con `(addonName, addonTable)`: replichiamo il
    comportamento passando gli argomenti alla chunk, come fa il vero client.
    """
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        src = fh.read().replace("\r\n", "\n").replace("\r", "\n")
    name = "@" + path
    loader = L.eval("function(src, name) return assert(loadstring(src, name)) end")
    chunk = loader(src, name)
    chunk(addon_folder(path), L.globals()["WoWGoldGambler"])
