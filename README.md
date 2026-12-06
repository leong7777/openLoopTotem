# Open Loop Totem

Bachelorprojekt Interaktive Medien. Ein physischer Tagesplan: Aufgaben werden am Handy angelegt, auf Elemente an einem Stab übertragen und am Stab bearbeitet. Das iPhone steckt hinter einer Maske in der Box und dient als Display.

Die App bildet genau **einen Tag** ab. Sie ist keine To-do-App und keine Langzeitplanung. Sie richtet das Objekt ein und begleitet es als Anzeige. Höchstens sieben Aufgaben, so viele wie Plätze am Stab.

## Ablauf

1. **Planen (Handy in der Hand):** bis zu sieben Aufgaben anlegen. Titel ist Pflicht, Kategorie und Beschreibung sind optional und erscheinen nur im Jetzt-Platz.
2. **In die Box:** Handy hinter die Maske stecken. Das obere Fenster zeigt jede Aufgabe einzeln („Element aufstecken“). Das nächste Element, das auf einen freien Platz gesteckt wird, gehört zu ihr.
3. **Arbeiten:** Element in den Jetzt-Platz → die Aufgabe steht groß oben. Noch offen → zurück auf einen beliebigen Platz, die Aufgabe wandert mit. Abnehmen allein erledigt nichts.
4. **Erledigt:** Haken-Knopf durch die Maske drücken. Das Licht leuchtet, bis das Element vom Stab genommen und in den Speicher gelegt ist. Nochmal drücken, solange das Element im Jetzt-Platz steckt, nimmt es zurück.
5. **Feierabend:** Rückblick „Heute geschafft“ mit den Titeln, ohne Zahl. Offenes am Stab lassen (morgen wieder da) oder den Plan zurücksetzen.

Bewusst nicht: Anmeldung, Push-Mitteilungen, Streaks, Punkte, Zähler, Prioritäten, Belohnung, Langzeitplanung.

## Aufbau

```
App/OpenLoopStab/                 Xcode-Projekt (SwiftUI, iOS 27)
  OpenLoopKulisse/
    MyApp.swift                   Einstieg, Erster Start oder Planen
    StabStore.swift               Logik: Aufgaben, Zuordnung Element ↔ Aufgabe, Erledigt, Feierabend
    BoxConnection.swift           Bluetooth zum Stab, merkt sich die gekoppelte Box
    PlanView.swift                „Heute“ mit sieben Zeilen, Aufgabe anlegen/bearbeiten
    DayEndView.swift              Feierabend
    OnboardingView.swift          Erster Start, Einsteck-Erklärung (Platzhalter für Animation)
    StabView.swift                Box-Ansicht hinter der Maske
    MaskLayout.swift              Lage der Maskenausschnitte
    SettingsView.swift            Einstellungen, versteckter Bereich „Entwicklung“
    Theme.swift                   Farben, Schrift (Instrument Sans), Knöpfe
    Fonts/                        Instrument Sans (.ttf), wird automatisch geladen
Arduino/OpenLoopKulisseStab/      ESP32-Sketch: Stab-Erkennung + Bluetooth
3d/Kulisse_v5/                    Skript für Säule, Fuß, Elemente (STL mit python3 kulisse_v5.py erzeugen)
index.html                        frühere Web-Test-App des Box-Prototyps mit NFC (nicht mehr aktiv)
```

## Hardware

- **ESP32 DevKit**, esp32-Core 4.x (neue BLE-Bibliothek).
- **Stab:** 7 Plätze + Jetzt-Platz, magnetische 8-mm-Pogo-Stecker (2-polig). Pins 32, 33, 25, 26, 27, 14, 13 (Platz 1–7) und 4 (Jetzt).
- **Elemente:** je ein Widerstand als Kennung, gemessen über die internen Pull-ups des ESP32.

| Element | E1 | E2 | E3 | E4 | E5 | E6 | E7 |
|---|---|---|---|---|---|---|---|
| Widerstand | 3,3k | 4,7k | 6,8k | 10k | 22k | 15k | 33k |

- **Bluetooth:** Service `6f4c0001-7a3e-4b8e-9d4f-0c1e5a7b2d10`, Kanal STAB `6f4c0003-…` sendet alle Plätze als Text, z. B. `E4,-,E1,-,-,-,-,E3` (P1…P7, Jetzt; `-` leer, `?` Kontaktfehler).
- Ein Wert gilt nach 6 gleichen Messungen (ca. 0,4 s), damit ein halb eingerasteter Stecker nicht falsch erkannt wird.

## Inbetriebnahme

1. Sketch in der Arduino IDE öffnen, Board „ESP32 Dev Module“, hochladen. Serieller Monitor 115200 Baud. Befehle: `mv` (Messwerte), `set 3 E5` / `clr 3` (Platz simulieren), `live`.
2. Xcode-Projekt öffnen, Team wählen, auf dem iPhone ausführen. Mit kostenlosem Apple-Konto läuft die App nach 7 Tagen ab und muss neu aufgespielt werden.
3. Beim ersten Start die Box einschalten, die App koppelt sie und verbindet sich danach nur mit ihr.

## Entwicklung

In der App: Einstellungen → fünfmal auf „Version“ tippen. Dann gibt es:
- **Testmodus:** Plätze ohne Stecker werden durch Antippen in der Maske simuliert.
- **Ausrichten:** in der Box lang auf das obere Fenster drücken → „Ausrichten“.
- **Maskenlage als Code kopieren:** Werte in `MaskLayout.swift` als Startwerte eintragen.

Alle Daten bleiben lokal auf dem Gerät.
