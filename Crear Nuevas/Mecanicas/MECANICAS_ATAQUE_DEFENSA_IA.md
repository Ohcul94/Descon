# ⚔️ GUÍA: CREAR MECÁNICAS DE ATAQUE, DEFENSA, MOVIMIENTO Y AMBIENTE

Esta guía cubre el flujo completo entre **Servidor (`Server/`) ↔ Cliente 2.5D (`descon/`) ↔ AdminDash (`AdminDash/`)** para crear cualquier mecánica nueva de enemigo o mapa.

---

## 1. DÓNDE VIVE CADA TIPO DE MECÁNICA

| Categoría | Clave en `config.json` | Array del enemigo | Ejecución en Servidor |
| :--- | :--- | :--- | :--- |
| **Ataque** (`laser`, `cone_cast`, `circle_cast`, `meteor`, `fireball`, `burrow`, `whip_summon`, `healer_totems`, `tank_judgment`, `orbital_strike`, `sobrecarga`, etc.) | `mechanicsLib` | `enemyModels[id].mechanics[]` | `BaseAI.applyCombatLogic` → `BaseAI._executeMechanic` + `behaviors/mechanics/*.js` |
| **Defensa** (`invulnerability`, `wall_dome`, `survival_dome`, `reflect`, `shield_steal`, `life_steal`, `strange_dimension`, `boss_pillars`, `boss_colors`, `boss_water_orbs`, `duplicado`, `invisibility`, `sobrecarga`, `aura_*`) | `defenseLib` | `enemyModels[id].defenseMechanics[]` | `BaseAI.update` (bloque `if (this._inCombat)`) + `behaviors/mechanics/*.js` |
| **Movimiento / Fase** (`chase`, `orbit`, `sniper`, `charger`, `gravity`, `prowler`, `zigzag`, `boss`, `altar_rush`, `nearest_target`) | `movementLib` | `enemyModels[id].movementPhases[]` (con `conditions`) | `BaseAI._evaluatePhaseConditions` + `AIManager.js` (`AI_MAP`) + `behaviors/*.js` |
| **Aura** (`aura_heal`, `aura_speed`, `aura_damage`) | `mechanicsLib` / `defenseLib` | `mechanics[]` o `defenseMechanics[]` | `BaseAI._handleAuraLogic` (`auraState[mId]`) → `serverEnemyAura` / `serverEnemyAuraTick` |
| **Ambiente de Mapa** (`radiation`, `nebula`, `vortex_hazard`, `blindness_hazard`, `interferencia_hazard`, `freeze_hazard`, `extreme_aggression`, `multiplicador`) | `ambienceLib` | `mapsConfig[zone].ambience[]` | `gameLoop.js` (loop de `100ms`) + `BaseAI.js` (para agresión/multiplicadores) |

---

## 2. CICLO DE VIDA EN EL SERVIDOR (`Tick → Broadcast → Resolve`)

### Archivo base: `Server/behaviors/BaseAI.js` (y `BossAI.js`)
1. **Estado por instancia:** Cada mecánica debe guardar su FSM dentro de la entidad (nunca en variables globales del módulo), usando:
   - `enemy.mechState[mId]` (ataques)
   - `enemy.defState[mId]` (defensas)
   - `enemy.auraState[mId]` (auras)
   - `enemy.strangeDimensionState[mId]`
   *(Donde `mId` suele ser `${mech.type}_${idx}` o el identificador único de la entrada).*
2. **Evaluación de combate (`BaseAI.update`):**
   - Actualiza fases de movimiento (`movementPhases[]`) según `engagement`, `hpPercentBelow`, `shieldPercentBelow`, `timeInCombatMs`, `timeSinceSpawnMs` → emite `enemyPhaseChange`.
   - Selecciona `activeTarget` (`threatTable.getTopThreatTarget` → `forcedTarget` taunt → `lastHitter` → `altar_rush`/`nearest_target`/`altar_aggro`/cercanía).
   - Si excede `leashRange`, marca `returningToSpawn = true` e interrumpe mecánicas en `_interruptActiveMechanics()`.
   - Si `_inCombat` es `true`, ejecuta `defenseMechanics[]` y luego `applyCombatLogic()` (que respeta `startDelay` y `burrowLock` e invoca `_executeMechanic`).
   - Movimiento (`executeActiveMovementLogic`): se congela automáticamente si `_castFreezeCount > 0`, `isCharging`, `isBurrowed`, `_ascendingUntil > now`, `_lockActions`, `isHooking` o tiene CC (`stun`, `freeze`, `sleep`, `fear`). *(Nota: `isRooted` por Enraizada no cancela casteos)*.
