-- Scenario: statistiche, alias, ban e comandi slash.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }
wgg.db.game.mode = "CLASSIC"
wgg.db.game.wager = 100

-- --- giocatore bannato non entra -------------------------------------------
T.slash("/wgg ban Bob")
T.equal(#wgg.db.bannedPlayers, 1, "ban registrato")
T.equal(wgg.db.bannedPlayers[1], "Bob", "il bannato e' Bob")

wgg:StartGame()
T.clear_chat()
T.say("Bob", "1")
T.check(wgg:FindPlayer("Bob") == nil, "il bannato non puo' iscriversi")
T.contains(T.chat_text(), "ban", "viene spiegato il motivo")
T.say("Alice", "1")
wgg:StartRolls()
T.roll_range("Alice", 100, 1, 100)
T.roll_range("Dealer", 50, 1, 100)
wgg:CancelGame()

-- --- alias: Alice e AltAlice sono la stessa persona ------------------------
T.slash("/wgg joinstats Alice AltAlice")
T.check(wgg.db.stats.aliases["Alice"] ~= nil, "alias creato")

wgg.db.stats.player["Alice"] = 500
wgg.db.stats.player["AltAlice"] = 300

T.clear_chat()
T.slash("/wgg allstats")
local text = T.chat_text()
T.contains(text, "Alice", "il main appare nelle stats")
T.contains(text, "800", "le stats degli alias sono sommate")

-- --- correzione manuale della statistica ----------------------------------
T.slash("/wgg updatestat Alice 1000")
T.equal(wgg.db.stats.player["Alice"], 1500, "stat aggiornata manualmente")

-- --- ban list --------------------------------------------------------------
T.slash("/wgg listbans")
T.contains(T.chat_text(), "Bob", "Bob compare nella lista dei bannati")
T.slash("/wgg unban Bob")
T.check(wgg.db.bannedPlayers[1] == nil, "Bob non e' piu' bannato")
T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
