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
* [ ] Phase 5 – Server
* [ ] Phase 6 – Online-Multiplayer
* [ ] Phase 7 – Browser-Unterstützung
* [ ] Phase 8 – Polishing

Aktuell existiert der **Game Core** (`game/core/`, `game/memory/`) mit
vollständiger Testsuite, sowie ein **vollständiges lokales Hotseat-Spiel**
(`client/`) mit Setup-Bildschirm (Spieleranzahl/-namen/-farben,
Content-Set-Auswahl), Flip-Animation, HUD und Game-Over-Anzeige.
Content-Sets werden aus `assets/content/*.json` geladen. Es gibt noch
keinen Server, kein Online-Multiplayer und keine Exports.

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
res://tests/test_runner.gd`), ohne Rendering oder laufende UI.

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

## Server, Windows-/Web-Build

Noch nicht verfügbar – folgt in den jeweiligen späteren Phasen (siehe
Projektstatus oben).

## Architektur

Siehe [ARCHITECTURE.md](ARCHITECTURE.md).
