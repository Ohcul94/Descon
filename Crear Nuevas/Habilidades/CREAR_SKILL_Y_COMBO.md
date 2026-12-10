# ⚡ GUÍA: CREAR SKILLS, DEFINITIVAS (ULTIMATES) Y COMBOS

Esta guía detalla cómo funciona el sistema de habilidades de esferas (`spheres`), definitivas (`ultimates`), pools de cargas (`chargePools`) y combos clásicos en **AdminDash ↔ Servidor ↔ Cliente Godot**.

---

## 1. MODELO DE HABILIDADES Y ACCIONES (7 SLOTS)

En `Player.gd` y `SkillsHUD.gd`, la barra del jugador tiene **7 slots**:
- **`slot_1` y `slot_2`:** Municiones equipadas (`ammo_slots[0..1]`), guardadas localmente en `user://ammo_slots_{user}.cfg` y sincronizadas al server por `syncAmmoSlots`.
- **`slot_3`:** **Definitiva (`"ultimate"`)**, ubicada en el nodo de UI `MineSlot` (`_update_ultimate_slot_ui`), con soporte de efecto activo (`ultEffect`) y pasiva al equiparla (`equipped_ultimate`).
- **`slot_4`..`slot_7`:** Habilidades de las 4 esferas orbitales (`sphere_0`..`sphere_3`), gestionadas por `SpheresManager.gd`.

> **Importante sobre recursos de casteo:** El juego **no** usa barra de maná/energía. La economía de habilidades usa **Cooldowns** (reducidos por `cooldown_reduction` + `skill:<id>:cd` en talentos), **Tiempos de Casteo** (`castTimeMs` + `playerCastStart` gate), y **Pools de Cargas de Combo** (`combatCombosConfig.chargePools`).

---

## 2. ESTRUCTURA EN `Server/config.json -> skillsData`

Cada entrada en `config.json -> skillsData["MI_SKILL"]`:
```json
{
  "id": "mi_skill",
  "name": "MI SKILL",
  "type": "Ataque",            // "Ataque" | "Defensa" | "Utilidad" | "Curación"
  "isUltimate": false,
  "ultEffect": "",             // Solo si isUltimate: true
  "desc": "Descripción...",
  "cd": 8000,                  // Cooldown base en milisegundos (ms)
  "castTimeMs": 0,             // >0 obliga a casteo previo con playerCastStart
  "amount": 500,               // Potencia base (daño o cura)
  "range": 600,                // Rango máximo (px)
  "duration": 3000,            // Duración (ms) si aplica
  "aimType": 0,                // -1/3 = Instantáneo, 0 = Direccional, 1 = Punto/Click, 2 = Área
  "canTargetOthers": false,
  "targetFilters": {
    "allies": false,
    "enemies": true,
    "bosses": true,
    "players": true,
    "clan": false,
    "blockProjectiles": false
  },
  "icon": "res://assets/Skills/Iconos/...",
  "sound": "res://assets/Audio/...",
  "soundVolumePercent": 100,
  "soundMaxDist": 1500,
  "requirements": [],
  "passive": { "requirements": [], "stats": {} }
}
```

---

## 3. PASO A PASO: CREAR UNA NUEVA SKILL DE ESFERA O DEFINITIVA

### Paso 1: Servidor (`e:\Descon\Server`)
1. **Clase de habilidad (`Server/systems/skills/<MiSkill>Skill.js`):**
   - Hereda de `BaseSkill` (`Server/systems/skills/BaseSkill.js`).
   - En `constructor(skillData)`, llama `super(skillData)` y lee sus parámetros desde `skillData`.
   - En `execute(p, data, { io, state, socket })`:
     - Usa `this.getEffectiveAttr(p, skillConfig, 'amount', defaultVal)` para aplicar automáticamente bonos de talentos (`_talentBonuses['skill:<id>:<attr>']`).
     - Si requiere objetivo, llama `this.getTarget(p, data, state, socket)` (que ya valida existencia, vida, rango con tolerancia +50px y `targetFilters` incluyendo PvP/Clan/Party/Bosses/HealerTotems).
     - Si es área, consulta **`state.grid.getNearbyEntities(...)`**.
     - Si cura, respeta `applyHealTalentBonus` (`statCalculator.js`), `healing_penalty` y `state.pendingHeals` / `state.healerTotemTargets`.
     - Si crea área persistente (ej. `HEAL_BEACON`, `SMOKE`, `ICE`, `WIND_BARRIER`), guarda en `state.activeAreas[areaId]`, emite `spawnArea` a `zone_${normalizeZone(p.zone)}` y se procesa en el loop de `100ms` de `gameLoop.js`.
     - Emite efectos específicos al cliente si aplica y **siempre** cierra con `this.broadcastUsage(p, data, { io, socket }, powerValue, extraPayload)` (emite `remotePlayerUsedSkill`).
2. **Registro (`Server/systems/combatHandlers.js` y `SkillManager.js`):**
   - Instanciar y registrar en `SkillManager.registerSkill(new MiSkill(cfg))` dentro de `combatHandlers.js` (donde se registran las demás skills; si es una Definitiva nueva con `ultEffect`, agregar su caso en `UltimateSkill.js` para `playerUseUltimate`).
   - El cooldown (`getSkillEffectiveCooldownMs`) y validación de requisitos (`checkRequirements`) los ejecuta `SkillManager.useSkill()` / `combatHandlers.js` de forma automática.
   - Si `castTimeMs > 0`, `combatHandlers.js` ya valida `playerCastStart` (`p.pendingCast` con tolerancia `120ms` y máximo `150px` de desplazamiento) antes de correr `execute`.