3. **Gate de Casteo Genérico:**
   - Si la mecánica usa barra de casteo genérica (`_isGenericCastType` / `_handleGenericCast`), el server emite `enemyCastStart`, bloquea acciones hasta `castEndTime` (emitiendo `enemyCastCancel` si recibe CC que corte cast), y al terminar emite `enemyCastEnd`.
4. **Módulos aislados en `Server/behaviors/mechanics/*.js`:**
   - Las mecánicas complejas viven en archivos separados (ej: `HealerTotemsMechanics.js`, `TankJudgmentMechanics.js`, `BossOffensiveMechanics.js`, `BossDefenseMechanics.js`, `EnraizadaMechanics.js`) y se invocan desde `BaseAI.js` pasando el contexto con `.call(this, ...)`:
     `this._handleMiMecanicaLogic(mech, mId, target, now, io, players, grid)`.
   - **Regla física:** Si afecta un área, usar `state.grid.getNearbyEntities(x, y, radius)` (o filtrar `players` en la zona validando `isSameZone(p, enemy)` y `!p.isDead` y `!p.inStrangeDimension`).
   - **Regla de red:** Todo telegraph, inicio, tick o explosión se emite únicamente a la sala de la zona:
     `io.to("zone_" + normalizeZone(enemy.zone)).emit("serverEnemyAction", { id: enemy.id, action: "mi_mecanica_start", ... })`.
   - **Resolución de daño autoritativa:**
     - Si dispara proyectiles (`serverEnemyFire`), el cliente reporta impacto en `playerHitByEnemy` y `combatHandlers.js` valida y aplica daño.
     - Si es zona/impacto por tiempo (`meteor`, `ascension`, `survival_dome`, `tank_judgment`, `sobrecarga`, `healer_totems`), el servidor calcula distancia/condición al cumplirse `now >= endTime`, aplica daño/debuffs (`applyDebuffsList`) en RAM, y emite `environmentDamage` + `playerStatSync` + `serverEnemyAction` de resultado.
   - **Hook en daño entrante (`combatHandlers.js -> enemyHit`):** Si tu defensa bloquea o refleja daño (ej. `wall_dome` por radio, `reflect` devolviendo porcentaje, `boss_colors` por `p.colorState`, `boss_pillars`/`invulnerability`), se valida dentro de `enemyHit` en `Server/systems/combatHandlers.js`.

---

## 3. SINCRONIZACIÓN VISUAL 2.5D EN GODOT (`descon/`)

El cliente nunca calcula resultados de combate de la mecánica; solo escucha eventos de `NetworkManager.gd` y los convierte en VFX dentro del `SubViewport` 3D y/o indicadores 2D sincronizados.

### Ruta de despacho en Cliente:
`NetworkManager.gd` (`server_enemy_action`) → `EntityManager.gd._on_server_enemy_action(data)` → elige una de 3 vías según complejidad:

1. **Vía A — Controlador `*Visual.gd` dedicado (`scripts/systems/MiMecanicaVisual.gd`)** *(Recomendado para mecánicas multi-fase con múltiples 3D/HUD proyectados, como `HealerTotemsVisual.gd`, `TankJudgmentVisual.gd`, `FireballSunVisual.gd`, `BurrowVisual.gd`, `WhipSummonVisual.gd`, `EnraizadaVisual.gd`, `WindWallVisual.gd`, `MeleeSlashVisual.gd`)*:
   - Se registra en `BossActionHandler.gd` (para eventos de Boss) o directamente en `EntityManager._on_server_enemy_action`.
   - Instancia un `Node2D` en `em.world.entities_node` (o `em`), obtiene el `map_node = get_tree().get_first_node_in_group("map")`, accede a `map_node.sub_viewport` para agregar un `Node3D` raíz (`_fx_root`), y convierte posiciones usando `scale_factor` (`0.02`) y `correction_z` (`1.41421356`).
   - **Proyectar textos/barras 2D sobre objetos 3D:** usar el patrón de `HealerTotemsVisual.gd`:
     `cam3d.unproject_position(pos3d)` → escalar por `viewport_container.size / sub_viewport.size` → `viewport_container.global_position + px * viewport_container.scale` → `get_viewport().get_canvas_transform().affine_inverse()`.
   - **Limpieza obligatoria:**
     - Guardar la instancia en `em.active_areas[key]` y limpiar con `WeakRef` en `tree_exiting` (ver `_bind_active_area_cleanup` en `BossActionHandler.gd`).
     - Al destruir el `Node2D`, liberar `_fx_root.queue_free()` en `_exit_tree()` (o `_force_free()`).
     - **NUNCA** usar `get_tree().create_timer(...)` con lambdas que capturen partículas o nodos hijos; usar `nodo.create_tween().tween_interval(dur); tw.tween_callback(nodo.queue_free)`.

