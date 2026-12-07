-- Scenario: senza gruppo/gilda l'addon avvisa invece di perdere i messaggi.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player }   -- da soli: nessun party, nessuna gilda
wgg.db.game.mode = "CLASSIC"
wgg.db.game.wager = 100
wgg.db.game.debug = false
wgg.isTestMode = false

T.clear_chat()
wgg:StartGame()
T.equal(wgg.session.state, wgg.STATE.REGISTER, "la sessione si apre comunque")
T.check(#wgg.session.players == 0, "nessuno puo' iscriversi senza canale")

-- modalita' test: i messaggi vanno solo in locale e tutto funziona
wgg:CancelGame()
wgg.db.game.debug = true
wgg.db.game.wager = 100
T.clear_chat()
wgg:StartGame()
T.equal(wgg.session.state, wgg.STATE.REGISTER, "test mode avvia la sessione")
T.check(#wgg.session.players >= 2, "i giocatori di test vengono aggiunti")
T.contains(T.chat_text(), "Tester", "i tester compaiono")

-- completa una partita in test mode
wgg:StartRolls()
T.roll_range("Tester", 90, 1, 100)
T.roll_range("Tester2", 20, 1, 100)
T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita di test si chiude")

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
