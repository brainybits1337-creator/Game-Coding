# Schrottgräber

Ein 3D-Grabspiel für Steam, gebaut mit [Godot 4.8](https://godotengine.org/download/).
Du gräbst dich mit Schaufel, Presslufthammer und Bohrfahrzeug in einen riesigen Schrottberg, sammelst Müll und Funde ein, verkaufst alles bei Schrott-Kurt und suchst das Auto aus Gold.

## Starten

1. Godot 4.8 öffnen, **Importieren** wählen und die Datei `project.godot` auswählen.
2. Mit F5 (Mac: Cmd+B) starten.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `scripts/game.gd` | Spielablauf, Einsammeln, Verkaufen, Bohrfahrzeug |
| `scripts/terrain.gd` | Verformbarer Schrottberg und seine Schichten |
| `scripts/loose_scrap.gd` | Ausgegrabener Schrott, der herumliegt und angezogen wird |
| `scripts/find.gd` | Alle Funde mit Wert, Tiefe, Seltenheit und Aussehen |
| `scripts/album.gd` | Sammlung der seltenen Stücke, bleibt über Spiele hinweg erhalten |
| `scripts/shop.gd` | Preise, Stufen und Wirkung aller Käufe |
| `scripts/shop_menu.gd`, `scripts/pictures.gd` | Ladenfenster und seine 3D-Bilder |
| `scripts/shop_building.gd`, `scripts/surroundings.gd` | Laden, Schrottplatz und Licht |
| `scripts/player.gd`, `scripts/machine.gd` | Laufen und Fahren |
| `scripts/low_poly.gd`, `scripts/wares.gd` | Baukasten für 3D-Modelle, Modelle der Ladenwaren |
| `locale/texts.csv` | Alle Texte auf Deutsch und Englisch |
| `tools/make_textures.py` | Erzeugt die Müll- und Kiestexturen |

## Automatischer Spieltest

```
godot --headless --import
godot --headless --fixed-fps 60 res://tests/playtest.tscn
```

Der Test spielt vom ersten Spatenstich bis zum Goldauto. Er prüft auch Magnet, Müllsauger, Verkauf und Sammlung, und ob jede Schicht genug Geld für das nächste Werkzeug einbringt.

## Browser-Version bauen

```
godot --headless --export-release Web
python3 tools/package_web.py
```

Das Ergebnis liegt in `build/web`. Für Mac und Windows gibt es die Exporte `macOS` und `Windows`.
Der Ordner `build` mit den Unterordnern `web`, `macos` und `windows` muss vorher angelegt sein.

## Fremdes Material

Die Schrift [Lilita One](https://fonts.google.com/specimen/Lilita+One) steht unter der SIL Open Font License, siehe `fonts/lilita_one_license.txt`.
