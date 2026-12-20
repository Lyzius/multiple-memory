# general

> **In diesem Projekt:** kein Submodule, sondern ein normaler Ordner - siehe die README im Projektordner, "Eigenständiges Projekt". Der Text unten beschreibt den Stand in My Little Games.

Der Rahmen für die kleinen Godot-Spiele (Color Party, Multiple Memory, ...):
eine App ist dieser Rahmen mit einem eingesetzten Spiel. Alles, was in
jedem Spiel gleich läuft - Startscreen, Warteraum, Server, Abstimmungen,
Wiederverbinden, Lokalmodus, der Rahmen des Spielbildschirms, Design -
steht nur hier. Kein eigenständiges Godot-Projekt: eine App hängt es als
Submodule unter `addons/shared` ein.

## Rahmen, Spiel, App

| Wo | Was | Beispiel |
|---|---|---|
| **Rahmen** (`general`) | alles, was in jedem Spiel gleich ist | Lobby, "Noch ein Spiel", Beenden, Reconnect |
| **Spiel** (`games/<spiel>`) | Tatsachen und Regeln des Spiels | Regeln, Raum-Logik, Spielfeld, Name, Spielerzahl, wer gewinnt, "3 Miese" |
| **App** (`apps/<app>`) | was die App entscheidet | Server-Adresse, Icon, Lokalmodus an/aus, Beenden an/aus, Einstellungen im Warteraum, eigene Bildschirme (Set-Editor) |

Ein Spiel beschreibt sich dem Rahmen über einen `GameModule` (z. B.
`ColorPartyGame`); eine App ist ein `GameApp`, dem sie diesen Module gibt:

```gdscript
extends GameApp

func _configure() -> void:
	module = ColorPartyGame.new()
	default_server_url = "wss://color-party.duckdns.org/ws"
	quit_enabled = true
```

Der Server einer App ist ein `GameServer` mit den Räumen des Spiels:

```gdscript
var server := GameServer.new(GameServer.rooms_of(ColorPartyGame.new()), GameServer.Afk.AUTO_PLAY)
```

## Was der Rahmen kann

* **Warteraum** - Raum erstellen/per Code beitreten, Spielerliste, Host-
  Wechsel; was der Host einstellt, liefert die App
  (`GameApp._build_lobby_options()`), der Raum des Spiels prüft es
  (`GameRoom._configure()`). Läuft gerade ein Spiel, kann niemand aus dem
  Warteraum ein weiteres starten.
* **Spielstart** - der Host startet, alle im Raum spielen mit (auch wer
  noch beim letzten Ergebnis steht).
* **Ergebnis** - "Noch ein Spiel"/"Nächste Runde" ist eine Abstimmung mit
  "(n/N)"-Zähler. "Zurück zur Lobby" geht jeder für sich: der Zähler der
  anderen sinkt um 1, und sind weniger als die Mindestzahl übrig, wird
  "Noch ein Spiel" ausgegraut. Das nächste Spiel spielen die, die noch da
  sind.
* **Beenden** (App schaltet es ein) - online eine Abstimmung, lokal ein
  Klick mit Rückfrage.
* **Abwesende** - bricht die Verbindung mitten im Spiel ab, bleibt der
  Platz frei; zurück kommt man per Reconnect (im Browser auch nach einem
  Neuladen der Seite). Ist ein Abwesender am Zug, handelt der Server nach
  Ablauf der Wartezeit (`GameServer.Afk`): ein Zug nach Wahl des Spiels
  (`AUTO_PLAY`) oder überspringen (`SKIP_TURN`). Die Spielerleiste zeigt
  den Countdown.
* **Bildschirmtastatur** (`TouchKeyboard`) - auf Handy und Tablet im Browser
  öffnet ein Tipp in ein Eingabefeld die Tastatur des Geräts; der Bildschirm
  rückt so weit hoch, dass das Feld und das darunter sichtbar bleiben.
* **Lokalmodus** (App schaltet ihn ein) - alle an einem Gerät: Setup mit
  Spielerzahl, Namen und Farben, die Einstellungen der App darunter. Der
  Raum des Spiels läuft dann direkt auf dem Gerät (`LocalSession`), mit
  denselben Aufrufen wie auf dem Server.

## Struktur

**Rahmen einer App (`app/`)**

* `app/game_app.gd` - `GameApp`, die Wurzel jeder App - oder eines
  Spiels in einer größeren App (`exit_text`: ein Knopf zurück zu ihr,
  `join_code`: Startscreen gleich zum Beitreten vorbereitet): schaltet zwischen
  Startscreen/Warteraum, Spielbildschirm, lokalem Setup und den
  Bildschirmen der App, nimmt nach einem Verbindungsabbruch den Platz
  wieder ein. Die App füllt die Hooks (`_configure()`,
  `_build_lobby_options()`, `_update_lobby_options()`,
  `_on_lobby_built()`, `_build_local_options()`, `_prepare_local()`,
  `_local_config()`, `_local_context()`)
* `app/game_view.gd` - `GameView`, der Spielbildschirm eines Spiels, mit
  seiner Sitzung verdrahtet: Ergebnis-Buttons und Zähler, Beenden,
  Countdown Abwesender. Ein Spiel erweitert ihn um sein Spielfeld
* `app/game_session.gd` - `GameSession`, ein Spiel, wie der Bildschirm es
  sieht; `app/online_session.gd` (`OnlineSession`, über einen
  `GameClient`) und `app/local_session.gd` (`LocalSession`, der Raum des
  Spiels auf dem Gerät)
* `app/game_lobby.gd` - `GameLobby`, `OnlineLobby` mit `GameClient`
* `app/local_setup_screen.gd` - `LocalSetupScreen`, das lokale Setup
* `app/session_storage.gd` - `SessionStorage`, merkt sich den Platz im
  Browser über ein Neuladen hinweg
