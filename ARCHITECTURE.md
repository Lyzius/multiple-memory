# Architektur

## Überblick

Dieses Repo ist nur die Schnittstelle zwischen dem allgemeinen Design
(`addons/shared`) und dem Spiel selbst (`addons/holiday_memory`) - gleicher
Aufbau wie `apps/color-party`:

```
addons/shared/          Allgemein    - alles Spielunabhängige: Rng/Action-Basisklasse/Protokoll/
                                       Room-Basisklassen/Tests, das Design (GameColors, LobbyScreen,
                                       GameScreen mit PlayerBar + EndGameDialog, ...), Deploy-Skripte
addons/holiday_memory/  Spiel        - Game Core (reines GDScript, RefCounted), State-Filter,
                                       HolidayMemoryRoom/-RoomManager, und ui/: das Spielfeld
                                       (BoardView/MemoryCardView) - der einzige Teil eines Bildschirms,
                                       der dem Spiel selbst gehört
client/                  Verknüpfung  - füllt die Leerstellen des Designs mit dem Spiel:
                                       welches Event welche Anzeige ändert, was in Spielerleiste
                                       und Rangliste steht, Content-Set-Auswahl, Set-Editor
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
(`MemoryGameState`, `MemoryRules`, `MemoryCard`, `SeededRng`, `NetworkProtocol`, ...), nie
über `res://`-Pfade - der Code in diesem Repo weiß nicht, dass die Klassen
aus einem Submodule kommen.

Wichtige Falle, auf die es bereits einmal hinauslief: Ein Submodule hängt
immer ein **ganzes** Repository ein. Lägen die Game Cores mehrerer Spiele
im selben Repo, würde das Einhängen eines Spiels automatisch auch die
Klassen des anderen mit einhängen - und beide Spiele verwenden aus
Konvention dieselben Namen (`MemoryCard`, `MemoryRules`, `MemoryGameState`, ...), was zu
einer projektweiten `class_name`-Kollision in Godot führt. Deshalb ist
`addons/holiday_memory` ein eigenes Repository, nicht Teil desselben Repos
wie Color Partys Game Core.

## Datenfluss

```
MemoryGameState + PlayerAction
        ↓
   MemoryRules.validate()   -- rein lesend, gibt "" oder einen Fehlercode zurück
        ↓
   MemoryRules.apply()      -- mutiert den MemoryGameState in place, gibt Array[MemoryEvent] zurück
        ↓
MemoryGameState (mutiert) + Events
```

Der Ablauf ist überall identisch - im lokalen Spiel, auf dem Server und in
Tests. Eine ungültige Action wird von `validate()` abgelehnt, bevor
`apply()` überhaupt aufgerufen wird, und verändert den MemoryGameState nicht.

## MemoryGameState (`addons/holiday_memory/game_state.gd`)

Beschreibt eine einzelne Partie (immer genau ein Durchgang) vollständig:

* `cards: Array[MemoryCard]` - alle Kärtchen, Index = feste Rasterposition
* `pending_positions: Array[int]` - in der laufenden, noch nicht
  aufgelösten Zugsequenz aufgedeckte Positionen
* `players: Array[MemoryPlayerState]`, `turn_order`, `current_player_index`
* `group_size: int` - für die ganze Partie fix, ergibt sich aus der Anzahl
  der vom Host aktivierten Content-Rollen (siehe unten)
* `phase: MemoryGameState.Phase` - `PLAYING` oder `FINISHED`

`to_dict()` / `from_dict()` serialisieren den vollständigen Zustand
(inklusive noch verdeckter Kärtcheninhalte) verlustfrei zu/aus reinen
Dictionaries/Arrays - geeignet für Savegames, Debugging und als Grundlage
für die später folgende Netzwerk-Sichtbarkeitsfilterung. Das `rng`-Feld wird
bewusst nicht serialisiert: Nach `MemoryRules.start_game()` liest `apply()` nie
wieder Zufall.

## MemoryCard (`addons/holiday_memory/card.gd`)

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

`MemoryRules.start_game()` validiert diese Auswahl (Bilder, Texte oder beides
gemischt - eine bestimmte Mischung ist nicht vorgeschrieben) und baut daraus die
tatsächlichen `MemoryCard`-Instanzen.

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
statische Aufruf `MemoryRules.start_game(set, active_role_ids, group_selection,
player_ids, player_names, seed)` - es gibt keinen Vorgängerzustand, den
`validate()`/`apply()` sinnvoll prüfen könnten.

Das Auflösen einer vollen oder verfehlten Gruppe ist **automatisch** in
`MemoryRules.apply()` erkannt, sobald `pending_positions.size() == group_size` -
keine eigene Action dafür.

