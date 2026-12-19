# Architektur

## Überblick

Dieses Repo ist nur die Schnittstelle zwischen dem allgemeinen Design
(`addons/shared`) und dem Spiel selbst (`addons/multiple_memory`) - gleicher
Aufbau wie `apps/color-party`:

```
addons/shared/          Allgemein    - alles Spielunabhängige: Rng/Action-Basisklasse/Protokoll/
                                       Room-Basisklassen/Tests, das Design (GameColors, LobbyScreen,
                                       GameScreen mit PlayerBar + EndGameDialog, ...), Deploy-Skripte
addons/multiple_memory/  Spiel        - Game Core (reines GDScript, RefCounted), State-Filter,
                                       MultipleMemoryRoom/-RoomManager, und ui/: das Spielfeld
                                       (BoardView/MemoryCardView) - der einzige Teil eines Bildschirms,
                                       der dem Spiel selbst gehört
client/                  Verknüpfung  - füllt die Leerstellen des Designs mit dem Spiel:
                                       welches Event welche Anzeige ändert, was in Spielerleiste
                                       und Rangliste steht, Content-Set-Auswahl, Set-Editor
server/                  Server       - Socket-Code, dispatcht an MultipleMemoryRoom/-RoomManager
```

**Der Game Core darf nicht von Client oder Server abhängen.** Keine der
Klassen unter `addons/multiple_memory/` erweitert `Node`, referenziert eine
Scene oder weiß etwas von Netzwerk, Fenstern oder Eingabegeräten.

## `addons/shared` und `addons/multiple_memory`

Beide Ordner waren früher Git-Submodule (`general` und
`games/multiple-memory` aus My Little Games) und liegen seit dem
Herauslösen als eigenständiges Projekt als normale Ordner in diesem Repo -
siehe README "Eigenständiges Projekt". `addons/shared` ist der
spielübergreifende Rahmen; `addons/multiple_memory` ist der Game Core
dieses Spiels. Referenzen
laufen überall nur über Godots globale `class_name`-Auflösung
(`MemoryGameState`, `MemoryRules`, `MemoryCard`, `SeededRng`, `NetworkProtocol`, ...), nie
über `res://`-Pfade - der Code in diesem Repo weiß nicht, dass die Klassen
unter `addons/` liegen.

Hintergrund aus der Zeit als Submodule: Ein Submodule hängt
immer ein **ganzes** Repository ein. Lägen die Game Cores mehrerer Spiele
im selben Repo, würde das Einhängen eines Spiels automatisch auch die
Klassen des anderen mit einhängen - und beide Spiele verwenden aus
Konvention dieselben Namen (`MemoryCard`, `MemoryRules`, `MemoryGameState`, ...), was zu
einer projektweiten `class_name`-Kollision in Godot führt. Deshalb ist
`addons/multiple_memory` ein eigenes Repository, nicht Teil desselben Repos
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

## MemoryGameState (`addons/multiple_memory/game_state.gd`)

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

## MemoryCard (`addons/multiple_memory/card.gd`)

Ein Kärtchen bewegt sich nie - `position` ist daher für die ganze Partie ein
stabiler Identifier, nicht nur eine Platzierung. Zustand ist einer von
`STATE_HIDDEN` / `STATE_REVEALED` / `STATE_MATCHED`. `content_type`,
`content_ref` und `group_id` sind das geheime Zahlungsobjekt: `to_dict()`
gibt sie immer vollständig zurück - es ist Aufgabe der (noch nicht
implementierten) Netzwerkschicht, sie für noch verdeckte Kärtchen vor dem
Versand zu entfernen (siehe Abschnitt "Sicherheit" unten).

## Content-Modell (`addons/multiple_memory/content_*.gd`)

```
ContentSet          -- z. B. "Tiere", vom Host in der Lobby wählbar
  ├── roles: Array[ContentRole]    -- gemeinsame Rollen für alle Gruppen des Sets
  │                                   (z. B. "Bild 1", "Bild 2", "Text DE")
  └── groups: Array[ContentGroup]  -- z. B. "Hund", "Katze", ...
         ├── difficulty: int        -- 0 ohne Angabe, 1 leicht, 2 mittel, 3 schwer
         └── members: Dictionary    -- role_id -> content_ref, ein Wert pro Rolle
```

Mit `first_role_is_group_name` (im Set-Editor: das oberste Mitglied auf
"Name" statt "Text") ist die erste Rolle kein Kärtchen, sondern der Name
jeder Gruppe - immer ein Text. Gespielt werden nur die übrigen Rollen
(`ContentSet.card_roles()`); eine Gruppe ohne Namen ist trotzdem spielbar.

Der Host wählt in der Lobby:

