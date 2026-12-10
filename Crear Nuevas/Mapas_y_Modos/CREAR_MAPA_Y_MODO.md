# 🗺️ GUÍA: CREAR MAPAS 2.5D Y MODOS DE JUEGO

Esta guía documenta el flujo completo de autoría en `MapEditor3D`, baking de colisiones y mapa satelital, carga en `BaseMap.gd`, `FogOfWar`, reglas de zona en el servidor y registro de modos de juego en `AdminDash`.

---

## 1. ARQUITECTURA DE MAPAS 2.5D

Un mapa en **Descon** tiene **3 capas sincronizadas**:
1. **Escena 3D de autoría (`descon/tools/MapEditor3D_<ID>.tscn`)**: contiene el `Terrain3D`, luces/cielo, decoraciones `.glb`, portales, cofres, mercados y helpers de colisión (`CSGBox3D` / `CSGCylinder3D` / `CollisionPolygon3D`) + `TerrainColliders`.
2. **Escena contenedora 2D (`descon/scenes/maps/*.tscn`)**:
   - `Map_Loby.tscn` (`BaseMap.gd`, lobby `2000x2000`)
   - `Map_Exploracion.tscn` (`BaseMap.gd`, exploración `4000x4000`)
   - `Map_Evento.tscn` (`Map_Extraction.gd`, eventos/raids `10000x10000`)
   - `Map_Housing.tscn` (`Map_Housing.gd`, zona `100` `2000x2000`)
   `BaseMap._setup_3d_dynamic()` crea el único `SubViewport` compartido (`ViewportCanvas layer = -5`) e instancia adentro la escena `MapEditor3D_*.tscn`, mientras proyecta sus colisiones 3D a `StaticBody2D` (`collision_layer = 2`).
3. **Configuración autoritativa (`Server/config.json -> mapsConfig[zoneId]`)**: límites (`minX`, `minY`, `width`, `height`), spawn (`spawnX`, `spawnY`), `pvpMode` (`safe_zone`, `tranquila`, `partial_drop`, `full_drop`, `mandatory`, `inferno`), `minLevel`, `warpCost`, `unlockRequired`, `timeRestrictionsEnabled`/`allowedHours`, `dropMultiplier`, `music`, `ambience[]`, `spawns[]`, `resources[]` y `objects[]` (`door`, `market`, etc.).

---

## 2. PASO A PASO: CREAR UN MAPA NUEVO

### Paso 1: Crear la entrada base en `Server/config.json -> mapsConfig`
*(AdminDash no tiene botón "+ Crear Mapa" en UI; lee las claves existentes en `mapsConfig`)*:
- Elegí el `zoneId` siguiente (ej. `"12"`). Configurá `name`, `desc`, `visible: false` (hasta terminar), `minX`, `minY`, `width`, `height`, `spawnX`, `spawnY`, `pvpMode`, `objects: []`, `spawns: []`, `resources: []`, `ambience: []`.
- Rutas esperadas para el resolver automático de `BaseMap._resolve_map_editor_path(z_id)` y `WorldMapDialog.gd`:
  - Normal: `res://tools/MapEditor3D_<ID>_Mapa_<ID>.tscn` (ej. `MapEditor3D_8_Mapa_8.tscn`).
  - Eventos: `MapEditor3D_Evento_1_Extraccion.tscn` (10), `MapEditor3D_Evento_2_Defensa_Altar.tscn` (11), `MapEditor3D_Evento_3_PVP.tscn` (9).

### Paso 2: Escena 3D con `MapEditor3D` en Godot Editor
1. Creá `descon/tools/MapEditor3D_<ID>_Mapa_<ID>.tscn` con el script `res://tools/MapEditor3D.gd` (`@tool extends Node3D`) y su nodo hijo `ObjectsRoot` + nodo `Terrain3D`.
2. **Importante:** Al arrastrar `.glb` dentro de `ObjectsRoot`, `MapEditor3D.gd` les asigna `editor_only = true`, `obj_type` (`wall`, `door`, `chest`, `tower`, `decor`, `vault`, `loot`, `altar`, `portal`, `spawn`, `nexus`, `pillar`, `market`, `spawner`, `custom`) y sus `ASSET_COLLIDER_PRESETS`.
3. **Bake de colisiones 2D del terreno:** Ejecutá `trigger_bake_terrain` en el Inspector de `MapEditor3D`. Esto usa `TerrainCollisionBaker2D.bake_to_editor_scene(...)` para muestrear alturas sobre `terrain_height_threshold` (`0.8m`), vectorizar polígonos con `BitMap.opaque_to_polygons()` y guardar `terrain_polygons` dentro de `TerrainColliders`.
   *(Además, en runtime `Player._prevent_terrain_mountain_crossing` y `Entity._prevent_terrain_mountain_crossing_enemy` frenan cruces por gradiente de altura como respaldo).*