## Events (`addons/holiday_memory/events/`)

`GameStartedEvent`, `CardFlippedEvent`, `GroupCompletedEvent`,
`CardsHiddenAgainEvent`, `MemoryTurnChangedEvent`, `ScoreChangedEvent`,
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
Client ──{"type":"action", "position": N}──▶ MemoryGameServer
                                                 │
                                       RoomManager.find_room_for_peer()
                                                 │
                                        Room.try_flip_card(peer_id, N)
                                                 │
                                 MemoryRules.validate() / MemoryRules.apply()  (derselbe Code wie lokal)
                                                 │
                                 HolidayMemoryStateFilter.filter_hidden_cards()
                                                 │
Client ◀──{"type":"state_update", "state":..., "events":...}── MemoryGameServer (an alle im Room)
```

* `addons/holiday_memory/state_filter.gd` (`HolidayMemoryStateFilter`,
  liegt im Spielpaket wie Color Partys `ColorPartyStateFilter`) - die einzige
  Stelle, die `MemoryGameState.to_dict()`/`MemoryCard.to_dict()`s volle Wahrheit vor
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
* `server/game_server.gd` (`MemoryGameServer`) - erweitert `LobbyServer` aus
  `addons/shared`. Sockets (`TCPServer` + `WebSocketPeer.accept_stream()`
  pro Verbindung, kein High-Level-RPC), Raum erstellen/beitreten und das
  Verteilen der Spielerliste kommen von dort; hier steht nur, was Holiday
  Memory dazu beiträgt: die Spielnachrichten (`configure_game`,
  `start_game`, `action`, `play_again`, `return_to_lobby`), was die Lobby
  zusätzlich erfährt (wählbare Sets, aktuelle Auswahl) und der Set-Katalog
  (`list_content_sets`, `get_content_set`, `save_content_set`,
  `delete_content_set`, siehe "Content-Sets: zwei Orte"). `play_again` ist
  eine Stimme, kein Befehl: jede Stimme geht als `advance_update` (n/N) an
  alle, erst wenn alle im Room gestimmt haben, startet die nächste Partie.
  `return_to_lobby` bleibt dem Host vorbehalten.
* `server/main.gd` - Einstiegspunkt; die Kommandozeile (`--port=`/
  `--bind=`, Default Port 9081) wertet `ServerCli` aus `addons/shared` aus.
  Pollt den Server jeden Frame über `SceneTree._process()`.

**Bewusst nicht im MVP:** Reconnect nach Verbindungsabbruch (Color Party
dokumentiert das selbst als "funktioniert grundlegend, aber
überarbeitungsbedürftig" - für dieses MVP erst recht kein Ziel). Verlässt
ein Spieler eine laufende Partie, bricht der Server sie deshalb ab
(`HolidayMemoryRoom.abort_game()`) und schickt alle Verbliebenen per
`lobby_update` zurück in den Warteraum - der MemoryGameState würde sonst für
immer auf den fehlenden Spieler warten.

## Tests (`tests/`)

Kein externes Testaddon - ein ~40-Zeilen-Runner (`TestFramework` aus
`addons/shared/tests/test_framework.gd`) reicht für die Regelmenge. Ausführung komplett headless über
`tests/test_runner.gd` als `SceneTree`-Skript, siehe README.

* `tests/rules/test_game_setup.gd` - Validierung und Determinismus von
  `MemoryRules.start_game()` (Spieleranzahl, Gruppenauswahl-Modi,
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
* `tests/integration/main_online_smoke_test.gd` - End-to-End: ein echter
  `MemoryGameServer` auf einem lokalen Port und zwei Instanzen von `main.tscn`,
  die über echte WebSockets nur über die UI gesteuert werden (Lobby
  erstellen/beitreten, Start, komplette Partie, Abstimmung "Noch ein
  Spiel", ein Spieler verlässt das Spiel). Läuft auf dem echten Frame-Loop
  der Engine statt in einer synchronen Schleife, weil Lobby-Übergänge und
  Controller-Polling davon abhängen.
* `tests/server/test_room.gd` - `Room`s Lebenszyklus ohne Sockets
  (add_player/configure/start/try_flip_card/Abstimmung + play_again/
  abort_game/return_to_lobby)
* `tests/server/test_room_manager.gd` - Join-Code-Format, Room voll,
  Host-Nachfolge beim Verlassen, ohne Sockets

## Client (`client/`, `networking/client/`)

```
MemoryLobbyView ──▶ LobbyScreen (addons/shared)       Startscreen + Warteraum
      │
      ├─ MemoryNetworkController ◀──WebSocket──▶ MemoryGameServer
      │
