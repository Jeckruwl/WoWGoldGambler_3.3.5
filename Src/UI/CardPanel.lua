--[[----------------------------------------------------------------------------
    WoWGoldGambler - Visualizzatore delle carte

    Finestra separata (spostabile) che compare SOLO in modalita' Poker e mostra:
      * la tua mano (2 carte private)
      * le 5 carte del tavolo (flop, turn, river)

    Le immagini delle carte sono .tga convertite dai .png e messe nella
    cartella Cards/ dell'addon (vedi Cards/README.md). Il percorso viene
    costruito dal nome della cartella dell'addon, quindi funziona anche se
    installi l'addon con un nome diverso.

    Se le immagini non ci sono (o non sono ancora state convertite) il
    pannello mostra comunque le carte disegnate con testo + colore del seme:
    l'addon resta perfettamente usabile.

    Ogni carta ha:
      * uno sfondo colorato (visibile sempre)
      * la texture Cards/<Rango><Seme>.tga, es. As.tga, 10h.tga, Kd.tga
      * rango e seme scritti sopra, cosi' si leggono anche senza immagini
----------------------------------------------------------------------------]]

local ADDON_NAME, WGG = ...

local L = WGG.L
local U = WGG.Util
local Wd = WGG.Widgets
local colors = Wd.colors

local cardPanel = {}
WGG.cardPanel = cardPanel

-- Dimensioni di una carta sullo schermo.
local CARD_WIDTH = 60
local CARD_HEIGHT = 87
local CARD_GAP = 6

-- Le texture sono quadrate (256x256) e la carta occupa una fascia centrale
-- larga 88/128 = 0.6875 del lato. Per far riempire il riquadro alla carta si
-- ingrandisce la texture di 1/0.6875 = 1.4545 e si ritaglia.
local ART_ASPECT = 0.6875
local ART_ZOOM = 1 / ART_ASPECT
local ART_U0 = (1 - ART_ASPECT) / 2
local ART_U1 = 1 - ART_U0