* `game/game_module.gd` - `GameModule`, was ein Spiel dem Rahmen sagt:
  Name, Beschreibung, Spielerzahl, Rangliste, Punktetext, Raum, Zustand
  und Events vom Netz, Spielbildschirm

**Server und Netz**

* `server/game_room.gd` - `GameRoom`, der Raum eines Spiels: Ablauf
  (Warteraum → Spiel → Ergebnis), wer mitspielt, Abstimmungen,
  Abwesende. Ein Spiel füllt die Hooks (`_start_game()`,
  `_apply_action()`, `_is_finished()`, `_state_for()`, ...)
* `server/game_server.gd` - `GameServer`, der Server jedes Spiels (das
  Protokoll steht oben in der Datei). Eine App kann ihn um eigene
  Nachrichten erweitern (`_on_extra_message()`)
* `server/game_room_manager.gd` - `GameRoomManager`, Räume aus einer
  Fabrikfunktion (`GameServer.rooms_of(module)`)
* `server/multi_game_room_manager.gd` - `MultiGameRoomManager`, für einen
  Server mit mehreren Spielen: jeder Raum ist vom Spiel, das sein
  Ersteller nennt, Lobby-Codes sind über alle Spiele eindeutig; der Code
  eines anderen Spiels wird abgelehnt (`wrong_game`), `find_room` verrät,
  zu welchem Spiel ein Code gehört. Wie mit Abwesenden umgegangen wird,
  legt `GameServer.afk_by_game` je Spiel fest
* `server/lobby_server.gd`, `server/game_socket_server.gd`,
  `server/room.gd`, `server/room_manager.gd`, `server/server_cli.gd` - die
  Schichten darunter: Lobby, Sockets, Raum-Grundlagen, Join-Codes,
  Kommandozeile (`--port=`, `--bind=`)
* `networking/client/game_client.gd` - `GameClient`, die Verbindung eines
  Clients zum `GameServer`; darunter `LobbyClient`, `NetworkClient`,
  `NetworkRequest` (eine einzelne Frage außerhalb jeder Lobby) und
  `networking/protocol.gd` (JSON-Encode/Decode)
* `game/core/rng.gd` - `SeededRng`, deterministischer Zufall mit Seed
* `game/core/action.gd`, `game/core/event.gd` - `GameAction`/`GameEvent`-
  Basisklassen

**Design und UI-Bausteine**

* `design/colors.gd` - `GameColors`, alle allgemeinen Farben und die
  Spielerfarben, damit alle Spiele optisch zusammenpassen
* `ui/game_theme.gd` - `GameTheme.apply(window)`, was alle Spiele am
  Standard-Aussehen von Godot ändern
* `ui/lobby_screen.gd` - `LobbyScreen`, Startscreen + Warteraum (Titel,
  Name/Farbe, "Erstellen"/"Beitreten", Lobby-Code, Spielerliste,
  Start/Verlassen); `ui/online_lobby.gd` - `OnlineLobby`, dasselbe mit
  Verbindung
* `ui/game_screen.gd` - `GameScreen`, das Layout jedes Spielbildschirms:
  Spielerleiste oben, Spielfeld mittig (`board_slot`), optionale Reihe
  darunter (`bottom_slot`), Ergebnis-Dialog, "Beenden" oben rechts
* `ui/player_bar.gd` - `PlayerBar`, die Spielerleiste: höchstens 3 pro
  Reihe, Name oben, eine Statuszeile darunter. Die Leerstellen füllt das
  Spiel: `name_suffix` (z. B. Miese, Countdown) und `status_text` (z. B.
  "5 Karten", "2 Gruppen")
* `ui/end_game_dialog.gd` - `EndGameDialog`: Titel, Rangliste, ein
  Konsens-"Weiter"-Button mit "(n/N)" (ausgegraut, wenn zu wenige übrig
  sind), optional "Zurück zur Lobby"
* `ui/blinking_title.gd`, `ui/segmented_control.gd`,
  `ui/player_color_picker.gd`, `ui/copy_button.gd`, `ui/dialog_button.gd`,
  `ui/confirm_dialog.gd`, `ui/dropdown_style.gd`, `ui/footer_label.gd`,
  `ui/content_scaler.gd`, `ui/platform.gd` - die kleineren Bausteine

**Werkzeuge und Tests**

* `tools/run-tests.sh` - alle Tests einer App: die der App, des Rahmens
  und des Spiels (`tests/unit/`, `addons/*/tests/unit/`, je
  `tests/integration/`)
* `tools/export.sh` - Web- bzw. Windows-Build einer App
* `tools/deploy/` - Server (und Web-Build) einer App auf eine VM bringen;
  Spiel, Port und Domain kommen aus der `deploy.env` der App
* `tests/test_framework.gd` - minimaler Headless-Test-Runner;
  `tests/run_unit_tests.gd` findet alle Suites
* `tests/frame_test_room.gd`, `tests/frame_test_game.gd` - ein winziges
  Testspiel, mit dem der Rahmen ohne echtes Spiel getestet wird;
  `tests/frame_test_net.gd` - Server und Clients von Hand gepollt, für
  Online-Tests von Rahmen und Spielen

## Einbinden in ein Projekt

```bash
git submodule add <pfad-oder-url-zu-diesem-repo> addons/shared
git submodule update --init --recursive
```

Referenzen laufen über Godots globale `class_name`-Registrierung - der
Pfad spielt keine Rolle, nur der Name muss projektweit eindeutig sein.

**Nach dem Einhängen/Aktualisieren:** Godot erkennt neue `class_name`-
Skripte in Headless-Läufen erst nach einem Reimport:

```bash
godot --headless --import
```