main.gd ──▶ GameScreen (addons/shared)                 Spielerleiste, Spielende-Dialog, Layout
      │        └─ board_slot ◀── BoardView (addons/holiday_memory/ui)
      │
      ├─ LocalGameController ──▶ MemoryRules                 Hotseat ohne Netzwerk
      └─ SetEditorView                                 Sets anlegen (nur Windows-App)
```

**Startscreen/Warteraum.** Aussehen (`LobbyScreen`) und Ablauf
(`OnlineLobby`: verbinden mit Zeitlimit, Warteraum, Spielerliste,
Host-Wechsel, Fehlermeldungen des Servers) kommen komplett aus
`addons/shared`. `client/ui/online_lobby_view.gd` erweitert `OnlineLobby`
nur um das, was diesem Spiel gehört: Titel und Server-Adresse, die
Memory-Set-Auswahl des Hosts im Warteraum (Gäste sehen sie nur) und die
beiden weiteren Buttons des Startscreens - "Lokal" neben "Lobby erstellen"
und "Sets bearbeiten" darunter, beides Leerstellen von `LobbyScreen`. Das
Hotseat-Setup hinter "Lokal" verwendet dieselben Maße, Abstände und
Bausteine wie der Warteraum.

**Spielbildschirm.** Der Rahmen ist `GameScreen`: oben die `PlayerBar` im
Color-Party-Format, darunter mittig die Leerstelle für das Spielfeld,
darüber bei Spielende der `EndGameDialog`. In die Leerstelle kommt
`BoardView` aus dem Spielpaket - Kärtchenraster und Flip-Animation (rein
kosmetisch, Entwicklungsauftrag §15, blockiert nie eine folgende Aktion).
Es gibt bewusst keine Textmeldungen ("X ist am Zug", "Kein Treffer") und
keine weiteren Buttons: wer dran ist, zeigt die Namensfarbe in der Leiste,
alles andere das Brett selbst. `client/main.gd` ist die einzige Stelle, die
Events auf Brett-, Leisten- und Dialog-Updates abbildet, und füllt die
Leerstellen der Bausteine: Punktetext "n Gruppen", Sortierung der Rangliste,
wer hervorgehoben ist.

**Lokal und online, ein Code.**
`networking/client/network_game_controller.gd` (erweitert `LobbyClient` aus
`addons/shared`, der Verbinden und Lobby mitbringt) ist das Online-Gegenstück zu
`client/local/local_game_controller.gd`: gleiche Form zum Spielbildschirm
hin (`state`, `event_emitted`, `flip_card()`), nur dass der eine `MemoryRules`
direkt aufruft und beim anderen Züge an den Server gehen und dessen Antwort
(gefilterter State + Events) zurückkommt. Online zusätzlich: geklickt wird
nur, wenn man selbst am Zug ist, "Noch ein Spiel" ist eine Stimme (Zähler
n/N im Dialog), und während einer Partie bleibt die Lobby samt Verbindung
nur versteckt, damit danach alle wieder im selben Warteraum stehen.

Farbe ist rein eine Client-Angelegenheit (nicht Teil von `MemoryPlayerState`/
`MemoryGameState`) - sie hat keine Spielregel-Bedeutung, nur Anzeigewert, und
wird wie in `Room.player_colors` als Index in `GameColors.PLAYER_COLORS`
geführt.

## Content-Sets: zwei Orte (`client/content_library.gd`)

```
user://content/           "Lokal"    privat auf diesem Gerät
user://server_content/    "Server"   auf dem Server, öffentlich für jede Lobby
```

Fest eingebaute Sets gibt es nicht. `res://assets/content/` enthält nur das
Beispiel-Set, und das kopiert ein Server beim ersten Start einmalig zu
seinen Sets (`ContentLibrary.seed_examples()`, eine Markierungsdatei
verhindert, dass ein gelöschtes Beispiel wiederkommt). Danach ist es dort
ein Set wie jedes andere. Ein Gerät hat anfangs keine eigenen Sets: auch
das lokale Spiel bietet die Sets des Servers an (`client/server_catalog.gd`
fragt die Liste ab und holt ein Set mit Bildern, sobald es gespielt wird),
dazu die privaten des Geräts. Ohne Verbindung bleiben nur die privaten.