-- Nomi dei semi leggibili (usati quando manca l'immagine).
local SUIT_LABEL = { s = "Spades", h = "Hearts", d = "Diamonds", c = "Clubs" }
local SUIT_COLOR = {
    s = { 0.55, 0.68, 0.85 },   -- picche: azzurro
    h = { 0.90, 0.20, 0.20 },   -- cuori: rosso
    d = { 0.95, 0.55, 0.10 },   -- quadri: arancio
    c = { 0.25, 0.75, 0.30 },   -- fiori: verde
}

--- Cartella delle immagini. Il primo vararg e' il nome della cartella
--- dell'addon, quindi il percorso resta valido anche se l'utente rinomina
--- la cartella (purche' .toc e cartella abbiano lo stesso nome).
local function artRoot()
    return "Interface\\AddOns\\" .. tostring(ADDON_NAME) .. "\\Cards\\"
end

--- Nome file atteso per una carta: rango + seme ("As", "10h", "Kd", "2c").
local function artName(card)
    if not card then return nil end
    return tostring(card.rankName) .. tostring(card.suit)
end

WGG.CardArtName = artName

-- ---------------------------------------------------------------------------
-- Creazione
-- ---------------------------------------------------------------------------

--- Crea una "carta" (frame con sfondo, texture opzionale e testo).
local function createCard(slot, parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetWidth(CARD_WIDTH)
    frame:SetHeight(CARD_HEIGHT)

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    bg:SetTexture(0.10, 0.10, 0.14, 0.95)
    frame.bg = bg

    -- bordo 1px
    local border = frame:CreateTexture(nil, "BORDER")
    border:SetTexture(0.75, 0.62, 0.25, 1)
    border:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    -- lasciamo 1px di "buco" disegnando un secondo frame sopra: qui semplifichiamo
    -- con un bordo pieno e una texture interna leggermente piu' piccola
    frame.border = border

    local inner = frame:CreateTexture(nil, "BORDER")
    inner:SetTexture(0.10, 0.10, 0.14, 1)
    inner:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.inner = inner

    -- immagine della carta (solo se disponibile)
    local art = frame:CreateTexture(nil, "ARTWORK")
    -- La texture resta DENTRO il riquadro, ancorata ai suoi bordi esatti.
    -- Il ritaglio della fascia centrale si fa con SetTexCoord, non
    -- ingrandendo la texture: ingrandirla la faceva sbordare fuori, perche'
    -- i frame di WoW non tagliano i figli.
    art:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    art:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    art:SetTexCoord(ART_U0, ART_U1, 0, 1)
    art:Hide()
    frame.art = art

    -- rango (in alto a sinistra) e seme (al centro) scritti sempre
    local rank = Wd:CreateText(frame, "", "GameFontNormal", SUIT_COLOR.s)
    rank:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -3)
    frame.rankText = rank

    local suit = Wd:CreateText(frame, "", "GameFontNormalSmall", SUIT_COLOR.s)
    suit:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 3)
    frame.suitText = suit

    frame.placeholder = Wd:CreateText(frame, "?", "GameFontNormalLarge", colors.dim)
    frame.placeholder:SetPoint("CENTER", 0, 0)
    frame.placeholder:Hide()

    cardPanel.slots[slot] = frame
    return frame
end

--- Costruisce la finestra del visualizzatore (idempotente).
function WGG:InitCardPanel()
    if cardPanel.frame then return cardPanel.frame end

    local frame = CreateFrame("Frame", "WoWGoldGamblerCardsFrame", UIParent)
    frame:SetWidth(630)
    frame:SetHeight(300)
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

    -- posizione: a destra della finestra principale, se c'e'
    local anchor = (WGG.ui and WGG.ui.frame) or UIParent
    frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, -40)

    local title = Wd:CreateText(frame, L("UI_CARDS_TITLE"), "GameFontNormal", colors.gold)
    title:SetPoint("TOPLEFT", 10, -8)

    cardPanel.slots = {}

    -- mano del giocatore (2 carte)
    local handLabel = Wd:CreateText(frame, L("UI_CARDS_HAND"), "GameFontNormalSmall", colors.white)
    handLabel:SetPoint("TOPLEFT", 10, -28)

    local x = 10
    for index = 1, 2 do
        local slot = createCard("hand" .. index, frame)
        slot:SetPoint("TOPLEFT", x, -42)
        x = x + CARD_WIDTH + CARD_GAP
    end

    -- separatore verticale
    local separator = frame:CreateTexture(nil, "ARTWORK")
    separator:SetTexture(0.35, 0.32, 0.22, 1)
    separator:SetWidth(1)
    separator:SetHeight(CARD_HEIGHT + 14)
    separator:SetPoint("TOPLEFT", x + 4, -34)

    -- carte del tavolo (5)
    x = x + 24
    local tableLabel = Wd:CreateText(frame, L("UI_CARDS_TABLE"), "GameFontNormalSmall", colors.white)
    tableLabel:SetPoint("TOPLEFT", x, -28)

    for index = 1, 5 do
        local slot = createCard("board" .. index, frame)
        slot:SetPoint("TOPLEFT", x, -42)
        x = x + CARD_WIDTH + CARD_GAP
    end

    -- descrizione della mano migliore
    local handName = Wd:CreateText(frame, "", "GameFontNormalSmall", colors.green)
    handName:SetPoint("TOPLEFT", 10, -138)
    cardPanel.handName = handName

    -- nota per l'utente quando le immagini non sono ancora installate
    local artNote = Wd:CreateText(frame, "", "GameFontNormalSmall", colors.dim)
    artNote:SetPoint("TOPRIGHT", -10, -138)
    artNote:SetJustifyH("RIGHT")
    cardPanel.artNote = artNote

    -- ----------------------------------------------------------------------
    -- Tasti di azione: stanno qui, sotto le carte, cosi' si gioca guardando
    -- la propria mano. La finestra principale tiene solo fiche/piatto/turno.
    -- ----------------------------------------------------------------------
    local actionLabel = Wd:CreateText(frame, L("UI_POKER_ACTIONS"), "GameFontNormalSmall", colors.gold)
    actionLabel:SetPoint("TOPLEFT", 10, -160)

    local function actionButton(text, x, y, onClick)
        local button = Wd:CreateButton(frame, text, 78, 22)
        button:SetPoint("TOPLEFT", x, y)
        button:SetScript("OnClick", onClick)
        WGG.ui.buttons[text] = button
        return button
    end

    local btnW, btnGap = 78, 4
    local bx = function(index) return 10 + (index - 1) * (btnW + btnGap) end

    WGG.ui.foldButton = actionButton(L("UI_POKER_FOLD"), bx(1), -178, function() WGG:PokerAction("fold") end)
    WGG.ui.checkButton = actionButton(L("UI_POKER_CHECK"), bx(2), -178, function() WGG:PokerAction("check") end)
    WGG.ui.callButton = actionButton(L("UI_POKER_CALL"), bx(3), -178, function() WGG:PokerAction("call") end)
    WGG.ui.allinButton = actionButton(L("UI_POKER_ALLIN"), bx(4), -178, function() WGG:PokerAction("allin") end)
    WGG.ui.nextHandButton = actionButton(L("UI_POKER_NEXT"), bx(5), -178, function() WGG:PokerNextHand() end)

    WGG.ui.raiseButton = actionButton(L("UI_POKER_RAISE"), bx(1), -204, function() WGG:PokerActionFromBox() end)

    WGG.ui.raiseBox = Wd:CreateEditBox(frame, 120, 20, true, 7)
    WGG.ui.raiseBox:SetPoint("TOPLEFT", bx(2), -205)
    WGG.ui.raiseBox:SetScript("OnEnterPressed", function(self)
        WGG:PokerAction("raise", self:GetText())
        self:ClearFocus()
    end)

    -- riga di stato del turno (prima stava nella finestra principale)
    local turnText = Wd:CreateText(frame, "", "GameFontNormalSmall", colors.green)
    turnText:SetPoint("TOPLEFT", 10, -234)
    WGG.ui.turnText = turnText

    local close = Wd:CreateButton(frame, L("UI_CLOSE"), 60, 18)
    close:SetPoint("BOTTOMRIGHT", -8, 6)
    close:SetScript("OnClick", function()
        frame:Hide()
        cardPanel.dismissed = WGG.session
    end)

    cardPanel.frame = frame
    return frame
