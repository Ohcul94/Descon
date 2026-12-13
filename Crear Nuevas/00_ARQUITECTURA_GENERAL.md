# 🌌 DESCON MMO — CONTEXTO MAESTRO DE ARQUITECTURA

> **Cómo usar esta carpeta (`E:\Descon\Crear Nuevas\`):**
> Cuando quieras pedirle a una IA que cree o modifique algo nuevo sin tener que reexplicarle todo el proyecto, decile:
> *"Leé `Crear Nuevas/00_ARQUITECTURA_GENERAL.md` y la guía específica del módulo que vamos a tocar, y creame [tu requerimiento]."*

---

## 📚 ÍNDICE DE GUÍAS MODULARES

| Archivo | Qué cubre |
| :--- | :--- |
| [00_ARQUITECTURA_GENERAL.md](file:///e:/Descon/Crear%20Nuevas/00_ARQUITECTURA_GENERAL.md) | Stack, flujo Tripartito (AdminDash ↔ Server ↔ Cliente), `config.json`, 2.5D Single-Viewport, reglas críticas de código. |
| [AdminDash/ADMIN_DASH_GUIA.md](file:///e:/Descon/Crear%20Nuevas/AdminDash/ADMIN_DASH_GUIA.md) | Estética CSS, layout, navegación por módulos/sub-tabs, **mecánica exacta de colapsar/expandir**, modales, dropdowns buscables, unidades e integración backend. |
| [Mecanicas/MECANICAS_ATAQUE_DEFENSA_IA.md](file:///e:/Descon/Crear%20Nuevas/Mecanicas/MECANICAS_ATAQUE_DEFENSA_IA.md) | Cómo crear mecánicas de Ataque, Defensa, Movimiento, Auras y Ambiente de principio a fin (`Server` + `Cliente` + `AdminDash`). |
| [Habilidades/CREAR_SKILL_Y_COMBO.md](file:///e:/Descon/Crear%20Nuevas/Habilidades/CREAR_SKILL_Y_COMBO.md) | Cómo crear Skills de Esfera, Definitivas (Ultimates), Combos/Charge Pools y Municiones especiales. |
| [Mapas_y_Modos/CREAR_MAPA_Y_MODO.md](file:///e:/Descon/Crear%20Nuevas/Mapas_y_Modos/CREAR_MAPA_Y_MODO.md) | Cómo crear Mapas 2.5D (`MapEditor3D` + baking de terreno/satélite + `BaseMap.gd` + `FogOfWar`) y Modos de Juego/Eventos. |
| [Mapas_y_Modos/CREAR_PBR_Y_ESTRUCTURAS.md](file:///e:/Descon/Crear%20Nuevas/Mapas_y_Modos/CREAR_PBR_Y_ESTRUCTURAS.md) | Cómo preparar PBR de Poly Haven para `Terrain3D` (empaquetado RGBA) y para paredes/estructuras `.glb` (`StandardMaterial3D` ORM + colisiones 2D). |
| [Entidades_Items_Progresion/CREAR_ENEMIGO_ITEM_PROGRESION.md](file:///e:/Descon/Crear%20Nuevas/Entidades_Items_Progresion/CREAR_ENEMIGO_ITEM_PROGRESION.md) | Enemigos/Bosses, Naves, Ítems (`shopItems`), Crafteo, Requerimientos (`equipRequirements`), Misiones, Talentos y Pase de Batalla. |
| [Protocolo_Red/EVENTOS_SOCKET_REFERENCIA.md](file:///e:/Descon/Crear%20Nuevas/Protocolo_Red/EVENTOS_SOCKET_REFERENCIA.md) | Mapa completo de eventos Socket.IO entrada/salida, `NetworkManager.gd`, AOI y sincronía de reloj. |

*(Los archivos heredados `Enemigo/Enemigo` y `Habilidad/Habilidad` se conservan como referencia rápida previa).*

---

## 🏛️ LOS 3 PILARES DEL PROYECTO Y CÓMO SE CONECTAN

```text
┌─────────────────────────┐      Socket.IO (saveAdminConfig)      ┌──────────────────────────────┐
│  1. AdminDash (HTML/JS) │ ────────────────────────────────────▶ │  2. Server (Node.js)         │
│  e:\Descon\AdminDash    │ ◀──────────────────────────────────── │  e:\Descon\Server            │
│  Fuente de diseño y     │  adminConfigUpdated / telemetría      │  ÚNICA AUTORIDAD DE JUEGO    │
│  balance Data-Driven    │                                       │  RAM (30Hz) + MongoDB (lento)│
└─────────────────────────┘                                       └──────────────┬───────────────┘
                                                                                 │
                                          Socket.IO (Engine.IO v4 / EIO=4)       │
                                          adminConfigUpdated / AOI / combat      ▼
                                                                  ┌──────────────────────────────┐
                                                                  │  3. Cliente (Godot 4.7.2)    │
                                                                  │  e:\Descon\descon            │
                                                                  │  2D lógica + 3D SubViewport  │
                                                                  │  (GL Compatibility)          │
                                                                  └──────────────────────────────┘
```

### 1. Servidor Autoritativo (`e:\Descon\Server`)
- **Stack:** Node.js + Express + Socket.IO (puerto `3333`) + MongoDB (`mongoose`).
- **Autoridad absoluta:** El servidor calcula daño, HP, escudo, cooldowns, casteos, movimiento válido, XP, botín, requisitos de equipo, clima/peligros de mapa y reglas PvP. El cliente **nunca** decide resultados; solo envía intenciones (`playerFire`, `playerSphereSkill`, `changeZone`, `playerMovement`) y reproduce visuales.
- **RAM vs MongoDB (Regla de Oro):**
  - Todo el tiempo real corre en RAM dentro del singleton `e:\Descon\Server\state.js` (`state.players`, `state.playersByZone`, `state.enemies`, `state.grid` con celdas de `500px`, `state.activeAreas`, `state.lootDrops`, `state.resourceNodes`).
  - **NUNCA** leer ni escribir MongoDB dentro de loops rápidos (`gameLoop.js` a 30Hz/10Hz/1Hz). Solo se persiste en login, warp persistente, comercio/tienda, muerte/extracción y auto-guardado cada 5 min (`savePlayerToDB` en `server.js`).
- **Zonas siempre normalizadas:** Usar `normalizeZone(z)` / `isSameZone(a, b)` de `e:\Descon\Server\utils\zoneUtils.js`. Convierte `undefined/null -> 1`, `"extract_10_..." -> 10`, `"dungeon_..." -> 99`, strings numéricos a `Number`, y deja strings especiales como `"arena_..."` intactos.

### 2. Fuente de Verdad Data-Driven (`Server/config.json` + Hot-Reload)
`e:\Descon\Server\config.json` tiene **30 claves raíz**:
`aggroConfig`, `ambienceLib`, `ammoMechLib`, `ammoMultipliers`, `battlePassConfig`, `chatConfig`, `combatCombosConfig`, `craftingCategories`, `craftingRecipes`, `defenseLib`, `enemyModels`, `gameModes`, `hordeConfig`, `housingConfig`, `inventoryConfig`, `lootConfig`, `mapsConfig`, `marketConfig`, `mechanicsLib`, `movementLib`, `pilotConfig`, `questsConfig`, `questsGlobalConfig`, `rankingConfig`, `shipModels`, `shopItems`, `skillsData`, `talentsConfig`, `talentsLockedConfig`, `vaultConfig`.

**Cómo viajan los cambios sin reiniciar:**
1. Desde **AdminDash** (`SINCRONIZAR LOCAL` o `🚀 DESPLEGAR A NUBE`) se emite `saveAdminConfig`.
2. `server.js` preserva `scale` y `rotY` de `mapsConfig[z].objects` del disco (porque `MapEditor3D` en Godot manda sobre el 3D), normaliza `shipModels`, guarda `config.json`, actualiza `state.SERVER_CONFIG` + `hordeManager`, recalcula stats de todos los jugadores (`calculateFinalStats`), purga enemigos en RAM para que respawneen con stats nuevos, sincroniza nodos y emite `adminConfigUpdated`.
3. `server.js` filtra lo que manda al jugador normal con `CLIENT_CONFIG_KEYS` (27 claves vía `buildClientConfig`, ocultando ítems `hidden: true`), mientras que a sockets admin les envía el config completo.
4. En **Godot**, `NetworkManager.gd` despacha `admin_config_updated` → `Constants.gd` (`GameConstants._on_config_updated`) actualiza `FULL_CONFIG`, `SKILLS_DATA`, `ENEMY_MODELS`, `MAPS_CONFIG`, `MECHANICS_LIB`, etc., y llama `VFXSystem.sync_mechanics_from_config(config)`.
5. Si se edita `config.json` desde disco (ej. `MapEditor3DPlugin` al guardar con `Ctrl+S`), `watchConfigFile()` en `server.js` (debounce `150ms`) detecta el cambio y hace hot-reload automático.

### 3. Cliente Híbrido 2.5D Single-Viewport (`e:\Descon\descon`)
- **Motor:** Godot `4.7.2` con renderer `gl_compatibility` (D3D12 en Windows, Jolt Physics en 3D).
- **Gameplay 2D + Render 3D unificado:** Toda la física, colisiones (`CharacterBody2D`, `Area2D`, `StaticBody2D` layer 2) y coordenadas de red operan en plano lógico 2D `(x, y)`. Todos los modelos 3D (terreno `Terrain3D`, naves, enemigos, props, VFX, niebla) viven en **un único `SubViewport` compartido** creado en `BaseMap._setup_3d_dynamic()` dentro de `ViewportCanvas` (`layer = -5`).
- **Desacople UI vs 3D (`project.godot`):** La ventana base es `1280x720` con `viewport_width=1920`, `viewport_height=1080` y `stretch/scale=1.35` (UI escalada para legibilidad). Para que el 3D no se vea borroso por ese `1.35`, `BaseMap.gd` compensa el `SubViewportContainer` con `anchor_right *= 1.35`, `anchor_bottom *= 1.35` y `scale = Vector2.ONE / 1.35`.

#### Matemática Exacta de Conversión 2D ↔ 3D
Constantes estándar de todo el proyecto (`BaseMap.gd`, `Entity.gd`, `Projectile.gd`):
- `scale_factor = 0.02` (`50 px` lógicos 2D = `1.0` metro 3D).
- `correction_z = 1.41421356` ($\sqrt{2}$, compensa el escorzo de la cámara inclinada para que los círculos del suelo se vean redondos).

| Conversión | Fórmula exacta |
| :--- | :--- |
| **2D lógico → 3D mundo** | `x3d = pos2d.x * scale_factor`, `z3d = pos2d.y * scale_factor * correction_z`, `y3d = altura_terreno + offsets` |
| **3D mundo → 2D lógico** | `x2d = pos3d.x / scale_factor`, `y2d = pos3d.z / (scale_factor * correction_z)` |
| **Rotación 2D → Yaw 3D** | `target_yaw = -atan2(sin(rot2d) * correction_z, cos(rot2d))` |
| **3D mundo → HUD 2D** | `sv_px = cam3d.unproject_position(pos3d) * (container.size / sub_vp.size)` → luego `container.global_position + sv_px * container.scale` → `get_canvas_transform().affine_inverse()` |

---

## ⚠️ REGLAS ESTRICTAS DE CÓDIGO (NO ROMPER JAMÁS)

1. **Idioma y estilo:** Pensar, responder y comentar bloques complejos siempre en **Español Latinoamericano**.
2. **Warnings tratados como error en Godot 4.7:**
   - **NUNCA** usar `var x := expr()` si `expr()` retorna `Variant` (ej: `weakref(...)`, `dict.get(...)`, `data[k]`): dispara `INFERRED_DECLARATION` (`Parse Error`). Usar tipado explícito: `var ref: WeakRef = weakref(obj)`.
   - Evitar divisiones enteras implícitas (`INTEGER_DIVISION`) usando `float(...)` o `/ 2.0`, y no mezclar tipos incompatibles en ternarios (`INCOMPATIBLE_TERNARY`).
3. **Cero fugas de Lambdas en Godot 4 (`Lambda capture at index 0 was freed`):**
   - **NUNCA** usar `get_tree().create_timer(t).timeout.connect(func(): ...)` capturando nodos transitorios. Usar un tween ligado al dueño: `var tw := nodo.create_tween(); tw.tween_interval(t); tw.tween_callback(nodo.queue_free)`.
   - Si un tween o señal de otro nodo captura `self` u otro nodo ajeno, envolverlo en `var ref: WeakRef = weakref(nodo)` (porque `WeakRef` es `RefCounted`) y validar `var obj = ref.get_ref(); if is_instance_valid(obj): ...`.
   - En señales globales (`NetworkManager.*`, `PartyManager.*`, `get_viewport().size_changed`), **siempre** conectar métodos nombrados y desconectarlos en `_exit_tree()`.
4. **Prohibido animar GLBs dentro de `SubViewport` (Bug v421.0 de Godot 4.6/4.7):**
   - No auto-reproducir `AnimationPlayer` en modelos `.glb` de naves/enemigos dentro del `SubViewport` porque congela el main loop en este renderer/arquitectura; los modelos 3D usan pose estática + shader/partículas/rotación/escala procedural.
5. **Seguridad y despliegue:**
   - Solo hacer `git pull` o desplegar a Oracle Cloud (`138.2.241.76`, `ubuntu`, `~/Descon`) cuando el usuario lo pida explícitamente.
   - Si una mecánica busca entidades en área en el servidor, usar **siempre** `state.grid.getNearbyEntities(...)` para no degradar los ticks de 30Hz.
   - Todo recurso 3D/VFX nuevo en Godot debe cuidar el rendimiento en GPU baja y Android (`GL Compatibility`, sin luces dinámicas masivas sin límite, reciclando escenas en `VFXSystem` pool).
