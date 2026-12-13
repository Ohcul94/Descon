# 🧱 GUÍA: CREAR NUEVOS PBR (TERRENO Y PAREDES 3D) EN DESCON

> **Uso rápido cuando descargues un material nuevo:**
> 1. Bajá los mapas de Poly Haven en `descon/Mapas/assets/Mapa<N>/Terreno/<Nombre del Material>/`.
> 2. Decile a la IA: *"Leé `Crear Nuevas/Mapas_y_Modos/CREAR_PBR_Y_ESTRUCTURAS.md` y aplicá el PBR de `<carpeta>` al terreno / a las paredes del Mapa `<N>`."*

---

## 1. POR QUÉ TERRAIN3D Y PAREDES USAN FORMATOS DISTINTOS

En **Descon** (`Godot 4.7.2`, renderer `GL Compatibility`), el suelo y las estructuras 3D usan pipelines distintos:

| Uso | Sistema en Godot | Mapas que exige | Dónde vive |
| :--- | :--- | :--- | :--- |
| **Piso / Terreno** | `Terrain3D` (`Terrain3DTextureAsset`) | **2 archivos RGBA empaquetados**:<br>1. `packed_albedo_height.png` (RGB = Albedo, A = Height/Disp)<br>2. `packed_normal_roughness.png` (RGB = Normal GL, A = Roughness) | `MapEditor3D_*.tscn` → nodo `Terrain3D` + fallback Web en `BaseMap.gd` (`_fix_scene_floor_to_black`) |
| **Paredes, Barricadas, Torres, Props** | `StandardMaterial3D` / `.glb` (`glTF 2.0`) | **3 mapas PBR estándar (ORM)**:<br>1. Difuso (`diff`) → `baseColorTexture`<br>2. Normal GL (`nor_gl`) → `normalTexture`<br>3. ORM (`arm`: R=AO, G=Roughness, B=Metallic) → `occlusionTexture` + `metallicRoughnessTexture` | `descon/Mapas/assets/Mapa<N>/Paredes/<Conjunto>/*.glb` |

> ⚠️ **Regla crítica de terreno vs paredes:**
> No apliques el archivo `*_arm_*` a `Terrain3D`, ni uses los archivos `packed_*` de `Terrain3D` como ORM de un `.glb`. Cada sistema requiere su empaquetado propio.

---

## 2. QUÉ DESCARGAR DE POLY HAVEN (CHECKLIST)

Descargar siempre en formato **PNG** (resolución **1K** recomendada para cuidar VRAM, WebGL2 y Android):

1. `*_diff_1k.png` → **Diffuse / Albedo** (color base seamless).
   - ⚠️ **Cuidado:** No guardar la imagen previa `.webp` de la página web (ej. `1520×760` con sombras horneadas); esa no es la textura `diff`.
2. `*_nor_gl_1k.png` → **Normal (GL / OpenGL)** (siempre GL, nunca DX sin invertir el canal verde).
3. `*_rough_1k.png` → **Roughness** (rugosidad).
4. `*_disp_1k.png` → **Displacement / Height** (desplazamiento, indispensable para el alpha de `Terrain3D` y mezcla por altura).
5. `*_arm_1k.png` → **ARM / ORM** (AO + Roughness + Metallic empaquetado, necesario para paredes/edificios `.glb` con `StandardMaterial3D`).

### Dónde guardar los archivos
```text
descon/Mapas/assets/Mapa<N>/
├── Terreno/
│   ├── <Nombre Material Poly>/
│   │   ├── <asset>_diff_1k.png
│   │   ├── <asset>_disp_1k.png
│   │   ├── <asset>_nor_gl_1k.png
│   │   ├── <asset>_rough_1k.png
│   │   ├── <asset>_arm_1k.png
│   │   └── Normal + Albedo/
│   │       ├── packed_albedo_height.png
│   │       └── packed_normal_roughness.png
│   └── terrain3d_*.res
└── Paredes/
    └── <Conjunto>/
        ├── Muro_*.glb
        ├── Torre_*.glb
        └── Barricada_*.glb
```

---

## 3. FLUJO PARA TERRENO (`Terrain3D`)

1. **Empaquetar los 2 archivos RGBA (`Normal + Albedo/`):**
   - **Manual en Godot Editor:** Vista 3D → menú superior `Terrain3D` → `Pack Textures...` → asignar `diff` en Albedo, `disp` en Height, `nor_gl` en Normal (`Convert DirectX to OpenGL` desmarcado) y `rough` en Roughness.
   - **Automático por CLI (Godot headless):** Ejecutar `Terrain3DUtil.pack_image(rgb_img, alpha_img, false, false, false, 0)` sobre ambos pares y generar sus `.import` con la plantilla `res://addons/terrain_3d/menu/channel_packer_import_template.txt` (`compress/mode=2`, `compress/normal_map=2`, `mipmaps/generate=true`), seguido de `godot --headless --editor --quit` para compilar `.ctex` y UIDs.