`client/ui/set_editor_view.gd` (nur in der Windows-App erreichbar, über
"Sets bearbeiten" unten auf dem Startscreen - `add_connect_extra()`) legt Sets an und fragt pro Set, wohin;
erfolgreiches Speichern führt direkt zurück zum Startscreen.
Ein Set ist dort eine Tabelle - Spalten sind die Rollen (`ContentRole`,
Bild oder Text, frei erweiterbar), Zeilen die Gruppen; mit drei Spalten
besteht jede Gruppe aus drei Kärtchen.
Dateiformat und Lesen/Schreiben sind in allen Fällen `ContentLoader` -
keine zweite Content-Pipeline.

* **Lokal:** eine Datei in `user://content/`. Taucht im lokalen Setup auf
  und beim Host im Warteraum, jeweils mit "(privat)". Wählt der Host ein
  privates Set, schickt `configure_game` das Set selbst mit; der Server
  prüft es (`ContentLoader.validate()`) und verwendet es nur für diesen
  Room (`HolidayMemoryRoom._custom_set`) - es landet nie im Katalog.
* **Server:** der Editor öffnet eine eigene kurze Verbindung und schickt
  `save_content_set`/`delete_content_set` mit dem Server-Passwort.
  `MemoryGameServer` prüft Passwort und Set, schreibt es nach
  `user://server_content/` (überlebt Neustarts und Deploys) und nimmt es
  in den Katalog auf, den sich alle Rooms teilen - offene Lobbys sehen es
  sofort. `list_content_sets` liefert den Katalog (ohne Passwort; Set-Inhalte
  sind kein Geheimnis, nur wo ein Kärtchen liegt).

Das Passwort kommt serverseitig aus der Umgebungsvariable
`HOLIDAY_MEMORY_ADMIN_TOKEN` (nicht von der Kommandozeile, damit es weder
in der Prozessliste noch im Repo steht); ohne sie sind Uploads abgeschaltet.
Weil ein Set-`id` zugleich Dateiname ist, lässt `validate()` nur
`a-z0-9_-` zu und begrenzt Gruppenzahl und Textlängen - alles, was über das
Netz hereinkommt, läuft dort durch.

## Hosting (`tools/deploy/deploy.env`, `addons/shared/tools/deploy/`)

Wie bei Color Party: der Godot-Server läuft als systemd-Dienst auf der VM
und spricht nur lokal `ws://` (127.0.0.1:9081); nginx davor terminiert TLS
und leitet `wss://holiday-memory.duckdns.org/ws` an ihn weiter. Die Skripte
sind spielunabhängig und liegen in `general` - jedes Spiel bringt nur
seine `deploy.env` mit und bekommt eigenen Dienst, eigenes Verzeichnis,
eigene nginx-Site und eigenes Zertifikat, sodass mehrere Spiele sich eine
VM teilen.

## Bilder

Eine Bild-Karte zeigt ein echtes Bild; Emojis oder Text als Ersatz lässt
`ContentLoader` nicht zu (ein Bild-Mitglied muss auf einen Eintrag in
`ContentSet.images` zeigen). Die Bilder stecken base64-kodiert im Set
selbst, beim Einlesen auf 192 Pixel Kantenlänge verkleinert
(`ContentImages`, Spielpaket) - ein Set bleibt so ein einziges, in sich
vollständiges Ding für alle drei Wege: Datei, Upload, Mitschicken für eine
Lobby.

Online reisen die Bilder genau einmal: der Server schickt sie beim
Spielstart als `game_assets` an alle im Room, Karten und Events nennen
danach nur noch die kurze Bild-ID (`content_ref`). Welche Bilder ein Set
hat, ist kein Geheimnis - nur wo sie liegen, und das filtert weiterhin
`HolidayMemoryStateFilter`. Damit so eine Nachricht durchpasst, stellen
Client (`NetworkClient`) und Server ihre WebSocket-Puffer auf
`NetworkProtocol.MAX_MESSAGE_BYTES` (1 MiB); `ContentLoader` begrenzt die
Bilder eines Sets auf zusammen 512 KiB. Der Katalog für den Editor
(`list_content_sets`) kommt ohne Bilder, ein einzelnes Set holt
`get_content_set` vollständig.

## Bildschirmformen

`ContentScaler` (`addons/shared`, aus Color Partys Client) hält die
Bezugshöhe von 900 fest und lässt das Seitenverhältnis dem echten Fenster
folgen - auf einem Hochkant-Handy wird die Fläche also schmaler statt die
UI winzig. Lobby und Setup sind schmale, zentrierte Spalten und passen
unverändert; das Spielbrett nimmt bei wenig Breite weniger Spalten und
mehr Reihen (`BoardView.available_width`).

## Noch nicht implementiert

Reconnect und der Windows-Export. Siehe README "Projektstatus".
