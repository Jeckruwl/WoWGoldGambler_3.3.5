--[[----------------------------------------------------------------------------
    WoWGoldGambler - Interaction panel

    Pannello di aiuto / controllo rapido (lista comandi, stato canali).
    Su 3.3.5a usa solo frame + FontString nativi.
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local Wd = WGG.Widgets
local colors = Wd.colors

local inspect = {}
WGG.inspect = inspect

function WGG:InitInspect()
    if inspect.frame then return inspect.frame end

    local frame = CreateFrame("Frame", "WoWGoldGamblerInspect", UIParent)
    frame:SetWidth(340)
    frame:SetHeight(300)
    frame:SetPoint("LEFT", (WGG.ui and WGG.ui.frame) or UIParent, "RIGHT", -10, 0)
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    Wd:ApplyBackground(frame, colors.bg)
    Wd:ApplyBorder(frame, colors.gold)

    local title = Wd:CreateText(frame, L("UI_HELP"), "GameFontNormal", colors.gold)
    title:SetPoint("TOPLEFT", 12, -10)

    local text = Wd:CreateText(frame, table.concat({
        "Dealer flow:",
        "1) pick mode/wager/channel",
        "2) Start Game",
        "3) players type 1 in chat",
        "4) Start Rolling",
        "5) players /roll when asked",
        "",
        "Poker chat commands:",
        "call / check / fold",
        "raise <amount> / allin",
        "",
        "Useful slash commands:",
        "/wgg show|hide|stats|records",
        "/wgg ban <name> / unban <name>",
        "/wgg resetstats",
    }, "\n"), "GameFontNormalSmall", colors.white)
    text:SetPoint("TOPLEFT", 12, -30)
    text:SetWidth(310)
    text:SetJustifyH("LEFT")

    local close = Wd:CreateButton(frame, "Close", 80, 20)
    close:SetPoint("BOTTOMRIGHT", -10, 10)
    close:SetScript("OnClick", function() frame:Hide() end)

    inspect.frame = frame
    return frame
end

function WGG:ToggleInspect()
    self:InitInspect()
    if inspect.frame:IsShown() then
        inspect.frame:Hide()
    else
        inspect.frame:Show()
    end
end
