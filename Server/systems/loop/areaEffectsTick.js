// Procesador del tick de 100ms: hazards globales de mapa, ambiente local,
// expiración de estados de enemigos y áreas activas (balizas, vínculo vital,
// humo, hielo, vórtice, barrera de viento, zonas de curación).
// Extraído de gameLoop.js.
const { handleEnemyDeath, wakeEnemy } = require('../enemyLogic');
const Logger = require('../../utils/logger');
const { checkAndProcessDeathDrop } = require('../deathDropHelper');
const { computeSplitDamage } = require('../deathRecap');
const combatTracker = require('../combatTracker');
const { recordPlayerCombat } = require('../../utils/partyUtils');
const { applyHealTalentBonus } = require('../statCalculator');
const HealSkill = require('../skills/HealSkill');
const { normalizeZone } = require('../../utils/zoneUtils');

function runAreaEffectsTick(io, state) {
    const grid = state.grid;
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
            // Optimización: no procesar ni emitir hazards globales en zonas sin jugadores activos
            const zonePlayersMap = state.playersByZone && state.playersByZone[zoneId];
            if (!zonePlayersMap || Object.keys(zonePlayersMap).length === 0) return;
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

            const targetZone = (target.zone !== undefined) ? target.zone : target.zoneId;
            if (targetZone === undefined || normalizeZone(owner.zone) !== normalizeZone(targetZone)) {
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
                const targetZone = (target.zone !== undefined) ? target.zone : target.zoneId;
                const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
                const mapCfg = (targetZone !== undefined) ? (maps[targetZone] || maps[String(targetZone)]) : null;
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
}

module.exports = { runAreaEffectsTick };
