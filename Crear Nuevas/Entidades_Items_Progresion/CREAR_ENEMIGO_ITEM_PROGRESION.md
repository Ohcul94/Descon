# 🚀 GUÍA: CREAR ENEMIGOS, NAVES, ÍTEMS, CRAFTEO, MISIONES Y TALENTOS

Guía de referencia rápida para ampliar el catálogo de entidades y progresión manteniendo sincronía entre `Server/config.json`, `AdminDash` y el cliente Godot 2.5D.

---

## 1. ENEMIGOS Y BOSSES (`enemyModels`)

- **IDs estándar:** `1..99` = enemigos comunes (pueden tener sub-tiers `"6-A"`, `"6-B"`, `"6-C"`, `"6-D"`); `>= 101` (`isBoss: true`) = Bosses. (`200` reservado para pilares, `201` para Totems/Orbes de agua).
- **Creación desde AdminDash (sin tocar código):**
  - Vista **Amenazas (IA)** → `➕ AGREGAR NUEVA AMENAZA` (`addNewEnemy()` / `addNewBoss()` en `renderItems.js`).
  - Se configura `name`, `hp`, `shield`, `speed`, `bulletDamage`, `bulletSpeed`, `fireRange`, `fireRate`, `visionRange`, `leashRange`, `chaseIdleTimeout`, `hpRegenPercent`, `shieldRegenPercent`, `regenDelayMs`, `regenIntervalMs`, `enrageEnabled/Mode/Value`, `useCustomAggro`, `movementPhases[]`, `mechanics[]`, `defenseMechanics[]`, `rewardExp`, `rewardHubs`, `rewardOhcu`, `chestDropChance`, `rankingPoints`, `lootDrops[]`.
- **Assets en Godot (`descon/assets/Enemigos/`):**
  - 3D: `res://assets/Enemigos/3D/Enemigo<N>/Enemigo<N>.glb` (o `Bosses/Boss<N>/...glb`), con ajustes `rotX`, `rotY`, `rotZ`, `scale`, `posY`, `hitboxRadius`, `canFloat`, `hudHeight`.
  - ⚠️ **Prohibido animar GLBs en SubViewport:** No configurar reproducción automática de `AnimationPlayer` por el bug v421.0 de Godot 4.6/4.7 que congela el loop principal en `SubViewport`.
  - 2D: `res://assets/Enemigos/2D/.../Enemigo<N>.png` (con transparencia para HUD/radar/preview).
- **Cómo lo usa el juego sin cambiar scripts:**
  - Server: `AIManager.js` lee `enemyModels[type]` y selecciona IA (`BaseAI.js` o `BossAI.js`); `enemyLogic.js` y `lootManager.js` procesan muerte y drops; al guardar con `saveAdminConfig`, el server purga la RAM para respawnear con los nuevos stats.
  - Cliente: `Entity.gd:_setup_enemy_visuals()` lee `GameConstants.ENEMY_MODELS[raw_type]` y aplica `.glb`, rotaciones y escala. *(Opcional: copiar la entrada a `Constants.gd -> ENEMY_MODELS` solo para respaldo offline).*

---

## 2. NAVES (`shipModels`)

- **Dónde viven:** `Server/config.json -> shipModels[]`. La nave base comparte estructura (`ensureBaseShipStructure` en `AdminDash`) y las skins heredan vía `resolveShipModel()` en `Server/server.js`.
- **Cómo agregar desde AdminDash:** Vista **Naves Estelares** (`renderItems.js`) → `➕ AGREGAR NUEVA SKIN` (`addNewShip()`), configurando `id`, `name`, `assetPath`, `rotX/Y/Z`, `posY`, `scale`, `icon`, `prices`, `requirements`, slots base (`slots.weapons`, `shields`, `engines`, `extras`, `spheres`).
- **Assets en Cliente:** `.glb` en `descon/assets/Personajes/3D/Nave<N>/...` e icono en `descon/assets/Personajes/2D/Nave<N>/Nave<N>.png` (excluyendo del export los archivos de diseño como `*Para Blender*` o `*mixboard-image*`).

---

## 3. ÍTEMS (`shopItems`) Y CRAFTEO (`craftingRecipes`)

### Categorías en `Server/config.json -> shopItems`:
`weapons`, `shields`, `engines`, `extras`, `spheres`, `slotExpanders`, `modifiers`, `resources`, `ammo`, `ammo_icons`.
*(Nota: `Server/server.js -> buildClientConfig` filtra ítems con `hidden: true` en `weapons`, `shields`, `engines`, `extra`/`extras` y `slotExpanders` para no exponer ítems ocultos al cliente).*

