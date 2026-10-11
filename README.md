# Holiday Memory

Eine digitale Umsetzung eines Memory-artigen Kartenspiels mit **Gruppen statt
Paaren**: eine Gruppe kann aus mehr als zwei Kärtchen bestehen, und ihre
Mitglieder sind Bilder und Texte, die inhaltlich zusammengehören statt optisch
identisch zu sein.

Entwickelt mit **Godot 4.x / GDScript**, als Windows- und Web-Anwendung,
lokal und als serverautoritatives Online-Multiplayer-Spiel.

## Projektstatus

* [x] Phase 1 – Analyse der Regeln und Architektur
* [x] Phase 2 – Game Core + Tests
* [x] Phase 3 – Lokaler Godot-Client (Grid-Rendering, Klick → Flip)
* [x] Phase 4 – Vollständiges lokales Spiel (Setup, HUD, Flip-Animation, Game-Over)
* [x] Phase 5 – Server (Rooms, WebSocket-Protokoll, Server-Tests ohne Sockets)
* [ ] Phase 6 – Online-Multiplayer (echter Client-Netzwerk-Code, Smoke-Tests mit Sockets)
* [ ] Phase 7 – Browser-Unterstützung
* [ ] Phase 8 – Polishing

Aktuell existiert der **Game Core** mit vollständiger Testsuite, ein
**vollständiges lokales Hotseat-Spiel** (`client/`) mit Setup-Bildschirm,
Flip-Animation, HUD und Game-Over-Anzeige, und ein **Server** (`server/`)
mit Room/RoomManager und rohem JSON-über-WebSocket-Protokoll.
Was noch fehlt: der eigentliche Online-Client (Phase 6 - der Server lässt
sich schon jetzt mit einem beliebigen WebSocket-Testclient ansprechen, nur
Holiday Memorys eigener Godot-Client spricht noch nicht mit ihm), sowie
Exports.

## Abhängigkeiten (Git-Submodule)

Dieses Repo ist nur die Schnittstelle zwischen dem allgemeinen Design und
dem Spiel selbst (Szenen, Client-Glue, Socket-Server, Tests) - aufgebaut
analog zu `apps/color-party`. Alles andere kommt aus zwei Submodulen:

* `addons/shared` → `../../general` - alles Spielunabhängige, für jede App
  gleich: Networking-Grundbausteine, `SeededRng`, `GameAction`-Basisklasse,
  `Room`/`RoomManager`-Basisklassen, Test-Framework, `GameColors` und die
  UI-Bausteine (`BlinkingTitle`, `PlayerColorPicker`, `PlayerBar`,
  `EndGameDialog`, ...)
* `addons/holiday_memory` → `../../games/holiday-memory` - alles
  Spielspezifische (`GameState`/`Rules`/`Card`/Content-Modell/Actions/
  Events, `HolidayMemoryStateFilter`, `HolidayMemoryRoom`/
  `HolidayMemoryRoomManager`) - **die einzige Kopie**, nicht nur eine
  Referenz

Nach einem frischen Clone:

```bash
git submodule update --init --recursive
godot --headless --import
```

(Der zweite Schritt ist nötig, weil Godot neue `class_name`-Skripte in
Headless-Läufen erst nach einem Reimport erkennt.)

## Voraussetzungen

* [Godot 4.7+](https://godotengine.org/) (Engine, nicht .NET-Variante nötig)

## Tests ausführen

```bash
tools/run-tests.sh
```

Setzt `GODOT` als Umgebungsvariable, falls die Engine nicht unter einem der
Standardpfade gefunden wird:

```bash
GODOT=/pfad/zu/Godot tools/run-tests.sh
```

Die Tests laufen vollständig headless (`godot --headless --script
res://tests/test_runner.gd`), ohne Rendering oder laufende UI - inklusive
der Server-Tests (Room/RoomManager, ohne echte Sockets).

## Eigene Content-Sets anlegen

Siehe [assets/content/README.md](assets/content/README.md) - dafür muss
kein Code oder Godot-Editor berührt werden, nur eine neue `.json`-Datei in
`assets/content/` angelegt werden.

## Starten des Clients

Lokal, ohne Server/Netzwerk (reines Hotseat-Spiel):

```bash
godot --path .
```

oder das Projekt im Godot-Editor öffnen und F5 drücken. Lädt automatisch
jedes Content-Set aus `assets/content/*.json`.

## Starten des Servers

```bash
godot --headless --path . --script res://server/main.gd -- --port=9081 --bind=*
```

`--port=`/`--bind=` sind optional (Default: Port 9081, alle Interfaces).
Der Server lädt beim Start ebenfalls jedes Content-Set aus
`assets/content/*.json`.

## Windows-/Web-Build

Noch nicht verfügbar – folgt in Phase 7/8 (siehe Projektstatus oben).

## Architektur

Siehe [ARCHITECTURE.md](ARCHITECTURE.md).
