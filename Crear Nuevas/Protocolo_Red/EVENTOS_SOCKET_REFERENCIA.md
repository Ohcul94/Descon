# 📡 REFERENCIA DE PROTOCOLO DE RED (SOCKET.IO ↔ NETWORKMANAGER)

Referencia exacta de cómo viajan los paquetes entre **Node.js (`Server/`)** y **Godot 4 (`descon/scripts/autoloads/NetworkManager.gd`)** más `AdminDash`.

---

## 1. TRANSPORTE Y SINCRONÍA

- **Protocolo:** Engine.IO v4 (`EIO=4`) / Socket.IO sobre WebSocket (`NetworkManager.gd`, buffer entrante `16 MB`).
- **Formato de frame:** `42["nombreEvento", { ...payload }]` (`NetworkManager.send_event` / `_dispatch_event`).
- **Anti-Flood en Servidor (`server.js`):** Desconecta automáticamente sockets que superen **60 paquetes por segundo (60 PPS)**.
- **Reloj sincronizado:** `ping_custom` / `pong_custom` y `latencyUpdate` mantienen `NetworkManager.server_time_offset_ms`, accesible vía `NetworkManager.get_secure_server_time_ms()` para casteos, barras de mecánicas y timestamps.
- **Zonas y AOI (`gameLoop.js` a 30Hz / broadcast 15Hz):**
  - El radio de entrada del AOI es `max(ship.vision * 1.25, 1650) px` y el de salida `ENTER_RADIUS + 350 px`.
  - `enemiesMoved` usa compresión delta: solo envía enemigos que cambiaron `>=2 px` de posición, `>=0.05 rad` de rotación, o modificaron HP/escudo/velocidad/estado/`status_effects`.
  - Al salir del AOI emite `aoiEntitiesExited` (`{ enemies, players }`).
  - Toda emisión zonal en servidor usa `io.to("zone_" + normalizeZone(zone)).emit(...)`.

---

## 2. CATÁLOGO DE EVENTOS SOCKET.IO

### A. Autenticación, Config y Sesión (`server.js`)
| Dirección | Eventos | Notas clave |
| :--- | :--- | :--- |
| **C → S** | `register`, `login`, `saveProgress`, `ping_custom`, `latencyUpdate`, `saveHudLayout`, `saveHUD` | `login` con `isAdmin: true` habilita config sin filtrar en `AdminDash`. |
| **S → C** | `authSuccess`, `authError`, `loginSuccess`, `adminConfigLoaded`, `adminConfigUpdated`, `pong_custom`, `onlineCount` | `loginSuccess` y `adminConfigUpdated` disparan `Constants.gd` + `VFXSystem`. |

### B. Movimiento, Zonas y Estado de Entidades (`movementHandler.js`, `zoneHandler.js`, `gameLoop.js`)
| Dirección | Eventos | Notas clave |
| :--- | :--- | :--- |
| **C → S** | `playerMovement`, `playerRespawn`, `changeZone`, `warpToZone`, `requestZoneSync`, `togglePvP`, `requestFog`, `updateFog` | `changeZone` valida requisitos, horarios, sellos y OHCU en el server (`changeZoneDone` gobierna `current_zone`). |
| **S → C** | `playerMoved`, `newPlayer`, `playerDisconnected`, `currentPlayers`, `currentEnemies`, `aoiEntitiesExited`, `enemiesMoved`, `changeZoneDone`, `playerStatSync`, `playerUpdated`, `statusEffectsSync`, `slowState`, `stunState`, `rootState`, `silenceState`, `blindState`, `fogData` | Nunca pisar `current_zone` en cliente fuera de `changeZoneDone`. |

