-- Scenario: la diagnostica aiuta a capire perche' l'addon "non appare".
T.start()
local wgg = T.addon()

T.clear_chat()
T.slash("/wgg diag")
local text = T.chat_text()
T.contains(text, "WoWGoldGambler 3.0.0-wotlk", "la versione viene mostrata")
T.contains(text, "Gia' inizializzato: true", "risulta inizializzato")
T.contains(text, "DB: ok", "il DB e' caricato")
T.contains(text, "CLASSIC", "elenca le modalita'")
T.contains(text, "Nessun errore", "nessun errore registrato")

-- il comando di emergenza funziona anche da solo
T.clear_chat()
T.slash("/wggdiag")
T.contains(T.chat_text(), "WoWGoldGambler", "il comando di emergenza risponde")

-- dopo un errore la diagnostica lo mostra
wgg.errors = { "TEST: errore finto" }
T.clear_chat()
T.slash("/wgg diag")
T.contains(T.chat_text(), "TEST: errore finto", "gli errori vengono riportati")

T.check(#T.errors_text() == 0, "nessun errore: " .. T.errors_text())
