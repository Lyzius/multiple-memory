# multiple-memory

> **In diesem Projekt:** kein Submodule, sondern ein normaler Ordner - siehe die README im Projektordner, "Eigenständiges Projekt". Der Text unten beschreibt den Stand in My Little Games.

Multiple Memory als Spiel für den Rahmen aus `general` - nur das, was
dieses Spiel ausmacht:

* Game Core: `MemoryGameState`/`MemoryRules`/`MemoryCard`/Content-Modell
  (`ContentSet`, `ContentCatalog`, ...)/Actions/Events, plus
  `state_filter.gd` (blendet den Inhalt noch verdeckter Kärtchen vor dem
  Versand aus)
* `server/multiple_memory_room.gd` (`MultipleMemoryRoom`, erweitert
  `GameRoom`) - Set und Gruppen wählen, Partie starten, aufdecken, Zug
  überspringen. Abstimmungen, Abwesende, Reconnect usw. sind der Rahmen.
* `ui/` - der Spielbildschirm: `MemoryGameView` (erweitert `GameView`)
  mit dem Kärtchenraster `BoardView`/`MemoryCardView`
* `app/` - was jede App mit diesem Spiel gleich macht:
  `MultipleMemoryApp` (erweitert `GameApp`: Lokalmodus und "Beenden" an,
  Set- und Gruppenwahl im Warteraum und im lokalen Setup, Set-Editor),
  `ContentLibrary` (wo Sets liegen), `ServerCatalog` (Sets beim Server
  erfragen). Die Server-Adresse setzt die App
* `ui/` außerdem: `SetEditorView` und die Gruppenauswahl
  (`GroupSelectionBox`, `GroupCountPicker`, `GroupExclusionDialog`)
* `server/memory_catalog_service.gd` (`MemoryCatalogService`) - der
  Set-Katalog eines Servers (auflisten, laden, hochladen, löschen); ein
  `GameServer` reicht ihm die Nachrichten weiter, die er nicht kennt
* `assets/content/` - das Beispiel-Set, das ein Server beim ersten Start
  übernimmt, und die Anleitung zum Set-Format
* `multiple_memory_game.gd` (`MultipleMemoryGame`) - die Beschreibung des
  Spiels für den Rahmen: Name, Spielerzahl, wer gewinnt, wie ein Punkt
  heißt ("1 Gruppe", "2 Gruppen"), und wie der Rahmen Raum, Zustand und
  Bildschirm erzeugt
* `tests/` - Regeln, Content-Laden und Raum; laufen in jeder App mit, die
  dieses Paket einhängt

Was nur eine App entscheidet - vor allem die Server-Adresse - liegt in
der App.

Anders als beim Color-Party-Pendant ist das hier **kein Snapshot**,
sondern der einzige Ort, an dem dieser Code liegt.

Liegt als `games/multiple-memory/` unter [My Little Games](../../) - ein eigenes
Repository, weil ein Submodule immer ein ganzes Repository einhängt: so
hängt eine App nur die Spiele ein, die sie braucht.

`content_images.gd` (`ContentImages`) macht aus Bilddateien die
verkleinerte, base64-kodierte Form, in der Bilder in einem `ContentSet`
mitreisen, und daraus wieder Texturen für die Karten.

`event.gd` liegt hier (nicht in `general`), weil seine `from_dict()`-
Dispatch-Logik bereits die konkreten Multiple-Memory-Event-Typen
(`card_flipped`, `group_completed`, ...) kennt und damit nicht
spielübergreifend generisch ist.

`content_loader.gd` zählt zum Game Core (reines GDScript, nutzt nur
`FileAccess`/`DirAccess`, keine Node-/UI-Abhängigkeit), obwohl es Dateien
liest - siehe `assets/content/README.md` für das Autoren-JSON-Format.

## Einbinden in ein Projekt

```bash
git submodule add <pfad-oder-url-zu-diesem-repo> addons/multiple_memory
git submodule add <pfad-oder-url-zu-general> addons/shared
git submodule update --init --recursive
godot --headless --import
```
