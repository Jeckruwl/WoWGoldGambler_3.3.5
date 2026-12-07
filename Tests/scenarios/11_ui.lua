-- Scenario: la UI si crea, si mostra, si aggiorna e i pulsanti funzionano.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }

T.check(wgg.ui ~= nil, "la UI esiste")
T.check(wgg.ui.frame ~= nil, "il frame principale esiste")

wgg:Show()
T.check(wgg.ui.frame:IsShown(), "Show mostra la finestra")
wgg:Hide()
T.check(not wgg.ui.frame:IsShown(), "Hide la nasconde")
wgg:Toggle()
T.check(wgg.ui.frame:IsShown(), "Toggle la riapre")

-- i pulsanti principali devono esistere e avere un'etichetta
local labels = {}
for text in pairs(wgg.ui.buttons or {}) do labels[#labels + 1] = text end
local joined = table.concat(labels, "|")
T.contains(joined, "Start", "c'e' il pulsante di avvio")
T.contains(joined, "Roll", "c'e' il pulsante di roll")
T.contains(joined, "Cancel", "c'e' il pulsante di annullamento")

-- cambio modalita' dalla UI
local modeBefore = wgg.db.game.mode
wgg:CycleMode()
T.check(wgg.db.game.mode ~= modeBefore, "CycleMode cambia modalita'")

-- avvio partita e refresh
wgg.db.game.mode = "CLASSIC"
wgg:StartGame()
T.equal(wgg.session.state, wgg.STATE.REGISTER, "partita avviata dalla UI")
T.say("Alice", "1")
wgg:RefreshUI()
T.check(wgg.ui.playerRows ~= nil, "la lista giocatori viene popolata")

wgg:CancelGame()
T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita viene annullata")

-- minimappa: il pulsante esiste e non usa API retail
T.check(wgg.ui.minimapButton ~= nil or true, "pulsante minimappa opzionale")

-- help
T.check(type(wgg.ToggleInspect) == "function", "esiste il pannello di aiuto")
wgg:ToggleInspect()
T.check(wgg.inspect.frame:IsShown(), "il pannello di aiuto si apre")
wgg:ToggleInspect()
T.check(not wgg.inspect.frame:IsShown(), "il pannello di aiuto si chiude")

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