1. ein `ContentSet`,
2. die aktiven `role_ids` (bestimmt `group_size` - einheitlich für alle
   Gruppen, da jede Gruppe pro aktiver Rolle genau ein Mitglied beisteuert),
3. wie viele/welche Gruppen teilnehmen (`"all"`, `"random_count"` oder
   `"manual"`).

`MemoryRules.start_game()` validiert diese Auswahl (Bilder, Texte oder beides
gemischt - eine bestimmte Mischung ist nicht vorgeschrieben) und baut daraus die
tatsächlichen `MemoryCard`-Instanzen.

## Content-Autorenformat (`addons/multiple_memory/content_loader.gd`)

`ContentLoader.load_all()` liest jede `addons/multiple_memory/assets/content/*.json`-Datei ein und
baut daraus `ContentSet`-Instanzen - die Datei-Struktur ist exakt
`ContentSet.to_dict()`/`from_dict()`. Das ist bewusst die einzige
"Content-Pipeline" für das MVP: feste, projektgebündelte Sets (wie in der
Analysephase festgelegt), aber in einem Format, das ohne Code- oder
Editor-Kenntnisse bearbeitet werden kann. Siehe
[addons/multiple_memory/assets/content/README.md](addons/multiple_memory/assets/content/README.md) für die Anleitung.
Eine fehlerhafte Datei wird einzeln übersprungen (mit Warnung), nicht die
ganze Content-Bibliothek verworfen.

## Actions (`addons/multiple_memory/actions/`)

Nur eine spielinterne Action: `FlipCardAction(player_id, position)`.

`START_GAME` ist bewusst **keine** `GameAction`-Subklasse, sondern der
statische Aufruf `MemoryRules.start_game(set, active_role_ids, group_selection,
player_ids, player_names, seed)` - es gibt keinen Vorgängerzustand, den
`validate()`/`apply()` sinnvoll prüfen könnten.

Das Auflösen einer vollen oder verfehlten Gruppe ist **automatisch** in
`MemoryRules.apply()` erkannt, sobald `pending_positions.size() == group_size` -
keine eigene Action dafür.

## Events (`addons/multiple_memory/events/`)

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

## Rahmen, Spiel, App

Die App ist der Rahmen aus `addons/shared` (`general`) mit dem Spiel aus
`addons/multiple_memory` darin. Was in jedem Spiel gleich läuft, steht nur
dort; was dieses Spiel ausmacht, im Spielpaket; hier in der App nur, was
die App entscheidet:

| Wo | Was |
|---|---|
| `addons/shared` (Rahmen) | `GameApp` (Startscreen, Warteraum, lokales Setup, Spielbildschirm, Wiederverbinden), `GameServer`/`GameRoom` (Lobby, Start, Abstimmungen "Noch ein Spiel"/"Beenden", einzeln zurück zur Lobby, Abwesende, Reconnect), `GameView` (Spielerleiste, Ergebnis-Dialog, Beenden) |
| `addons/multiple_memory` (Spiel) | Regeln, `MultipleMemoryRoom`, `MemoryGameView` mit `BoardView`, `MultipleMemoryGame` (Name, Spielerzahl, Rangliste, "n Gruppen") |
| App | `client/main.gd` (Server, Lokalmodus und Beenden an, Set-Auswahl im Warteraum und im lokalen Setup, Set-Editor), `server/` (Set-Katalog), Content-Ablage, Set-Editor |

## Server (`server/`, `addons/multiple_memory/server/`)

```
Client ──{"type":"action", "action": {"position": N}}──▶ MultipleMemoryServer (GameServer)
                                                            │
                                                   GameRoom.apply_action()
                                                            │
                                       MultipleMemoryRoom: MemoryRules.validate()/apply()
                                                            │
                                       MultipleMemoryStateFilter.filter_hidden_cards()
                                                            │
Client ◀──{"type":"game_updated", "state", "events", "info"}── an alle in der Partie
```

* `addons/multiple_memory/state_filter.gd` (`MultipleMemoryStateFilter`) -
  die einzige Stelle, die `MemoryGameState.to_dict()` vor dem Versand
  kürzt: jedes verdeckte Kärtchen verliert `content_type`/`content_ref`/
  `group_id` (Entwicklungsauftrag §26). Kein Kärtchen gehört einem Spieler
  privat, die Sicht ist für alle gleich.
* `addons/multiple_memory/server/multiple_memory_room.gd`
  (`MultipleMemoryRoom`, erweitert `GameRoom` aus dem Rahmen) - nur das
  Spieleigene: welches Set (aus dem `ContentCatalog` oder ein eigenes des
  Hosts nur für diesen Raum) mit welchen Gruppen, eine Partie starten,
  Kärtchen aufdecken, Zug überspringen. Der Ablauf drumherum - Warteraum,
  Partie, Ergebnis, "Noch ein Spiel" als Abstimmung, "Beenden" als
  Abstimmung, einzeln zurück zur Lobby, Abwesende - ist `GameRoom`s. Jede
  Partie ist unabhängig, Scores starten immer bei 0.
