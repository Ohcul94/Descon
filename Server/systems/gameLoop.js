/**
 * GameLoop
 * El corazón del servidor. Maneja los intervalos de tiempo para IA, regeneración y limpieza.
 */
const { handleEnemyDeath, isEnemyInCombat, wakeEnemy } = require('./enemyLogic');
const Logger = require('../utils/logger');
const extractionManager = require('./extractionManager');
const { checkAndProcessDeathDrop } = require('./deathDropHelper');
const { emitDeathRecap } = require('./deathRecap');
const { computeSplitDamage } = require('./deathRecap');
const combatTracker = require('./combatTracker');
const altarDefenseManager = require('./altarDefenseManager');
const { updatePartyCombatLoop, recordPlayerCombat } = require('../utils/partyUtils');
const { calculateFinalStats, applyHealTalentBonus, getSkillSpeedBonus } = require('./statCalculator');
const { tickPlayerCharges } = require('./comboSystem');
const { tickBasicProjectiles } = require('./basicAttackHandler');
const HealSkill = require('./skills/HealSkill');

const { normalizeZone, getCombatLockDelayMs } = require('../utils/zoneUtils');
const { getCleanPlayerData } = require('../utils/entitySanitizer');
const { resolveShipModel } = require('../utils/shipUtils');

/** Evaluates whether a timed CC/debuff flag is active at `now`. */
const {
    getStatusEffects,
    getStatusTimers,
    getEnemyRealSpeedPxPerSec
} = require('./loop/statusSnapshot');
const { runPlayerRegenTick } = require('./loop/playerRegenTick');
const { runAreaEffectsTick } = require('./loop/areaEffectsTick');

