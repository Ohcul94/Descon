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
const isTimedEffectActive = (flag, endTime, now) => {
    const end = Number(endTime || 0);
    if (end > 0) return now < end;
    return !!flag;
};

const getStatusEffects = (ent) => {
    const now = Date.now();
    return {
        slowed: isTimedEffectActive(ent.isSlowed, ent.slowEndTime, now),
        stunned: isTimedEffectActive(ent.isStunned, ent.stunEndTime, now),
        bleeding: isTimedEffectActive(ent.isBleeding, ent.bleedEndTime, now),
        poisoned: isTimedEffectActive(ent.isPoisoned, ent.poisonEndTime, now),
        frozen: isTimedEffectActive(ent.isFrozen, ent.freezeEndTime, now),
        feared: isTimedEffectActive(ent.isFeared, ent.fearEndTime, now),
        provoked: !!(ent.forcedTarget && ent.tauntEndTime && now < ent.tauntEndTime),
        polymorphed: isTimedEffectActive(ent.isPolymorphed, ent.polyEndTime, now),
        rooted: isTimedEffectActive(ent.isRooted, ent.rootEndTime, now),
        silenced: isTimedEffectActive(ent.isSilenced, ent.silencedUntil, now)
    };
};

const getStatusTimers = (ent, now) => {
    const timers = {};
    if (ent.slowEndTime && now < ent.slowEndTime) timers.slow = ent.slowEndTime - now;
    if (ent.stunEndTime && now < ent.stunEndTime) timers.stun = ent.stunEndTime - now;
    if (ent.bleedEndTime && now < ent.bleedEndTime) timers.bleed = ent.bleedEndTime - now;
    if (ent.poisonEndTime && now < ent.poisonEndTime) timers.poison = ent.poisonEndTime - now;
    if (ent.freezeEndTime && now < ent.freezeEndTime) timers.freeze = ent.freezeEndTime - now;
    if (ent.fearEndTime && now < ent.fearEndTime) timers.fear = ent.fearEndTime - now;
    if (ent.tauntEndTime && now < ent.tauntEndTime && ent.forcedTarget) timers.provoked = ent.tauntEndTime - now;
    if (ent.polyEndTime && now < ent.polyEndTime) timers.poly = ent.polyEndTime - now;
    if (ent.rootEndTime && now < ent.rootEndTime) timers.root = ent.rootEndTime - now;
    if (ent.silencedUntil && now < ent.silencedUntil) timers.silence = ent.silencedUntil - now;
    return timers;
};

const getEnemyRealSpeedPxPerSec = (e, now) => {
    if (!e) return 0;
    const lockedByCC = !!(
        isTimedEffectActive(e.isStunned, e.stunEndTime, now) ||
        isTimedEffectActive(e.isFrozen, e.freezeEndTime, now) ||
        isTimedEffectActive(e.isAsleep, e.sleepEndTime, now) ||
        isTimedEffectActive(e.isRooted, e.rootEndTime, now) ||
        e.isHooking
    );
    if (lockedByCC) return 0;
    if (e.ai && typeof e.ai.getSpeed === 'function') {
        return Math.max(0, Math.round(e.ai.getSpeed() / 0.033));
    }
    return Math.max(0, Math.round(Number(e.speed) || 0));
};

