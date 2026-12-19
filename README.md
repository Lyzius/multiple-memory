# Multiple Memory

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
* [x] Phase 6 – Online-Multiplayer (Startscreen/Lobby, Netzwerk-Client, End-to-End-Smoke-Test mit Sockets)
* [x] Phase 7 – Browser-Unterstützung (Web-Build, Anpassung an Hochkant-Bildschirme)
* [ ] Phase 8 – Polishing

Die App ist der gemeinsame Rahmen aus `addons/shared` mit dem Spiel aus
`addons/multiple_memory` darin: online gegen den Server oder lokal als
Hotseat-Spiel auf einem Gerät - Startscreen, Warteraum und
Spielbildschirm im gemeinsamen Design. Bricht die Verbindung mitten in
einer Partie ab, bleibt der Platz frei und man kann zurückkehren; wer
abwesend am Zug ist, wird nach einer Weile übersprungen. Die Windows-App
kann zusätzlich Content-Sets anlegen, privat oder für alle auf dem Server -
mit echten Bildern, die im Set mitreisen. Der Web-Build läuft unter
`https://multiple-memory.duckdns.org/`.

## Eigenständiges Projekt

Dieses Projekt ist der Godot-Stand von Multiple Memory vom 19.12.2026,
herausgelöst aus `Projekte/My Little Games/apps/multiple-memory`, damit es
unabhängig weiterläuft, während My Little Games umgebaut wird. Rahmen und
Spiel liegen hier als **normale Ordner**, nicht mehr als Git-Submodule -
das Projekt braucht nichts außerhalb dieses Ordners. Stand der beiden
Ordner beim Herauslösen: `addons/shared` = `general` @ `484e909`,
`addons/multiple_memory` = `games/multiple-memory` @ `e64b772`.

## Aufbau

Diese App ist der Rahmen mit eingesetztem Spiel - in der App selbst
liegt nur, was die App entscheidet (`client/main.gd`: der Server - Lokalmodus,
"Beenden", die Set-Auswahl in Warteraum und lokalem Setup, der
Set-Editor; `server/`: der Set-Katalog; die Content-Ablage). Alles andere
liegt in zwei Ordnern unter `addons/`:

* `addons/shared` - der Rahmen, für jede App gleich:
  `GameApp`, `GameServer`/`GameRoom`, `GameView`, Sitzungen (online und
  lokal), Networking, Test-Framework, `GameColors` und die UI-Bausteine
* `addons/multiple_memory` - das Spiel:
  Regeln, Content-Modell, `MultipleMemoryRoom`, der Spielbildschirm
  (`MemoryGameView`, `BoardView`) und `MultipleMemoryGame`, die
  Beschreibung des Spiels für den Rahmen

Siehe [ARCHITECTURE.md](ARCHITECTURE.md) für die Aufteilung im Einzelnen.

Nach einem frischen Clone:

```bash
godot --headless --import
```

(Der Schritt ist nötig, weil Godot neue `class_name`-Skripte in
Headless-Läufen erst nach einem Reimport erkennt.)

## Voraussetzungen

