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
* [ ] Phase 3 – Lokaler Godot-Client
* [ ] Phase 4 – Vollständiges lokales Spiel
* [ ] Phase 5 – Server
* [ ] Phase 6 – Online-Multiplayer
* [ ] Phase 7 – Browser-Unterstützung
* [ ] Phase 8 – Polishing

Aktuell existiert ausschließlich der **Game Core** (`game/core/`,
`game/memory/`) mit vollständiger Testsuite. Es gibt noch keine spielbare
Oberfläche, keinen Server und keine Exports.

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

## Starten des Clients / Servers, Windows-/Web-Build

Noch nicht verfügbar – folgt in den jeweiligen späteren Phasen (siehe
Projektstatus oben). Dieser Abschnitt wird erweitert, sobald Client (Phase
3/4), Server (Phase 5/6) und Exporte (Phase 7) existieren.

## Architektur

Siehe [ARCHITECTURE.md](ARCHITECTURE.md).