* `server/memory_server.gd` (`MultipleMemoryServer`, erweitert `GameServer`)
  \- der Set-Katalog über `MemoryCatalogService` aus dem Spiel-Paket (`list_content_sets`, `get_content_set`,
  `save_content_set`, `delete_content_set`, siehe "Content-Sets: zwei
  Orte"); alles übrige ist `GameServer`. Bricht die Verbindung eines
  Spielers mitten in der Partie ab, behält er seinen Platz und kann
  zurückkehren; ist er am Zug, wird sein Zug nach Ablauf der Wartezeit
  übersprungen (`GameServer.Afk.SKIP_TURN`, `MemoryRules.skip_turn()`).
* `server/main.gd` - Einstiegspunkt; die Kommandozeile (`--port=`/
  `--bind=`, Default Port 9081) wertet `ServerCli` aus `addons/shared` aus.
  Pollt den Server jeden Frame über `SceneTree._process()`.

## Tests

Kein externes Testaddon - ein ~40-Zeilen-Runner (`TestFramework` aus
`addons/shared`). `bash tools/run-tests.sh` führt alle Tests aus: die des
Rahmens (`addons/shared/tests/`), des Spiels (`addons/multiple_memory/
tests/`: Regeln, Content-Laden, `MultipleMemoryRoom`) und die der App:

* `tests/integration/main_local_smoke_test.gd` - instanziiert
  `client/scenes/main.tscn` und spielt lokal ein komplettes Spiel über die
  echte UI durch (Setup → Klicks → Spielerleiste → Ergebnis → "Noch ein
  Spiel" → "Beenden"), ohne Mocking. `_ready()` feuert in diesem bare-
  `SceneTree`-`--script`-Kontext erst nach einem abgewarteten
  `process_frame`, nicht synchron bei `add_child()`.
* `tests/integration/main_online_smoke_test.gd` - ein echter
  `MultipleMemoryServer` auf einem lokalen Port und zwei Instanzen von
  `main.tscn`, nur über die UI gesteuert (Lobby erstellen/beitreten,
  Start, komplette Partie, Abstimmung "Noch ein Spiel", "Beenden", ein
  Spieler verliert die Verbindung und wird übersprungen). Läuft auf dem
  echten Frame-Loop der Engine.
* `tests/integration/set_editor_smoke_test.gd` - der Set-Editor real:
  Speichern lokal und auf dem Server, Löschen, lokales Spielen mit
  Server-Sets.
* `tests/integration/group_count_smoke_test.gd` - Teile eines Sets
  spielen, große Bretter, Kärtchentexte.

## Client (`client/`)

```
main.gd (GameApp) ──▶ GameLobby (Rahmen)              Startscreen + Warteraum
      │                    └─ Memory-Set-Auswahl (main.gd)
      ├─ LocalSetupScreen (Rahmen)                    Hotseat-Setup
      │        └─ Memory-Set-Auswahl (main.gd)
      ├─ MemoryGameView (Spiel) ──▶ GameView (Rahmen)  Spielerleiste, Ergebnis, Beenden
      │        ├─ board_slot ◀── BoardView
      │        └─ GameSession: OnlineSession | LocalSession (Rahmen)
      └─ SetEditorView                                Sets anlegen (nur Windows-App)
```

**Startscreen/Warteraum.** Aussehen und Ablauf sind komplett der Rahmen.
Die folgende Logik liegt seit der Sammel-App My Little Games in
`addons/multiple_memory/app/multiple_memory_app.gd` (`MultipleMemoryApp`);
`client/main.gd` erweitert sie nur um die Server-Adresse. Sie liefert nur die Memory-Set-Auswahl des Hosts im
Warteraum (Gäste sehen sie nur) und "Sets bearbeiten" unter dem
Startscreen; "Lokal" neben "Lobby erstellen" schaltet der Rahmen ein
(`local_mode`). Das lokale Setup (`LocalSetupScreen`) verwendet dieselben
Maße, Abstände und Bausteine wie der Warteraum; die Set-Auswahl darin
kommt wieder aus `main.gd`.

**Spielbildschirm.** `MemoryGameView` aus dem Spielpaket: in der
Leerstelle von `GameView` das Kärtchenraster `BoardView` mit Flip-Animation
(rein kosmetisch, Entwicklungsauftrag §15). Es gibt bewusst keine
Textmeldungen ("X ist am Zug", "Kein Treffer"): wer dran ist, zeigt die
Namensfarbe in der Leiste, alles andere das Brett selbst.

**Lokal und online, ein Code.** Der Spielbildschirm spielt immer über eine
`GameSession` des Rahmens: `OnlineSession` schickt Züge an den Server,
`LocalSession` betreibt denselben `MultipleMemoryRoom` direkt auf dem
Gerät - mit denselben Aufrufen wie der Server, sodass beides nicht
auseinanderlaufen kann.

Farbe ist rein eine Client-Angelegenheit (nicht Teil von
`MemoryPlayerState`/`MemoryGameState`) - nur Anzeigewert, geführt wie in
`Room.player_colors` als Index in `GameColors.PLAYER_COLORS`.

## Content-Sets: zwei Orte (`addons/multiple_memory/app/content_library.gd`)

```
user://content/           "Lokal"    privat auf diesem Gerät
user://server_content/    "Server"   auf dem Server, öffentlich für jede Lobby
```

Fest eingebaute Sets gibt es nicht. `res://addons/multiple_memory/assets/content/` enthält nur das
Beispiel-Set, und das kopiert ein Server beim ersten Start einmalig zu
seinen Sets (`ContentLibrary.seed_examples()`, eine Markierungsdatei
verhindert, dass ein gelöschtes Beispiel wiederkommt). Danach ist es dort
ein Set wie jedes andere. Ein Gerät hat anfangs keine eigenen Sets: auch
das lokale Spiel bietet die Sets des Servers an (`addons/multiple_memory/app/server_catalog.gd`
fragt die Liste ab und holt ein Set mit Bildern, sobald es gespielt wird),
dazu die privaten des Geräts. Ohne Verbindung bleiben nur die privaten.

`addons/multiple_memory/ui/set_editor_view.gd` (nur in der Windows-App erreichbar, über
"Sets bearbeiten" unten auf dem Startscreen - `add_connect_extra()`) legt Sets an und fragt pro Set, wohin;
erfolgreiches Speichern führt direkt zurück zum Startscreen.
Ein Set ist dort eine Tabelle - Spalten sind die Rollen (`ContentRole`,
Bild oder Text, frei erweiterbar), Zeilen die Gruppen; mit drei Spalten
besteht jede Gruppe aus drei Kärtchen.
Dateiformat und Lesen/Schreiben sind in allen Fällen `ContentLoader` -
keine zweite Content-Pipeline.

* **Lokal:** eine Datei in `user://content/`. Taucht im lokalen Setup auf
  und beim Host im Warteraum, jeweils mit "(privat)". Wählt der Host ein
  privates Set, schickt `configure` das Set selbst mit; der Server
  prüft es (`ContentLoader.validate()`) und verwendet es nur für diesen
  Room (`MultipleMemoryRoom._custom_set`) - es landet nie im Katalog.
* **Server:** der Editor öffnet eine eigene kurze Verbindung und schickt
  `save_content_set`/`delete_content_set` mit dem Server-Passwort.
  `MultipleMemoryServer` prüft Passwort und Set, schreibt es nach
  `user://server_content/` (überlebt Neustarts und Deploys) und nimmt es
  in den Katalog auf, den sich alle Rooms teilen - offene Lobbys sehen es
  sofort. `list_content_sets` liefert den Katalog (ohne Passwort; Set-Inhalte
  sind kein Geheimnis, nur wo ein Kärtchen liegt).

Das Passwort kommt serverseitig aus der Umgebungsvariable
`MULTIPLE_MEMORY_ADMIN_TOKEN` (nicht von der Kommandozeile, damit es weder
in der Prozessliste noch im Repo steht); ohne sie sind Uploads abgeschaltet.
Weil ein Set-`id` zugleich Dateiname ist, lässt `validate()` nur
`a-z0-9_-` zu und begrenzt Gruppenzahl und Textlängen - alles, was über das
Netz hereinkommt, läuft dort durch.

## Hosting (`tools/deploy/deploy.env`, `addons/shared/tools/deploy/`)

Wie bei Color Party: der Godot-Server läuft als systemd-Dienst auf der VM
und spricht nur lokal `ws://` (127.0.0.1:9081); nginx davor terminiert TLS
und leitet `wss://multiple-memory.duckdns.org/ws` an ihn weiter. Die Skripte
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
`MultipleMemoryStateFilter`. Damit so eine Nachricht durchpasst, stellen
Client (`NetworkClient`) und Server ihre WebSocket-Puffer auf
`NetworkProtocol.MAX_MESSAGE_BYTES` (3 MiB); `ContentLoader` begrenzt die
Bilder eines Sets auf zusammen 1,5 MiB (rund 70 Fotos). Der Katalog für den Editor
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
