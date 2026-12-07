-- Scenario: robustezza. Comandi fuori ordine, doppi tiri, sessione annullata
-- e roll di giocatori non iscritti non devono rompere nulla.
T.start()
local wgg = T.addon()
MOCK.group = { MOCK.player, "Alice", "Bob" }

-- doppio StartGame
wgg.db.game.mode = "CLASSIC"
wgg.db.game.wager = 100
wgg:StartGame()
T.equal(wgg:StartGame(), false, "il secondo StartGame viene rifiutato")
T.equal(wgg.session.state, wgg.STATE.REGISTER, "la sessione resta in registrazione")

-- StartRolls senza giocatori
T.equal(wgg:StartRolls(), false, "StartRolls senza giocatori fallisce")
T.equal(wgg.session.state, wgg.STATE.REGISTER, "lo stato non cambia")

-- CancelGame e poi di nuovo
T.equal(wgg:CancelGame(), true, "annullamento riuscito")
T.equal(wgg:CancelGame(), false, "non si puo' annullare due volte")

-- roll di un giocatore non iscritto con sessione chiusa: nessun errore
T.roll_range("Alice", 50, 1, 100)
T.equal(wgg.session.state, wgg.STATE.IDLE, "il roll a sessione chiusa viene ignorato")

-- roll in fase di registrazione: ignorato
wgg:StartGame()
T.roll_range("Alice", 50, 1, 100)
T.equal(wgg.session.state, wgg.STATE.REGISTER, "roll in registrazione ignorato")

-- doppio tiro dello stesso giocatore: vince il primo
T.say("Alice", "1")
T.say("Bob", "1")
wgg:StartRolls()
T.roll_range("Alice", 10, 1, 100)
T.roll_range("Alice", 99, 1, 100)
T.equal(wgg.session.players[1].roll, 10, "il secondo tiro di Alice viene scartato")
T.roll_range("Bob", 50, 1, 100)
T.equal(wgg.session.state, wgg.STATE.IDLE, "la partita si chiude")
T.equal(wgg.session.result.winners[1].name, "Bob", "Bob vince con 50 contro 10")

-- tiro con range sbagliato: ignorato
wgg:StartGame()
T.say("Alice", "1")
T.say("Bob", "1")
wgg:StartRolls()
T.roll_range("Alice", 50, 1, 5000)   -- range diverso dalla puntata
T.equal(wgg.session.players[1].roll, nil, "il tiro con range sbagliato viene ignorato")
T.roll_range("Alice", 10, 1, 100)
T.equal(wgg.session.players[1].roll, 10, "il tiro giusto viene accettato")
wgg:CancelGame()

-- giocatore che esce e rientra
wgg:StartGame()
T.say("Alice", "1")
T.say("Alice", "-1")
T.equal(#wgg.session.players, 0, "Alice esce")
T.say("Alice", "1")
T.equal(#wgg.session.players, 1, "Alice rientra")
wgg:CancelGame()

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