function startGameLoop(io, state, aiManager) {
    const grid = state.grid;
    
    // v370.1: Monitor de Performance AAA (Profiling con Percentiles)
    let lastTickTime = Date.now();
    let tickCount    = 0;
    let totalTickTime = 0;
    const TICK_SAMPLE_SIZE = 300;            // ~10s de historia a 30fps
    const tickSamples = [];                  // Array circular de duraciones de tick
    let loopCounter  = 0;

    // 1. LOOP DE IA Y MOVIMIENTO (33ms ~ 30fps para suavidad)
    setInterval(() => {
        loopCounter++;
        const start = Date.now();
        const now = start;
        const { enemies, players } = state;

        // v950.0: Sincronización continua de estado de combate en Party por rango de visión
        updatePartyCombatLoop(state, now);

        // v247.11: Actualizar grid para IA y Colisiones (Frecuencia 30fps, inserción O(1) tras clear)
        grid.clear();
        const insertFn = typeof grid.insertFast === 'function' ? grid.insertFast.bind(grid) : grid.insert.bind(grid);
        for (const sid in players) {
            const pl = players[sid];
            if (pl) insertFn(pl, 'player');
        }
        for (const eid in enemies) {
            const en = enemies[eid];
            if (en && en.hp > 0 && !en.isHealerTotem) insertFn(en, 'enemy');
        }

        // v268.820: Resetear bonos de aura acumulativos antes de procesar IAs
        for (const eid in enemies) {
            if (enemies[eid]) enemies[eid].auraSpeedBonus = 0;
        }

        // v312.0: Cachear zonas con agresividad extrema una sola vez por tick en tiempo O(N_mapas)
        const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
        const extremeZones = new Set();
        Object.keys(maps).forEach(zoneId => {
            const mapCfg = maps[zoneId];
            if (mapCfg && mapCfg.ambience && mapCfg.ambience.some(a => a.type === 'extreme_aggression')) {
                extremeZones.add(String(zoneId));
            }
        });

        // LOBBY OPTIMIZATION: determinar la zona de Lobby una sola vez por tick
        const lobbyZoneId = Number(state.SERVER_CONFIG?.pilotConfig?.startingMapId || 1);

        // v2.3: Optimización de IA por Zonas Activas — CPU 0% en zonas sin jugadores
        // Construir Set de zonas con al menos 1 jugador conectado (O(N_mapas_activos))
        const activeZones = new Set();
        Object.keys(state.playersByZone || {}).forEach(zoneId => {
            if (state.playersByZone[zoneId] && Object.keys(state.playersByZone[zoneId]).length > 0) {
                activeZones.add(String(zoneId));
            }
        });

        // v2.4: Despawn de enemigos en zonas vacías respetando excepciones (altar_rush, mecánicas activas, retorno, prowler)
        for (const eId in state.enemies) {
            const e = state.enemies[eId];
            if (!e) continue;
            if (activeZones.has(String(e.zone))) continue;
            const keepAltarRush = e.ai && (
                e.ai.config?.movementAI === 'altar_rush' ||
                (e.ai.config?.movementPhases && e.ai.config.movementPhases.some(ph => ph.type === 'altar_rush')) ||
                e.focusTarget === 'altar' ||
                e.focusTarget === 'altar_aggro'
            );
            const keepMech = e.mechState && Object.values(e.mechState).some(m => m.isActive || m.isCharging || m.isLocked || m.isFiring);
            const keepDef = e.defState && Object.values(e.defState).some(d => d.isActive);
            const keepAura = e.auraState && Object.values(e.auraState).some(a => a.isActive);
            const keepProwler = e.ai && e.ai.constructor.name === 'ProwlerAI';
            if (keepAltarRush || keepMech || keepDef || keepAura || e.returningToSpawn || keepProwler) continue;

            if (e.ai && typeof e.ai.cleanUp === 'function') e.ai.cleanUp(io);
            state.grid.remove(e, 'enemy');
            delete state.enemies[eId];
        }

        for (const id in enemies) {
            const e = enemies[id];

            // Procesar muertes pendientes siempre, sin importar si hay jugadores en la zona
            if (e.hp <= 0) {
                if (!e.isDeadProcessed) handleEnemyDeath(id, io, state);
                continue;
            }

            // LOBBY OPTIMIZATION: saltar IA para enemigos en la zona del Lobby (no hay combate)
            if (Number(e.zone) === lobbyZoneId) continue;

            // v2.3: SKIP completo si la zona del enemigo no tiene jugadores activos
            // Excepción: mecánicas activas, defensivas, auras, retorno al spawn o ProwlerAI que deben seguir aunque la zona esté vacía
            const zoneHasPlayers = activeZones.has(String(e.zone));
            const hasActiveMech = e.mechState && Object.values(e.mechState).some(m => m.isActive || m.isCharging || m.isLocked || m.isFiring);
            const hasActiveDef = e.defState && Object.values(e.defState).some(d => d.isActive);
            const hasActiveAura = e.auraState && Object.values(e.auraState).some(a => a.isActive);
            const isReturning = !!e.returningToSpawn;
            const isProwler = e.ai && e.ai.constructor.name === 'ProwlerAI';
            const isAltarRush = e.ai && (
                e.ai.config?.movementAI === 'altar_rush' ||
                (e.ai.config?.movementPhases && e.ai.config.movementPhases.some(p => p.type === 'altar_rush')) ||
                e.focusTarget === 'altar' ||
                e.focusTarget === 'altar_aggro'
            );

            if (!zoneHasPlayers && !hasActiveMech && !hasActiveDef && !hasActiveAura && !isReturning && !isProwler && !isAltarRush) continue;

            // Normalizar zona del enemigo una sola vez por ciclo
            const eZoneNormalized = normalizeZone(e.zone);

            // v262.35: IA Inteligente (LOD) - Evaluación reactiva según rango de visión real del enemigo/Boss
            const configVision = e.ai?.config?.visionRange !== undefined ? Number(e.ai.config.visionRange) : (e.config?.visionRange ? Number(e.config.visionRange) : 800);
            const isBoss = !!(e.isBoss || (e.ai && e.ai.constructor.name === 'BossAI') || (e.type && String(e.type).toLowerCase().includes('boss')));
            const effectiveVision = isBoss ? Math.max(configVision, 2000) : (configVision > 0 ? configVision : 800);
            const visionCells = Math.min(Math.ceil(effectiveVision / grid.cellSize), 5); // Hasta 2500px

            const nearbyPs = grid.getNearbyPlayers(e.x, e.y, e.zone, visionCells);
            const effectiveVisionSq = effectiveVision * effectiveVision;
            const isNearPlayer = nearbyPs.some(p => {
                if (normalizeZone(p.zone) !== eZoneNormalized) return false;
                const dx = p.x - e.x;
                const dy = p.y - e.y;
                return (dx * dx + dy * dy) <= effectiveVisionSq;
            });
            
            // v266.999: Detección de Agresividad Extrema para Bypass de LOD (Usando Set optimizado O(1))
            const isExtreme = extremeZones.has(String(e.zone));
            const isEngaged = !!(e.lastHitter || e.currentTarget || (e.ai && (e.ai._inCombat || e.ai._inPlayerCombat)));

            if (isNearPlayer || hasActiveMech || isExtreme || isProwler || isAltarRush || isEngaged || (now % 1000 < 33)) {
                if (e.ai) e.ai.update(grid, players, now, io);
            }

            // v247.12: Repulsión física optimizada vía Grid
            const { enemies: nearbyEnemies } = grid.getNearbyEntities(e.x, e.y, e.zone);
            nearbyEnemies.forEach(other => {
                if (e.id !== other.id && eZoneNormalized === normalizeZone(other.zone)) {
                    const dx = e.x - other.x;
                    const dy = e.y - other.y;
                    const d = Math.hypot(dx, dy);
                    if (d > 0 && d < 45) { // Distancia de repulsión
                        const force = (45 - d) * 0.05;
                        e.x += (dx / d) * force;
                        e.y += (dy / d) * force;
                    } else if (d === 0) {
                        // v313.0: Evitar NaN si dos enemigos están en la misma posición exacta
                        const angle = Math.random() * Math.PI * 2;
                        e.x += Math.cos(angle) * 2;
                        e.y += Math.sin(angle) * 2;
                    }
                }
            });
        }

        // Proyectiles autoritativos de Ataque Básico (ranged / boomerang)
        tickBasicProjectiles(io, state, now);

        // v262.30: Broadcast por AOI (Area of Interest) AAA con Histeresis y Delta Compression (15 FPS)
        const isNetworkTick = (loopCounter % 2 === 0);

        if (isNetworkTick) {
            Object.values(players).forEach(p => {
                if (!p.zone) return;
                // LOBBY OPTIMIZATION: no enviar enemiesMoved a jugadores del Lobby (no hay IAs activas ahí)
                if (Number(p.zone) === lobbyZoneId) return;

                if (!p._lastSentEnemies) {
                    p._lastSentEnemies = {};
                }
                if (!p._lastSentPlayers) {
                    p._lastSentPlayers = {};
                }
                
                let playerVision = 1300;
                if (state.SERVER_CONFIG && state.SERVER_CONFIG.shipModels) {
                    const ship = resolveShipModel(p.currentShipId, state.SERVER_CONFIG);
                    if (ship && ship.vision !== undefined) {
                        playerVision = Number(ship.vision);
                    }
                }

                // Histeresis AAA:
                // Enter: Alineado con la niebla de guerra cliente (1300 * 1.25 = 1625px, mínimo 1650px)
                // Leave: Margen de 350px extra (2000px) para evitar spam de paquetes en los bordes
                const ENTER_RADIUS = Math.max(playerVision * 1.25, 1650);
                const LEAVE_RADIUS = ENTER_RADIUS + 350;
                const ENTER_RADIUS_SQ = ENTER_RADIUS * ENTER_RADIUS;
                const LEAVE_RADIUS_SQ = LEAVE_RADIUS * LEAVE_RADIUS;

                const currentAoiEnemyIds = new Set();
                const currentAoiPlayerIds = new Set();
                const aoiData = {};
                let count = 0;

                const cellRange = Math.ceil(LEAVE_RADIUS / 500);
                const cx = Math.floor(p.x / 500);
                const cy = Math.floor(p.y / 500);
                const pZoneStr = String(p.zone);

                for (let dx = -cellRange; dx <= cellRange; dx++) {
                    for (let dy = -cellRange; dy <= cellRange; dy++) {
                        const key = `${p.zone}_${cx + dx},${cy + dy}`;
                        const cell = grid.grid.get(key);
                        if (!cell) continue;

                        // 1. Filtrado de Enemigos por Histeresis
                        if (cell.enemies && cell.enemies.length > 0) {
                            for (let i = 0; i < cell.enemies.length; i++) {
                                const e = cell.enemies[i];
                                if (String(e.zone) === pZoneStr && enemies[e.id] && enemies[e.id].hp > 0) {
                                    const edx = p.x - e.x;
                                    const edy = p.y - e.y;
                                    const distSq = edx * edx + edy * edy;
                                    const wasInAoi = !!p._lastSentEnemies[e.id];
                                    const inRange = wasInAoi ? (distSq <= LEAVE_RADIUS_SQ) : (distSq <= ENTER_RADIUS_SQ);

                                    if (!inRange) continue;

                                    currentAoiEnemyIds.add(e.id);
                                    
                                    // Precision Reduction: Redondear posiciones y rotaciones para achicar el JSON de red
                                    const roundedX = Math.round(e.x);
                                    const roundedY = Math.round(e.y);
                                    const roundedRot = Math.round(e.rotation * 100) / 100;
                                    const roundedHp = Math.round(e.hp);
                                    const roundedMaxHp = Math.round((e.maxHp !== undefined && e.maxHp !== null) ? e.maxHp : (e.hp || 0));
                                    const roundedShield = Math.round(e.shield);
                                    const roundedMaxShield = Math.round((e.maxShield !== undefined && e.maxShield !== null) ? e.maxShield : (e.shield || 0));
                                    const isRamming = !!(e.ai && e.ai.isRamming);
                                    const isInvulnerable = !!e.isInvulnerable;
                                    const isRage = !!e.isRage;
                                    const isInvisible = !!e.isInvisible;
                                    const isCamouflaged = !!e.isCamouflaged;
                                    const isBurrowed = !!e.isBurrowed;
                                    const inCombat = isEnemyInCombat(e);
                                    const currentSpeed = getEnemyRealSpeedPxPerSec(e, now);
                                    const status_effects = getStatusEffects(e);
                                    const tauntTargetId = status_effects.provoked ? (e.forcedTarget || null) : null;
                                    const slowEndSnap = Number(e.slowEndTime || 0);
                                    const silenceEndSnap = Number(e.silencedUntil || 0);
                                    const last = p._lastSentEnemies[e.id];
                                    let shouldSend = false;

                                    if (!last) {
                                        shouldSend = true;
                                    } else {
                                        const posChanged = Math.abs(last.x - roundedX) >= 2 || Math.abs(last.y - roundedY) >= 2;
                                        const rotChanged = Math.abs(last.rotation - roundedRot) >= 0.05;
                                        const last_se = last.status_effects || {};
                                        const seChanged = last_se.slowed !== status_effects.slowed ||
                                                          last_se.stunned !== status_effects.stunned ||
                                                          last_se.bleeding !== status_effects.bleeding ||
                                                          last_se.poisoned !== status_effects.poisoned ||
                                                          last_se.frozen !== status_effects.frozen ||
                                                            last_se.feared !== status_effects.feared ||
                                                            last_se.provoked !== status_effects.provoked ||
                                                            last_se.rooted !== status_effects.rooted ||
                                                            last_se.polymorphed !== status_effects.polymorphed ||
                                                            last_se.silenced !== status_effects.silenced ||
                                                            (last.slowEndTime || 0) !== slowEndSnap ||
                                                            (last.silencedUntil || 0) !== silenceEndSnap;
                                        const stateChanged = last.hp !== roundedHp || 
                                                             last.maxHp !== roundedMaxHp ||
                                                             last.shield !== roundedShield || 
                                                             last.maxShield !== roundedMaxShield ||
                                                             last.speed !== currentSpeed ||
                                                             last.isRage !== isRage || 
                                                             last.isRamming !== isRamming || 
                                                             last.isInvulnerable !== isInvulnerable ||
                                                             last.isInvisible !== isInvisible ||
                                                             last.isCamouflaged !== isCamouflaged ||
                                                             last.isBurrowed !== isBurrowed ||
                                                             last.inCombat !== inCombat ||
                                                             (last.tauntTargetId || null) !== tauntTargetId ||
                                                             seChanged;

                                        if (posChanged || rotChanged || stateChanged) {
                                            shouldSend = true;
                                        }
                                    }

                                    if (shouldSend) {
                                        aoiData[e.id] = {
                                            id: e.id,
                                            x: roundedX,
                                            y: roundedY,
                                            rotation: roundedRot,
                                            hp: roundedHp,
                                            shield: roundedShield,
                                            speed: currentSpeed,
                                            zone: e.zone,
                                            isRage: isRage,
                                            isRamming: isRamming,
                                            isInvulnerable: isInvulnerable,
                                            isInvisible: isInvisible,
                                            isCamouflaged: isCamouflaged,
                                            isBurrowed: isBurrowed,
                                            inCombat: inCombat,
                                            tauntTargetId: tauntTargetId,
                                            status_effects: Object.assign({}, e.status_effects || {}, status_effects),
                                            statusTimers: getStatusTimers(e, now)
                                        };
                                        if (!last || !last.type || last.maxHp !== roundedMaxHp || last.maxShield !== roundedMaxShield) {
                                            aoiData[e.id].type = e.type;
                                            aoiData[e.id].name = e.name;
                                            aoiData[e.id].maxHp = roundedMaxHp;
                                            aoiData[e.id].maxShield = roundedMaxShield;
                                            aoiData[e.id].isBoss = !!e.isBoss;
                                        }
                                        p._lastSentEnemies[e.id] = {
                                            type: e.type,
                                            name: e.name,
                                            x: roundedX,
                                            y: roundedY,
                                            rotation: roundedRot,
                                            hp: roundedHp,
                                            maxHp: roundedMaxHp,
                                            shield: roundedShield,
                                            maxShield: roundedMaxShield,
                                            speed: currentSpeed,
                                            isRage: isRage,
                                            isRamming: isRamming,
                                            isInvulnerable: isInvulnerable,
                                            isInvisible: isInvisible,
                                            isCamouflaged: isCamouflaged,
                                            isBurrowed: isBurrowed,
                                            inCombat: inCombat,
                                            tauntTargetId: tauntTargetId,
                                            slowEndTime: slowEndSnap,
                                            silencedUntil: silenceEndSnap,
                                            status_effects: Object.assign({}, status_effects)
                                        };
                                        count++;
                                    }
                                }
                            }
                        }

                        // 2. Filtrado de Jugadores Remotos por Histeresis (incluye caídos para mostrar restos y permitir RESURRECCIÓN)
                        if (cell.players && cell.players.length > 0) {
                            for (let i = 0; i < cell.players.length; i++) {
                                const other = cell.players[i];
                                if (other.socketId && other.socketId !== p.socketId && String(other.zone) === pZoneStr) {
                                    const pdx = p.x - other.x;
                                    const pdy = p.y - other.y;
                                    const pdistSq = pdx * pdx + pdy * pdy;
                                    const prevSnap = p._lastSentPlayers[other.socketId];
                                    const wasInAoi = !!prevSnap;
                                    const inRange = wasInAoi ? (pdistSq <= LEAVE_RADIUS_SQ) : (pdistSq <= ENTER_RADIUS_SQ);

                                    if (inRange) {
                                        currentAoiPlayerIds.add(other.socketId);
                                        const otherDead = !!other.isDead || (Number(other.hp) || 0) <= 0;
                                        const otherHp = Math.ceil(Math.max(0, Number(other.hp) || 0));
                                        const otherShield = Math.ceil(Math.max(0, Number(other.shield) || 0));

                                        if (!wasInAoi) {
                                            // v450.1: Enviar presentación completa del jugador que acaba de entrar en rango visual
                                            const cleanOther = getCleanPlayerData(other, other.socketId);
                                            if (cleanOther) {
                                                io.to(p.socketId).emit('newPlayer', cleanOther);
                                            }
                                        } else if (
                                            typeof prevSnap === 'object' &&
                                            (prevSnap.isDead !== otherDead || prevSnap.hp !== otherHp || prevSnap.shield !== otherShield)
                                        ) {
                                            // Sync autoritativo por AOI: garantiza que muerte, resurrección y cambios de HP/Escudo
                                            // siempre lleguen al cliente remoto aunque falle o se desfase un broadcast de sala.
                                            const syncPayload = {
                                                id: other.socketId,
                                                hp: otherHp,
                                                shield: otherShield,
                                                maxHp: other.maxHp,
                                                maxShield: other.maxShield,
                                                isDead: otherDead,
                                                isInvisible: !!other.isInvisible,
                                                isInvulnerable: !!other.isInvulnerable,
                                                suppressDamagePopup: true,
                                                suppressHealPopup: true,
                                                suppressShieldPopup: true
                                            };
                                            if (prevSnap.isDead && !otherDead) {
                                                syncPayload.x = Math.round(other.x);
                                                syncPayload.y = Math.round(other.y);
                                            }
                                            io.to(p.socketId).emit('playerStatSync', syncPayload);
                                        }
                                        p._lastSentPlayers[other.socketId] = {
                                            isDead: otherDead,
                                            hp: otherHp,
                                            shield: otherShield
                                        };
                                    }
                                }
                            }
                        }
                    }
                }

                // Cleanup y detección de entidades que SALIERON del AOI
                const exitedEnemyIds = [];
                for (const cachedId in p._lastSentEnemies) {
                    if (!currentAoiEnemyIds.has(Number(cachedId)) && !currentAoiEnemyIds.has(cachedId)) {
                        const enemyRef = enemies[cachedId];
                        // Si el enemigo está muriendo (hp <= 0 o isDeadProcessed), su limpieza y restos los maneja enemyDead
                        if (!enemyRef || (enemyRef.hp > 0 && !enemyRef.isDeadProcessed)) {
                            exitedEnemyIds.push(cachedId);
                            delete p._lastSentEnemies[cachedId];
                        }
                    }
                }

                const exitedPlayerIds = [];
                for (const cachedSocketId in p._lastSentPlayers) {
                    if (!currentAoiPlayerIds.has(cachedSocketId)) {
                        exitedPlayerIds.push(cachedSocketId);
                        delete p._lastSentPlayers[cachedSocketId];
                    }
                }

                // Enviar actualizaciones de movimiento
                if (count > 0) {
                    io.to(p.socketId).emit('enemiesMoved', aoiData);
                }

                // v450.0: Notificar al cliente la salida de entidades de su AOI para que las devuelva al pool / libere
                if (exitedEnemyIds.length > 0 || exitedPlayerIds.length > 0) {
                    io.to(p.socketId).emit('aoiEntitiesExited', {
                        enemies: exitedEnemyIds,
                        players: exitedPlayerIds
                    });
                }
            });
        }

        // v370.1: Métricas de Ciclo con Percentiles AAA
        const end      = Date.now();
        const duration = end - start;
        totalTickTime += duration;
        tickCount++;

        // Acumular en array circular para cálculo de percentiles
        tickSamples.push(duration);
        if (tickSamples.length > TICK_SAMPLE_SIZE) tickSamples.shift();

        if (state.performance) {
            state.performance.lastTickDuration = duration;
            state.performance.maxTickTime = Math.max(state.performance.maxTickTime || 0, duration);
        }

        if (duration > 33) {
            Logger.warn('PERF', `Tick lento: ${duration}ms (Presión en CPU o Red)`);
        }

        if (tickCount >= TICK_SAMPLE_SIZE) {
            if (state.performance) {
                state.performance.avgTickTime = parseFloat((totalTickTime / tickCount).toFixed(2));
                state.performance.maxTickTime = 0; // Reset cada ventana de 300 ticks

                // Calcular P50 y P99 sobre el array de muestras acumulado
                if (tickSamples.length >= 2) {
                    const sorted = [...tickSamples].sort((a, b) => a - b);
                    const p50Idx = Math.floor(sorted.length * 0.50);
                    const p99Idx = Math.min(Math.floor(sorted.length * 0.99), sorted.length - 1);
                    state.performance.p50TickTime = sorted[p50Idx];
                    state.performance.p99TickTime = sorted[p99Idx];
                }
            }
            tickCount    = 0;
            totalTickTime = 0;
        }
    }, 33);

    // 2. LOOP DE REGENERACIÓN (1s) — Modularizado en systems/loop/playerRegenTick.js
    setInterval(() => {
        runPlayerRegenTick(io, state);
    }, 1000);

    // 3. LOOP DE GUARDIANÍA (1s para Respawn Dinámico v266.999)
    setInterval(() => {
        aiManager.runGuardians();

        // Nodos de recursos recolectables (respawn + canales activos)
        if (state.resourceNodeManager) state.resourceNodeManager.updateLoop();
        // v2.0: Procesar Lógica de Extracción (1Hz)
        extractionManager.updateLoop();
        
        // Limpieza de Áreas expiradas
        const now = Date.now();
        for (const aid in state.activeAreas) {
            if (state.activeAreas[aid].endTime < now) {
                io.to(`zone_${state.activeAreas[aid].zone}`).emit('removeArea', { id: aid });
                delete state.activeAreas[aid];
            }
        }

        // Anti-OOM: Purgar entradas vencidas de state.pendingHeals (> 10s o más de 500 registros)
        if (Array.isArray(state.pendingHeals) && state.pendingHeals.length > 0) {
            state.pendingHeals = state.pendingHeals.filter(h => h && (now - (h.time || 0)) < 10000);
            if (state.pendingHeals.length > 500) {
                state.pendingHeals = state.pendingHeals.slice(-500);
            }
        }

        // Anti-leak: Purgar claves antiguas de p.hazardCooldowns (> 30s)
        for (const sid in state.players) {
            const pl = state.players[sid];
            if (pl && pl.hazardCooldowns) {
                for (const hk in pl.hazardCooldowns) {
                    if ((now - (pl.hazardCooldowns[hk] || 0)) > 30000) {
                        delete pl.hazardCooldowns[hk];
                    }
                }
            }
        }
    }, 1000);
    
    // 4. LOOP DE EFECTOS DE ÁREA (100ms) — Modularizado en systems/loop/areaEffectsTick.js
    setInterval(() => {
        runAreaEffectsTick(io, state);
    }, 100);
}

module.exports = { startGameLoop };
