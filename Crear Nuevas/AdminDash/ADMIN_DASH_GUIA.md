# 🎛️ GUÍA MAESTRA DE ADMINDASH (`e:\Descon\AdminDash`)

Esta guía explica la estética, arquitectura modular, navegación, **sistema de colapsables/expandibles**, convenciones de inputs y hooks exactos para agregar cualquier módulo nuevo al panel de administración.

---

## 1. ARQUITECTURA DE ARCHIVOS Y ORDEN DE CARGA

El dashboard es una SPA en Vanilla JS + HTML + CSS conectada por Socket.IO y HTTP REST a `Server/server.js`.
Archivo de entrada: [index.html](file:///e:/Descon/AdminDash/index.html) (`L1113–L1127`). **El orden de `<script>` importa** porque comparten funciones y librerías globales en `window`:

1. `js/definitions.js` — Librerías por defecto (`DEFAULT_MECHANICS_LIB`, `DEFAULT_DEFENSE_LIB`, `DEFAULT_MOVEMENT_LIB`, `MOVEMENT_CONDITION_FIELDS`, `AMMO_MECH_LIB`, `AMBIENCE_LIB`, `AMMO_NAMES/ICONS/GAME_ICONS/COLORS`, `UNLOCK_TYPES_LIB`, `DEFAULT_HOUSING_CONFIG`, `DEFAULT_MARKET_CONFIG`, `DEFAULT_QUESTS_CONFIG`, `DEFAULT_RANKING_CONFIG`, `DEFAULT_TALENTS_LOCKED_CONFIG`).
2. `js/renderers/renderRequirements.js` — Constructor universal de `requirements` (`requirementsSectionHtml`) y dropdowns buscables genéricos (`renderSearchableEnemySelect`, `renderSearchableResourceSelect`, `renderSearchableMapSelect`).
3. `js/renderers/renderItems.js` — Mercado, municiones, armas, escudos, motores, esferas (`SPHERE_STATS_CATALOG`), expansores, modificadores, naves (`ensureBaseShipStructure`, `toggleShipCard`), creación de amenazas (`addNewEnemy`, `addNewBoss`, `addNewThreat`).
4. `js/renderers/renderEnemies.js` — Buscador `buildSD` para fases/mecánicas/defensas, overrides de sonido (`mechanicSoundOverrideHtml`), lista y detalle de enemigos (`renderEnemies`, `renderEnemyDetail`).
5. `js/renderers/renderMechanics.js` — Librerías maestras (`attack`, `defense`, `ammo`, `ambience`, `aggro`, `movement`).
6. `js/renderers/renderMaps.js` — Cartografía y detalle de mapa (`renderMaps`, `renderMapDetail`, `toggleMapVisibility`).
7. `js/renderers/renderSkills.js` — Habilidades y definitivas (`renderSkills`, `toggleSkillCard`, `createNewUltimatePrompt`, `updateProgressiveSpeedField`).
8. `js/renderers/renderCombos.js` — Sobrescribe `renderCombosSection` con pools de carga (`chargePools`) y combos clásicos.
9. `js/renderers/renderPlayers.js` — Piloto, jugadores online, sesiones, usuarios registrados, precio de bóveda/inventario.
10. `js/renderers/renderBattlePass.js` — Pase de Batalla (`addBattlePassLevel`, `editBattlePassReward`) y editor visual de HUD (`HUD_ELEMENTS_CONFIG`).
11. `js/renderers/renderLoot.js` — Botín global, botín por enemigo, crafteo (categorías, materiales, recetas) y telemetría (`renderPerformance`).
12. `js/renderers/renderModes.js` — Modos (`hunting`, `extraction`, `altar_defense`, `arenas`), housing, misiones, carga/búsqueda de assets (`triggerAssetUpload`, `openAssetPicker`), `getMasterItemCatalog` y `renderLootTableComponent`.
13. `js/renderers/renderRankingsReports.js` — Rankings y reportes de bugs (`renderRanking`, `renderBugReports`).
14. `js/renderers.js` — `resolveAssetWebUrl`, `assetIconHtml`, mapa de render `refreshCurrentTab()`, `renderAll()`, `updateSidebar()`, `initWebHUDDesigner()`.
15. `js/app.js` — Conexión dual (`local` `127.0.0.1:3333` / `cloud` `138.2.241.76:3333`), navegación `showTab()`, colapsables globales, mutadores por defecto (`patchMechanicsLib`, `updateMechanicType`, etc.), radares tácticos (`initRadar`, `initMapRadar`), dibujo de polígonos, editor visual de talentos y `saveConfig()` / `deployToCloud()`.

---

## 2. ESTILO ARTÍSTICO Y DESIGN TOKENS ([styles.css](file:///e:/Descon/AdminDash/css/styles.css))

El estilo es **Sci-Fi Tactical Glassmorphism Dark** con alto contraste y tipografía técnica:

### Variables `:root` (`styles.css` L1–L13)
```css
--bg: #020617;                   /* Fondo espacial profundo (Slate 950) */
--surface: #0f172a;              /* Superficie de tarjetas (Slate 900) */
--glass: rgba(15, 23, 42, 0.8);  /* Header/Sidebar translúcido con backdrop-filter: blur(20px) */
--accent: #06b6d4;               /* Cian táctico principal (también usado #00d2ff en inline) */
--accent-glow: rgba(6, 182, 212, 0.4);
--text: #f8fafc;                 /* Blanco frío legible */
--text-dim: #94a3b8;             /* Etiquetas secundarias */
--danger: #ef4444;               /* Rojo alerta / eliminar */
--success: #10b981;              /* Verde activo / guardar */
--warning: #f59e0b;              /* Ámbar / advertencias / XP */
--sidebar-width: 280px;          /* 80px cuando nav#sidebar tiene .collapsed */
```

### Tipografía y Scrollbars
- **Títulos y UI:** `'Outfit', sans-serif` (pesos `300, 400, 600, 700`).
- **IDs, tags y JSON:** `'JetBrains Mono', monospace` (`400, 700`), ej. en `.card-tag` (`0.65rem`).
- **Scrollbars anchas (`16px`):** pensadas para arrastrar cómodo con mouse o pantalla táctil (`thumb` `rgba(255,255,255,0.35)`).

### Clases Estructurales Obligatorias al Renderizar Vistas
Al construir HTML dentro de cualquier `render*()`:
- **Vista raíz:** `<section id="view-<tabId>" class="view">` (solo `.view.active` se muestra con `slideIn`). Arriba vive el header global con `<h2 id="current-view-title">` y `<input id="global-filter" oninput="refreshCurrentTab()">`.
- **Grilla de tarjetas:** `.grid` (`repeat(auto-fill, minmax(380px, 1fr))`, `gap: 2rem`).
- **Tarjeta estándar:** `.card` (`border-radius: 20px`, `padding: 1.75rem`, `border: 1px solid rgba(255,255,255,0.05)`). Al hacer hover sube `-4px` (excepto `.talent-list-item` y `#view-talent-mapper .card`).
- **Grilla de campos interna:** `.form-grid` (2 columnas `1fr 1fr`, `gap: 1rem`).
  - `.field` = media fila (1 columna).
  - `.field.full` = fila completa (`grid-column: 1 / -1` / `span 2`).
- **Labels:** `0.65rem; font-weight: 700; text-transform: uppercase; color: var(--text-dim); letter-spacing: 0.05em`.
- **Inputs:** `background: #020617; border: 1px solid rgba(255,255,255,0.1); padding: 0.6rem 0.75rem; border-radius: 8px; color: var(--text)`.
- **Cajas de precios/subgrupos:** `.price-group` (2 columnas con fondo `rgba(0,0,0,0.2)`).
- **Botones:** `.btn`, `.btn-primary`, `.btn-secondary`, `.btn-danger`. El botón flotante abajo a la derecha (`.btn-sync-float`) ejecuta `saveConfig()`.

---

## 3. MENÚS, SUB-TABS, COLAPSABLES Y MODALES

### A. Menú Lateral y Vistas (`showTab(tabId)` en `app.js` L69–L222)
- El sidebar (`#sidebar` → `#sidebar-scroll`) agrupa enlaces en `.nav-group`, carpetas colapsables `.nav-folder` + `.folder-content`, e ítems `.nav-link` / `.nav-link.sub`.
- `toggleSidebar()` alterna `nav#sidebar.collapsed` (`280px ↔ 80px`).
- `showTab(tabId)` activa `#view-<tabId>`, abre automáticamente su carpeta padre según `folderMapping` (`folder-maps`, `folder-enemies`, `folder-mechanics`, `folder-equipment`, `folder-market`, `folder-skills`, `folder-modes`, `folder-loot`, `folder-crafting`), cambia el título, llama a `refreshCurrentTab()` (mapa `renderMap[tabId]` en `renderers.js`) y actualiza el sidebar (`updateSidebar()`).
- **Sub-tabs internas dentro de una vista:**
  - Amenazas: `setEnemySubTab('regular' | 'boss')`
  - Mecánicas: `setMechTab('attack' | 'defense' | 'movement' | 'ammo' | 'ambience' | 'aggro')`
  - Municiones: `setAmmoTab('laser' | 'missile' | 'mine' | 'melee' | 'heal' | 'siphon' | 'emp' | 'electron')`
  - Habilidades: `setSkillTab('Ataque' | 'Defensa' | 'Utilidad' | 'Curación' | 'Definitivas' | 'Combos')`
  - Modos de Juego: `setModeTab('hunting' | 'extraction' | 'altar_defense' | 'arenas')`
  - Telemetría: `setPerformanceEnv('local' | 'cloud')` / `setSessionSubTab(...)`

### B. Cómo Funcionan TODOS los Colapsables y Expandibles
Si agregás tarjetas o secciones nuevas, **reutilizá exactamente estas clases/patrones** para mantener coherencia visual y fluidez:

| Módulo | Clases CSS / Mecanismo | Dónde guarda el estado | Funciones controladoras |
| :--- | :--- | :--- | :--- |
| **Carpetas del Sidebar** | `.nav-folder` + `.folder-content.show` + `.chevron` (`▶` / `▼`) | DOM (`classList.toggle('show')`) | `toggleFolder(id, event)` (`app.js`) |
| **Mecánicas / Fases / Defensas de Enemigo** | `.mech-card-header` + `.mech-card-chevron(.collapsed)` (rota `-90deg`) + `.mech-card-body(.collapsed)` (`max-height: 5000px ↔ 0`, `opacity: 1 ↔ 0`) | En memoria dentro del objeto: `m._collapsed` | `toggleMechCard(enemyId, listName, idx)` y `toggleAllMechCards(...)` (`app.js`) |
| **Tarjetas de Skills** | Reusa `.mech-card-header` / `.mech-card-body` | `localStorage`: `admin_skills_collapsed_v1` (por defecto colapsado `true`) | `toggleSkillCard(key)`, `toggleAllSkillCards(collapse)` (`renderSkills.js`) |
| **Tarjetas de Combos** | Reusa `.mech-card-chevron` / `.mech-card-body` | `localStorage`: `admin_combos_collapsed_v1` | `toggleComboCard(key, domId)`, `toggleAllComboCards(collapse)` (`renderCombos.js`) |
| **Tarjetas de Naves / Skins** | Reusa `.mech-card-header` / `.mech-card-body` | `localStorage`: `admin_ships_collapsed_v1` (Base abierta, skins colapsadas) | `toggleShipCard(id)`, `toggleAllShipCards(collapse)` (`renderItems.js`) |
| **Tarjetas en Detalle de Mapa** | Acordeón inline controlado por clave | `window._mapCardExpanded` (`amb-i`, `spawn-i`, `resource-i`, `door-i`, `market-i`) | `isMapCardExpanded(key)`, `toggleMapCard(key)` (`app.js`) |
| **Crafteo (Grupos y Cards)** | Headers de grupo + cards individuales | `localStorage`: `adminDash_craftingCollapsed` y `adminDash_craftCardsCollapsed` | `toggleCraftingGroup()`, `toggleCraftCard()`, `setAllCraftCards()` (`renderLoot.js`) |
| **Misiones (Quests)** | `.quest-card-header` + `.quest-card-chevron(.collapsed)` + `.quest-card-body(.collapsed)` (`max-height: 2000px ↔ 0`) | `window._questCollapsed[idx]` | `toggleQuestCollapse(idx)`, `toggleAllQuests(collapse)` (`renderModes.js`) |
| **Oleadas Defensa Altar** | Acordeón por oleada | `window.collapsedWaves[idx]` | `toggleWaveCollapse(idx)` (`app.js`) |

### C. Dropdowns Buscables y Modales
- **Buscador de Mecánicas/Fases (`renderEnemies.js`):** `buildSD(id, currentValue, options, color, cbCode)` usando `.sd-wrap.active`, `.sd-trig`, `.sd-box.open`, `.sd-opts-list`.
- **Selectores buscables (`renderRequirements.js`):** `renderSearchableEnemySelect()`, `renderSearchableResourceSelect()`, `renderSearchableMapSelect()` con filtro en `#dropdown-list-<extraId>`.
- **Modales existentes (`index.html` + dinámicos):** `#login-overlay`, `#toast-overlay`, `#confirm-overlay` (`openConfirm`/`closeConfirm`), `#threat-add-overlay`, `#map-add-overlay`, `#asset-picker-overlay`, `#player-sessions-overlay`, `#talent-create-modal`, `#sphere-stat-picker-modal`, `#talent-categories-modal`, `#bp-reward-overlay`, `#effect-picker-overlay`, `#skill-param-picker-overlay`. Todos se cierran con `Escape` en `handleGlobalKeydown`.

---

## 4. CONVENCIÓN DE INPUTS, UNIDADES Y PERSISTENCIA

1. **Idioma y unidades obligatorias:** Todo `<label>` va en **Español Latinoamericano** y expresa la unidad entre paréntesis:
   - `(ms)` tiempos/cooldowns/casteos/delays/intervalos
   - `(px)` rangos/radios/anchos/offsets
   - `(px/s)` velocidades/fuerzas de empuje o pull
   - `(%)` porcentajes/chances/volúmenes
   - `(pts)` vida/escudo/daño o cura plana
   - `(pts/s)` daño o regeneración por segundo
   - `(uds)` cantidades discretas
   - `(x)` multiplicadores
   - `(grados)` o `(rad/s)` rotaciones
   - `(qty)` cantidades de moneda/ítems
   - `(Sí/No)` booleanos
2. **Mutación directa sobre `window.config`:** Cada input hace `onchange="config.<ruta> = ..."` y solo re-renderiza la sección si aparecen/desaparecen campos condicionales.
3. **Guardar vs Desplegar:**
   - `SINCRONIZAR LOCAL` (`saveConfig()`) emite `socket.emit('saveAdminConfig', config)` al server activo. *(Excepción: `toggleMapVisibility` guarda de inmediato)*.
   - `🚀 DESPLEGAR A NUBE` (`deployToCloud()`) abre un socket temporal a `http://138.2.241.76:3333` y emite `saveAdminConfig`.
4. **Resolución de Assets (`triggerAssetUpload` en `renderModes.js`):**
   - Para rutas de juego (`enemy_glb`, `enemy_icon`, `ship_glb`, `ship_icon`, `skill_icon`, `skill_sound`, `mechanic_sound`, etc.) llama a `GET /api/find-asset?fileName=...` y devuelve `res://assets/...` sin duplicar archivos.
   - Si no existe y es subida nueva, `POST /api/upload-asset` guarda imágenes/GLBs/audio en `descon/assets/Crafteo/...`.
   - Para vistas previas web, `resolveAssetWebUrl()` convierte `res://assets/...` en `http://<server>/assets/...` servido estáticamente por Express.

---

## 5. CHECKLIST: DÓNDE TOCAR EN ADMINDASH SEGÚN LO QUE CREES

| Qué agregás | Archivos exactos de `AdminDash/` a modificar |
| :--- | :--- |
| **Nueva Mecánica (Ataque/Defensa/Mov/Ammo/Ambiente)** | 1) `js/definitions.js` (`DEFAULT_MECHANICS_LIB` / `DEFAULT_DEFENSE_LIB` / `DEFAULT_MOVEMENT_LIB` / `AMMO_MECH_LIB` / `AMBIENCE_LIB`)<br>2) `js/app.js` (`patchMechanicsLib()` + `updateMechanicType()` / `updateDefenseMechanicType()` / `updateMovementPhaseType()` / `updateAmmoMechanicType()` / `updateAmbienceType()`)<br>3) `js/renderers/renderMechanics.js` (`fieldLabels` / `ml` / `labels`)<br>4) `js/renderers/renderEnemies.js` (`fieldLabelsMap` / `defLabels` / `moveLabels` + inputs condicionales) o `renderMaps.js` / `renderItems.js` |
| **Nueva Skill o Ultimate** | 1) `Server/config.json -> skillsData[KEY]` (o `+ NUEVA DEFINITIVA` via `createNewUltimatePrompt`)<br>2) `js/renderers/renderSkills.js` (si agrega campos especiales no genéricos o un nuevo `ultEffect`)<br>3) `js/app.js` (`patchMechanicsLib()` si requiere defaults retrocompatibles). Combos y Esferas leen `config.skillsData` automáticamente. |
| **Nuevo Enemigo o Boss** | Ningún cambio de código en AdminDash: botón `➕ AGREGAR NUEVA AMENAZA` (`renderEnemies` → `addNewEnemy` / `addNewBoss`). Solo editar `renderEnemies.js` L216–L225 si inventás una clase de IA nueva que no esté en el selector rápido de grilla. |
| **Nuevo Mapa** | Agregar la entrada en `Server/config.json -> mapsConfig[id]` (AdminDash no tiene botón "Crear Mapa") + imagen satelital en `AdminDash/assets/maps/terrain_zone_<id>.png`. Sidebar, radar, quests y modos lo detectan automáticamente. |
| **Nuevo Modo de Juego** | 1) `index.html` (enlace bajo `#folder-modes` con `setModeTab('mi_modo', this)`)<br>2) `js/app.js` (init en `loginSuccess` + soporte en `initRadar()` / `addFromRadar()` si usa radar)<br>3) `js/renderers/renderModes.js` (rama `else if (currentModeTab === 'mi_modo')` en `renderModes()`). |
| **Nuevo Ítem o Categoría** | Esferas/Expansores/Modificadores/Materiales/Skins ya tienen botón `+ AGREGAR` en UI. Armas/Escudos/Motores se agregan en `config.json -> shopItems`. Nueva munición requiere tocar `index.html`, `definitions.js`, `renderers.js` (`ammoMap`) y `renderItems.js` (`ammosList`). Si agregás una categoría nueva a `shopItems`, registrarla también en `getMasterItemCatalog()` (`renderModes.js`), `renderLootTableComponent()` (`renderModes.js`), `allGameItems` (`renderLoot.js`) y `CLIENT_CONFIG_KEYS` / `buildClientConfig` (`Server/server.js`). |
