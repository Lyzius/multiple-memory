# Architektur

## Überblick

Dieses Repo ist nur die Schnittstelle zwischen dem allgemeinen Design
(`addons/shared`) und dem Spiel selbst (`addons/holiday_memory`) - gleicher
Aufbau wie `apps/color-party`:

```
addons/shared/          Allgemein    - alles Spielunabhängige (Rng/Action-Basisklasse/Protokoll/
                                       Room-Basisklassen/Tests, GameColors + UI-Bausteine)
addons/holiday_memory/  Spiel        - Game Core (reines GDScript, RefCounted), State-Filter,
                                       HolidayMemoryRoom/-RoomManager
client/                  Client       - Szenen, Board-Rendering, Verdrahtung Spiel <-> UI-Bausteine
server/                  Server       - Socket-Code, dispatcht an HolidayMemoryRoom/-RoomManager
```

**Der Game Core darf nicht von Client oder Server abhängen.** Keine der
Klassen unter `addons/holiday_memory/` erweitert `Node`, referenziert eine
Scene oder weiß etwas von Netzwerk, Fenstern oder Eingabegeräten.

## Submodule (`addons/shared`, `addons/holiday_memory`)

Der Game Core liegt nicht in diesem Repo, sondern in zwei Git-Submodulen -
siehe README "Abhängigkeiten". `addons/shared` ist spielübergreifend
geteilter Code (auch von Color Party genutzt); `addons/holiday_memory` ist
dieses Spiels eigener, alleiniger Game Core (keine lokale Kopie, keine
Referenz - der einzige Ort, an dem dieser Code existiert). Referenzen
laufen überall nur über Godots globale `class_name`-Auflösung
(`GameState`, `Rules`, `Card`, `SeededRng`, `NetworkProtocol`, ...), nie
über `res://`-Pfade - der Code in diesem Repo weiß nicht, dass die Klassen
aus einem Submodule kommen.

Wichtige Falle, auf die es bereits einmal hinauslief: Ein Submodule hängt
immer ein **ganzes** Repository ein. Lägen die Game Cores mehrerer Spiele
im selben Repo, würde das Einhängen eines Spiels automatisch auch die
Klassen des anderen mit einhängen - und beide Spiele verwenden aus
Konvention dieselben Namen (`Card`, `Rules`, `GameState`, ...), was zu
einer projektweiten `class_name`-Kollision in Godot führt. Deshalb ist
`addons/holiday_memory` ein eigenes Repository, nicht Teil desselben Repos
wie Color Partys Game Core.

## Datenfluss

```
GameState + PlayerAction
        ↓
   Rules.validate()   -- rein lesend, gibt "" oder einen Fehlercode zurück
        ↓
   Rules.apply()      -- mutiert den GameState in place, gibt Array[GameEvent] zurück
        ↓
GameState (mutiert) + Events
```

Der Ablauf ist überall identisch - im lokalen Spiel, auf dem Server und in
Tests. Eine ungültige Action wird von `validate()` abgelehnt, bevor
`apply()` überhaupt aufgerufen wird, und verändert den GameState nicht.

## GameState (`addons/holiday_memory/game_state.gd`)

Beschreibt eine einzelne Partie (immer genau ein Durchgang) vollständig:

* `cards: Array[Card]` - alle Kärtchen, Index = feste Rasterposition
* `pending_positions: Array[int]` - in der laufenden, noch nicht
  aufgelösten Zugsequenz aufgedeckte Positionen
* `players: Array[PlayerState]`, `turn_order`, `current_player_index`
* `group_size: int` - für die ganze Partie fix, ergibt sich aus der Anzahl
  der vom Host aktivierten Content-Rollen (siehe unten)
* `phase: GameState.Phase` - `PLAYING` oder `FINISHED`

`to_dict()` / `from_dict()` serialisieren den vollständigen Zustand
(inklusive noch verdeckter Kärtcheninhalte) verlustfrei zu/aus reinen
Dictionaries/Arrays - geeignet für Savegames, Debugging und als Grundlage
für die später folgende Netzwerk-Sichtbarkeitsfilterung. Das `rng`-Feld wird
bewusst nicht serialisiert: Nach `Rules.start_game()` liest `apply()` nie
wieder Zufall.

## Card (`addons/holiday_memory/card.gd`)

