--[[----------------------------------------------------------------------------
    WoWGoldGambler - Widgets

    Piccolo toolkit per costruire la UI. Su 3.3.5a NON esistono
    BackdropTemplate, SetColorTexture, CreateLine.
    Quindi:
      * il pannello usa le texture native del client (UI-Tooltip-Border,
        UI-DialogBox-Background) applicate come texture di sfondo / bordo
      * le linee sono texture 1px colorate con SetTexture(r,g,b,a)
      * i testi usano le font object native (GameFontNormal, GameFontHighlight...)
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local W = {}
WGG.Widgets = W

local L = WGG.L

W.colors = {
    bg = { 0.05, 0.05, 0.07, 0.90 },
    panel = { 0.09, 0.09, 0.11, 0.95 },
    border = { 0.35, 0.30, 0.15, 1 },
    gold = { 1.0, 0.82, 0.0 },
    green = { 0.30, 1.0, 0.30 },
    red = { 1.0, 0.25, 0.25 },
    yellow = { 1.0, 0.82, 0.0 },
    white = { 1, 1, 1 },
    gray = { 0.6, 0.6, 0.6 },
    dim = { 0.45, 0.45, 0.45 },
    blue = { 0.55, 0.75, 1.0 },
}

local BACKDROP_TEXTURE = "Interface\\DialogFrame\\UI-DialogBox-Background"
local BORDER_TEXTURE = "Interface\\Tooltips\\UI-Tooltip-Border"
local BUTTON_UP = "Interface\\Buttons\\UI-Panel-Button-Up"
local BUTTON_DOWN = "Interface\\Buttons\\UI-Panel-Button-Down"
local BUTTON_HIGHLIGHT = "Interface\\Buttons\\UI-Panel-Button-Highlight"

--- Applica uno sfondo tex-based (niente SetBackdrop: non esiste senza
--- BackdropTemplate su 3.3.5a... in realta' SetBackdrop esiste ma i frame
--- creati con CreateFrame senza template NON hanno il mixin backdrop:
--- qui usiamo sempre texture esplicite per essere sicuri).
function W:ApplyBackground(frame, color)
    color = color or W.colors.bg
    if not frame.bg then
        frame.bg = frame:CreateTexture(nil, "BACKGROUND")
        frame.bg:SetAllPoints(frame)
        frame.bg:SetTexture(BACKDROP_TEXTURE)
    end
    frame.bg:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    return frame.bg
end

--- Aggiunge un bordo sottile di 1px formato da 4 texture.
--- Su 3.3.5a le texture piatte si ottengono con SetTexture(r,g,b,a).
function W:ApplyBorder(frame, color, size)
    color = color or W.colors.border
    size = size or 1
    if frame.__borders then return frame.__borders end
    local r, g, b, a = color[1], color[2], color[3], color[4] or 1
    local borders = {}
    local function bar(anchorA, pointA, anchorB, pointB, width, height)
        local texture = frame:CreateTexture(nil, "BORDER")
        texture:SetTexture(r, g, b, a)
        texture:SetPoint(pointA, frame, pointA, 0, 0)
        texture:SetPoint(pointB, frame, pointB, 0, 0)
        if width then texture:SetWidth(width) end
        if height then texture:SetHeight(height) end
        borders[#borders + 1] = texture
        return texture
    end
    bar(nil, "TOPLEFT", nil, "TOPRIGHT", nil, size)
    bar(nil, "BOTTOMLEFT", nil, "BOTTOMRIGHT", nil, size)
    bar(nil, "TOPLEFT", nil, "BOTTOMLEFT", size, nil)
    bar(nil, "TOPRIGHT", nil, "BOTTOMRIGHT", size, nil)
    frame.__borders = borders
    return borders
end

function W:SetBorderColor(frame, color)
    if not frame.__borders then return end
    local r, g, b, a = color[1], color[2], color[3], color[4] or 1
    for _, texture in ipairs(frame.__borders) do
        texture:SetTexture(r, g, b, a)
    end
end

--- Linea orizzontale o verticale 1px.
function W:CreateLine(parent, orientation, color)
    color = color or W.colors.border
    local line = parent:CreateTexture(nil, "ARTWORK")
    if orientation == "vertical" then
        line:SetWidth(1)
        line:SetPoint("TOP")
        line:SetPoint("BOTTOM")
    else
        line:SetHeight(1)
        line:SetPoint("LEFT")
        line:SetPoint("RIGHT")
    end
    line:SetTexture(color[1], color[2], color[3], color[4] or 1)
    return line
end

--- Font string con font object nativo.
function W:CreateText(parent, text, fontObject, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontNormal")
    fs:SetText(text or "")
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    return fs
end

--- Etichetta in stile "GameFontNormalSmall" con clipping.
function W:CreateLabel(parent, text, color)
    local fs = W:CreateText(parent, text, "GameFontNormalSmall", color or W.colors.white)
    return fs
end

-- ---------------------------------------------------------------------------
-- Pannello con sfondo e bordo
-- ---------------------------------------------------------------------------

function W:CreatePanel(parent, width, height)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetWidth(width or 400)
    frame:SetHeight(height or 300)
    W:ApplyBackground(frame)
    W:ApplyBorder(frame)
    return frame
end

-- ---------------------------------------------------------------------------
-- Bottoni: usando i template nativi (UIPanelButtonTemplate esiste in 3.3.5)
-- ---------------------------------------------------------------------------

--- Crea un bottone nativo (UIPanelButtonTemplate). Ritorna frame + metodo per
--- cambiare il testo, con fallback se il template non e' disponibile.
function W:CreateButton(parent, text, width, height, template)
    local button
    local ok = pcall(function()
        button = CreateFrame("Button", nil, parent, template or "UIPanelButtonTemplate")
    end)
    if not ok or not button then
        button = CreateFrame("Button", nil, parent)
        local up = button:CreateTexture(nil, "BACKGROUND")
        up:SetTexture(BUTTON_UP)
        up:SetAllPoints(button)
        button.up = up
        -- SetNormalTexture vuole una texture, non un metodo sul frame
        if button.SetNormalTexture then pcall(button.SetNormalTexture, button, up) end
    end
    button:SetWidth(width or 120)
    button:SetHeight(height or 22)
    if button.SetText then
        button:SetText(text or "")
    else
        button.label = W:CreateText(button, text, "GameFontNormal")
        button.label:SetPoint("CENTER", 0, 0)
    end
    return button
end

--- Cambia il testo di un bottone creato con CreateButton.
function W:SetButtonText(button, text)
    if not button then return end
    if button.SetText then
        button:SetText(text)
    elseif button.label then
        button.label:SetText(text)
    end
end

function W:GetButtonText(button)
    if not button then return "" end
    if button.GetText then
        local ok, text = pcall(button.GetText, button)
        if ok and text ~= nil then return text end
    end
    if button.label then return button.label:GetText() or "" end
    return ""
end

-- ---------------------------------------------------------------------------
-- Campi testo numerici
-- ---------------------------------------------------------------------------

function W:CreateEditBox(parent, width, height, numeric, maxLetters)
    local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    editBox:SetWidth(width or 100)
    editBox:SetHeight(height or 20)
    editBox:SetMaxLetters(maxLetters or 12)
    editBox:SetNumeric(numeric and true or false)
    editBox:SetJustifyH("CENTER")
    return editBox
end

-- ---------------------------------------------------------------------------
-- Barre/etichette di stato colorate
-- ---------------------------------------------------------------------------

function W:ColorText(text, color)
    if not color then return tostring(text) end
    return string.format("|cff%02x%02x%02x%s|r",
        math.floor(color[1] * 255), math.floor(color[2] * 255), math.floor(color[3] * 255), tostring(text))
end

W.goldText = function(value)
    return W:ColorText(WGG.Util.formatNumber(value) .. "g", W.colors.gold)
end

-- ---------------------------------------------------------------------------
-- Icona sul minimappa (sostituisce LibDBIcon, incompatibile con 3.3.5)
-- ---------------------------------------------------------------------------

--- Crea un bottone circolare sul minimappa in stile 3.3.5a.
--- Nota: niente CreateAnimationGroup per l'icona — esiste dal 3.1.0 ma non
--- serve qui, e il drag deve restare compatibile con il client WotLK.
function W:CreateMinimapButton(onClick)
    local button = CreateFrame("Button", "WoWGoldGamblerMinimapButton", Minimap)
    button:SetWidth(32)
    button:SetHeight(32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\inv_misc_coin_17")
    icon:SetWidth(20)
    icon:SetHeight(20)
    icon:SetPoint("CENTER", 0, 0)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(54)
    border:SetHeight(54)
    border:SetPoint("TOPLEFT", 0, 0)

    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    button:SetScript("OnClick", function(self, mouseButton)
        if onClick then onClick(self, mouseButton) end
    end)

    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            x, y = x / scale, y / scale
            local mx, my = Minimap:GetCenter()
            -- math.atan2 non esiste in Lua 5.1: usiamo atan + correzione
            -- del quadrante, esattamente come fa il resto dell'addon.
            local dx, dy = x - mx, y - my
            local angle
            if dx == 0 then
                angle = dy >= 0 and math.pi / 2 or -math.pi / 2
            else
                angle = math.atan(dy / dx)
                if dx < 0 then
                    angle = angle + math.pi
                end
            end
            local radius = 80
            self:ClearAllPoints()
            self:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
            self.angle = angle
            -- salva la posizione per il prossimo login
            if WGG.db then
                WGG.db.minimap = WGG.db.minimap or {}
                WGG.db.minimap.angle = angle
            end
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("WoWGoldGambler")
        GameTooltip:AddLine("Click: open the menu", 1, 1, 1)
        GameTooltip:AddLine("Drag: move the icon", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- posizione iniziale: se l'utente ha gia' trascinato l'icona, ripristinala
    local saved = WGG.db and WGG.db.minimap
    if saved and saved.angle then
        button:SetPoint("CENTER", Minimap, "CENTER",
            math.cos(saved.angle) * 80, math.sin(saved.angle) * 80)
        button.angle = saved.angle
    else
        local angle = math.rad(45)
        button:SetPoint("CENTER", Minimap, "CENTER",
            math.cos(angle) * 80, math.sin(angle) * 80)
        button.angle = angle
    end
    return button
end
