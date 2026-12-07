--[[----------------------------------------------------------------------------
    WoWGoldGambler - Finestra principale

    UI completamente in Lua per 3.3.5a:
      * pannello sinistro: stato, giocatori, comandi
      * pannello destro: opzioni e log
      * riga extra per il poker (fiches, pulsanti d'azione)
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local U = WGG.Util
local C = WGG.Chat
local Wd = WGG.Widgets
local colors = Wd.colors

WGG.ui = WGG.ui or {}

local ui = WGG.ui

-- ---------------------------------------------------------------------------
-- Costruzione
-- ---------------------------------------------------------------------------

--- Crea la finestra principale. Idempotente: chiamarla due volte non duplica.
function WGG:InitUI()
    if ui.frame then return ui.frame end

    local frame = CreateFrame("Frame", "WoWGoldGamblerFrame", UIParent)
    frame:SetWidth(620)
    frame:SetHeight(430)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    Wd:ApplyBackground(frame, colors.bg)
    Wd:ApplyBorder(frame, colors.gold)

    -- titolo
    local title = Wd:CreateText(frame, L("UI_TITLE") .. " " .. WGG.version, "GameFontNormalLarge", colors.gold)
    title:SetPoint("TOPLEFT", 14, -10)

    local status = Wd:CreateText(frame, "", "GameFontNormalSmall", colors.white)
    status:SetPoint("TOPLEFT", 16, -32)
    ui.statusText = status

    local modeText = Wd:CreateText(frame, "", "GameFontNormalSmall", colors.yellow)
    modeText:SetPoint("TOPLEFT", 16, -48)
    ui.modeText = modeText

    ui:BuildOptionsPanel(frame)
    ui:BuildPlayersPanel(frame)
    ui:BuildActionPanel(frame)
    ui:BuildPokerPanel(frame)
    ui:BuildLogPanel(frame)
    ui:BuildBottomBar(frame)

    -- chiusura con ESC
    if UISpecialFrames then
        tinsert(UISpecialFrames, "WoWGoldGamblerFrame")
    end

    ui.frame = frame

    -- icona minimappa
    ui.minimapButton = Wd:CreateMinimapButton(function()
        WGG:Toggle()
    end)

    WGG:RefreshUI()
    return frame
end

function WGG.ui:BuildOptionsPanel(frame)
    local panel = Wd:CreatePanel(frame, 285, 130)
    panel:SetPoint("TOPLEFT", 14, -68)
    self.optionsPanel = panel

    local wagerLabel = Wd:CreateText(panel, L("UI_WAGER_LABEL"), "GameFontNormalSmall", colors.gray)
    wagerLabel:SetPoint("TOPLEFT", 8, -8)

    local wagerBox = Wd:CreateEditBox(panel, 90, 20, true, 12)
    wagerBox:SetPoint("TOPLEFT", 8, -24)
    wagerBox:SetScript("OnEnterPressed", function(self)
        WGG:SetWager(self:GetText())
        self:ClearFocus()
    end)
    wagerBox:SetScript("OnEditFocusLost", function(self)
        WGG:SetWager(self:GetText())
    end)
    self.wagerBox = wagerBox

    -- canale
    local channelLabel = Wd:CreateText(panel, L("OPT_CHANNEL"), "GameFontNormalSmall", colors.gray)
    channelLabel:SetPoint("TOPLEFT", 120, -8)

    local channel = Wd:CreateText(panel, "", "GameFontHighlightSmall", colors.white)
    channel:SetPoint("TOPLEFT", 120, -26)
    self.channelText = channel

    self.channelLeft = Wd:CreateButton(panel, "<", 24, 20)
    self.channelLeft:SetPoint("TOPLEFT", 200, -22)
    self.channelLeft:SetScript("OnClick", function() WGG:CycleChannel(-1) end)

    self.channelRight = Wd:CreateButton(panel, ">", 24, 20)
    self.channelRight:SetPoint("TOPLEFT", 226, -22)
    self.channelRight:SetScript("OnClick", function() WGG:CycleChannel(1) end)

    -- modalita'
    local modeLabel = Wd:CreateText(panel, L("OPT_MODE"), "GameFontNormalSmall", colors.gray)
    modeLabel:SetPoint("TOPLEFT", 8, -56)

    local mode = Wd:CreateText(panel, "", "GameFontHighlightSmall", colors.yellow)
    mode:SetPoint("TOPLEFT", 8, -74)
    self.modeBoxText = mode

    self.modeLeft = Wd:CreateButton(panel, "<", 24, 20)
    self.modeLeft:SetPoint("TOPLEFT", 150, -70)
    self.modeLeft:SetScript("OnClick", function() WGG:CycleMode(-1) end)

    self.modeRight = Wd:CreateButton(panel, ">", 24, 20)
    self.modeRight:SetPoint("TOPLEFT", 176, -70)
    self.modeRight:SetScript("OnClick", function() WGG:CycleMode(1) end)

    -- taglio del banco
    local houseLabel = Wd:CreateText(panel, L("OPT_HOUSE"), "GameFontNormalSmall", colors.gray)
    houseLabel:SetPoint("TOPLEFT", 8, -100)

    local houseBox = Wd:CreateEditBox(panel, 40, 18, true, 3)
    houseBox:SetPoint("TOPLEFT", 90, -97)
    houseBox:SetScript("OnEnterPressed", function(self)
        WGG:SetHouseCut(self:GetText())
        self:ClearFocus()
    end)
    houseBox:SetScript("OnEditFocusLost", function(self)
        WGG:SetHouseCut(self:GetText())
    end)
    self.houseBox = houseBox

    local percent = Wd:CreateText(panel, "%", "GameFontNormalSmall", colors.gray)
    percent:SetPoint("LEFT", houseBox, "RIGHT", 4, 0)

    self.debugButton = Wd:CreateButton(panel, L("OPT_DEBUG"), 80, 18)
    self.debugButton:SetPoint("TOPLEFT", 130, -97)
    self.debugButton:SetScript("OnClick", function()
        WGG.db.game.debug = not WGG.db.game.debug
        WGG:Print("Test mode " .. (WGG.db.game.debug and "ON" or "OFF"))
        WGG:RefreshUI()
    end)
end

function WGG.ui:BuildPlayersPanel(frame)
    local panel = Wd:CreatePanel(frame, 285, 130)
    panel:SetPoint("TOPLEFT", 14, -205)
    self.playersPanel = panel

    local header = Wd:CreateText(panel, L("UI_PLAYERS"), "GameFontNormalSmall", colors.gold)
    header:SetPoint("TOPLEFT", 8, -8)

    local scroll = CreateFrame("ScrollFrame", "WoWGoldGamblerPlayerScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -24)
    scroll:SetWidth(255)
    scroll:SetHeight(96)

    -- il contenuto deve essere PIU' ALTO del frame per far scorrere la barra
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(240)
    content:SetHeight(16)
    scroll:SetScrollChild(content)
    self.playerScroll = scroll
    self.playerContent = content
    self.playerRows = {}
end

function WGG.ui:BuildActionPanel(frame)
    local panel = Wd:CreatePanel(frame, 290, 190)
    panel:SetPoint("TOPLEFT", 310, -68)
    self.actionPanel = panel
    self.buttons = self.buttons or {}

    local function button(text, x, y, width, onClick)
        local button = Wd:CreateButton(panel, text, width or 88, 22)
        button:SetPoint("TOPLEFT", x, y)
        button:SetScript("OnClick", onClick)
        WGG.ui.buttons[text] = button
        return button
    end

    self.startButton = button(L("UI_START"), 8, -8, 130, function() WGG:StartGame() end)
    self.joinButton = button(L("UI_JOIN"), 144, -8, 130, function() WGG:JoinButton() end)
    self.lastCallButton = button(L("UI_LAST_CALL"), 8, -38, 130, function() WGG:LastCall() end)
    self.startRollsButton = button(L("UI_START_ROLLS"), 144, -38, 130, function() WGG:StartRolls() end)
    self.rollButton = button(L("UI_ROLL_FOR_ME"), 8, -68, 130, function() WGG:RollForMe() end)
    self.cancelButton = button(L("UI_CANCEL"), 144, -68, 130, function() WGG:CancelGame() end)
    self.helpButton = button(L("UI_HELP"), 8, -98, 130, function() WGG:PrintHelp() end)
    self.optionsButton = button(L("OPT_TITLE"), 144, -98, 130, function() WGG:PrintOptions() end)
    self.minimapButton = button("Minimap", 8, -128, 130, function() WGG:ToggleMinimap() end)
    self.closeButton = button("Close", 144, -128, 130, function() WGG:Hide() end)
end

function WGG.ui:BuildPokerPanel(frame)
    local panel = Wd:CreatePanel(frame, 290, 104)
    panel:SetPoint("TOPLEFT", 310, -265)
    panel:Hide()
    self.pokerPanel = panel

    local chips = Wd:CreateText(panel, "", "GameFontNormalSmall", colors.gold)
    chips:SetPoint("TOPLEFT", 8, -6)
    self.chipsText = chips

    local pot = Wd:CreateText(panel, "", "GameFontNormalSmall", colors.white)
    pot:SetPoint("TOPLEFT", 8, -22)
    self.potText = pot

    local yourTurn = Wd:CreateText(panel, "", "GameFontNormalSmall", colors.green)
    yourTurn:SetPoint("TOPLEFT", 8, -38)
    self.turnText = yourTurn

    local function actionButton(text, x, y, onClick)
        local button = Wd:CreateButton(panel, text, 62, 20)
        button:SetPoint("TOPLEFT", x, y)
        button:SetScript("OnClick", onClick)
        WGG.ui.buttons[text] = button
        return button
    end

    self.foldButton = actionButton(L("UI_POKER_FOLD"), 8, -56, function() WGG:PokerAction("fold") end)
    self.checkButton = actionButton(L("UI_POKER_CHECK"), 74, -56, function() WGG:PokerAction("check") end)
    self.callButton = actionButton(L("UI_POKER_CALL"), 140, -56, function() WGG:PokerAction("call") end)
    self.allinButton = actionButton(L("UI_POKER_ALLIN"), 206, -56, function() WGG:PokerAction("allin") end)
    self.raiseButton = actionButton(L("UI_POKER_RAISE"), 8, -78, function() WGG:PokerActionFromBox() end)

    self.raiseBox = Wd:CreateEditBox(panel, 60, 18, true, 7)
    self.raiseBox:SetPoint("TOPLEFT", 74, -79)
    self.raiseBox:SetScript("OnEnterPressed", function(self)
        WGG:PokerAction("raise", self:GetText())
        self:ClearFocus()
    end)

    self.nextHandButton = actionButton(L("UI_POKER_NEXT"), 140, -78, function() WGG:PokerNextHand() end)
end

function WGG.ui:BuildLogPanel(frame)
    local panel = Wd:CreatePanel(frame, 606, 100)
    panel:SetPoint("BOTTOM", frame, "BOTTOM", 0, 8)
    self.logPanel = panel

    local header = Wd:CreateText(panel, L("UI_SESSION"), "GameFontNormalSmall", colors.gold)
    header:SetPoint("TOPLEFT", 8, -6)

    local scroll = CreateFrame("ScrollFrame", "WoWGoldGamblerLogScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -20)
    scroll:SetWidth(570)
    scroll:SetHeight(72)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(560)
    content:SetHeight(16)
    scroll:SetScrollChild(content)
    self.logScroll = scroll
    self.logContent = content
    self.logText = Wd:CreateText(content, "", "GameFontNormalSmall", colors.white)
    self.logText:SetPoint("TOPLEFT", 0, 0)
    self.logText:SetWidth(556)
    self.logText:SetJustifyH("LEFT")
end

function WGG.ui:BuildBottomBar(frame)
    local hint = Wd:CreateText(frame, "/wgg help for the command list", "GameFontNormalSmall", colors.dim)
    hint:SetPoint("BOTTOMLEFT", 16, 112)
    self.hintText = hint
end

-- ---------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------

function WGG:RefreshUI()
    if not ui or not ui.frame then return end

    local session = self.session
    local state = session.state

    local stateText
    if state == self.STATE.IDLE then
        stateText = Wd:ColorText(L("STATE_IDLE"), colors.gray)
    elseif state == self.STATE.REGISTER then
        stateText = Wd:ColorText(L("STATE_REGISTER"), colors.green)
    else
        stateText = Wd:ColorText(L("STATE_ROLLING"), colors.yellow)
    end
    ui.statusText:SetText(L("UI_STATUS") .. ": " .. stateText .. "   " .. #session.players .. " " .. L("UI_PLAYERS") .. " " .. (self.isTestMode and "|cffff2020" .. L("UI_DEBUG_ON") .. "|r" or ""))

    local modeName = state == self.STATE.IDLE and self.db.game.mode or session.modeName
    ui.modeText:SetText(L("UI_MODE") .. ": " .. Wd:ColorText(modeName, colors.yellow) .. "   " .. L("UI_WAGER_LABEL") .. ": " .. Wd.goldText(self.db.game.wager))

    -- opzioni
    if ui.wagerBox and ui.wagerBox:GetText() ~= tostring(self.db.game.wager) then
        ui.wagerBox:SetText(tostring(self.db.game.wager))
    end
    ui.channelText:SetText(self.db.game.chatChannel)
    ui.modeBoxText:SetText(modeName)
    if ui.houseBox and ui.houseBox:GetText() ~= tostring(self.db.game.houseCut) then
        ui.houseBox:SetText(tostring(self.db.game.houseCut))
    end
    Wd:SetButtonText(ui.debugButton, (self.db.game.debug and "|cff20ff20" or "|cff808080") .. L("OPT_DEBUG") .. "|r")

    self:RefreshPlayerList()

    -- abilitazione bottoni
    local idle = state == self.STATE.IDLE
    self:EnableButton(ui.startButton, idle)
    self:EnableButton(ui.joinButton, state ~= self.STATE.IDLE or true)
    self:EnableButton(ui.lastCallButton, state == self.STATE.REGISTER)
    self:EnableButton(ui.startRollsButton, state == self.STATE.REGISTER)
    self:EnableButton(ui.rollButton, state == self.STATE.ROLLING)
    self:EnableButton(ui.cancelButton, not idle)
    self:EnableButton(ui.modeLeft, idle)
    self:EnableButton(ui.modeRight, idle)
    self:EnableButton(ui.channelLeft, idle)
    self:EnableButton(ui.channelRight, idle)

    Wd:SetButtonText(ui.joinButton, self:IsDealerJoined() and L("UI_LEAVE") or L("UI_JOIN"))

    -- pannello poker
    local isPoker = (state ~= self.STATE.IDLE and session.modeName == "POKER")
    if isPoker and WGG.PokerRefreshUI then
        ui.pokerPanel:Show()
        WGG:PokerRefreshUI()
    else
        ui.pokerPanel:Hide()
    end

    -- visualizzatore delle carte (finestra separata, solo in poker)
    if WGG.RefreshCardPanel then
        WGG:RefreshCardPanel(true)
    end

    -- log
    local history = WGG.Chat.history
    local lines = {}
    for i = math.max(1, #history - 40), #history do
        lines[#lines + 1] = history[i]
    end
    ui.logText:SetText(table.concat(lines, "\n"))
    if ui.logContent then
        ui.logContent:SetHeight(math.max(16, #lines * 12 + 4))
    end
    if ui.logScroll and ui.logScroll.SetVerticalScroll then
        -- vai in fondo al log (dopo che il frame ha ricalcolato il range)
        local range = ui.logScroll.GetVerticalScrollRange and ui.logScroll:GetVerticalScrollRange() or 0
        ui.logScroll:SetVerticalScroll(range)
    end
end

function WGG:EnableButton(button, enabled)
    if not button then return end
    if enabled then
        button:Enable()
        if button:GetObjectType() == "Button" then
            local label = button.label or button
            if not button.SetText then
                label:SetTextColor(1, 0.82, 0)
            end
        end
    else
        button:Disable()
    end
end

function WGG:RefreshPlayerList()
    if not ui.playerContent then return end
    for _, row in ipairs(ui.playerRows) do
        row:Hide()
    end
    local rows = ui.playerRows
    local session = self.session

    while #rows < #session.players do
        local index = #rows + 1
        local row = CreateFrame("Frame", nil, ui.playerContent)
        row:SetWidth(240)
        row:SetHeight(16)
        row:SetPoint("TOPLEFT", 0, -(index - 1) * 16)
        row.label = Wd:CreateText(row, "", "GameFontNormalSmall", colors.white)
        row.label:SetPoint("TOPLEFT", 0, 0)
        row.status = Wd:CreateText(row, "", "GameFontNormalSmall", colors.green)
        row.status:SetPoint("TOPRIGHT", 0, 0)
        row.status:SetJustifyH("RIGHT")
        rows[index] = row
    end

    if #session.players == 0 then
        if not ui.noPlayers then
            ui.noPlayers = Wd:CreateText(ui.playerContent, L("UI_NO_PLAYERS"), "GameFontNormalSmall", colors.dim)
            ui.noPlayers:SetPoint("TOPLEFT", 0, 0)
        end
        ui.noPlayers:Show()
        return
    end
    if ui.noPlayers then ui.noPlayers:Hide() end

    ui.playerContent:SetHeight(math.max(16, #session.players * 16))

    for index, player in ipairs(session.players) do
        local row = rows[index]
        row:Show()
        local name = player.name
        local isDealer = self:IsDealer(name)
        row.label:SetText((isDealer and "|cffffd200" or "|cffffffff") .. name .. "|r")

        local statusText = L("UI_WAITING")
        local color = colors.gray
        if player.roll ~= nil then
            statusText = tostring(player.roll)
            color = colors.green
        elseif player.folded then
            statusText = "fold"
            color = colors.red
        elseif player.chips then
            statusText = Wd:ColorText(U.formatNumber(player.chips) .. "g", colors.gold)
            color = colors.gold
        elseif player.rollTotal ~= nil then
            statusText = U.formatNumber(player.rollTotal) .. "g"
            color = colors.yellow
        end
        if player.responded then
            statusText = L("UI_READY")
            color = colors.green
        end
        row.status:SetText(Wd:ColorText(statusText, color))
    end
end

-- ---------------------------------------------------------------------------
-- Azioni UI
-- ---------------------------------------------------------------------------

function WGG:IsDealerJoined()
    return self:FindPlayer(self.session.dealer) ~= nil
end

function WGG:JoinButton()
    if self.session.state == self.STATE.IDLE then
        self:Print("Start a game first.")
        return
    end
    if self:IsDealerJoined() then
        WGG.Chat:Send("-1")
    else
        WGG.Chat:Send("1")
    end
end

function WGG:LastCall()
    WGG.Chat:Send(L("MSG_LAST_CALL"))
end

function WGG:RollForMe()
    local mode = self.session.modeName
    local modeData = self.session.modeData
    if mode == "POKER" then
        self:Print("In Poker the addon deals cards, no /roll needed.")
        return
    end

    local minValue = 1
    local maxValue = self.db.game.wager
    if mode == "COINFLIP" then
        maxValue = 2
    elseif mode == "CHICKEN" then
        maxValue = modeData.currentRoll or self.db.game.wager
    elseif mode == "PRICE IS RIGHT" then
        maxValue = self.db.game.wager
    elseif mode == "1v1 DEATH ROLL" then
        maxValue = modeData.currentRoll or self.db.game.wager
    elseif mode == "LOTTERY" then
        minValue = #self.session.players > 0 and 1 or 1
        maxValue = math.max(#self.session.players, 1)
    elseif mode == "CLASSIC" then
        maxValue = self.db.game.wager
    end
    WGG.Chat:Roll(minValue, maxValue)
end

function WGG:PokerActionFromBox()
    local value = ui.raiseBox and ui.raiseBox:GetText() or ""
    WGG:PokerAction("raise", value)
end

function WGG:PrintHelp()
    self:Print(table.concat({
        "1 = join, -1 = leave (in chat)",
        "Dealer: Start Game -> Start Rolling",
        "Poker: in chat type call / raise <n> / check / fold",
        "Slash commands: /wgg help",
    }, "\n"))
end

function WGG:PrintOptions()
    self:Print("Mode: " .. self.db.game.mode .. " | Wager: " .. U.formatNumber(self.db.game.wager) ..
        " | Channel: " .. self.db.game.chatChannel .. " | House: " .. self.db.game.houseCut .. "%" ..
        " | Realm filter: " .. (self.db.game.realmFilter and "ON" or "OFF"))
end

-- ---------------------------------------------------------------------------
-- Show / Hide / Toggle
-- ---------------------------------------------------------------------------

--- Su 3.3.5a non c'e' AceConfig: le opzioni sono i controlli del pannello
--- in alto a sinistra della finestra principale.
function WGG:ShowOptions()
    self:Show()
    if ui.wagerBox then
        ui.wagerBox:SetFocus()
        ui.wagerBox:HighlightText()
    end
end

function WGG:Show()
    self:InitUI()
    ui.frame:Show()
    if self.InitCardPanel then self:InitCardPanel() end
    self:RefreshUI()
end

function WGG:Hide()
    if ui.frame then ui.frame:Hide() end
end

function WGG:Toggle()
    if ui.frame and ui.frame:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

function WGG:ToggleMinimap()
    self.db.minimap.hide = not self.db.minimap.hide
    if ui.minimapButton then
        if self.db.minimap.hide then
            ui.minimapButton:Hide()
        else
            ui.minimapButton:Show()
        end
    end
end

-- ---------------------------------------------------------------------------
-- Cambio opzioni
-- ---------------------------------------------------------------------------

function WGG:SetWager(text)
    local value = tonumber(text)
    if value and value > 0 then
        self.db.game.wager = math.floor(value)
        self:SaveDB()
    end
    self:RefreshUI()
end

function WGG:SetHouseCut(text)
    local value = tonumber(text)
    if value then
        self.db.game.houseCut = U.clamp(math.floor(value), 0, 100)
        self:SaveDB()
    end
    self:RefreshUI()
end

function WGG:CycleMode(direction)
    if self.session.state ~= self.STATE.IDLE then return end
    local current = self.db.game.mode
    local index = 1
    for i, mode in ipairs(self.modes) do
        if mode == current then index = i end
    end
    index = index + (direction or 1)
    if index < 1 then index = #self.modes end
    if index > #self.modes then index = 1 end
    self.db.game.mode = self.modes[index]
    self.session.modeName = self.db.game.mode
    self:SaveDB()
    self:RefreshUI()
end

function WGG:CycleChannel(direction)
    if self.session.state ~= self.STATE.IDLE then return end
    local current = self.db.game.chatChannel
    local index = 1
    for i, channel in ipairs(self.channels) do
        if channel == current then index = i end
    end
    index = index + (direction or 1)
    if index < 1 then index = #self.channels end
    if index > #self.channels then index = 1 end
    self.db.game.chatChannel = self.channels[index]
    self:SaveDB()
    self:RefreshUI()
end

-- ---------------------------------------------------------------------------
-- Log live
-- ---------------------------------------------------------------------------

function WGG:OnLogUpdated(_, line)
    if not ui.frame or not ui.frame:IsShown() then return end
    self:RefreshUI()
end

-- ---------------------------------------------------------------------------
-- Pannello Poker: aggiornamento e azioni
-- ---------------------------------------------------------------------------

--- Aggiorna le informazioni del tavolo nel pannello poker (fiche, piatto,
--- turno) e abilita/disabilita i pulsanti di azione.
function WGG:PokerRefreshUI()
    if not ui or not ui.pokerPanel then return end
    local data = self.session and self.session.modeData
    if not data then return end

    local me = self:FindPlayer(self.session.dealer)
    if me then
        ui.chipsText:SetText(L("UI_POKER_CHIPS") .. ": " .. Wd.goldText(me.chips or 0))
    else
        ui.chipsText:SetText(L("UI_POKER_CHIPS") .. ": -")
    end
    ui.potText:SetText(L("UI_POKER_POT") .. ": " .. Wd.goldText(data.pot or 0))

    local myTurn = data.myTurn and data.awaiting and true or false
    if myTurn then
        local toCall = math.max(0, (data.currentBet or 0) - ((data.current and data.current.betStreet) or 0))
        ui.turnText:SetText(Wd:ColorText(L("UI_POKER_YOUR_TURN") ..
            (toCall > 0 and (" (" .. L("UI_POKER_TO_CALL") .. " " .. U.formatNumber(toCall) .. "g)") or ""), colors.green))
    else
        local current = data.current and data.current.name
        if current then
            ui.turnText:SetText(Wd:ColorText(string.format(L("UI_POKER_WAITING"), current), colors.gray))
        else
            ui.turnText:SetText("")
        end
    end

    self:EnableButton(ui.foldButton, myTurn)
    self:EnableButton(ui.checkButton, myTurn)
    self:EnableButton(ui.callButton, myTurn)
    self:EnableButton(ui.allinButton, myTurn)
    self:EnableButton(ui.raiseButton, myTurn)
    self:EnableButton(ui.nextHandButton, data.street == "idle" and #self.session.players > 0)
end

--- Passa alla mano successiva (pulsante della UI).
function WGG:PokerNextHand()
    local data = self.session and self.session.modeData
    if not data or data.street ~= "idle" then
        return
    end
    self:PokerStartHand()
end

--- Aggiunge fiches al giocatore locale (per continuare a giocare).
function WGG:PokerTopUp(amount)
    local player = self:FindPlayer(self.session.dealer)
    if not player or self.session.modeName ~= "POKER" then
        self:Print(L("UI_POKER_NO_TABLE"))
        return
    end
    amount = U.toInt(amount, self.db.game.wager)
    if amount <= 0 then
        self:Print("Usage: /wgg pokertopup <amount>")
        return
    end
    player.chips = (player.chips or 0) + amount
    C:Send(string.format(L("UI_POKER_TOPUP"), player.name, U.formatNumber(amount)))
    if WGG.RefreshUI then WGG:RefreshUI() end
end