* [Godot 4.7+](https://godotengine.org/) (Engine, nicht .NET-Variante nötig)

## Tests ausführen

```bash
bash tools/run-tests.sh
```

Führt die Tests des Rahmens, des Spiels und der App aus (der eigentliche
Runner liegt in `addons/shared/tools/`). Setzt `GODOT` als Umgebungsvariable, falls die Engine nicht unter einem der
Standardpfade gefunden wird:

```bash
GODOT=/pfad/zu/Godot bash tools/run-tests.sh
```

Die Tests laufen vollständig headless, ohne Rendering - inklusive der
Server-Tests (Räume, ohne echte Sockets) und End-to-End-Tests, die zwei
Clients über echte WebSockets gegen einen Server im selben Prozess spielen
lassen.

## Eigene Content-Sets anlegen

Siehe [addons/multiple_memory/assets/content/README.md](addons/multiple_memory/assets/content/README.md) - dafür muss
kein Code oder Godot-Editor berührt werden, nur eine neue `.json`-Datei in
`addons/multiple_memory/assets/content/` angelegt werden.

## Starten des Clients

```bash
godot --path .
```

oder das Projekt im Godot-Editor öffnen und F5 drücken. Der Startscreen
bietet:

* **Erstellen** / **Beitreten** - online spielen: Name und Farbe wählen,
  eine Lobby erstellen oder per Lobby-Code beitreten. Der Host wählt im
  Warteraum das Content-Set und startet, sobald mindestens zwei Spieler da
  sind.
* **Lokal** (neben "Lobby erstellen") - Hotseat auf einem Gerät. Zur Wahl
  stehen die Sets des Servers und die eigenen privaten; ohne Verbindung
  nur die privaten.
* **Sets bearbeiten** (abgesetzt darunter, nur in der Windows-App) - der
  Set-Editor.

Der Client verbindet sich mit dem gehosteten Server
(`wss://multiple-memory.duckdns.org/ws`). Gegen einen Server auf dem eigenen
Rechner oder im LAN:

```bash
godot --path . -- --server=ws://localhost:9081
```

## Starten des Servers (lokal)

```bash
godot --headless --path . --script res://server/main.gd -- --port=9081 --bind=*
```

`--port=`/`--bind=` sind optional (Default: Port 9081, alle Interfaces).
Zum Ausprobieren auf einem Rechner: Server starten, dann den Client zweimal
mit `-- --server=ws://localhost:9081` starten.

## Sets auf dem Server

Welche Sets ein Host im Warteraum wählen kann, bestimmt der Server: alles,
was über den Set-Editor der Windows-App auf dem "Server" gespeichert wurde
- anfangs nur das Beispiel-Set, das wie jedes andere geändert oder
gelöscht werden kann. Dazu kommen beim Host
selbst seine privaten ("Nur lokal") Sets - die schickt sein Client für
genau diese Lobby mit, ohne dass sie öffentlich werden.

Hochladen und Löschen verlangt das Server-Passwort. Der Server liest es aus
der Umgebungsvariable `MULTIPLE_MEMORY_ADMIN_TOKEN`; ist sie nicht gesetzt,
nimmt er gar keine Sets an. Lokal zum Ausprobieren:

```bash
MULTIPLE_MEMORY_ADMIN_TOKEN=geheim godot --headless --path . --script res://server/main.gd
```

Auf der VM erzeugt `deploy.sh setup` einmalig ein zufälliges Passwort
(`deploy.sh secret` zeigt es an). Der Editor merkt es sich nach der ersten
erfolgreichen Eingabe auf diesem Gerät.

## Server hosten

Die Skripte dafür sind spielunabhängig und liegen in
`addons/shared/tools/deploy/`; was an Multiple Memory spezifisch ist (Name,
Port 9081, Domain), steht in `tools/deploy/deploy.env`. Der Server läuft
neben Color Party auf derselben VM, mit eigenem Dienst, eigenem
Verzeichnis und eigener Domain.

Vorher einmalig: `multiple-memory.duckdns.org` im DuckDNS-Dashboard auf die
öffentliche IP der VM zeigen lassen (oder `DUCKDNS_TOKEN=<token>` beim
`setup`-Aufruf mitgeben, dann erledigt das Skript es).

```bash
SERVER_HOST=<vm-ip> SSH_KEY=<pfad-zum-private-key> bash addons/shared/tools/deploy/deploy.sh setup
```

```bash
SERVER_HOST=<vm-ip> SSH_KEY=<pfad-zum-private-key> bash addons/shared/tools/deploy/deploy.sh server
```

`setup` ist einmalig (Dienst, nginx-Site, HTTPS-Zertifikat), `server` lädt
nach jeder Änderung das Projekt hoch und startet den Dienst neu. `status`
zeigt Zustand und letzte Log-Zeilen, `web` lädt später den Web-Export hoch.
IP und Schlüssel gehören nicht ins Repo.

## Web-Build

```bash
bash tools/export.sh web
```

exportiert nach `build/web/` (Export-Vorlagen für die installierte
Godot-Version müssen vorhanden sein); `deploy.sh web` lädt das Ergebnis
hoch. Im Browser gibt es keinen Set-Editor - gespielt wird mit den Sets
des Servers.

## Windows-Build

```bash
bash tools/export.sh windows
```

Eine einzelne `.exe` unter `build/windows/`, ohne weitere Dateien. Nur sie
hat den Set-Editor ("Sets bearbeiten" auf dem Startscreen).

## Architektur

Siehe [ARCHITECTURE.md](ARCHITECTURE.md).
