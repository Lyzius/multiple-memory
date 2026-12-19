## Zentrale Farbpalette für alle Spiele, die dieses Paket nutzen - damit
## Lobby/Startscreen/Dialoge über mehrere Spiele hinweg gleich aussehen,
## statt dass jedes Spiel seine eigenen Grautöne erfindet. Reine Daten,
## keine Logik. Spielspezifische Farben (z. B. Kartenfarben) gehören NICHT
## hierher, sondern ins jeweilige `games/<spiel>/`-Paket.
class_name GameColors
extends RefCounted

## Allgemeiner Seitenhintergrund (= Godots Default-
## `rendering/environment/defaults/default_clear_color`).
const PAGE_BACKGROUND := Color(0.3, 0.3, 0.3)

## Segmented Control "Pille auf Spur" (siehe shared/ui/segmented_control.gd).
const TAB_TRACK_BG := Color(0.2, 0.2, 0.2)
## Gedeckteres Grau-Weiß statt reinem Weiß - deutlich genug vom dunklen
## Track abgesetzt, aber nicht grell.
const TAB_PILL_BG := Color(0.65, 0.65, 0.65)
const TAB_PILL_BG_HOVER := Color(0.70, 0.70, 0.70)
## Dunkler Text auf der hellen Pille (aktive Option).
const TAB_ACTIVE_FONT_COLOR := Color(0.12, 0.12, 0.12)
## Gedimmter Text auf dem Track (inaktive Option) - deutlich blasser als der
## Seitentext, damit "gerade nicht gewählt" ohne Vergleich mit der Pille
## erkennbar ist.
const TAB_INACTIVE_FONT_COLOR := Color(0.62, 0.62, 0.62)
const TAB_INACTIVE_FONT_COLOR_HOVER := Color(0.8, 0.8, 0.8)
## Inaktive Option bleibt transparent (Track scheint durch) - nur beim
## Hover leicht sichtbar, sonst gäbe es dort kein Feedback.
const TAB_INACTIVE_BG_HOVER := Color(1, 1, 1, 0.06)

## Klein, unaufdringlich am Bildschirmrand (z. B. Server-Adresse im
## Startscreen).
const FOOTER_TEXT := Color(0.55, 0.55, 0.55)

## Dialog-Buttons (z. B. Spielende-Dialog), klar vom dunklen
## Dialog-Hintergrund abgehoben.
const DIALOG_BUTTON_BG := Color(0.28, 0.28, 0.30)
const DIALOG_BUTTON_BG_HOVER := Color(0.36, 0.36, 0.40)
const DIALOG_BUTTON_BG_PRESSED := Color(0.22, 0.22, 0.24)
const DIALOG_BUTTON_BG_DISABLED := Color(0.20, 0.20, 0.22)
const DIALOG_BUTTON_BORDER := Color(1, 1, 1, 0.25)

## Kleine Icon-/Hilfsbuttons (z. B. "Lobby-Code kopieren").
const ICON_BUTTON_BG := Color(0.18, 0.18, 0.18)
const ICON_BUTTON_BG_HOVER := Color(0.22, 0.22, 0.22)

## Aufklappende Listen-Panels (z. B. Dropdown-artige Auswahllisten).
const DROPDOWN_PANEL_BG := Color(0.13, 0.13, 0.13, 0.98)

## Die 6 Spieler-/Akzentfarben, an denen die Farbauswahl in der Lobby
## hängt (siehe ui/player_color_picker.gd) - fester Standard für alle
## Spiele, die dieses Paket nutzen, nicht nur Color Party. Ursprünglich
## Color Partys Kartenfarben (card_view.gd COLOR_MAP); hier als
## eigenständige, spielneutrale Palette geführt, damit ein Spiel ohne
## eigenes Kartenfarbkonzept (z. B. Multiple Memory) sie trotzdem für
## "Spieler X ist diese Farbe" verwenden kann, ohne `CardView` zu kennen.
## Die ersten fünf in Reihenfolge und Werten wie Color Partys COLOR_MAP/
## LOBBY_COLOR_NAMES; Orange kam dazu, damit auch sechs Spieler
## verschiedene Farben haben.
const PLAYER_COLORS: Array = [
	Color(0.85, 0.2, 0.2),   # Rot
	Color(0.2, 0.4, 0.85),   # Blau
	Color(0.85, 0.75, 0.15), # Gelb
	Color(0.55, 0.25, 0.75), # Lila
	Color(0.2, 0.7, 0.35),   # Grün
	Color(0.95, 0.5, 0.1),   # Orange
]
const PLAYER_COLOR_NAMES: Array = ["Rot", "Blau", "Gelb", "Lila", "Grün", "Orange"]
## What a color picker starts on before the player has chosen anything -
## Gelb, as in Color Party's lobby.
const DEFAULT_PLAYER_COLOR_INDEX := 2