const getPlayerRealSpeedPxPerSec = (p, now) => {
    if (!p) return 0;
    const locked = !!(
        p.isDead ||
        isTimedEffectActive(p.isStunned, p.stunEndTime, now) ||
        isTimedEffectActive(p.isFrozen, p.freezeEndTime, now) ||
        isTimedEffectActive(p.isAsleep, p.sleepEndTime, now) ||
        isTimedEffectActive(p.isRooted, p.rootEndTime, now) ||
        (isTimedEffectActive(p.isPolymorphed, p.polyEndTime, now) && p.polyCanMove === false)
    );
    if (locked) return 0;
    let spd = (Number(p.speed) || 300) + getSkillSpeedBonus(p, now);
    if (isTimedEffectActive(p.isSlowed, p.slowEndTime, now) && p.slowPoints) {
        const slowAmt = p.slowIsPercentage ? (spd * (Number(p.slowPoints) / 100)) : Number(p.slowPoints);
        spd = Math.max(10, spd - slowAmt);
    }
    return Math.max(0, Math.round(spd));
};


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

        // v247.11: Actualizar grid para IA y Colisiones (Frecuencia 30fps)
        grid.clear();
        Object.values(players).forEach(p => grid.insert(p, 'player'));
        Object.values(enemies).forEach(e => { if (e.hp > 0 && !e.isHealerTotem) grid.insert(e, 'enemy'); });

        const zoneMoveData = {};
        
        // v268.820: Resetear bonos de aura acumulativos antes de procesar IAs
        Object.values(enemies).forEach(e => { e.auraSpeedBonus = 0; });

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

        // v2.4: Despawn de enemigos en zonas vacías para liberar RAM y contadores
        // Si no hay jugadores en una zona, destruimos sus enemigos. AIManager los regenerará al entrar alguien.
        for (const eId in state.enemies) {
            const e = state.enemies[eId];
            if (!activeZones.has(String(e.zone))) {
                if (e.ai && typeof e.ai.cleanUp === 'function') e.ai.cleanUp();
                state.grid.remove(e, 'enemy');
                delete state.enemies[eId];
            }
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

    // 2. LOOP DE REGENERACIÓN (1s)
    setInterval(() => {
        const { players } = state;
        const now = Date.now();

        // v950.0: Sincronizar estado de combate de party antes de validar regeneración
        updatePartyCombatLoop(state, now);

        Object.values(players).forEach(p => {
            if ((p.isDead || p.hp <= 0) && !p._deathRecapSent) {
                emitDeathRecap(p, io, state);
            }
            if (p.hp <= 0) return;

            // Validar si el mapa actual del jugador es inactivo o no es accesible por horario
            const zoneId = p.zone;
            const lobbyZoneId = Number(state.SERVER_CONFIG?.pilotConfig?.startingMapId || 1);
            if (Number(zoneId) !== lobbyZoneId && state.SERVER_CONFIG.mapsConfig && state.SERVER_CONFIG.mapsConfig[zoneId]) {
                const mapCfg = state.SERVER_CONFIG.mapsConfig[zoneId];
                
                let redirectNeeded = false;
                let reason = "";

                // v770.0 FIX OPCIÓN B: Si el mapa es de Defensa del Altar y el jugador entró vía evento, no expulsar aunque visible===false
                // El mapa queda invisible para warp manual (AdminDash), pero accesible vía registerAltarDefenseParty -> warpPartyToAltarDefense
                const adMaps = (state.SERVER_CONFIG && state.SERVER_CONFIG.gameModes && state.SERVER_CONFIG.gameModes.altar_defense && state.SERVER_CONFIG.gameModes.altar_defense.maps)
                    ? state.SERVER_CONFIG.gameModes.altar_defense.maps.map(String)
                    : [];
                const isAltarDefenseZone = adMaps.includes(String(zoneId));
                // Solo los participantes del evento activo permanecen en zona invisible; el resto sigue siendo expulsado
                const activeAltarMatch = altarDefenseManager.activeMatch;
                const isInAltarEvent = isAltarDefenseZone && activeAltarMatch && String(activeAltarMatch.zoneId) === String(zoneId) && Array.isArray(activeAltarMatch.members) && activeAltarMatch.members.includes(p.id);
                
                // 1. Redirigir si está inactivo/invisible (excepto Defensa del Altar en evento activo)
                if (mapCfg.visible === false && !isInAltarEvent) {
                    redirectNeeded = true;
                    reason = "EL SECTOR HA SIDO DESACTIVADO POR EL ADMINISTRADOR";
                }
                // 2. Redirigir si expiró el horario permitido (también exceptuado para participantes del evento)
                else if (!isInAltarEvent && mapCfg.timeRestrictionsEnabled && mapCfg.allowedHours && mapCfg.allowedHours.length > 0) {
                    const serverTime = new Date();
                    const currentDay = serverTime.getDay(); // 0=Dom, 1=Lun, ..., 6=Sáb
                    const currentHours = serverTime.getHours();
                    const currentMinutes = serverTime.getMinutes();
                    const currentTimeVal = currentHours * 60 + currentMinutes;
                    
                    let isAllowed = false;
                    for (const group of mapCfg.allowedHours) {
                        const days = group.days || [0,1,2,3,4,5,6];
                        if (!days.includes(currentDay)) continue;
                        
                        const hours = group.hours || [{ start: group.start, end: group.end }];
                        for (const range of hours) {
                            if (!range.start || !range.end) continue;
                            const [startH, startM] = range.start.split(':').map(Number);
                            const [endH, endM] = range.end.split(':').map(Number);
                            const startVal = startH * 60 + startM;
                            const endVal = endH * 60 + endM;
                            
                            if (startVal > endVal) { // Rango nocturno
                                if (currentTimeVal >= startVal || currentTimeVal <= endVal) {
                                    isAllowed = true;
                                    break;
                                }
                            } else {
                                if (currentTimeVal >= startVal && currentTimeVal <= endVal) {
                                    isAllowed = true;
                                    break;
                                }
                            }
                        }
                        if (isAllowed) break;
                    }
                    
                    if (!isAllowed) {
                        redirectNeeded = true;
                        reason = "HORARIO DE PERMANENCIA EXPIRADO";
                    }
                }
                
                if (redirectNeeded) {
                    const oldZone = p.zone;
                    const socket = io.sockets.sockets.get(p.socketId);
                    
                    if (socket) {
                        console.log(`[AUTOROTATION] Redirigiendo a ${p.user} al Lobby desde sector ${oldZone} por: ${reason}`);
                        
                        socket.leave(`zone_${oldZone}`);
                        socket.join(`zone_${lobbyZoneId}`);
                        
                        if (state.playersByZone[oldZone] && state.playersByZone[oldZone][socket.id]) {
                            delete state.playersByZone[oldZone][socket.id];
                        }
                        if (!state.playersByZone[lobbyZoneId]) {
                            state.playersByZone[lobbyZoneId] = {};
                        }
                        state.playersByZone[lobbyZoneId][socket.id] = p;
                        
                        p.zone = lobbyZoneId;
                        p.x = 1000;
                        p.y = 1000;
                        p.authorizedTeleport = { x: 1000, y: 1000, zone: lobbyZoneId, timestamp: Date.now() };
                        p.lastMoveTime = Date.now();
                        
                        const User = require('../models/User');
                        User.updateOne({ _id: socket.dbUser._id }, { $set: { "gameData.zone": lobbyZoneId } })
                            .catch(e => console.error("Error persistiendo warp automático:", e));
                            
                        socket.emit('changeZoneDone', lobbyZoneId);
                        socket.emit('authError', `FUISTE DEVUELTO AL LOBBY: ${reason}`);
                        socket.to(`zone_${oldZone}`).emit('playerDisconnected', socket.id);
                        socket.to(`zone_${lobbyZoneId}`).emit('newPlayer', {
                            id: socket.id,
                            user: p.user,
                            x: p.x,
                            y: p.y,
                            hp: p.hp,
                            maxHp: p.maxHp,
                            sh: p.shield,
                            maxSh: p.maxShield,
                            zone: lobbyZoneId
                        });
                    }
                }
            }

            let changed = false;

            // NUEVO: Al morir se limpian de forma autoritativa los estados alterados
            // (inclinuido ROOT y SILENCIO). El respawn también limpia vía clearAllDebuffs.
            if (p.isDead && (p.isRooted || p.isSilenced || (p.silencedUntil && p.silencedUntil > 0))) {
                if (p.isRooted) {
                    p.isRooted = false; p.rootEndTime = 0;
                    p.rootDps = 0; p.rootInterval = 0; p.lastRootTick = 0;
                    io.to(p.socketId).emit('rootState', { active: false });
                }
                if (p.isSilenced || (p.silencedUntil && p.silencedUntil > 0)) {
                    p.isSilenced = false; p.silencedUntil = 0; p.lastSilenceTime = 0; p._silenceActive = false;
                    io.to(p.socketId).emit('silenceState', { active: false });
                }
                changed = true;
            }

            // v266.360: Procesamiento de Sueño (Sleep Mechanic)
            if (p.isAsleep) {
                // Verificar si expiró el sueño
                if (now >= p.sleepEndTime) {
                    p.isAsleep = false;
                    p.isStunned = false;
                    p.sleepEndTime = 0;
                    p.sleepDmgPerSecond = 0;
                    io.to(p.socketId).emit('stunState', { active: false });
                    io.to(p.socketId).emit('gameNotification', { msg: "💤 Te has despertado.", type: "info" });
                    changed = true;
                } else {
                    // Aplicar daño por segundo del sueño si corresponde
                    if (p.sleepDmgPerSecond > 0 && now >= p.sleepNextTickDmgTime) {
                        p.sleepNextTickDmgTime = now + 1000;
                        const dmg = p.sleepDmgPerSecond;
                        const splitSleep = computeSplitDamage(p, dmg);
                        recordPlayerCombat(p, state, now);
                        if (p.shield >= dmg) {
                            p.shield -= dmg;
                        } else {
                            p.hp -= (dmg - p.shield);
                            p.shield = 0;
                        }
                        if (p.hp < 0) p.hp = 0;
                        combatTracker.trackDamageTaken(p.socketId, 'sleep', dmg, 'sleep', state, {
                            attackerKind: 'env',
                            sourceId: 'sleep',
                            sourceName: 'Pesadilla (Sueño)',
                            sourceCategory: 'debuff',
                            shieldDmg: splitSleep.shieldDmg,
                            hpDmg: splitSleep.hpDmg
                        });
                        if (p.hp <= 0) {
                            p.hp = 0;
                            p.isDead = true;
                            p.isAsleep = false;
                            p.isStunned = false;
                            io.to(p.socketId).emit('stunState', { active: false });
                            checkAndProcessDeathDrop(p, io, state);
                        }
                        
                        io.to(p.socketId).emit('environmentDamage', { damage: dmg });
                        changed = true;
                    }
                }
            }

            const timeSinceCombat = now - (p.lastCombatTime || 0);
            if (timeSinceCombat > 10000 && !p.isAsleep && !p.isDead) {
                // Bonuses de talentos para regen (si existen)
                const tb = p._talentBonuses || {};
                const hpRegenMult = 1.0 + (tb.hp_regen || 0);
                const shRegenMult = 1.0 + (tb.shield_regen || 0);
                const regenAmount = p.maxHp * 0.05 * hpRegenMult;
                const shieldRegen = p.maxShield * 0.08 * shRegenMult;

                if (p.hp < p.maxHp) {
                    p.hp = Math.min(p.maxHp, p.hp + regenAmount);
                    changed = true;
                }
                if (p.shield < p.maxShield) {
                    p.shield = Math.min(p.maxShield, p.shield + shieldRegen);
                    changed = true;
                }
            }

            // Daño por Debuffs de Sangrado y Veneno con ticks dinámicos (v268.830)
            let debuffDmg = 0;
            let debuffType = null;
            if (p.bleedEndTime && now < p.bleedEndTime && p.bleedDps) {
                const interval = p.bleedInterval || 1000;
                const lastTick = p.lastBleedTick || (now - 1000);
                const elapsed = now - lastTick;
                if (elapsed >= interval) {
                    const ticks = Math.floor(elapsed / interval);
                    debuffDmg += p.bleedDps * ticks;
                    p.lastBleedTick = lastTick + (ticks * interval);
                    debuffType = 'bleed';
                }
            } else if (p.bleedEndTime && now >= p.bleedEndTime) {
                p.bleedEndTime = 0;
                p.bleedDps = 0;
                p.bleedInterval = 0;
            }

            if (p.poisonEndTime && now < p.poisonEndTime && p.poisonDps) {
                const interval = p.poisonInterval || 1000;
                const lastTick = p.lastPoisonTick || (now - 1000);
                const elapsed = now - lastTick;
                if (elapsed >= interval) {
                    const ticks = Math.floor(elapsed / interval);
                    debuffDmg += p.poisonDps * ticks;
                    p.lastPoisonTick = lastTick + (ticks * interval);
                    debuffType = debuffType ? 'mixed' : 'poison';
                }
            } else if (p.poisonEndTime && now >= p.poisonEndTime) {
                p.poisonEndTime = 0;
                p.poisonDps = 0;
                p.poisonInterval = 0;
            }

            // NUEVO: Daño por tick mientras está INMOVILIZADO (root) por la mecánica "enraizada"
            // Solo aplica si el root tiene dps configurado (el Dashboard permite root sin daño).
            if (p.rootEndTime && now < p.rootEndTime && p.rootDps) {
                const interval = p.rootInterval || 1000;
                const lastTick = p.lastRootTick || (now - 1000);
                const elapsed = now - lastTick;
                if (elapsed >= interval) {
                    const ticks = Math.floor(elapsed / interval);
                    debuffDmg += p.rootDps * ticks;
                    p.lastRootTick = lastTick + (ticks * interval);
                    debuffType = debuffType ? 'mixed' : 'root';
                }
            } else if (p.rootEndTime && now >= p.rootEndTime) {
                p.rootEndTime = 0;
                p.rootDps = 0;
                p.rootInterval = 0;
                p.lastRootTick = 0;
            }

            if (debuffDmg > 0) {
                const splitDebuff = computeSplitDamage(p, debuffDmg);
                recordPlayerCombat(p, state, now);
                if (p.shield >= debuffDmg) {
                    p.shield -= debuffDmg;
                } else {
                    p.hp -= (debuffDmg - p.shield);
                    p.shield = 0;
                }
                combatTracker.trackDamageTaken(p.socketId, 'debuff', debuffDmg, 'debuff', state, {
                    attackerKind: 'env',
                    sourceId: debuffType || 'debuff',
                    sourceCategory: 'debuff',
                    shieldDmg: splitDebuff.shieldDmg,
                    hpDmg: splitDebuff.hpDmg
                });
                if (p.hp <= 0) {
                    p.hp = 0;
                    p.isDead = true;
                    checkAndProcessDeathDrop(p, io, state);
                }

                io.to(p.socketId).emit('environmentDamage', { damage: debuffDmg, source: 'debuff', isDebuff: true, debuffType: debuffType || 'bleed' });
                changed = true;
            }

            // Simular estados de sangrado (Bleed) si recibió daño de radiación recientemente (desactivado en Dimensión Extraña)
            if (!p.inStrangeDimension && !p.isInvulnerable && p.hazardCooldowns && Object.keys(p.hazardCooldowns).length > 0) {
                const hasRecentRad = Object.values(p.hazardCooldowns).some(t => now - t < 1500);
                if (hasRecentRad && (!p.bleedEndTime || now > p.bleedEndTime)) {
                    p.bleedEndTime = now + 4000;
                    p.bleedDps = 25; // DPS default de radiacion
                    p.bleedInterval = 1000;
                    p.lastBleedTick = now;
                    p.isBleeding = true;
                }
            }

            // Sincronizar estados activos al cliente para el visualizador del HUD
            // v266.360: El veneno del sueño (Poison) solo se activa si hay daño por segundo
            if (p.isAsleep && p.sleepDmgPerSecond > 0) {
                p.poisonEndTime = p.sleepEndTime;
                p.poisonDps = p.sleepDmgPerSecond;
                p.poisonInterval = 1000;
                if (!p.lastPoisonTick) p.lastPoisonTick = now;
                p.isPoisoned = true;
            } else if (!p.isAsleep && (!p.poisonEndTime || now >= p.poisonEndTime)) {
                p.poisonEndTime = 0;
                p.poisonDps = 0;
            }

            // Sincronizar estados activos al cliente para el visualizador del HUD
            const activeSlow = p.slowEndTime ? Math.max(0, p.slowEndTime - now) : 0;
            const activeStun = p.stunEndTime ? Math.max(0, p.stunEndTime - now) : 0;
            const activeHeal = p.healEndTime ? Math.max(0, p.healEndTime - now) : 0;
            if (activeHeal <= 0) p.healStacks = 0;
            const activeBleed = p.bleedEndTime ? Math.max(0, p.bleedEndTime - now) : 0;
            const activePoison = p.poisonEndTime ? Math.max(0, p.poisonEndTime - now) : 0;
            const activeRoot = p.rootEndTime ? Math.max(0, p.rootEndTime - now) : 0;
            const activeSilence = p.silencedUntil ? Math.max(0, p.silencedUntil - now) : 0;
            const activeUltDmg = p.ultDamageBuffUntil ? Math.max(0, p.ultDamageBuffUntil - now) : 0;
            const activeUltDr = p.ultDmgReductionUntil ? Math.max(0, p.ultDmgReductionUntil - now) : 0;
            const activeUltCast = p.ultCastSpeedBuffUntil ? Math.max(0, p.ultCastSpeedBuffUntil - now) : 0;
            const activeUltSpeed = p.ultSpeedBuffUntil ? Math.max(0, p.ultSpeedBuffUntil - now) : 0;
            const activeAmbush = p.ambushReadyUntil ? Math.max(0, p.ambushReadyUntil - now) : 0;
            const activeReflect = p.reflectEndTime ? Math.max(0, p.reflectEndTime - now) : 0;
            const activeInvul = p.invulnerableUntil ? Math.max(0, p.invulnerableUntil - now) : 0;
            const activeStealth = p.invisibleUntil ? Math.max(0, p.invisibleUntil - now) : 0;
            const activeTurbo = (p.turboSpeedBuff && p.turboSpeedBuff.endTime) ? Math.max(0, p.turboSpeedBuff.endTime - now) : 0;
            const activeHyperDash = (p.dashSpeedBuff && p.dashSpeedBuff.endTime) ? Math.max(0, p.dashSpeedBuff.endTime - now) : 0;
            if (p.turboSpeedBuff && activeTurbo <= 0) p.turboSpeedBuff = null;
            if (p.dashSpeedBuff && activeHyperDash <= 0) p.dashSpeedBuff = null;
            
            // v410.7: Expirar flags booleanas en el servidor cuando sus timers terminen
            if (activeSlow <= 0 && p.isSlowed && (!p.lastSlowTime || now - p.lastSlowTime > 400)) {
                p.isSlowed = false;
                p.slowPoints = 0;
                p.slowEndTime = 0;
                io.to(p.socketId).emit('slowState', { active: false });
                changed = true;
            }
            if (activeStun <= 0 && p.isStunned && !p.isAsleep) {
                p.isStunned = false;
                p.stunEndTime = 0;
                io.to(p.socketId).emit('stunState', { active: false });
                changed = true;
            }
            if (activeBleed <= 0 && p.isBleeding) {
                p.isBleeding = false;
                p.bleedEndTime = 0;
                p.bleedDps = 0;
                p.bleedInterval = 0;
                changed = true;
            }
            if (activePoison <= 0 && p.isPoisoned) {
                p.isPoisoned = false;
                p.poisonEndTime = 0;
                p.poisonDps = 0;
                p.poisonInterval = 0;
                changed = true;
            }
            const activeFreeze = p.freezeEndTime ? Math.max(0, p.freezeEndTime - now) : 0;
            if (activeFreeze <= 0 && p.isFrozen) {
                p.isFrozen = false;
                p.freezeEndTime = 0;
                changed = true;
            }
            const activeFear = p.fearEndTime ? Math.max(0, p.fearEndTime - now) : 0;
            if (activeFear <= 0 && p.isFeared) {
                p.isFeared = false;
                p.fearEndTime = 0;
                io.to(p.socketId).emit('stunState', { active: false });
                changed = true;
            }

            // NUEVO: Expiración de INMOVILIZACIÓN (root). Solo libera el movimiento;
            // no tocamos casteos ni skills porque el root nunca los bloqueó.
            if (activeRoot <= 0 && p.isRooted) {
                p.isRooted = false;
                p.rootEndTime = 0;
                p.rootDps = 0;
                p.rootInterval = 0;
                p.lastRootTick = 0;
                io.to(p.socketId).emit('rootState', { active: false });
                changed = true;
            }

            // NUEVO: Expiración de SILENCIO. silencedUntil es la fuente de verdad
            // (el flag isSilenced lo resetea además el loop corto cada 200ms).
            // _silenceActive recuerda si ya avisamos al cliente para emitir el "off" una sola vez.
            if (activeSilence > 0) {
                p._silenceActive = true;
            } else if (p._silenceActive) {
                p._silenceActive = false;
                p.isSilenced = false;
                p.silencedUntil = 0;
                p.lastSilenceTime = 0;
                io.to(p.socketId).emit('silenceState', { active: false });
                changed = true;
            }

            // v410: Polimorfia - Expirar estado
            const activePoly = p.polyEndTime ? Math.max(0, p.polyEndTime - now) : 0;
            if (activePoly <= 0 && p.isPolymorphed) {
                p.isPolymorphed = false;
                p.polyEndTime = 0;
                p.polyCanMove = true;
                p.polyCanUseSkills = true;
                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                    id: p.socketId,
                    isPolymorphed: false,
                    polymorphed: false,
                    polyCanMove: true,
                    polyCanUseSkills: true
                });
                io.to(p.socketId).emit('gameNotification', { msg: "🟦 Has recuperado tu forma.", type: "info" });
                changed = true;
            }

            // Expiración autoritativa del Buff de Velocidad de Munición Electrón
            if (p.electronSpeedBuffActive) {
                if (!p.electronSpeedBuffEndTime || now >= p.electronSpeedBuffEndTime) {
                    p.electronSpeedBuffActive = false;
                    p.electronSpeedBuffStacks = 0;
                    p.electronSpeedBuffEndTime = 0;
                    calculateFinalStats(p, state.SERVER_CONFIG);
                    io.to(`zone_${p.zone}`).emit('playerStatSync', {
                        id: p.socketId,
                        speed: p.speed,
                        electronSpeedBuff: {
                            duration: 0,
                            pct: 0,
                            stacks: 0
                        }
                    });
                    changed = true;
                }
            }

            // Expiración autoritativa del Buff de Velocidad de Definitiva Paso Fantasma
            if (p.ultSpeedBuffActive) {
                if (!p.ultSpeedBuffUntil || now >= p.ultSpeedBuffUntil) {
                    p.ultSpeedBuffActive = false;
                    p.ultSpeedBuffPct = 0;
                    p.ultSpeedBuffUntil = 0;
                    calculateFinalStats(p, state.SERVER_CONFIG);
                    io.to(`zone_${p.zone}`).emit('playerStatSync', {
                        id: p.socketId,
                        speed: p.speed,
                        ultSpeedBuff: {
                            duration: 0,
                            pct: 0
                        }
                    });
                    changed = true;
                }
            }

            // Limpieza y sync de pools de cargas de combos expirados
            tickPlayerCharges(p, io, state, now);

            // v2.5: Delta Compression — Solo emitir statusEffectsSync si algún estado cambió
            // Evita enviar 75+ paquetes/segundo de ceros cuando los jugadores no tienen debuffs activos
            const newStatusSnapshot = `${activeSlow}|${activeStun}|${activeHeal}|${p.healStacks||0}|${activeBleed}|${activePoison}|${activePoly}|${activeRoot}|${activeSilence}|${activeUltDmg > 0 ? 1 : 0}|${activeUltDr > 0 ? 1 : 0}|${activeUltCast > 0 ? 1 : 0}|${activeUltSpeed > 0 ? 1 : 0}|${activeAmbush > 0 ? 1 : 0}|${activeReflect > 0 ? 1 : 0}|${activeInvul > 0 ? 1 : 0}|${activeStealth > 0 ? 1 : 0}|${activeTurbo > 0 ? 1 : 0}|${activeHyperDash > 0 ? 1 : 0}`;
            if (newStatusSnapshot !== p._lastStatusSnapshot) {
                p._lastStatusSnapshot = newStatusSnapshot;
                io.to(p.socketId).emit('statusEffectsSync', {
                    slow: activeSlow,
                    stun: activeStun,
                    heal: activeHeal,
                    healStacks: p.healStacks || 0,
                    bleed: activeBleed,
                    poison: activePoison,
                    poly: activePoly,
                    root: activeRoot,
                    silence: activeSilence,
                    ult_dmg: activeUltDmg,
                    ultDmgPct: activeUltDmg > 0 ? (p.ultDamageBuffPct || 25) : 0,
                    ult_dr: activeUltDr,
                    ult_cast: activeUltCast,
                    ult_speed: activeUltSpeed,
                    ambush: activeAmbush,
                    reflect: activeReflect,
                    invul: activeInvul,
                    stealth: activeStealth,
                    turbo: activeTurbo,
                    hyper_dash: activeHyperDash,
                    polyCanUseSkills: activePoly > 0 ? (p.polyCanUseSkills !== undefined ? p.polyCanUseSkills : true) : true,
                    polyCanMove: activePoly > 0 ? (p.polyCanMove !== undefined ? p.polyCanMove : true) : true
                });
            }

            // Sync del relojito de estado en combate (incluye propagación de party en rango de visión)
            const combatDelayMs = getCombatLockDelayMs(p, state.SERVER_CONFIG);
            const lastCombatTs = Number(p.lastCombatTime) || 0;
            const combatDiffMs = now - lastCombatTs;
            const isInCombatLock = (combatDelayMs > 0 && lastCombatTs > 0 && combatDiffMs < combatDelayMs && !p.isDead);
            const combatRemainingMs = isInCombatLock ? Math.max(0, combatDelayMs - combatDiffMs) : 0;
            if (isInCombatLock || p._wasInCombatLock) {
                p._wasInCombatLock = isInCombatLock;
                io.to(p.socketId).emit('combatStateSync', {
                    inCombat: isInCombatLock,
                    remainingMs: combatRemainingMs,
                    totalMs: combatDelayMs
                });
            }

            const effectiveSpd = getPlayerRealSpeedPxPerSec(p, now);
            if (effectiveSpd !== p._lastBroadcastSpeed) {
                p._lastBroadcastSpeed = effectiveSpd;
                changed = true;
            }

            // Sync obligatorio solo si hubo cambios por ambiente o regen o sueño o velocidad real PvP
            if (changed) {
                const statPayload = {
                    id: p.socketId, 
                    hp: Math.ceil(p.hp), 
                    shield: Math.ceil(p.shield),
                    maxHp: p.maxHp, 
                    maxShield: p.maxShield,
                    speed: effectiveSpd,
                    isDead: !!p.isDead,
                    isInvisible: p.isInvisible,
                    isSlowed: !!p.isSlowed,
                    isStunned: !!p.isStunned,
                    isRooted: !!p.isRooted,
                    isBleeding: !!p.isBleeding,
                    isPoisoned: !!p.isPoisoned
                };
                if (debuffDmg > 0) {
                    statPayload.debuffDamage = debuffDmg;
                    statPayload.debuffType = debuffType || 'bleed';
                    statPayload.suppressDamagePopup = true;
                }
                io.to(`zone_${p.zone}`).emit('playerStatSync', statPayload);
            }
        });
        combatTracker.broadcastCombatMeterUpdates(io, state);
        combatTracker.cleanupEmptyGroups(state);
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
    }, 1000);
    
    // 4. LOOP DE EFECTOS DE ÁREA (100ms)
    setInterval(() => {
        const now = Date.now();
        const { players, enemies, activeAreas } = state;

        // v270.0: Optimización - No limpiar ni re-poblar el grid aquí. 
        // El loop principal de 33ms ya actualiza state.grid de manera constante a 30fps.

        // A. Reset temporal de flags para Jugadores
        Object.values(players).forEach(p => {
            if (now - (p.lastSilenceTime || 0) > 200) p.isSilenced = false;
            if (p.nanoRegen) HealSkill.processNanoRegen(p, now, io, state);
        });
            
        // v267.500: PROCESAR MECÁNICAS GLOBALES DE MAPA (Sincronizadas)
        if (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) {
            if (!state.mapTimers) state.mapTimers = {};
            
            Object.keys(state.SERVER_CONFIG.mapsConfig).forEach(zoneId => {
                const mapConfig = state.SERVER_CONFIG.mapsConfig[zoneId];
                if (mapConfig.ambience && mapConfig.ambience.length > 0) {
                    mapConfig.ambience.forEach((hazard, idx) => {
                        if (hazard.type === 'vortex_hazard') {
                            const tKey = `vortex_${zoneId}_${idx}`;
                            const lastSpawnEnd = state.mapTimers[tKey] || 0; 
                            const interval = hazard.spawnInterval || 10000;

                            if (now - lastSpawnEnd >= interval) {
                                const duration = hazard.duration || 8000;
                                state.mapTimers[tKey] = now + duration; // El próximo intervalo cuenta desde el fin
                                
                                // v267.500: Spawnear debajo de CADA jugador (Optimizado)
                                const playersInZone = state.playersByZone[zoneId] ? Object.values(state.playersByZone[zoneId]) : [];
                                playersInZone.forEach(p => {
                                    if (p.hp > 0) {
                                        const areaId = `vortex_${zoneId}_${p.user}_${Date.now()}`;
                                        state.activeAreas[areaId] = {
                                            id: areaId,
                                            zone: zoneId,
                                            type: 'VORTEX_HAZARD',
                                            x: p.x,
                                            y: p.y,
                                            radius: hazard.radius || 300,
                                            pullForce: hazard.pullForce || 8,
                                            damage: hazard.damage || 500,
                                            damageInterval: hazard.damageInterval || 1000,
                                            endTime: now + duration,
                                            ownerId: 'environment'
                                        };
                                        io.to(`zone_${zoneId}`).emit('spawnArea', state.activeAreas[areaId]);
                                    }
                                });
                            }
                        }
                        else if (hazard.type === 'blindness_hazard') {
                            const tKey = `blind_${zoneId}_${idx}`;
                            const lastEnd = state.mapTimers[tKey] || 0;
                            const interval = hazard.spawnInterval || 15000;

                            if (now - lastEnd >= interval) {
                                Logger.debug('AMB', `Disparando Ceguera en zona ${zoneId} (Intervalo: ${interval}ms)`);
                                const duration = hazard.duration || 5000;
                                state.mapTimers[tKey] = now + duration;
                                
                                // v267.900: Emitir evento de ceguera sincronizado a toda la zona
                                io.to(`zone_${zoneId}`).emit('blindnessEvent', {
                                    duration: duration,
                                    radius: hazard.radius || 150
                                });
                                // console.log(`[MAP-EVENT] Ceguera de Vacío activada en Zona ${zoneId} por ${duration}ms`);
                            }
                        }
                        else if (hazard.type === 'interferencia_hazard') {
                            const tKey = `inter_${zoneId}_${idx}`;
                            const lastEnd = state.mapTimers[tKey] || 0;
                            const interval = hazard.spawnInterval || 20000;

                            if (now - lastEnd >= interval) {
                                const duration = hazard.duration || 4000;
                                state.mapTimers[tKey] = now + duration;
                                
                                io.to(`zone_${zoneId}`).emit('interferenceEvent', {
                                    duration: duration,
                                    shakeIntensity: hazard.shakeIntensity || 10.0,
                                    staticIntensity: hazard.staticIntensity || 0.4
                                });
                                // console.log(`[MAP-EVENT] 📡 INTERFERENCIA activada en Zona ${zoneId} por ${duration}ms`);
                            }
                        }
                        else if (hazard.type === 'freeze_hazard') {
                            const tKey = `freeze_${zoneId}_${idx}`;
                            const lastEnd = state.mapTimers[tKey] || 0;
                            const interval = hazard.spawnInterval || 25000;

                            if (now - lastEnd >= interval) {
                                const duration = hazard.duration || 6000;
                                state.mapTimers[tKey] = now + duration;
                                
                                io.to(`zone_${zoneId}`).emit('freezeEvent', {
                                    duration: duration,
                                    slowPercentage: hazard.slowPercentage || 0,
                                    slowFixed: hazard.slowFixed || 0
                                });
                                // console.log(`[MAP-EVENT] ❄️ CONGELACIÓN activada en Zona ${zoneId} por ${duration}ms`);
                            }
                        }
                    });
                }
            });
        }

        // B. Procesar Jugadores (Daño/Ambiente local)
        const lobbyZoneIdArea = Number(state.SERVER_CONFIG?.pilotConfig?.startingMapId || 1);
        Object.values(players).forEach(p => {
            const wasBlinded = p.isBlinded;
            if (now - (p.lastBlindTime || 0) > 200) p.isBlinded = false;
            if (wasBlinded && !p.isBlinded) io.to(p.socketId).emit('blindState', { active: false });

            const wasSlowed = p.isSlowed;
            if (now - (p.lastSlowTime || 0) > 400 && (!p.slowEndTime || now > p.slowEndTime)) {
                p.isSlowed = false;
                p.slowPoints = 0;
            }

            // LOBBY OPTIMIZATION: saltar todos los efectos ambientales para jugadores del Lobby
            if (Number(p.zone) !== lobbyZoneIdArea) {
                const mapConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig ? state.SERVER_CONFIG.mapsConfig[p.zone] : null;
                if (mapConfig && mapConfig.ambience && p.hp > 0 && !p.isDead) { // v_fix_dead: no aplicar daño ambiental a jugadores ya muertos
                    mapConfig.ambience.forEach((hazard, idx) => {
                        const dmg = hazard.damage || hazard.damagePerSecond || 0;
                        const interval = hazard.intervalMs || 1000;
                        
                        if (hazard.type === 'radiation' && dmg > 0) {
                            if (!p.hazardCooldowns) p.hazardCooldowns = {};
                            const hKey = `rad_${idx}`;
                            const lastHit = p.hazardCooldowns[hKey] || 0;
                            if (now - lastHit >= interval) {
                                p.hazardCooldowns[hKey] = now;
                                const splitRad = computeSplitDamage(p, dmg);
                                recordPlayerCombat(p, state, now);
                                if (p.shield >= dmg) p.shield -= dmg;
                                else { p.hp -= (dmg - p.shield); p.shield = 0; }
                                combatTracker.trackDamageTaken(p.socketId, 'environment', dmg, 'radiation', state, {
                                    attackerKind: 'env',
                                    sourceId: 'radiation',
                                    sourceName: 'Radiación Ambiental',
                                    sourceCategory: 'env',
                                    shieldDmg: splitRad.shieldDmg,
                                    hpDmg: splitRad.hpDmg
                                });
                                if (p.hp <= 0) {
                                    p.hp = 0;
                                    p.isDead = true;
                                    checkAndProcessDeathDrop(p, io, state);
                                }
                                io.to(p.socketId).emit('environmentDamage', { damage: dmg });
                                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                    id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield),
                                    maxHp: p.maxHp, maxShield: p.maxShield, isDead: p.isDead, isInvisible: p.isInvisible, isSlowed: p.isSlowed
                                });
                            }
                        }
                        else if (hazard.type === 'nebula' && hazard.slowPercentage) {
                            p.isSlowed = true;
                            p.lastSlowTime = now;
                            p.slowPoints = hazard.slowPercentage;
                            p.slowIsPercentage = true;
                        }
                    });
                }
            }
            
            if (wasSlowed !== p.isSlowed) {
                io.to(p.socketId).emit('slowState', {
                    active: p.isSlowed,
                    amount: p.slowPoints,
                    isPercentage: !!p.slowIsPercentage,
                    duration: p.isSlowed && p.slowEndTime ? Math.max(p.slowEndTime - now, 0) : 0
                });
            }
        });

        // B. Reset temporal de flags para Enemigos
        Object.values(enemies).forEach(e => {
            if ((e.silencedUntil && now >= e.silencedUntil) || (!e.silencedUntil && e.isSilenced && now - (e.lastSilenceTime || 0) > 200)) {
                e.isSilenced = false;
                e.silencedUntil = 0;
            }
            if ((e.slowEndTime && now >= e.slowEndTime) || (!e.slowEndTime && (e.isSlowed || (e.slowMultiplier !== undefined && e.slowMultiplier < 1.0)) && now - (e.lastSlowTime || 0) > 200)) {
                e.isSlowed = false;
                e.slowEndTime = 0;
                e.slowAmount = 0;
                e.slowMultiplier = 1.0;
            }
            if (e.rootEndTime && now >= e.rootEndTime) {
                e.isRooted = false;
                e.rootEndTime = 0;
            }
            if (e.stunEndTime && now >= e.stunEndTime) {
                e.isStunned = false;
                e.stunEndTime = 0;
            }
            if (e.freezeEndTime && now >= e.freezeEndTime) {
                e.isFrozen = false;
                e.freezeEndTime = 0;
            }
            if (e.sleepEndTime && now >= e.sleepEndTime) {
                e.isAsleep = false;
                e.sleepEndTime = 0;
            }
            if (e.fearEndTime && now >= e.fearEndTime) {
                e.isFeared = false;
                e.fearEndTime = 0;
            }
            if (e.polyEndTime && now >= e.polyEndTime) {
                e.isPolymorphed = false;
                e.polyEndTime = 0;
            }
            if (e.bleedEndTime && now < e.bleedEndTime && e.bleedDps > 0 && !e.isDead && !e.isDeadProcessed) {
                const bInterval = Math.max(250, Number(e.bleedInterval) || 1000);
                const bLast = Number(e.lastBleedTick) || now;
                if (now - bLast >= bInterval) {
                    const ticks = Math.floor((now - bLast) / bInterval);
                    const bDmg = Math.max(1, Math.round(e.bleedDps * ticks));
                    e.lastBleedTick = bLast + (ticks * bInterval);
                    if (e.shield >= bDmg) e.shield -= bDmg;
                    else { e.hp -= (bDmg - e.shield); e.shield = 0; }
                    if (e.bleedOwnerSocketId) {
                        combatTracker.trackDamageDealt(e.bleedOwnerSocketId, e.id, bDmg, 'pve', state);
                        const ownerSock = io.sockets.sockets.get(e.bleedOwnerSocketId);
                        if (ownerSock) {
                            ownerSock.emit('enemyDamaged', { id: e.id, hp: Math.max(0, e.hp), shield: e.shield, bulletId: 'basic_bleed', damage: bDmg });
                        }
                    }
                    if (e.hp <= 0 && !e.isDeadProcessed) {
                        handleEnemyDeath(e.id, io, state, e.bleedOwnerSocketId || e.lastHitter || null);
                    }
                }
            } else if (e.bleedEndTime && now >= e.bleedEndTime) {
                e.isBleeding = false;
                e.bleedEndTime = 0;
                e.bleedDps = 0;
                e.bleedInterval = 0;
                e.bleedOwnerSocketId = null;
            }
            if (e.poisonEndTime && now >= e.poisonEndTime) {
                e.isPoisoned = false;
                e.poisonEndTime = 0;
                e.poisonDps = 0;
            }
        });

        // C. Procesar Áreas Activas y Limpieza
        for (const id in activeAreas) {
            const area = activeAreas[id];

            // v267.300: Limpieza de Áreas Expiradas
            if (now >= (area.endTime || 0)) {
                io.to(`zone_${area.zone}`).emit('removeArea', { id });
                delete activeAreas[id];
                Logger.debug('VORTEX', `Area ${id} expired and removed.`);
                continue;
            }

            // SOPORTE DE BALIZA DE CURACIÓN (Pulsos Periódicos de Sanación)
            if (area.type === 'HEAL_BEACON') {
                if (now - (area.lastPulseTime || 0) >= (area.pulse_interval || 1500)) {
                    area.lastPulseTime = now;
                    
                    // Emitir evento de pulso a la zona para VFX en el cliente
                    io.to(`zone_${area.zone}`).emit('beaconPulse', { id: area.id, radius: area.radius });
                    
                    const owner = players[area.ownerId];
                    const healVal = applyHealTalentBonus(owner, area.heal_amount || 250);
                    const filters = area.targetFilters || { allies: true, enemies: false, bosses: false, players: true };
                    
                    // Obtener tanto jugadores como enemigos cercanos
                    const { players: nearbyPlayers, enemies: nearbyEnemies } = grid.getNearbyEntities(area.x, area.y, area.zone);
                    
                    // 1. Curar jugadores según filtros (aliados, enemigos PvP, jugadores neutrales)
                    nearbyPlayers.forEach(p => {
                        if (String(p.zone) === String(area.zone) && !p.isDead) {
                            const dx = p.x - area.x;
                            const dy = p.y - area.y;
                            const dist = Math.hypot(dx, dy);
                            
                            if (dist < area.radius) {
                                const sameClan = (owner && p.clanId && owner.clanId && String(p.clanId) === String(owner.clanId));
                                const pUid = p.id ? p.id.toString() : null;
                                const oUid = owner ? (owner.id ? owner.id.toString() : null) : null;
                                const sameParty = (pUid && oUid && state.playerParty[pUid] && state.playerParty[pUid] === state.playerParty[oUid]);
                                
                                const isDirectAlly = (p.socketId === area.ownerId) || sameClan || sameParty;
                                const isAlly = isDirectAlly || (owner && !owner.pvpEnabled && !p.pvpEnabled);
                                const isEnemy = !isDirectAlly && owner && (owner.pvpEnabled || p.pvpEnabled);
                                
                                let isValid = false;
                                if (isAlly && filters.allies) isValid = true;
                                else if (isEnemy && (filters.enemies || filters.players)) isValid = true;
                                else if (!isAlly && !isEnemy && filters.players) isValid = true;
                                
                                if (isValid) {
                                    const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                                    const mapCfg = maps[p.zone] || maps[p.zone.toString()];
                                    const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
                                    let finalHealVal = healVal;
                                    if (healPenaltyMech) {
                                        if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                                            const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                                            finalHealVal = finalHealVal * (1 - pct / 100);
                                        }
                                        if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                                            const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                                            finalHealVal = Math.max(0, finalHealVal - fixed);
                                        }
                                    }

                                    const oldH = p.hp;
                                    p.hp = Math.min(p.maxHp, p.hp + finalHealVal);
                                    const actualHeal = p.hp - oldH;
                                    if (actualHeal > 0 && area.ownerId) {
                                        combatTracker.trackHealingDone(area.ownerId, p.socketId, actualHeal, 'beacon', state);
                                        if (!state.pendingHeals) state.pendingHeals = [];
                                        state.pendingHeals.push({
                                            socketId: area.ownerId,
                                            amount: actualHeal,
                                            x: owner ? owner.x : area.x,
                                            y: owner ? owner.y : area.y,
                                            zone: area.zone,
                                            time: now,
                                            source: 'skill'
                                        });
                                    }
                                    
                                    io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                        id: p.socketId,
                                        hp: Math.ceil(p.hp),
                                        shield: Math.ceil(p.shield),
                                        maxHp: p.maxHp,
                                        maxShield: p.maxShield,
                                        healPopup: actualHeal > 0 ? Math.max(1, Math.round(actualHeal)) : 0,
                                        showZeroHealPopup: true
                                    });
                                    
                                    io.to(`zone_${p.zone}`).emit('remotePlayerUsedSkill', {
                                        id: area.ownerId,
                                        skillName: 'BALIZA DE CURACION',
                                        targetId: p.socketId,
                                        powerValue: actualHeal
                                    });
                                }
                            }
                        }
                    });
                    
                    // 2. Curar enemigos NPCs según filtros (enemies y bosses)
                    nearbyEnemies.forEach(e => {
                        if (String(e.zone) === String(area.zone) && e.hp > 0) {
                            const dx = e.x - area.x;
                            const dy = e.y - area.y;
                            const dist = Math.hypot(dx, dy);
                            
                            if (dist < area.radius) {
                                const eCfg = state.SERVER_CONFIG?.enemyModels?.[String(e.type)];
                                const isBoss = !!e.isBoss || !!(eCfg && eCfg.isBoss) || (typeof e.type === 'number' && e.type >= 100);
                                let isValid = false;
                                if (isBoss && filters.bosses) isValid = true;
                                else if (!isBoss && filters.enemies) isValid = true;
                                
                                if (isValid) {
                                    const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                                    const mapCfg = maps[e.zone] || maps[e.zone.toString()];
                                    const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
                                    let finalHealVal = healVal;
                                    if (healPenaltyMech) {
                                        if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                                            const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                                            finalHealVal = finalHealVal * (1 - pct / 100);
                                        }
                                        if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                                            const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                                            finalHealVal = Math.max(0, finalHealVal - fixed);
                                        }
                                    }

                                    const oldH = e.hp;
                                    const maxHp = e.maxHp || (state.SERVER_CONFIG && state.SERVER_CONFIG.enemyModels && state.SERVER_CONFIG.enemyModels[e.type] ? Number(state.SERVER_CONFIG.enemyModels[e.type].hp) : (e.hp || 0));
                                    e.hp = Math.min(maxHp, e.hp + finalHealVal);
                                    const actualHeal = e.hp - oldH;
                                    
                                    // Emitir remotePlayerUsedSkill para mostrar el texto curativo sobre el enemigo
                                    io.to(`zone_${e.zone}`).emit('remotePlayerUsedSkill', {
                                        id: area.ownerId,
                                        skillName: 'BALIZA DE CURACION',
                                        targetId: e.id,
                                        powerValue: actualHeal
                                    });
                                }
                            }
                        }
                    });

                    // Curar el totem verdadero si la baliza está dentro de su radio visible.
                    const totemTargetsBeacon = Object.values(state.healerTotemTargets || {});
                    for (const tt of totemTargetsBeacon) {
                        if (!tt || String(tt.zone) !== String(area.zone)) continue;
                        if (typeof tt.applyHeal !== 'function') continue;
                        const distTotem = Math.hypot(tt.x - area.x, tt.y - area.y);
                        const effectiveRadius = Math.max(area.radius || 0, tt.healRadius || 0);
                        if (distTotem <= effectiveRadius) {
                            const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                            const mapCfg = maps[area.zone] || maps[String(area.zone)];
                            const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
                            let finalTotemHeal = healVal;
                            if (healPenaltyMech) {
                                if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                                    const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                                    finalTotemHeal = finalTotemHeal * (1 - pct / 100);
                                }
                                if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                                    const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                                    finalTotemHeal = Math.max(0, finalTotemHeal - fixed);
                                }
                            }
                            tt.applyHeal(finalTotemHeal, 'skill', area.ownerId, area.x, area.y);
                        }
                    }
                }
                continue; // La baliza de curación no colisiona físicamente con los enemigos
            }

            // SOPORTE DE VÍNCULO VITAL (Lazo Curativo Continuo)
            if (area.type === 'VITAL_LINK') {
                const owner = players[area.ownerId];
                let target = players[area.targetId];
                let isEnemyNPC = false;
                let isHealerTotem = false;
                if (area.targetId && String(area.targetId).startsWith('healer_totem_')) {
                    target = (state.healerTotemTargets && state.healerTotemTargets[area.targetId]) || (enemies && enemies[area.targetId]);
                    isHealerTotem = true;
                } else if (!target && enemies[area.targetId]) {
                    target = enemies[area.targetId];
                    if (target.isHealerTotem) {
                        isHealerTotem = true;
                    } else {
                        isEnemyNPC = true;
                    }
                }
                if (!target && state.healerTotemTargets && state.healerTotemTargets[area.targetId]) {
                    target = state.healerTotemTargets[area.targetId];
                    isHealerTotem = true;
                }

                // Si el totem ya fue retirado, romper el lazo
                if (isHealerTotem && (!state.healerTotemTargets || !state.healerTotemTargets[area.targetId])) {
                    io.to(`zone_${area.zone}`).emit('removeArea', { id });
                    delete activeAreas[id];
                    continue;
                }

                // Si alguno murió o se desconectó, romper el lazo
                if (!owner || owner.isDead || !target || (target.isDead && !isHealerTotem)) {
                    io.to(`zone_${area.zone}`).emit('removeArea', { id });
                    delete activeAreas[id];
                    continue;
                }

                const targetZone = isHealerTotem ? target.zone : (isEnemyNPC ? target.zoneId : target.zone);
                if (owner.zone !== targetZone) {
                    io.to(`zone_${area.zone}`).emit('removeArea', { id });
                    delete activeAreas[id];
                    continue;
                }

                // Validar distancia máxima
                const dist = Math.hypot(target.x - owner.x, target.y - owner.y);
                if (dist > area.radius) {
                    io.to(`zone_${area.zone}`).emit('removeArea', { id });
                    delete activeAreas[id];
                    
                    io.to(area.ownerId).emit('gameNotification', { msg: "¡VÍNCULO VITAL ROTO! Te alejaste demasiado.", type: "warning" });
                    if (!isEnemyNPC) {
                        io.to(area.targetId).emit('gameNotification', { msg: "¡VÍNCULO VITAL ROTO! Te alejaste demasiado.", type: "warning" });
                    }
                    continue;
                }

                // Procesar tick de curación periódica
                if (now - (area.lastTickTime || 0) >= (area.tickInterval || 1000)) {
                    const targetZone = isEnemyNPC ? target.zoneId : target.zone;
                    const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                    const mapCfg = maps[targetZone] || maps[targetZone.toString()];
                    const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
                    let finalHealVal = applyHealTalentBonus(owner, area.amount || 250);
                    if (healPenaltyMech) {
                        if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                            const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                            finalHealVal = finalHealVal * (1 - pct / 100);
                        }
                        if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                            const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                            finalHealVal = Math.max(0, finalHealVal - fixed);
                        }
                    }

                    let actualHeal = 0;
                    if (isHealerTotem && typeof target.applyHeal === 'function') {
                        actualHeal = target.applyHeal(finalHealVal, 'skill', area.ownerId, owner.x, owner.y) || 0;
                    } else {
                        const oldH = target.hp;
                        target.hp = Math.min(target.maxHp, target.hp + finalHealVal);
                        actualHeal = target.hp - oldH;
                        if (actualHeal > 0 && area.ownerId && !isEnemyNPC) {
                            combatTracker.trackHealingDone(area.ownerId, area.targetId, actualHeal, 'vital_link', state);
                            if (!state.pendingHeals) state.pendingHeals = [];
                            state.pendingHeals.push({
                                socketId: area.ownerId,
                                amount: actualHeal,
                                x: owner.x,
                                y: owner.y,
                                zone: area.zone,
                                time: now,
                                source: 'skill',
                                totemTargetId: isHealerTotem ? target.id : undefined,
                                handledByTotem: isHealerTotem
                            });
                        }

                        if (!isEnemyNPC && !isHealerTotem) {
                            // Sync estadísticas del receptor jugador
                            io.to(`zone_${target.zone}`).emit('playerStatSync', {
                                id: target.socketId,
                                hp: Math.ceil(target.hp),
                                shield: Math.ceil(target.shield),
                                maxHp: target.maxHp,
                                maxShield: target.maxShield,
                                healPopup: actualHeal > 0 ? Math.max(1, Math.round(actualHeal)) : 0,
                                showZeroHealPopup: true
                            });
                        }
                    }

                    // Notificar números verdes de curación sobre el receptor (jugador o NPC)
                    io.to(`zone_${owner.zone}`).emit('remotePlayerUsedSkill', {
                        id: area.ownerId,
                        skillName: 'VÍNCULO VITAL',
                        targetId: area.targetId,
                        powerValue: actualHeal
                    });

                    area.lastTickTime = now;
                }
                continue; // El lazo vital no necesita colisionar físicamente con el grid
            }

            const { players: nearbyPlayers, enemies: nearbyEnemies } = grid.getNearbyEntities(area.x, area.y, area.zone);

            // Efectos a Jugadores
            nearbyPlayers.forEach(p => {
                if (String(p.zone) === String(area.zone) && !p.isDead) {
                    const dx = p.x - area.x;
                    const dy = p.y - area.y;
                    const distSq = dx * dx + dy * dy;
                    const dist = Math.sqrt(distSq);
                    
                    if (dist < area.radius) {
                        const owner = players[area.ownerId];
                        let is_ally = (p.socketId === area.ownerId);
                        if (owner && !is_ally) {
                            if (p.clanId && owner.clanId && String(p.clanId) === String(owner.clanId)) is_ally = true;
                            const pUid = p.id ? p.id.toString() : null;
                            const oUid = owner.id ? owner.id.toString() : null;
                            if (pUid && oUid && state.playerParty[pUid] && state.playerParty[pUid] === state.playerParty[oUid]) is_ally = true;
                        }

                        if (area.type === 'SMOKE' && !is_ally && !p.inStrangeDimension && !p.isInvulnerable) {
                            p.isSilenced = true; p.lastSilenceTime = now;
                            if (!p.isBlinded) { p.isBlinded = true; io.to(p.socketId).emit('blindState', { active: true }); }
                            p.lastBlindTime = now;
                        } else if (area.type === 'ICE' && p.socketId !== area.ownerId && !p.inStrangeDimension && !p.isInvulnerable) {
                            const iceFilters = area.targetFilters || { allies: false, enemies: true, players: true };
                            const applyIce = is_ally ? !!iceFilters.allies : (!!iceFilters.enemies || !!iceFilters.players);
                            if (applyIce) {
                                const prevSlow = p.isSlowed;
                                p.isSlowed = true; p.lastSlowTime = now;
                                p.slowPoints = (area.slowAmount || 0.5) * 100;
                                p.slowIsPercentage = true;
                                if (!prevSlow) io.to(p.socketId).emit('slowState', { active: true, amount: p.slowPoints, isPercentage: true, duration: p.slowEndTime ? Math.max(p.slowEndTime - now, 0) : 0 });
                            }
                        } else if (area.type === 'HEAL_ZONE') {
                            let isValidTarget = false;
                            const filters = area.filters || { allies: true, enemies: false, bosses: false, players: true };
                            if (is_ally) {
                                if (filters.allies) isValidTarget = true;
                            } else {
                                if (filters.enemies || filters.players) isValidTarget = true;
                            }

                            if (isValidTarget) {
                                const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                                const mapCfg = maps[p.zone] || maps[p.zone.toString()];
                                const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
                                let finalHealVal = applyHealTalentBonus(players[area.ownerId], area.amount || 1500);
                                if (healPenaltyMech) {
                                    if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                                        const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                                        finalHealVal = finalHealVal * (1 - pct / 100);
                                    }
                                    if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                                        const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                                        finalHealVal = Math.max(0, finalHealVal - fixed);
                                    }
                                }

                                const oldH = p.hp;
                                p.hp = Math.min(p.maxHp, p.hp + finalHealVal);
                                const actualHeal = p.hp - oldH;
                                if (actualHeal > 0 && area.ownerId) {
                                    combatTracker.trackHealingDone(area.ownerId, p.socketId, actualHeal, 'heal_zone', state);
                                    if (!state.pendingHeals) state.pendingHeals = [];
                                    const healOwner = players[area.ownerId];
                                    state.pendingHeals.push({
                                        socketId: area.ownerId,
                                        amount: actualHeal,
                                        x: healOwner ? healOwner.x : area.x,
                                        y: healOwner ? healOwner.y : area.y,
                                        zone: area.zone,
                                        time: now,
                                        source: 'skill'
                                    });
                                }

                                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                    id: p.socketId,
                                    hp: Math.ceil(p.hp),
                                    shield: Math.ceil(p.shield),
                                    maxHp: p.maxHp,
                                    maxShield: p.maxShield,
                                    healPopup: actualHeal > 0 ? Math.max(1, Math.round(actualHeal)) : 0,
                                    showZeroHealPopup: true
                                });

                                io.to(`zone_${p.zone}`).emit('remotePlayerUsedSkill', {
                                    id: area.ownerId,
                                    skillName: 'REGENERACIÓN ALFA',
                                    targetId: p.socketId,
                                    powerValue: actualHeal
                                });

                                io.to(`zone_${area.zone}`).emit('removeArea', { id });
                                delete activeAreas[id];
                            }
                        }
                        // v267.800: EFECTO FÍSICO DEL VÓRTICE AMBIENTAL SINCRO 1:1
                        if (area.type === 'VORTEX_HAZARD' && !p.inStrangeDimension && !p.isInvulnerable) {
                            // 1. Succión Literal (Fuerza en PX/S)
                            const pullBase = (area.pullForce || 400); 
                            const proximityMult = 1.0 + (1.0 - dist / area.radius);
                            
                            // El servidor corre a 10fps (100ms), así que dividimos por 10
                            const pullPerTick = (pullBase * proximityMult) / 10;
                            
                            const angle = Math.atan2(area.y - p.y, area.x - p.x);
                            p.x += Math.cos(angle) * pullPerTick;
                            p.y += Math.sin(angle) * pullPerTick;

                            // 2. Daño periódico
                            if (!p.hazardCooldowns) p.hazardCooldowns = {};
                            const dmgKey = `vortex_dmg_${area.id}`;
                            const lastDmg = p.hazardCooldowns[dmgKey] || 0;
                            const dmgInterval = area.damageInterval || 1000;

                            if (now - lastDmg >= dmgInterval) {
                                p.hazardCooldowns[dmgKey] = now;
                                const dmg = area.damage || 500;
                                const splitVortex = computeSplitDamage(p, dmg);
                                recordPlayerCombat(p, state, now);
                                if (p.shield >= dmg) p.shield -= dmg;
                                else { p.hp -= (dmg - p.shield); p.shield = 0; }
                                if (p.hp < 0) p.hp = 0;
                                combatTracker.trackDamageTaken(p.socketId, 'vortex', dmg, 'vortex', state, {
                                    attackerKind: 'env',
                                    sourceId: 'vortex',
                                    sourceName: 'Vórtice Gravitacional',
                                    sourceCategory: 'env',
                                    shieldDmg: splitVortex.shieldDmg,
                                    hpDmg: splitVortex.hpDmg
                                });

                                // v_fix_dead: Si el vórtex mata al jugador, marcar correctamente y procesar deathDrop
                                if (p.hp <= 0 && !p.isDead) {
                                    p.isDead = true;
                                    checkAndProcessDeathDrop(p, io, state);
                                }

                                io.to(p.socketId).emit('environmentDamage', { damage: dmg });
                                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                    id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield),
                                    maxHp: p.maxHp, maxShield: p.maxShield, isDead: p.isDead
                                });
                            }

                            // Sincronizar posición forzada por succión (solo si sigue vivo)
                            if (!p.isDead) {
                                io.to(p.socketId).emit('playerStatSync', { id: p.socketId, x: p.x, y: p.y });
                            }
                        }
                        
                        // v2.5: Repulsión Física Plana por Barrera de Viento
                        if (area.type === 'WIND_BARRIER' && !is_ally) {
                            const filters = area.targetFilters || { allies: false, enemies: true, bosses: false, players: false };
                            if (filters.players) {
                                const areaAngle = area.angle || 0;
                                const halfW = (area.width || 150) / 2;
                                const perpAngle = areaAngle + Math.PI / 2;
                                
                                const ax = area.x + Math.cos(perpAngle) * halfW;
                                const ay = area.y + Math.sin(perpAngle) * halfW;
                                const bx = area.x - Math.cos(perpAngle) * halfW;
                                const by = area.y - Math.sin(perpAngle) * halfW;
                                
                                const thickness = 50; // Grosor de colisión del viento
                                
                                const abx = bx - ax;
                                const aby = by - ay;
                                const apx = p.x - ax;
                                const apy = p.y - ay;
                                
                                const ab2 = abx * abx + aby * aby;
                                let dist = 999999;
                                let nx = 0;
                                let ny = 0;
                                
                                if (ab2 === 0) {
                                    const pdx = p.x - ax;
                                    const pdy = p.y - ay;
                                    dist = Math.hypot(pdx, pdy);
                                    if (dist > 0) { nx = pdx / dist; ny = pdy / dist; }
                                } else {
                                    let t = (apx * abx + apy * aby) / ab2;
                                    t = Math.max(0, Math.min(1, t));
                                    const cx = ax + t * abx;
                                    const cy = ay + t * aby;
                                    
                                    const pdx = p.x - cx;
                                    const pdy = p.y - cy;
                                    dist = Math.hypot(pdx, pdy);
                                    if (dist > 0) { nx = pdx / dist; ny = pdy / dist; }
                                }
                                
                                if (dist < thickness) {
                                    const pushSpeed = 30; // 300px/s para impedir el cruce
                                    p.x += nx * pushSpeed;
                                    p.y += ny * pushSpeed;
                                    io.to(p.socketId).emit('playerStatSync', { id: p.socketId, x: p.x, y: p.y });
                                }
                            }
                        }
                    }
                }

            });

            // Curar el totem verdadero si el área de Regeneración Alfa cae sobre él.
            if (activeAreas[id] && area.type === 'HEAL_ZONE') {
                const totemTargetsAlpha = Object.values(state.healerTotemTargets || {});
                for (const tt of totemTargetsAlpha) {
                    if (!tt || String(tt.zone) !== String(area.zone)) continue;
                    if (typeof tt.applyHeal !== 'function') continue;
                    const distTotem = Math.hypot(tt.x - area.x, tt.y - area.y);
                    if (distTotem <= (area.radius || 0) || distTotem <= (tt.healRadius || 0)) {
                        const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                        const mapCfg = maps[area.zone] || maps[String(area.zone)];
                        const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
                        let finalTotemHeal = applyHealTalentBonus(players[area.ownerId], area.amount || 1500);
                        if (healPenaltyMech) {
                            if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
                                const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
                                finalTotemHeal = finalTotemHeal * (1 - pct / 100);
                            }
                            if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
                                const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
                                finalTotemHeal = Math.max(0, finalTotemHeal - fixed);
                            }
                        }
                        tt.applyHeal(finalTotemHeal, 'skill', area.ownerId, area.x, area.y);
                        if (activeAreas[id]) {
                            io.to(`zone_${area.zone}`).emit('removeArea', { id });
                            delete activeAreas[id];
                        }
                    }
                }
            }

            // Efectos a Enemigos
            nearbyEnemies.forEach(e => {
                if (e.zone === area.zone && e.hp > 0) {
                    const dx = e.x - area.x;
                    const dy = e.y - area.y;
                    const distSq = dx * dx + dy * dy;
                    if (distSq < (area.radius * area.radius)) {
                        if (area.type === 'SMOKE') {
                            e.isSilenced = true;
                            e.lastSilenceTime = now;
                            if (area.ownerId && players[area.ownerId] && String(players[area.ownerId].zone) === String(e.zone)) {
                                wakeEnemy(e, area.ownerId, players[area.ownerId], state, now, { addPullThreat: true, preserveHitterIfInCombat: true });
                            }
                        } else if (area.type === 'ICE') {
                            const iceFiltersE = area.targetFilters || { enemies: true, bosses: true };
                            const isBossIce = !!e.isBoss || e.type === 4 || e.type === 10 || e.type === 11 || (typeof e.type === 'number' && e.type >= 100);
                            const applyIceE = isBossIce ? !!iceFiltersE.bosses : !!iceFiltersE.enemies;
                            if (applyIceE) {
                                e.isSlowed = true;
                                e.lastSlowTime = now;
                                e.slowMultiplier = area.slowAmount || 0.5;
                                if (area.ownerId && players[area.ownerId] && String(players[area.ownerId].zone) === String(e.zone)) {
                                    wakeEnemy(e, area.ownerId, players[area.ownerId], state, now, { addPullThreat: true, preserveHitterIfInCombat: true });
                                }
                            }
                        } else if (area.type === 'WIND_BARRIER') {
                            const filters = area.targetFilters || { allies: false, enemies: true, bosses: false, players: false };
                            const isBoss = !!e.isBoss;
                            const shouldRepel = isBoss ? filters.bosses : filters.enemies;
                            if (shouldRepel) {
                                const areaAngle = area.angle || 0;
                                const halfW = (area.width || 150) / 2;
                                const perpAngle = areaAngle + Math.PI / 2;
                                
                                const ax = area.x + Math.cos(perpAngle) * halfW;
                                const ay = area.y + Math.sin(perpAngle) * halfW;
                                const bx = area.x - Math.cos(perpAngle) * halfW;
                                const by = area.y - Math.sin(perpAngle) * halfW;
                                
                                const thickness = 50; // Grosor de colisión del viento
                                
                                const abx = bx - ax;
                                const aby = by - ay;
                                const apx = e.x - ax;
                                const apy = e.y - ay;
                                
                                const ab2 = abx * abx + aby * aby;
                                let dist = 999999;
                                let nx = 0;
                                let ny = 0;
                                
                                if (ab2 === 0) {
                                    const edx = e.x - ax;
                                    const edy = e.y - ay;
                                    dist = Math.hypot(edx, edy);
                                    if (dist > 0) { nx = edx / dist; ny = edy / dist; }
                                } else {
                                    let t = (apx * abx + apy * aby) / ab2;
                                    t = Math.max(0, Math.min(1, t));
                                    const cx = ax + t * abx;
                                    const cy = ay + t * aby;
                                    
                                    const edx = e.x - cx;
                                    const edy = e.y - cy;
                                    dist = Math.hypot(edx, edy);
                                    if (dist > 0) { nx = edx / dist; ny = edy / dist; }
                                }
                                
                                if (dist < thickness) {
                                    const pushSpeed = 30; // 300px/s para impedir que lo cruce
                                    e.x += nx * pushSpeed;
                                    e.y += ny * pushSpeed;
                                    if (area.ownerId && players[area.ownerId] && String(players[area.ownerId].zone) === String(e.zone)) {
                                        wakeEnemy(e, area.ownerId, players[area.ownerId], state, now, { addPullThreat: true, preserveHitterIfInCombat: true });
                                    }
                                }
                            }
                        }
                    }
                }

            });
        }
    }, 100);
}

module.exports = { startGameLoop };