2. **Vía B — Hijo de Entidad (`EntityMechanicsVFX.gd`)** *(Para mecánicas pegadas a la entidad: `survival_dome`, `wall_dome`, `reflect`, `choque_devastador`, `sobrecarga`, `enemy_aura`, `orbital_strike`)*:
   - `Entity.gd` delega en su componente `EntityMechanicsVFX`.
   - Se limpia automáticamente cuando la entidad muere/sale del árbol (usando `WeakRef` en señales/tweens).

3. **Vía C — Directo en `EntityManager.gd` + `VFXSystem` pool**:
   - Para telegraphs simples en el suelo (conos/círculos conformados al `Terrain3D` vía `_make_cone_mesh_conforming`, `_make_circle_disc_conforming` o `Decal` con `_create_decal_node`, o escenas `.tscn` recicladas con `VFXSystem.get_vfx_from_pool` / `recycle_vfx_to_pool`).

---

## 4. REGISTRO EN ADMINDASH (`AdminDash/`)

Para que puedas crear, activar y balancear la mecánica desde el panel sin volver a tocar código:

1. **`AdminDash/js/definitions.js`**:
   - Si es ataque → `DEFAULT_MECHANICS_LIB.mi_mecanica = { label: "Mi Mecánica", icon: "🔥", desc: "...", fields: ["damage", "radius", "castTimeMs", "cooldown", ...], sound: "...", soundVolumePercent: 100, soundMaxDist: 1500 }`.
   - Si es defensa → `DEFAULT_DEFENSE_LIB.mi_defensa = { ... }`.
   - Si es movimiento → `DEFAULT_MOVEMENT_LIB.mi_movimiento = { ... }`.
   - Si es ambiente → `AMBIENCE_LIB.mi_ambiente = { ... }`.
2. **`AdminDash/js/app.js`**:
   - En `updateMechanicType()` (o `updateDefenseMechanicType()` / `updateMovementPhaseType()` / `updateAmbienceType()`), agregar los valores por defecto iniciales para cada campo nuevo de `fields` cuando el usuario selecciona esa mecánica en un enemigo/mapa.
   - Si agregás nuevos campos a una mecánica *ya existente*, agregar su backfill en `patchMechanicsLib()`.
3. **`AdminDash/js/renderers/renderMechanics.js`**:
   - Agregar etiquetas legibles con unidad entre paréntesis en `fieldLabels` (o `ml` / `labels`), ej: `castTimeMs: "Tiempo de Casteo (ms)"`, `radius: "Radio de Efecto (px)"`.
4. **`AdminDash/js/renderers/renderEnemies.js`** (o `renderMaps.js` para ambiente):
   - Agregar etiquetas en `fieldLabelsMap` (ataque) / `defLabels` (defensa) / `moveLabels` (movimiento).
   - Si algún campo no es numérico estándar (ej. es un `<select>` de modos, checkbox `(Sí/No)`, array de sub-debuffs o color), agregar su render condicional dentro del `.map(f => ...)` de `renderEnemies.js`.

---

## 5. CHECKLIST ANTES DE DAR POR TERMINADA UNA MECÁNICA

- [ ] `Server/config.json`: entrada en `mechanicsLib`/`defenseLib`/`movementLib`/`ambienceLib` (o se inyecta desde `patchMechanicsLib` al abrir AdminDash).
- [ ] `Server/behaviors/BaseAI.js` + `Server/behaviors/mechanics/<MiMecanica>Mechanics.js`: usa `state.grid`, normaliza zona con `normalizeZone`, limpia timers/estados en `_interruptActiveMechanics` y muerte de entidad.
- [ ] `Server/systems/combatHandlers.js`: solo si requiere validación en `enemyHit` o nuevo evento cliente→server.
- [ ] `descon/scripts/systems/<MiMecanica>Visual.gd` (o `BossActionHandler.gd` / `EntityMechanicsVFX.gd`): proyección 2D↔3D con `scale_factor` y `correction_z`, sin `AnimationPlayer` en `SubViewport`, sin lambdas con nodos capturados sin `WeakRef`, y limpieza completa en `_exit_tree`.
- [ ] `AdminDash/`: `definitions.js`, `app.js`, `renderMechanics.js`, `renderEnemies.js` con etiquetas en español latinoamericano y unidades `(...)`.
- [ ] Validado en Godot headless (`--headless --path e:\Descon\descon --quit`) sin errores de parseo ni warnings tratados como error.
