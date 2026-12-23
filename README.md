# Schatzgräber

Ein 3D-Grabspiel für Steam, gebaut mit [Godot 4.8](https://godotengine.org/download/).
Du gräbst dich mit Schaufel, Presslufthammer und Bohrfahrzeug in die Tiefe, verkaufst deine Funde und suchst den goldenen Sarkophag.

## Starten

1. Godot 4.8 öffnen, **Importieren** wählen und die Datei `project.godot` auswählen.
2. Mit F5 (Mac: Cmd+B) starten.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `scripts/game.gd` | Spielablauf, Funde einsammeln, Laden, Bohrfahrzeug |
| `scripts/terrain.gd` | Verformbare Erde und Gesteinsschichten |
| `scripts/find.gd` | Alle Funde mit Wert, Tiefe und Aussehen |
| `scripts/shop.gd` | Preise und Wirkung aller Käufe |
| `scripts/player.gd`, `scripts/machine.gd` | Laufen und Fahren |
| `scripts/surroundings.gd` | Wiese, Laden, Licht |
| `locale/texts.csv` | Alle Texte auf Deutsch und Englisch |

## Automatischer Spieltest

```
godot --headless --import
godot --headless --fixed-fps 60 res://tests/playtest.tscn
```

Der Test spielt vom ersten Spatenstich bis zum Sarkophag und prüft dabei auch, ob jede Schicht genug Geld für das nächste Werkzeug einbringt.

## Browser-Version bauen

```
godot --headless --export-release Web
python3 tools/package_web.py
```

Das Ergebnis liegt in `build/web`. Für Mac und Windows gibt es die Exporte `macOS` und `Windows`.
Der Ordner `build` mit den Unterordnern `web`, `macos` und `windows` muss vorher angelegt sein.