end

-- ---------------------------------------------------------------------------
-- Aggiornamento
-- ---------------------------------------------------------------------------

--- Riempie una singola carta. [card] puo' essere nil (carta non ancora
--- distribuita): in quel caso si mostra un segnaposto.
local function paintCard(slot, card, showArt)
    if not slot then return end
    local color = card and SUIT_COLOR[card.suit] or colors.dim

    if not card then
        slot.rankText:SetText("")
        slot.suitText:SetText("")
        slot.rankText:Hide()
        slot.suitText:Hide()
        slot.art:Hide()
        slot.placeholder:Show()
        slot.placeholder:SetAlpha(0.45)
        slot.bg:SetTexture(0.07, 0.07, 0.09, 0.95)
        return
    end

    slot.placeholder:Hide()
    slot.rankText:SetText(tostring(card.rankName))
    slot.rankText:SetTextColor(color[1], color[2], color[3])
    slot.suitText:SetText(SUIT_LABEL[card.suit] or tostring(card.suit))
    slot.suitText:SetTextColor(color[1], color[2], color[3])
    slot.bg:SetTexture(0.14, 0.14, 0.19, 0.95)

    if showArt then
        local name = artName(card)
        slot.art:SetTexture(artRoot() .. name)
        slot.art:Show()
        -- con l'immagine della carta il testo diventa un doppione illeggibile
        -- sopra i simboli: si nasconde (riappare se le immagini sono spente)
        slot.rankText:Hide()
        slot.suitText:Hide()
    else
        slot.art:SetTexture(nil)
        slot.art:Hide()
        slot.rankText:Show()
        slot.suitText:Show()
    end
end

--- Aggiorna il pannello con lo stato del tavolo. Va chiamata dal refresh
--- della UI quando la modalita' e' POKER.
function WGG:RefreshCardPanel(auto)
    -- auto == true: chiamata dal ciclo della UI (puo' chiudere la finestra)
    -- auto assente/false: apertura manuale, lo stato viene solo disegnato
    if not cardPanel.frame then return end
    local session = self.session
    local inPoker = session and session.modeName == "POKER" and session.state ~= self.STATE.IDLE
    -- il ciclo automatico chiude la finestra fuori dal poker; l'apertura
    -- manuale (/wgg cards) invece resta visibile e mostra lo stato attuale
    if auto and not inPoker then
        cardPanel.frame:Hide()
        return
    end
    -- chiusura manuale: non riaprirla da sola nella stessa partita
    if auto and cardPanel.dismissed == self.session then
        return
    end
    cardPanel.frame:Show()

    local data = session and session.modeData
    if not data or not data.seats then
        -- nessun tavolo attivo: carte vuote e messaggio dedicato
        for index = 1, 2 do paintCard(cardPanel.slots["hand" .. index], nil, false) end
        for index = 1, 5 do paintCard(cardPanel.slots["board" .. index], nil, false) end
        cardPanel.handName:SetText(L("UI_CARDS_NOT_IN_GAME"))
        cardPanel.artNote:SetText("")
        return
    end

    local showArt = self.db.game.cardArt ~= false

    -- trova la mia sedia
    local hero
    for _, player in ipairs(data.seats) do
        if U.isSelf(player.name) then hero = player end
    end

    -- mano
    for index = 1, 2 do
        local card = hero and hero.hand and hero.hand[index] or nil
        paintCard(cardPanel.slots["hand" .. index], card, showArt)
    end

    -- tavolo
    for index = 1, 5 do
        local card = data.board and data.board[index] or nil
        paintCard(cardPanel.slots["board" .. index], card, showArt)
    end

    -- nome della mano migliore (mano + tavolo)
    local handText = ""
    if hero and hero.hand and #hero.hand == 2 then
        local cards = { hero.hand[1], hero.hand[2] }
        for _, card in ipairs(data.board or {}) do cards[#cards + 1] = card end
        if #cards >= 5 then
            local _, handName = WGG.PokerBestHand(cards)
            handText = L("UI_CARDS_YOURS") .. ": " .. tostring(handName)
        else
            handText = L("UI_CARDS_WAITING")
        end
    elseif not hero then
        handText = L("UI_CARDS_NOT_SEATED")
    end
    cardPanel.handName:SetText(handText)

    cardPanel.artNote:SetText(showArt and "" or L("UI_CARDS_ART_OFF"))
end

--- Apre/chiude il pannello a mano (comando /wgg cards).
function WGG:ToggleCardPanel()
    self:InitCardPanel()
    if cardPanel.frame:IsShown() then
        cardPanel.frame:Hide()
        cardPanel.dismissed = self.session
    else
        cardPanel.dismissed = nil
        cardPanel.frame:Show()
        self:RefreshCardPanel()
    end
end
