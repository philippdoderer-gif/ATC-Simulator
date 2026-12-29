# ATC Tower 3D – Munich (Godot 4.8)

3D tower view of Munich Airport (EDDM) built with **Godot 4.8** (Forward+ renderer).
Simulation only – not for real navigation.

## Open and run
1. Install Godot 4.8 (standard build) from godotengine.org.
2. In the project manager choose **Import** and pick `godot/project.godot`.
3. Press **F5**.

Controls: drag to look around, mouse wheel or pinch to zoom, select a flight strip, then use the buttons or type a call
(e.g. `Lufthansa 456 cleared to land runway 26 right`). "Binoculars" follows the selected aircraft.

## What is in it
| Area | Implementation |
|---|---|
| Terrain | Bavarian field patchwork shader, forests (canopy volumes + instanced trees), villages, **Alps** 70–118 km south with earth curvature and aerial perspective |
| Sky & weather | Own sky shader (sun, clouds, stars), real **sun position for Munich** (live clock or slider), clear / few clouds / overcast / rain / fog, volumetric fog, wet pavement with puddles and screen-space reflections |
| Materials | Procedural PBR: concrete slabs with joints, asphalt, rubber deposits, glass facades with lit windows at night |
| Airport | OpenStreetMap geometry: aprons, taxiways, runways, terminals, buildings, stands; runway/taxiway/approach lights incl. sequenced flashers and PAPI |
| Aircraft | Procedural airliner (airfoil-section wings, sharklets, nacelles, retractable gear), nav lights, strobes, beacon, landing lights |
| Flight physics | 3° glide path, flare, touchdown with gear compression and tyre smoke, derotation, braking, rotation at Vr and climb, go-arounds |
| Pathfinding | Aircraft taxi via A* over the real taxiway network; apron vehicles and ground crew use a baked navigation mesh (Recast/Detour) with RVO avoidance |
| Physics engine | Jolt Physics is selected as the 3D physics engine |

Quality: "High" enables SSAO, SSIL, SSR (rain), volumetric fog, TAA and 8k shadows; "Low" is meant for iPad/iPhone.

## Exporting
Install the export templates (Editor → Manage Export Templates), then Project → Export:
- **Windows / macOS / Linux**: full quality.
- **iOS (iPad/iPhone)**: needs a Mac with Xcode; uses the Mobile renderer.
- **Web**: Godot's web export only supports the Compatibility renderer, so volumetric fog, SSR and SSAO are not
  available there. The browser game in the repository root stays the main web version.

`data/muc.json` is generated from `src/data/d6_MUC.json` (map data © OpenStreetMap contributors, ODbL).