Ein Kärtchen bewegt sich nie - `position` ist daher für die ganze Partie ein
stabiler Identifier, nicht nur eine Platzierung. Zustand ist einer von
`STATE_HIDDEN` / `STATE_REVEALED` / `STATE_MATCHED`. `content_type`,
`content_ref` und `group_id` sind das geheime Zahlungsobjekt: `to_dict()`
gibt sie immer vollständig zurück - es ist Aufgabe der (noch nicht
implementierten) Netzwerkschicht, sie für noch verdeckte Kärtchen vor dem
Versand zu entfernen (siehe Abschnitt "Sicherheit" unten).

## Content-Modell (`addons/holiday_memory/content_*.gd`)

```
ContentSet          -- z. B. "Tiere", vom Host in der Lobby wählbar
  ├── roles: Array[ContentRole]    -- gemeinsame Rollen für alle Gruppen des Sets
  │                                   (z. B. "Bild 1", "Bild 2", "Text DE")
  └── groups: Array[ContentGroup]  -- z. B. "Hund", "Katze", ...
         └── members: Dictionary    -- role_id -> content_ref, ein Wert pro Rolle
```

Der Host wählt in der Lobby:

1. ein `ContentSet`,
2. die aktiven `role_ids` (bestimmt `group_size` - einheitlich für alle
   Gruppen, da jede Gruppe pro aktiver Rolle genau ein Mitglied beisteuert),
3. wie viele/welche Gruppen teilnehmen (`"all"`, `"random_count"` oder
   `"manual"`).

`Rules.start_game()` validiert diese Auswahl (u. a. Pflicht-Mix: mindestens
eine Bild- und eine Text-Rolle müssen aktiv sein) und baut daraus die
tatsächlichen `Card`-Instanzen.

## Content-Autorenformat (`addons/holiday_memory/content_loader.gd`)

`ContentLoader.load_all()` liest jede `assets/content/*.json`-Datei ein und
baut daraus `ContentSet`-Instanzen - die Datei-Struktur ist exakt
`ContentSet.to_dict()`/`from_dict()`. Das ist bewusst die einzige
"Content-Pipeline" für das MVP: feste, projektgebündelte Sets (wie in der
Analysephase festgelegt), aber in einem Format, das ohne Code- oder
Editor-Kenntnisse bearbeitet werden kann. Siehe
[assets/content/README.md](assets/content/README.md) für die Anleitung.
Eine fehlerhafte Datei wird einzeln übersprungen (mit Warnung), nicht die
ganze Content-Bibliothek verworfen.

## Actions (`addons/holiday_memory/actions/`)

Nur eine spielinterne Action: `FlipCardAction(player_id, position)`.

`START_GAME` ist bewusst **keine** `GameAction`-Subklasse, sondern der
statische Aufruf `Rules.start_game(set, active_role_ids, group_selection,
player_ids, player_names, seed)` - es gibt keinen Vorgängerzustand, den
`validate()`/`apply()` sinnvoll prüfen könnten.

Das Auflösen einer vollen oder verfehlten Gruppe ist **automatisch** in
`Rules.apply()` erkannt, sobald `pending_positions.size() == group_size` -
keine eigene Action dafür.

## Events (`addons/holiday_memory/events/`)

`GameStartedEvent`, `CardFlippedEvent`, `GroupCompletedEvent`,
`CardsHiddenAgainEvent`, `TurnChangedEvent`, `ScoreChangedEvent`,
`GameFinishedEvent`. Beschreiben, was passiert ist, nicht warum - der
spätere Client leitet daraus Animationen ab, ohne selbst Regeln zu kennen.

`CardFlippedEvent` enthält den Karteninhalt bewusst: Ein aufgedecktes
Kärtchen liegt wie am echten Tisch für alle sichtbar offen, bis es wieder
verdeckt oder gematcht wird.

## Zug-Mechanik (geklärte Regel)

Ein Spieler deckt pro Zug genau `group_size` Kärtchen auf (nacheinander, je
eine `FlipCardAction`). Nach dem `group_size`-ten Flip löst sich der Zug
immer eindeutig auf:

* **Alle** aufgedeckten Kärtchen gehören zur selben Gruppe → Treffer, Karten
  bleiben gematcht liegen, **derselbe Spieler ist erneut am Zug**.