### C. Combate, Skills, Casteo y Mecánicas (`combatHandlers.js`, `skillHandlers.js`, `BaseAI.js`, `BossActionHandler.gd`)
| Dirección | Eventos | Notas clave |
| :--- | :--- | :--- |
| **C → S** | `playerCastStart`, `playerCastCancel`, `playerFire`, `syncAmmoSlots`, `playerSphereSkill`, `playerUseUltimate`, `fearSphereHit`, `enemyHit`, `playerHitByEnemy`, `playerHitByPlayer`, `altarHit`, `investSkill`, `investSkillBatch`, `resetSkills`, `equipUltimate`, `resetCombatMeter`, `requestCombatMeter` | `playerSphereSkill` / `playerUseUltimate` validan `p.pendingCast` si `castTimeMs > 0`. |
| **S → C** | `playerCastStart`, `playerCastCancel`, `castCancelled`, `castRejected`, `playerFire`, `remotePlayerUsedSkill`, `ultimateTriggered`, `ultimateUpdated`, `ultimateCdRefund`, `enemySpawn`, `enemyDamaged`, `enemyDead`, `enemyDeath`, `enemyHealed`, `enemyPhaseChange`, `bossPhase`, `serverEnemyFire`, `serverEnemyAction`, `serverEnemyAura`, `serverEnemyAuraTick`, `serverEnemyInvis`, `enemyCastStart`, `enemyCastEnd`, `enemyCastCancel`, `enemyExploded`, `enemyUpdated`, `vfx_invulnerable`, `bossEffect`, `bossColorsEnd`, `clearEnemyProjectiles`, `removeEntity`, `hookPulled`, `windPush`, `environmentDamage`, `spawnArea`, `removeArea`, `beaconPulse`, `comboChargesSync`, `comboTriggered`, `combatMeterUpdate`, `combatLog`, `blindnessEvent`, `interferenceEvent`, `freezeEvent` | `serverEnemyAction` es el bus principal para mecánicas custom (`EntityManager` / `BossActionHandler` / `*Visual.gd`). |

### D. Inventario, Botín, Modos, Social y Admin
- **Inventario/Crafteo/Mercado/Bóveda:**
  - C → S: `getInventory`, `getShipEquip`, `inspectPlayer`, `buyItem`, `equipItem`, `switchShip`, `unequipItem`, `sellItem`, `splitStack`, `equipSphere`, `unequipSphere`, `equipSphereItem`, `unequipSphereItem`, `craftItem`, `useConsumableItem`, `installSlotExpander`, `respecSlots`.
  - S → C: `inventoryData`, `gameNotification`.
- **Loot:** C → S: `inspectLoot`, `claimAllLoot`, `claimLootItem` | S → C: `lootSpawned`, `lootDespawned`, `lootContent`.
- **Modos de Juego / Eventos:**
  - C → S: `joinExtractionMatch`, `joinExtractionQueue`, `leaveExtractionQueue`, `joinArenaQueue`, `leaveArenaQueue`, `arenaHit`, `registerAltarDefenseParty`, `leaveAltarDefenseQueue`, `acceptAltarDefenseInvite`, `rejectAltarDefenseInvite`, `enterDungeon`, `startHordeEvent`, `stopHordeEvent`.
  - S → C: `extraction_queue_joined`, `extraction_match_countdown`, `extraction_match_cancelled`, `extraction_match_found`, `raid_time_update`, `extraction_start`, `extraction_countdown`, `extraction_cancelled`, `extraction_final_success`, `extraction_failed`, `altarDefenseInvitation`, `altarDefenseCancelled`, `altarDefenseSuccess`, `altarStateUpdate`, `updateExitPortals`, `arenaQueueJoined`, `arenaQueueLeft`, `arenaQueueUpdate`, `arenaMatchStarted`, `arenaCountdown`, `pillarAttack`, `arenaStateUpdate`, `arenaFinished`.
- **Chat y Soporte:** `chatMessage`, `adminGlobalMessage`, `reportBug`, `replyToBugReport`, `closeBugReport`, `deleteSupportMail`, `getBugReports`, `deleteBugReport`, `setBugReportStatus`.
- **AdminDash Exclusivos:**
  - C → S: `saveAdminConfig`, `adminPurgeEnemies`, `getAssetFiles`, `getSessions`, `getPlayerSessions`, `getOnlinePlayers`, `getServerPerformance`, `getRegisteredUsers`, `adminGetMarketListings`, `adminCancelMarketListing`.
  - HTTP REST (`server.js`): `POST /api/upload-asset`, `GET /api/find-asset?fileName=...`, `GET /assets/*`.

---

## 3. REGLA PARA AGREGAR UN EVENTO NUEVO DE RED

1. **Servidor:** Emitir siempre al socket o sala filtrada por zona (`io.to("zone_" + normalizeZone(z)).emit("miEvento", payload)`), y validar permisos/rangos/zona al recibirlo en `socket.on("miEvento", ...)`.
2. **Cliente (`NetworkManager.gd`):**
   - Declarar `signal mi_evento(data)` arriba en `NetworkManager.gd`.
   - Agregar el mapeo `"miEvento": mi_evento.emit(payload)` dentro de `_dispatch_event()` (y `_dispatch_single_player()` si aplica).
   - Conectar la señal mediante método nombrado en el script receptor y **siempre** desconectar en `_exit_tree()` (para evitar `Lambda capture at index 0 was freed`).
