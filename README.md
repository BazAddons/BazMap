# BazMap

Explore Azeroth and Zephras Isle on a continuous, zoomable terrain map for World of Warcraft Forever. Follow the roads into town, check the next boat, or mark a spot for later.

## Install

Install **BazMap** and its required [**BazMap SD Maps**](https://www.curseforge.com/wow/addons/bazmap-sd-maps) dependency. CurseForge installs it automatically. For manual installation, extract both ZIPs into your Forever client's Interface/AddOns folder. The folders should be named BazMap and BazMapSD.

**BazMap HD Maps** is optional. Extract the HD download alongside the other folders as BazMapHD and restart WoW. BazMap automatically uses HD when the pack is enabled. Disable it to return to SD. Keep SD installed in both modes. Interface updates only require the small BazMap download. BazLib is bundled.

## Explore

- Press **M** or type **/bazmap**. Drag to pan, scroll at the cursor, click a highlighted zone or place name to zoom in, and right-click to zoom out.
- Search for towns, services and trainers. Use the magnifier to choose which layers appear.
- Shift-click to save a pin. Add notes, colors, favorites and sketches.
- Check flight connections, ferries, zeppelins, airships and the Deeprun Tram. Transport times are estimates.
- Browse dungeon and raid floor plans with approximate boss locations. Show party and raid members outdoors when position data is available.

Use **/bazmap settings** to customize the map. BazGPS and BazQuest provide optional navigation and quest integrations. Gathering locations are excluded from this release.

## Source

This repository contains the addon runtime. For development, install BazMapSD alongside the checkout. Map.lua and the map artwork here are inputs to the separate SD package. See the bundled license and attribution files for third-party components and data.

[Report an issue](https://github.com/BazAddons/BazMap/issues) | [Baz Addons](https://bazaddons.com)

## License

BazMap's original code, including v001, is available under the [MIT License](LICENSE). Third-party data, fonts, artwork and game assets retain their respective rights and licenses. See the bundled notices.
