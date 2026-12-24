# Schrottgräber

Ein 3D-Grabspiel für Steam, gebaut mit [Godot 4.8](https://godotengine.org/download/).
Du gräbst dich mit Brechstange, Schrottgreifer, Trennschleifer und Bohrfahrzeug in einen riesigen Schrottberg, sammelst Müll und Funde ein, verkaufst alles am Computer von Schrott-Kurt und suchst das Auto aus Gold.

## Starten

1. Godot 4.8 öffnen, **Importieren** wählen und die Datei `project.godot` auswählen.
2. Mit F5 (Mac: Cmd+B) starten.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `scripts/game.gd` | Spielablauf, Einsammeln, Verkaufen, Bohrfahrzeug |
| `scripts/terrain.gd` | Verformbarer Schrottberg und seine Schichten |
| `scripts/junk.gd` | Woraus der Berg besteht: welche Gegenstände in welcher Schicht liegen, ihr Gewicht und ihr Platz |
| `scripts/loose_scrap.gd` | Ausgegrabener Schrott, der herumliegt und angezogen wird |
| `scripts/find.gd` | Alle Funde mit Wert, Tiefe, Seltenheit und Aussehen |
| `scripts/album.gd` | Sammlung der seltenen Stücke, bleibt über Spiele hinweg erhalten |
| `scripts/shop.gd` | Preise, Stufen und Wirkung aller Käufe |
| `scripts/shop_menu.gd`, `scripts/pictures.gd`, `scripts/bevel.gd` | Bildschirm des Computers, auf dem man verkauft und einkauft |
| `scripts/shop_building.gd`, `scripts/shop_computer.gd`, `scripts/surroundings.gd` | Hütte mit dem Computer, Schrottplatz und Licht |
| `scripts/view.gd` | Kamera und Stirnlampe, auch die Fahrt zum Computer |
| `scripts/quality.gd` | Senkt die Bildqualität, wenn der Rechner zu langsam ist |
| `scripts/player.gd`, `scripts/machine.gd` | Laufen und Fahren |
| `scripts/wares.gd` | Welches Modell zu welcher Ladenware gehört |
| `scripts/low_poly.gd` | Baukasten für einfache Formen in der Umgebung und bei den seltenen Funden |
| `locale/texts.csv` | Alle Texte auf Deutsch und Englisch |
| `models/junk.glb`, `textures/objects*.webp` | Alle Gegenstände, Werkzeuge, das Bohrfahrzeug, die Hütte und der Computer mit ihrer gemeinsamen Textur |
| `tools/junk/` | Baut die Modelle und die Textur, siehe unten |
| `tools/make_textures.py` | Erzeugt den Untergrund zwischen den Gegenständen und den Kies |

## Automatischer Spieltest

```
godot --headless --import
godot --headless --fixed-fps 60 res://tests/playtest.tscn
```

Der Test spielt vom ersten Gegenstand bis zum Goldauto. Er prüft auch Magnet, Müllsauger, Verkauf und Sammlung, und ob jede Schicht genug Geld für das nächste Werkzeug einbringt.

## Browser-Version bauen

```
godot --headless --export-release Web
python3 tools/package_web.py
```

Das Ergebnis liegt in `build/web`. Für Mac und Windows gibt es die Exporte `macOS` und `Windows`.
Der Ordner `build` mit den Unterordnern `web`, `macos` und `windows` muss vorher angelegt sein.

## Gegenstände ändern

```
pip install bpy pillow numpy
python3 tools/junk/make_atlas.py <Ordner mit materials.png, devices.png und prints.png>
python3 tools/junk/make_models.py
```

`make_atlas.py` schneidet die Bilder zu einer gemeinsamen Textur zurecht und zeichnet die Kacheln aus `drawn.py` dazu, zum Beispiel Segeltuch, Warnstreifen und Armaturen. `make_models.py` baut daraus die Modelle.
Werkzeuge und Waren stehen in `gear_models.py`, das Bohrfahrzeug in `vehicle.py`, Hütte und Computer in `shop_models.py`, die Grundformen in `shapes.py`.
Ein neuer Gegenstand braucht eine Funktion in `make_models.py` und einen Eintrag in `LAYERS` in `scripts/junk.gd`.

## Fremdes Material

Die Bilder für die Gegenstände wurden mit KI erzeugt (ElevenLabs, Modell Seedream). Das muss auf Steam im Fragebogen zum Inhalt angegeben werden.
Die Marken auf Dosen und Kartons sind erfunden. Vor dem Verkauf sollte man prüfen, ob es sie doch gibt.


Die Schrift [Lilita One](https://fonts.google.com/specimen/Lilita+One) steht unter der SIL Open Font License, siehe `fonts/lilita_one_license.txt`.
Die Schrift [DejaVu Sans Mono](https://dejavu-fonts.github.io) darf ebenfalls frei verwendet und mitgeliefert werden, siehe `fonts/dejavu_license.txt`.