- **Con botón "+ Agregar" directo en AdminDash:**
  - `spheres` (`addNewSphere()`), `slotExpanders` (`addNewSlotExpander()`), `modifiers` (`addNewModifier()`), `resources` (`addCraftingResource()` en `renderLoot.js`), y `housingConfig.placeableItems` (`addHousingItem()` en `renderModes.js`).
- **Armas / Escudos / Motores:** Editar `Server/config.json -> shopItems.weapons|shields|engines` (o desde la pestaña JSON del AdminDash) con `{ id, name, base, ...Mods, prices: { hubs, ohcu }, icon, hidden, soulbound, requirements }`.
- **Recetas de Crafteo:** Desde **AdminDash → Crafteo** (`renderLoot.js`: categorías `craftingCategories`, materiales `shopItems.resources`, recetas `craftingRecipes`). `craftingHandlers` / `inventoryHandlers.js` las procesan en el servidor y `CraftingTab.gd` en el cliente.
- **Iconos y Thumbnails 3D automáticos en Cliente (`InventoryCache.gd` y `ModelIconGenerator.gd`):**
  1. Primero busca `item.icon`.
  2. Si no tiene, intenta rutas por ID (`las*`, `sh*`, `en*`, `esf_*`).
  3. Si tampoco existe PNG 2D pero tiene `.glb` (`assetPath`), **`ModelIconGenerator` renderiza automáticamente un thumbnail `128x128` off-screen** en `SubViewport` y lo cachea como `ImageTexture`.
- **Si agregás una categoría totalmente nueva a `shopItems`:** actualizar `statCalculator.js` (si da stats), `inventoryHandlers.js`, `Server/server.js` (`CLIENT_CONFIG_KEYS` / `buildClientConfig` / `syncPlayerItems`), y en AdminDash `getMasterItemCatalog()` + `renderLootTableComponent()` (`renderModes.js`) + `allGameItems` (`renderLoot.js`).

---

## 4. SISTEMA DE REQUERIMIENTOS (`equipRequirements`)

Compartido entre habilidades, definitivas, armas, escudos, motores, esferas, expansores y naves:
- **Validación autoritativa:** `Server/systems/equipRequirements.js -> checkRequirements(p, requirements, config)`. Evalúa con **AND** los siguientes tipos:
  - `level`: `{ type: "level", min: N }`
  - `ship`: `{ type: "ship", shipId: ... }`
  - `quest_completed`: `{ type: "quest_completed", questId: "..." }`
  - `unlock`: `{ type: "unlock", key: "...", label: "..." }` (evaluado por `unlockSystem.hasUnlock`)
  - `spheres`: `{ type: "spheres", esferas: [{ color: "roja"|"azul"|"verde"|"amarilla", count: N }] }` (máx 4)
  - `talent`: `{ type: "talent", talentId: "...", minLevel: N }`
- **Editor visual en AdminDash:** `AdminDash/js/renderers/renderRequirements.js -> requirementsSectionHtml(secId, itemExpr)`.
- **Validación en Cliente:** `NetworkManager.check_equip_requirements()` y `check_sphere_slot_requirements()`.

---

## 5. MISIONES, TALENTOS Y PASE DE BATALLA

- **Misiones (`questsConfig` + `questsGlobalConfig`):**
  - Editar desde **AdminDash → Misiones** (`renderModes.js -> renderQuests()`). Soportan objetivos de kills (`enemyModels`), recolección (`resources`), exploración (`mapsConfig`), desbloqueos (`unlockRequired` en mapas / `portalGate`), recompensas de moneda, XP, ítems y unlocks.
  - Procesadas en servidor por `Server/systems/questHandlers.js` y mostradas en `PlayerQuestsUI.gd` / `QuestsTab.gd`.
- **Talentos (`talentsConfig` + `talentsLockedConfig`):**
  - Se editan desde **AdminDash → Creador de Talentos** y **Mapeador de Talentos** (`app.js`: `renderTalentCreator`, `renderTalentMapper`, `addCategory`, `addNewTalent`, `showTalentNodeEditor`).
  - **Importante:** Las claves de bonos por skill siguen el formato `skill:<skillId>:<attrName>` (ej. `skill:blink:cd`, `skill:heal_beacon:amount`) y son leídas automáticamente por `BaseSkill.getEffectiveAttr` y `statCalculator.getTalentBonuses()`.
  - Flujo en red: cliente envía `investSkill` / `investSkillBatch` / `resetSkills`; `combatHandlers.js` valida y recalcula stats; `TalentSystem.gd` + `PlayerTalentsUI.gd` renderizan el árbol.
- **Pase de Batalla (`battlePassConfig`):**
  - Editado en **AdminDash → Pase de Batalla** (`renderBattlePass.js`: niveles, XP, recompensas free/premium).
  - En servidor: `battlePassHandlers.js` (`awardBattlePassExpServer` llamado al matar enemigos, etc.). En cliente: `PaseBatalla.gd`.