* **Irgendein** Kärtchen gehört zu einer anderen Gruppe → Fehlversuch, **alle**
  aufgedeckten Kärtchen werden wieder verdeckt (auch korrekt zugeordnete
  Teiltreffer einer größeren Gruppe), der nächste Spieler ist am Zug.

Es gibt daher keinen über mehrere Züge hinweg persistenten Teil-Treffer-
Zustand. Punktewertung: 1 Punkt pro vollständig gefundener Gruppe. Bei
Punktegleichstand am Spielende gibt es mehrere Sieger (`winner_ids`).

## Server (`server/`, `addons/holiday_memory/server/`)

```
Client ──{"type":"action", "position": N}──▶ GameServer
                                                 │
                                       RoomManager.find_room_for_peer()
                                                 │
                                        Room.try_flip_card(peer_id, N)
                                                 │
                                 Rules.validate() / Rules.apply()  (derselbe Code wie lokal)
                                                 │
                                 HolidayMemoryStateFilter.filter_hidden_cards()
                                                 │
Client ◀──{"type":"state_update", "state":..., "events":...}── GameServer (an alle im Room)
```

* `addons/holiday_memory/state_filter.gd` (`HolidayMemoryStateFilter`,
  liegt im Spielpaket wie Color Partys `ColorPartyStateFilter`) - die einzige
  Stelle, die `GameState.to_dict()`/`Card.to_dict()`s volle Wahrheit vor
  dem Versand kürzt: jedes Kärtchen mit `state == STATE_HIDDEN` verliert
  `content_type`/`content_ref`/`group_id` (Entwicklungsauftrag §26). Da
  kein Kärtchen einem Spieler privat gehört, ist diese gefilterte Sicht
  für alle Spieler identisch - ein einziger gefilterter Broadcast pro
  Update, kein Filtern pro Empfänger (anders als z. B. verdeckte
  Handkarten in Color Party).
* `addons/holiday_memory/server/holiday_memory_room.gd`
  (`HolidayMemoryRoom`, erweitert das allgemeine `Room` aus
  `addons/shared/server/room.gd`) - eine Partie Lebenszyklus: Lobby →
  Playing → Finished → (`play_again` | `return_to_lobby`) → Lobby ...
  `peer_id` ist `player_id` (kleine, vertraute Spielerzahl pro Room,
  gleiche Vereinfachung wie bei Color Party). Keine
  rundenübergreifende `GameMatch`-Schicht - jede Partie ist unabhängig,
  Scores starten immer bei 0.
* `addons/holiday_memory/server/holiday_memory_room_manager.gd`
  (`HolidayMemoryRoomManager`, erweitert das allgemeine `RoomManager`) -
  verwaltet `room_id -> Room`; die kurzen, vorlesbaren Join-Codes
  (Alphabet ohne 0/O/1/I) kommen aus der Basisklasse.
* `server/game_server.gd` (`GameServer`) - die einzige Stelle mit echtem
  Socket-Code: `TCPServer` + `WebSocketPeer.accept_stream()` pro
  Verbindung, kein High-Level-RPC. Dispatcht rohe `{"type": ...}`-
  Nachrichten (`create_room`, `join_room`, `configure_game`,
  `start_game`, `action`, `play_again`, `return_to_lobby`) an
  Room/RoomManager.
* `server/main.gd` - CLI-Einstiegspunkt (`--port=`/`--bind=`, Default
  Port 9081), pollt den Server jeden Frame über `SceneTree._process()`.