### Paso 2: Cliente Godot (`e:\Descon\descon`)
1. **Script de Skill (`scripts/resources/skills/Skill_<MiSkill>.gd`):**
   - Extiende `SphereSkill` (`scripts/resources/SphereSkill.gd`, cuyo `cooldown` y `power_value` leen dinámicamente de `GameConstants.SKILLS_DATA[skill_name]`).
   - Define `class_name Skill_<MiSkill>`, inicializa `skill_name = "MI_SKILL"` y fallbacks offline en `_init()`, e implementa `activate(player: CharacterBody2D)`: disparando VFX locales si corresponde y llamando `super.activate(player)`.
2. **Mapeo en `SpheresManager.gd`:**
   - Registrar el nombre/script en `_build_skill_from_data()` para que al equipar la esfera en un slot se instancie `Skill_<MiSkill>`.
3. **Apuntado (`Player.gd` y `SkillController.gd`):**
   - `Player.trigger_skill_by_id()` resuelve `SkillType` desde `SKILLS_DATA[name].aimType` (`0=DIRECTIONAL, 1=POINT_CLICK, 2=AREA, 3=INSTANT`).
   - `SkillController.gd` dibuja anillos/flechas 3D proyectados sobre el terreno (y soporta `QUICK_CAST`, `ON_RELEASE`, `NORMAL_CAST` + joystick táctil).
4. **Sincronización Remota y VFX (`EntityManager.gd` + `VFXSystem`):**
   - Al recibir `remote_player_used_skill` (`_on_remote_skill_used`), `EntityManager` dispara proyectiles (`fear`, `hook`), teleports (`BLINK`), o `target.play_skill_vfx(...)`.
   - Al recibir `spawn_area` (`_on_spawn_area`), instancia la escena/área 2.5D correspondiente y la limpia con `remove_area`.
   - Si usa escena `.tscn` de `VFX/scenes/`, reciclarla con `VFXSystem.get_vfx_from_pool` / `recycle_vfx_to_pool` (sin `AnimationPlayer` colgado en modelos del `SubViewport`).
5. **Respaldo Offline (opcional):** `scripts/autoloads/Constants.gd` -> `SKILLS_DATA`.

### Paso 3: AdminDash (`AdminDash/`)
1. **`Server/config.json -> skillsData["MI_SKILL"]`** (para Definitivas, podés crearlas directo desde el botón `+ NUEVA DEFINITIVA` → `createNewUltimatePrompt()` en `renderSkills.js`).
2. **`AdminDash/js/renderers/renderSkills.js`:**
   - Las tarjetas de skills se renderizan dinámicamente por `type` (`Ataque`, `Defensa`, `Utilidad`, `Curación`, `Definitivas`).
   - Si agregás propiedades especiales nuevas no estándar (como `pull_speed`, `rampUpMs`, etc.) o un nuevo `ultEffect`, agregá sus `<option>` / inputs en `L345–L444` con etiquetas en español y su unidad entre paréntesis `(ms)`, `(px)`, `(%)`.
3. **`AdminDash/js/app.js` (`patchMechanicsLib()`):** Agregar default retrocompatible si hace falta.
4. *(Automático)* `renderCombos.js`, `renderItems.js` (bonos de esferas) y `renderModes.js` (unlocks de quests) leen `Object.keys(config.skillsData)` dinámicamente.

---

## 4. CÓMO FUNCIONAN LOS COMBOS Y CHARGE POOLS

- **Configuración (`Server/config.json -> combatCombosConfig`):**
  - `chargePools`: pools de cargas elementales/tácticas (ej. `bastion`, `sobrecarga`). Una munición o skill seleccionada genera cargas (sincronizadas al cliente por `comboChargesSync`), y un detonador las consume produciendo daño/escudo/buff (`comboTriggered`).
  - Combos clásicos: secuencias de skills/municiones dentro de una ventana temporal.
- **Lógica en Servidor:** `Server/systems/comboSystem.js` (`comboSystem.onSkillUsed` y hooks en `combatHandlers.js` al disparar/impactar munición).
- **UI en Cliente:** `SkillsHUD.gd` lee `GameConstants.FULL_CONFIG.combatCombosConfig.chargePools` y dibuja los badges en `ComboBadgesTop`; `PlayerCombosUI.gd` muestra la guía de combos.
- **UI en AdminDash:** `AdminDash/js/renderers/renderCombos.js` (`createChargePoolCombo`, `addPoolDetonator`, editores colapsables persistidos en `admin_combos_collapsed_v1`).

---

## 5. MUNICIONES CON MECÁNICA ESPECIAL (`ammoMechLib`)

Cada tipo de munición (`laser`, `missile`, `mine`, `melee`, `heal`, `siphon`, `emp`, `electron`) puede tener tiers en `shopItems.ammo` y multiplicadores en `ammoMultipliers`. Si agregás un efecto nuevo en `ammoMechLib`:
1. **`AdminDash/js/definitions.js`:** agregar en `AMMO_MECH_LIB`.
2. **`AdminDash/js/app.js`:** defaults en `updateAmmoMechanicType()`.
3. **`AdminDash/js/renderers/renderMechanics.js` y `renderItems.js`:** labels en español.
4. **Si creás un tipo de munición totalmente nuevo** (además de los 8 existentes): actualizar `AdminDash/index.html` (`subfolder-ammo`), `definitions.js` (`AMMO_NAMES`, `AMMO_ICONS`, `AMMO_GAME_ICONS`, `AMMO_COLORS`), `renderers.js` (`ammoMap`), `renderItems.js` (`ammosList`), `Server/systems/combatHandlers.js` y `descon/scripts/entities/projectiles/Projectile.gd`.