4. **Bake del mapa satelital (Minimap + WorldMap + AdminDash Radar):** Ejecutá `trigger_bake_satellite_map`. Genera y guarda automáticamente:
   - `res://assets/maps/terrain_zone_<ID>.png`
   - `res://../AdminDash/assets/maps/terrain_zone_<ID>.png`
5. **Guardar con `Ctrl+S`:** El plugin `tools/MapEditor3DPlugin.gd` intercepta `_save_external_data()` y llama a `save_to_server()`, escribiendo `mapsConfig[zone_id].objects` (con `scale`/`rotY`), límites y `terrainImage` directo en `Server/config.json`.
   > ⚠️ **Regla de Autoridad:** Para objetos 3D (`objects`), `MapEditor3D` manda en `scale` y `rotY` (el servidor los protege al guardar desde AdminDash); mientras que AdminDash manda en spawns, recursos, portales lógicos (`targetZone`, `targetX`, `targetY`), `ambience` y reglas PvP.

### Paso 3: Conectar en `World.gd` y `zoneHandler.js`
1. En `descon/scripts/systems/World.gd` (`_update_background`), verificar qué escena base instancia para tu `zone_id` (`Map_Loby.tscn`, `Map_Housing.tscn`, `Map_Evento.tscn` o por defecto `Map_Exploracion.tscn`).
2. En `descon/scripts/systems/FogOfWar.gd` (`FogOfWarManager`): ya crea el grid `64x64` (`VisionViewport`/`HistoryViewport`) y persiste por zona vía `"requestFog"` / `"updateFog"`. En móviles / calidad baja renderiza `fog_of_war_lite.gdshader` en `FogOfWarPlane`.
3. En `Server/handlers/zoneHandler.js` y `Server/utils/zoneUtils.js`:
   - `changeZone` valida automáticamente `visible`, `timeRestrictionsEnabled`/`allowedHours`, `minLevel`, `unlockRequired` (`unlockSystem.hasUnlock(user, 'map:' + zoneId)`), sellos `portalGate` y costo `warpCost` en OHCU.
   - Si tu mapa es un mapa especial bloqueado al warp normal (como `10`/`11`) o un string dinámico (`extract_*`, `arena_*`, `dungeon_*`), actualizar `normalizeZone()` en `Server/utils/zoneUtils.js`.

### Paso 4: Excluir del export si corresponde (opcional)
Recordar que `descon/tools/MapEditor3D_*.tscn` SÍ se exportan en `export_presets.cfg` porque `BaseMap.gd` y `WorldMapDialog.gd` las cargan por ruta en runtime.

---

## 3. PASO A PASO: CREAR UN MODO DE JUEGO / EVENTO NUEVO

Modos actuales en `Server/config.json -> gameModes`: `hunting`, `extraction`, `altar_defense`, `arenas` (más `hordeConfig` en raíz).

1. **Backend (`Server/systems/<MiModo>Manager.js` + `Server/server.js`):**
   - Mantén el estado de salas/colas/partidas en RAM dentro del manager (y vinculado a `state.js`).
   - Usa `normalizeZone()` para identificar instancias dinámicas (ej. `extract_${id}`, `arena_${id}`).
   - Registra los listeners socket (`joinMiModoQueue`, etc.) en `server.js` y, si requiere ticks periódicos (`1000ms` o `2000ms`), engánchalo en `gameLoop.js` o en su propio interval controlado con `hordeManager`/`extractionManager`.
   - Si otorga recompensas al salir/terminar, persistir con `savePlayerToDB(socketId)`.
2. **Cliente (`descon/`):**
   - Señales en `NetworkManager.gd` (`_dispatch_event`), UI de cola/invitación en `EventsPanel.gd` / `MainHUD.gd`, y lógica visual del mapa en `World.gd` / `BaseMap.gd` (o subclase de mapa como `Map_Extraction.gd`).
3. **AdminDash (`AdminDash/`):**
   - `AdminDash/index.html`: agregar `<div class="nav-link sub" onclick="setModeTab('mi_modo', this); showTab('modes')">...</div>` dentro de `#folder-modes`.
   - `AdminDash/js/app.js`: inicializar `config.gameModes.mi_modo` en `loginSuccess`, y agregar soporte en `initRadar()` / `addFromRadar()` si usa el radar táctico del modo.
   - `AdminDash/js/renderers/renderModes.js`: agregar `else if (currentModeTab === 'mi_modo')` en `renderModes()` renderizando dentro de `#modes-content`.