**Bewusst nicht im MVP:** Reconnect nach Verbindungsabbruch (Color Party
dokumentiert das selbst als "funktioniert grundlegend, aber
überarbeitungsbedürftig" - für dieses MVP erst recht kein Ziel).

## Tests (`tests/`)

Kein externes Testaddon - ein ~40-Zeilen-Runner (`TestFramework` aus
`addons/shared/tests/test_framework.gd`) reicht für die Regelmenge. Ausführung komplett headless über
`tests/test_runner.gd` als `SceneTree`-Skript, siehe README.

* `tests/rules/test_game_setup.gd` - Validierung und Determinismus von
  `Rules.start_game()` (Spieleranzahl, Pflicht-Mix, Gruppenauswahl-Modi,
  Seed-Reproduzierbarkeit)
* `tests/rules/test_turn_flow.gd` - Flip-Validierung, Treffer/Fehlversuch,
  insbesondere der Teiltreffer-bei-Gruppengröße-3-Fall
* `tests/rules/test_scoring.gd` - Punktezählung, Spielende, Gleichstand
* `tests/rules/test_serialization.gd` - `to_dict()`/`from_dict()`-Rundtrip
* `tests/rules/test_content_loader.gd` - JSON-Schema-Validierung, defekte
  Dateien werden einzeln übersprungen
* `tests/test_helpers.gd` - feste, kleine Test-Content-Sets (unabhängig von
  den echten, projektseitig gebündelten Sets unter `assets/content/`)
* `tests/integration/main_local_smoke_test.gd` - echter Smoke-Test, der
  `client/scenes/main.tscn` tatsächlich instanziiert, ein komplettes
  Spiel über die echte UI durchspielt (Setup → Klicks → Score/HUD →
  Game-Over → "nochmal spielen") und dabei kein Mocking verwendet -
  eigener `SceneTree`-Einstiegspunkt wie bei Color Party. Wichtige Lektion
  dabei: `_ready()` feuert in diesem bare-`SceneTree`-`--script`-Kontext
  erst nach einem abgewarteten `process_frame`, nicht synchron bei
  `add_child()`.
* `tests/integration/set_editor_smoke_test.gd` - testet den versteckten
  Set-Editor real: Unlock-Kombination, Gruppe anlegen, Speichern, Datei
  existiert und ist wieder ladbar, Aufräumen danach.
* `tests/server/test_room.gd` - `Room`s Lebenszyklus ohne Sockets
  (add_player/configure/start/try_flip_card/play_again/return_to_lobby)
* `tests/server/test_room_manager.gd` - Join-Code-Format, Room voll,
  Host-Nachfolge beim Verlassen, ohne Sockets

## Client (`client/`, Phase 3+4 - lokales Hotseat-Spiel)

`client/local/local_game_controller.gd` treibt `Rules` direkt an (kein
Netzwerk) - exakt derselbe Code-Pfad, den später auch der Server nutzt.
`client/board/board_view.gd` + `client/scenes/card_view.tscn` rendern das
Raster und wandeln Klicks in `FlipCardAction`s um; der Flip selbst ist eine
rein kosmetische Tween-Animation (Entwicklungsauftrag §15) und blockiert
nie eine folgende Aktion. `client/main.gd` ist die einzige Stelle, die
Events auf Board-, HUD- und Game-Over-Updates abbildet; es schaltet
zwischen drei Panels um: Setup (Spieleranzahl/-namen/-farben,
Content-Set-Auswahl), Spiel (Board + HUD + "was ist gerade passiert") und
Set-Editor; am Spielende legt sich der Spielende-Dialog darüber (Rangliste,
"Noch ein Spiel" mit identischer Konfiguration, "Zurück zum Setup").

Alles, was über alle Spiele hinweg gleich aussehen soll, baut `main.gd`
nicht selbst, sondern nimmt es aus `addons/shared`: Titel
(`BlinkingTitle`), Farbwahl pro Spieler (`PlayerColorPicker` mit
`GameColors.PLAYER_COLORS`), die HUD (`PlayerBar`) und den Spielende-Dialog
(`EndGameDialog`). Spielspezifisch bleibt hier nur, WAS darin steht
(Punktetext "n Gruppen", Sortierung der Rangliste, wer am Zug ist).

Farbe ist rein eine Client-Angelegenheit (nicht Teil von `PlayerState`/
`GameState`) - sie hat keine Spielregel-Bedeutung, nur Anzeigewert, und
wird wie in `Room.player_colors` als Index in `GameColors.PLAYER_COLORS`
geführt. Ein versteckter Set-Editor (Zugang: Spielername "Lyzius" + Farbe
"Gelb" im Setup) baut ein `ContentSet` mit genau einer Bild- und einer
Text-Rolle zusammen und schreibt es über dieselbe `to_dict()`-Struktur wie
der JSON-Loader nach `assets/content/` - keine zweite Content-Pipeline.

## Noch nicht implementiert

Der eigentliche Online-Client (Netzwerk-Verbindung, Lobby-UI, Senden von
`FlipCardAction`s über WebSocket statt direkt an `LocalGameController`) -
der Server existiert und ist getestet, aber noch kein Godot-Client spricht
mit ihm. Dazu: echte Bild-Assets, Windows-/Web-Export. Siehe README
"Projektstatus" für die geplante Reihenfolge.
