# Schrottgräber

Ein 3D-Grabspiel für Steam, gebaut mit [Godot 4.8](https://godotengine.org/download/).
Du gräbst dich mit Brechstange, Schrottgreifer, Trennschleifer und Bohrfahrzeug in einen riesigen Schrottberg, sammelst Müll und Funde ein, verkaufst alles am Computer von Schrott-Kurt und suchst das Auto aus Gold.
Das geht allein oder zu zweit, mit einer Figur, die man selbst gestaltet.

## Starten

1. Godot 4.8 öffnen, **Importieren** wählen und die Datei `project.godot` auswählen.
2. Mit F5 (Mac: Cmd+B) starten.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `scripts/game.gd` | Spielablauf, Einsammeln, Verkaufen, Bohrfahrzeug |
| `scripts/main_menu.gd`, `scripts/stage.gd`, `scripts/dressing_room.gd`, `scripts/ui.gd` | Hauptmenü mit der eigenen Figur, Seite „Meine Figur“, Aussehen der Knöpfe |
| `scripts/save_game.gd`, `scripts/profile.gd` | Drei Spielstände, dazu Name und Figur des Spielers |
| `scripts/team.gd`, `scripts/reach.gd`, `scripts/neighbours.gd`, `scripts/partner.gd` | Zu zweit spielen: Verbindung, Einladungs-Codes, Suche im eigenen Netz und der Mitspieler, den man sieht |
| `scripts/looks.gd`, `scripts/tailor.gd`, `scripts/worker.gd`, `scripts/motion.gd` | Auswahl für die Figur, ihr Körper mit Kleidung und Haaren, ihre Bewegungen |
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
| `models/worker.bin`, `textures/worker/` | Körper, Kleidung und Haare der Figur |
| `tools/junk/` | Baut die Modelle und die Textur, siehe unten |
| `tools/worker/` | Baut die Figur, siehe unten |
| `tools/make_textures.py` | Erzeugt den Untergrund zwischen den Gegenständen und den Kies |

## Automatischer Spieltest

```
godot --headless --import
godot --headless --fixed-fps 60 res://tests/playtest.tscn
```

Der Test spielt vom ersten Gegenstand bis zum Goldauto. Er prüft auch den allerersten Start, Speichern und Laden, Magnet, Müllsauger, Verkauf und Sammlung, und ob jede Schicht genug Geld für das nächste Werkzeug einbringt. Mit `-- --part=1` bis `-- --part=3` laufen drei Teile gleichzeitig.

Für das Spiel zu zweit laufen zwei Spiele gleichzeitig. Sie prüfen, ob beide denselben Schrottplatz sehen:

```
godot --headless --max-fps 60 res://tests/duo.tscn -- --host
godot --headless --max-fps 60 res://tests/duo.tscn -- --guest
```

## Zu zweit spielen

Das geht in der Version für Mac und Windows, nicht im Browser. Einer öffnet sein Spiel, der andere kommt dazu.

- Im selben Netz findet das Spiel des anderen sich von selbst.
- Über das Internet schickt der eine dem anderen einen Einladungs-Code und trägt dessen Antwort-Code ein. Danach sind beide Rechner direkt verbunden, ein eigener Server ist nicht nötig.
- Die Codes enthalten die Internet-Adresse des Anschlusses. Sie wird bei öffentlichen STUN-Servern von Telekom, 1&1, sipgate und Google abgefragt (`servers` in `scripts/reach.gd`). Das gehört vor dem Verkauf in die Datenschutzerklärung.
- Manche Anschlüsse, zum Beispiel im Mobilfunk, lassen keine direkte Verbindung zu. Mit den Einladungen von Steam fällt diese Grenze weg.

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

## Figur ändern

```
python3 tools/worker/make_worker.py <Ordner data von MakeHuman 1.1.1> .
```

Das Programm macht aus den Körpern, Kleidern und Haaren von MakeHuman eine kleine Datei und eigene Texturen. Es gibt nur einen Körper: Geschlecht, Alter, Statur und Gesicht verschieben seine Punkte, und Kleidung und Haare hängen an diesen Punkten.
Neue Kleidungsstücke, Frisuren und Farben brauchen einen Eintrag in `make_worker.py` und in `scripts/looks.gd`.

## Fremdes Material

Die Figur beruht auf dem Körper, der Kleidung und den Haaren von [MakeHuman](http://www.makehumancommunity.org). Das Projekt hat dieses Material inzwischen unter CC0 freigegeben. Verwendet wurde das ältere Paket `makehuman-data` 1.1.1, in dessen Dateien noch die AGPL genannt ist. Vor dem Verkauf sollte man die Lizenz deshalb noch einmal prüfen oder die Figur aus der neuen Version bauen.

Die Bilder für die Gegenstände wurden mit KI erzeugt (ElevenLabs, Modell Seedream). Das muss auf Steam im Fragebogen zum Inhalt angegeben werden.
Die Marken auf Dosen und Kartons sind erfunden. Vor dem Verkauf sollte man prüfen, ob es sie doch gibt.

Die Schrift [Lilita One](https://fonts.google.com/specimen/Lilita+One) steht unter der SIL Open Font License, siehe `fonts/lilita_one_license.txt`.
Die Schrift [DejaVu Sans Mono](https://dejavu-fonts.github.io) darf ebenfalls frei verwendet und mitgeliefert werden, siehe `fonts/dejavu_license.txt`.
