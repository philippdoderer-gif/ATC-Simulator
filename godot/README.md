# ATC Simulator 3D (Godot 4.8)

3D tower view of **Munich (EDDM), Frankfurt (EDDF) and London Heathrow (EGLL)** built with **Godot 4.8** (Forward+ renderer).
Simulation only – not for real navigation.

## Open and run
1. Install Godot 4.8 (standard build) from godotengine.org.
2. In the project manager choose **Import** and pick `godot/project.godot`.
3. Press **F5**.

Play in the browser: https://philippdoderer-gif.github.io/ATC-Simulator/3d/ (web build, Compatibility renderer).

Main menu: choose the airport, your position (**Tower**, **Ground**, **Ground + Tower**, **Center (radar)** or **All positions**), the traffic level and single player or multiplayer.
The position you do not work is handled by an AI controller; its radio calls are shown dimmed.

Calls you can give:
- Ground: `pushback approved`, `taxi to holding point`, `taxi to stand`, `hold position`, `continue taxi`
- Tower: `cleared to land`, `line up and wait`, `cleared for takeoff`, `go around`
- Center: `radar contact`, `turn left heading 250`, `descend 5000` / `climb flight level 110`, `speed 210`, `direct ROKIL`, `cleared ILS approach`, `contact tower`, `contact next sector`

Center works a radar scope (range rings, extended centrelines, entry/exit fixes from the browser game, trails, data blocks,
3 NM / 1000 ft separation alert). Arrivals enter at the published entry fixes, are vectored to the ILS and handed to Tower;
departures are handed from Tower to Center after takeoff.

Multiplayer: one player chooses "host new room" and shares the 5-letter room code, the others "join room" with a different
position. It uses the same public MQTT brokers as the browser game (WebSocket), so no own server is needed; the host runs the
simulation and the AI works every position nobody has taken.

Controls: drag to look around, mouse wheel or pinch to zoom, select a flight strip, then use the buttons or type a call
(e.g. `Lufthansa 456 cleared to land runway 26 right`). "Binoculars" follows the selected aircraft.

## What is in it
| Area | Implementation |
|---|---|
| Terrain | Field patchwork shader, forests (canopy volumes + instanced trees), villages; **Alps** south of Munich, **Taunus** north-west of Frankfurt, low hills near London – with earth curvature and aerial perspective |
| Sky & weather | Own sky shader (sun, clouds, stars), real **sun position for the airport** (live local time incl. summer time, or slider), clear / few clouds / overcast / rain / fog, volumetric fog, wet pavement with puddles and screen-space reflections |
| Materials | Procedural PBR: concrete slabs with joints, asphalt, rubber deposits, glass facades with lit windows at night |
| Airport | OpenStreetMap geometry: aprons, taxiways, runways, terminals, buildings, stands; runway/taxiway/approach lights incl. sequenced flashers and PAPI |
| Aircraft | Procedural airliner (airfoil-section wings, sharklets, nacelles, retractable gear), nav lights, strobes, beacon, landing lights |
| Flight physics | 3° glide path, flare, touchdown with gear compression and tyre smoke, derotation, braking, rotation at Vr and climb, go-arounds |
| Traffic | Airlines, aircraft types and destinations per airport (from the browser game), pushback, taxi, hand-offs Ground ↔ Tower, scoring incl. penalties for unsafe clearances and waiting pilots |
| Pathfinding | Aircraft taxi via A* over the real taxiway network; apron vehicles and ground crew use a baked navigation mesh (Recast/Detour) with RVO avoidance |
| Physics engine | Jolt Physics is selected as the 3D physics engine |

Quality: "High" enables SSAO, SSIL, SSR (rain), volumetric fog, TAA and 8k shadows; "Low" is meant for iPad/iPhone.

## Export

Web: `export_presets.cfg` contains a "Web" preset (single-threaded, works on GitHub Pages without special headers):
`godot --headless --path godot --export-release Web export/web/index.html`, then copy `export/web/*` to `/3d/` on `main`.
ing
Install the export templates (Editor → Manage Export Templates), then Project → Export:
- **Windows / macOS / Linux**: full quality.
- **iOS (iPad/iPhone)**: needs a Mac with Xcode; uses the Mobile renderer.
- **Web**: Godot's web export only supports the Compatibility renderer, so volumetric fog, SSR and SSAO are not
  available there. The browser game in the repository root stays the main web version.

`data/muc.json`, `fra.json`, `lhr.json` are generated from `src/data/d6_*.json` (map data © OpenStreetMap contributors, ODbL).
