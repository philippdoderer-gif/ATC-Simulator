# ATC Simulator – Unreal Engine 5

Echte Flughäfen in 3D (Google Photorealistic 3D Tiles über Cesium), Himmel mit echter Sonne, Wolken, Nebel, Regen,
Lumen-Licht, dazu die komplette Simulation aus der Web-/Godot-Version: Tower, Ground, Center/Radar, Funkbefehle per Text.

## Einmalig installieren

1. **Epic Games Launcher** → Unreal Engine → **UE 5.5 oder neuer** installieren.
2. **Visual Studio 2022** (Community reicht) mit den Workloads
   *„Spieleentwicklung mit C++“* und *„Desktopentwicklung mit C++“* (inkl. Windows SDK).
3. **Cesium for Unreal** (kostenlos): im Epic Launcher → *Fab* → „Cesium for Unreal“ suchen →
   *Zur Engine hinzufügen* für deine UE-Version.
4. **Cesium-ion-Token** (kostenlos): auf <https://ion.cesium.com> anmelden → *Access Tokens* → Token kopieren.
   Dann unter *Asset Depot* → „Google Photorealistic 3D Tiles“ (Asset 2275207) zu „My Assets“ hinzufügen.

## Projekt starten

1. Repo herunterladen (Branch `claude/godot-tower-1798588061`) und den Ordner `unreal/ATCSim` öffnen.
2. Rechtsklick auf `ATCSim.uproject` → **Generate Visual Studio project files**.
3. `ATCSim.uproject` doppelklicken → Frage „Module fehlen, jetzt bauen?“ mit **Ja** beantworten.
   (Alternativ `ATCSim.sln` in Visual Studio öffnen, Konfiguration *Development Editor*, **F5**.)
4. Im Editor oben auf **Play** (oder Alt+P). Es erscheint das Hauptmenü.
5. Im Menü den **Cesium-ion-Token** einfügen, Flughafen und Position wählen → **Start**.
   Der Token wird lokal gespeichert (GameUserSettings.ini), nicht im Repo.

Ohne Token läuft die Simulation auf einer grünen Fläche – zum Testen reicht das.

## Bedienung

| Aktion | Eingabe |
|---|---|
| Umschauen | linke oder rechte Maustaste gedrückt ziehen |
| Zoom / Fernglas | Mausrad |
| Flugzeug auswählen | Flugzeug anklicken oder Strip rechts |
| Fernglas folgt Auswahl | **B** oder Häkchen links |
| Radar einblenden | **F2** oder Häkchen links |
| Befehle | Buttons unten oder Text, z. B. `Lufthansa 456 cleared to land runway 26 right` |

## Wenn etwas nicht klappt

Bitte schick mir:
- beim **Bauen**: den Text aus dem Fenster *Ausgabe/Output* in Visual Studio (die ersten Zeilen mit `error`),
- beim **Spielen**: einen Screenshot und *Window → Output Log* (Rechtsklick → Copy All),
- deine UE-Version und Cesium-Version.

Ich korrigiere den Code und du holst dir den neuen Stand.

## Aufbau

```
ATCSim/
  ATCSim.uproject            Projekt (Cesium-Plugin aktiv)
  Config/                    Lumen, Ray Tracing, Startkarte, GameMode
  Content/Data/*.json        Flughafendaten (OSM: Bahnen, Rollwege, Gates)
  Source/ATCSim/
    Core/                    reine C++-Simulation (ohne Unreal, mit g++ getestet)
    ATCWorld.*               Cesium, Himmel/Sonne/Wetter, Flugzeuge, Sim-Schleife
    ATCAircraft.*            Flugzeug aus Grundformen + Lichter (später echte Modelle)
    ATCTowerPawn.*           Kamera im echten Tower
    SATCMenu/SATCHud/SATCRadar  Oberfläche (Slate)
```

Nur Simulation – nicht für echte Navigation. Kartendaten © OpenStreetMap-Mitwirkende (ODbL),
3D-Daten © Google, über Cesium.
