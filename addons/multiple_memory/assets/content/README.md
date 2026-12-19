# Eigene Content-Sets anlegen

Du kannst ein neues Set anlegen, **ohne irgendetwas in Godot oder im Code zu
berühren** - einfach eine neue `.json`-Datei in diesen Ordner legen.

## Schnellstart

1. Kopiere [`beispiel.json`](beispiel.json) und gib der Kopie einen neuen
   Dateinamen, z. B. `weihnachten.json`.
2. Passe `id` und `name` an (die `id` muss im ganzen Ordner eindeutig sein).
3. Ersetze die `groups` durch deine eigenen Gruppen.
4. Starte das Spiel (bzw. lass es neu starten) - jede `.json`-Datei in
   diesem Ordner wird automatisch eingelesen.

Beim Start wird jede Datei geprüft; eine fehlerhafte Datei wird übersprungen
(mit einer Warnung), ohne die anderen Sets zu beeinträchtigen.

## Aufbau einer Set-Datei

```json
{
  "id": "weihnachten",
  "name": "Weihnachten",
  "roles": [
    { "id": "image_1", "content_type": "image", "label": "Bild" },
    { "id": "text_de", "content_type": "text", "label": "Text (Deutsch)" }
  ],
  "groups": [
    {
      "id": "weihnachtsbaum",
      "name": "Weihnachtsbaum",
      "members": {
        "image_1": "res://assets/graphics/content/weihnachten/baum.png",
        "text_de": "Weihnachtsbaum"
      }
    }
  ]
}
```

* **`roles`** - die "Rollen", die jede Gruppe ausfüllt. Jede Rolle hat einen
  `content_type` (`"image"` oder `"text"`) und ein `label` (nur für eine
  spätere Auswahl-Oberfläche, aktuell nicht sichtbar). Eine Partie braucht
  mindestens eine Bild- und eine Text-Rolle - lege also pro Set mindestens
  zwei Rollen an, eine von jedem Typ.
* **`groups`** - die inhaltlich zusammengehörigen "Dinge" (z. B. ein Tier,
  ein Weihnachtssymbol, ...). `id` muss innerhalb des Sets eindeutig sein,
  `name` ist nur zur Orientierung beim Bearbeiten.
* **`difficulty`** - optional, je Gruppe: 1 (leicht), 2 (mittel) oder
  3 (schwer). Danach lassen sich beim Spielen Gruppen auswählen; Gruppen
  ohne Angabe sind immer dabei.
* **`members`** - für **jede** in `roles` definierte Rolle muss hier ein
  Eintrag stehen, mit dem gleichen `id`-Wert als Schlüssel:
  * bei `content_type: "image"`: ein Bildpfad, z. B.
    `"res://assets/graphics/content/weihnachten/baum.png"` - lege die
    Bilddatei einfach unter `assets/graphics/content/<dein-set>/` ab und
    verweise von dort aus darauf.
  * bei `content_type: "text"`: der Text selbst, z. B. `"Weihnachtsbaum"`.

Wie viele Gruppen ein Set hat und wie viele Rollen aktiv sind, bestimmt
später in der Lobby der Host - du musst beim Anlegen des Sets also nicht an
eine bestimmte Rastergröße denken. Wichtig ist nur: **jede Gruppe braucht
für jede Rolle einen Eintrag**, auch wenn nicht jede Rolle in jeder Partie
am Ende genutzt wird.

## Alternative: Editor im Spiel

Die Windows-App hat einen Set-Editor: "Sets bearbeiten" unten auf dem
Startscreen. Ein Set ist dort eine Tabelle: oben legt man fest, woraus
jede Gruppe besteht - beliebig viele Mitglieder, jedes mit eigenem Namen
(z. B. "Flagge", "Hauptstadt") und der Wahl Bild oder Text, mindestens je
eines von beiden. Darunter stehen die Gruppen als Zeilen. Bilder wählt man als Datei vom eigenen Rechner. Beim Speichern
fragt der Editor, wo das Set liegen soll:

* **Nur lokal** - eine Datei im Benutzerordner dieses Geräts (nicht in
  `assets/content/`). Privat: lokal spielbar und in Lobbys, die man selbst
  hostet, aber für niemanden sonst auswählbar.
* **Auf dem Server** - öffentlich: jeder Host kann es wählen. Braucht das
  Server-Passwort (siehe Projekt-README "Sets auf dem Server").

`assets/content/` selbst enthält nur das Beispiel-Set. Es ist kein festes,
eingebautes Set: ein Server kopiert es beim ersten Start einmalig zu
seinen Sets, und dort ist es ein Set wie jedes andere - änderbar und
endgültig löschbar.

## Bilder

Ein Bild ist immer ein echtes Bild (PNG, JPG, WebP, BMP) - Emojis,
Platzhalter-Wörter oder Dateipfade als Ersatz gibt es nicht, ein solches
Set wird beim Laden abgelehnt. Die Bilder stecken verkleinert (längere
Kante 192 Pixel) direkt in der Set-Datei, unter `"images"`:

```json
"images": {
  "hund": { "format": "jpg", "data": "<Bilddaten, base64>" }
},
"groups": [
  { "id": "hund", "name": "Hund", "members": { "image_1": "hund", "text_de": "Hund" } }
]
```

Bei einer Bild-Rolle steht in `members` also der Schlüssel eines Eintrags
aus `"images"`. Von Hand schreibt man das nicht: der Set-Editor der
Windows-App erledigt Verkleinern und Einbetten bei der Dateiauswahl. Dass
alles in einer Datei liegt, ist Absicht - ein Set lässt sich so als Ganzes
speichern, auf den Server laden oder für eine Lobby mitschicken.

Das mitgelieferte `beispiel.json` (gezeichnete Formen) erzeugt
`tools/make_example_set.gd`.