2. **Asignar en `MapEditor3D_<ID>.tscn`:**
   - En `Terrain3DTextureAsset`:
     - `albedo_texture` = `.../Normal + Albedo/packed_albedo_height.png`
     - `normal_texture` = `.../Normal + Albedo/packed_normal_roughness.png`
     - Ajustar `uv_scale` según escala del mapa (en Loby/Mapa 1: `~0.50`–`0.55` para placas/losas realistas; en mapas amplios de exploración como Mapa 4: `~0.06`–`0.16`), `normal_depth` (`1.1`–`1.3`), `ao_strength` (`0.35`–`0.50`), `detiling_rotation` y `detiling_shift`.
   - En `Terrain3DMaterial`: asegurarse de que `macro_variation1` y `macro_variation2` tengan tintes neutros suaves (no verde/negro puro que manche el piso).
3. **Actualizar Fallback Web (`BaseMap.gd`):**
   - En `descon/scripts/systems/BaseMap.gd` → `_fix_scene_floor_to_black()`, actualizar la rama `z_id == "<N>"` para que en WebGL2 cargue los nuevos `packed_albedo_height.png` y `packed_normal_roughness.png`.

---

## 4. FLUJO PARA PAREDES Y ESTRUCTURAS 3D (`.glb`)

1. **Geometría y UVs (sin colisiones 3D):**
   - Toda pared o decorativo `.glb` es **solo visual**; nunca debe incluir colisionadores 3D físicos para la nave.
   - Usar UVs proporcionales en metros reales (`~0.35` a `0.50` unidades UV por metro) para que el patrón (piedra, ladrillo, metal) no se estire en muros largos ni en zócalos/contrafuertes.
   - Pivot en `Y = 0.0` (base apoyada sobre el suelo) para usar `yOffset = 0.0` en escena.
2. **Material PBR glTF 2.0 (`StandardMaterial3D`):**
   - `baseColorTexture`: `*_diff_1k`
   - `normalTexture`: `*_nor_gl_1k`
   - `metallicRoughnessTexture` y `occlusionTexture`: `*_arm_1k` (`R = AO`, `G = Roughness`, `B = Metallic`; en materiales no metálicos como piedra/enlucido usar `metallicFactor = 0.0`).
   - Opcional: un segundo material con `baseColorFactor` más oscuro (`~0.55`) para contrafuertes, zócalos y vigas/remates para ganar lectura en cámara aérea `25°`–`45°`.
3. **Colisiones 2D en `MapEditor3D` y `BaseMap.gd`:**
   - Todo muro colocado en `MapEditor3D_*.tscn` lleva `metadata/obj_type = "wall"`, `metadata/editor_only = true` y nodos hijos `CSGBox3D` / `CSGCylinder3D` (`visible = false` en runtime, proyectados por `BaseMap._spawn_objects_from_custom_scene()` a `StaticBody2D` con `CollisionPolygon2D` anisotrópico `correction_z = 1.41421356`).
   - Para muros rotos con brecha pasable, usar **dos** `CSGBox3D` hijos (`Collider1` y `Collider2`) dejando libre el centro.
   - Registrar el nombre base del `.glb` en `tools/MapEditor3D.gd` → `ASSET_COLLIDER_PRESETS` para que al arrastrarlo en el editor cree sus colliders automáticamente.

---

## 5. SINCRONIZACIÓN FINAL OBLIGATORIA

Cada vez que se modifiquen texturas, paredes u objetos de un mapa:
1. **Importar en Godot:** correr `--headless --editor --quit` y verificar 0 errores de importación.
2. **Sincronizar Servidor (`Server/config.json`):** `mapsConfig["<ID>"].objects` y la propiedad `json_to_import` de `MapEditor3D_*.tscn` deben coincidir exactamente (el servidor es la autoridad).
3. **Regenerar Mapa Satelital 2D:** actualizar `descon/Mapas/terrains_2d/terrain_zone_<ID>.png` y `AdminDash/assets/maps/terrain_zone_<ID>.png`.
4. **Verificar visualmente:** capturar vista 3D real (`Compatibility` / `Vulkan`, nunca solo `Dummy` headless) para comprobar escala de UV, iluminación y que ningún muro tape spawns, puertas ni edificios existentes.
