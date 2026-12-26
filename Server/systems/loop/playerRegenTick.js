// Procesador del tick de 1 segundo para jugadores: autorotación, regeneración,
// debuffs, expiración de estados, sincronización delta y métricas de combate.
// Extraído de gameLoop.js.
const User = require('../../models/User');
const { checkAndProcessDeathDrop } = require('../deathDropHelper');
const { emitDeathRecap, computeSplitDamage } = require('../deathRecap');
const combatTracker = require('../combatTracker');
const altarDefenseManager = require('../altarDefenseManager');
const { updatePartyCombatLoop, recordPlayerCombat } = require('../../utils/partyUtils');
const { calculateFinalStats } = require('../statCalculator');
const { tickPlayerCharges } = require('../comboSystem');
const { getCombatLockDelayMs } = require('../../utils/zoneUtils');
const { getCleanPlayerData } = require('../../utils/entitySanitizer');
const { getPlayerRealSpeedPxPerSec } = require('./statusSnapshot');

function runPlayerRegenTick(io, state) {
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
                    
                    // User importado al inicio del módulo
                    const targetDbId = p.id || (socket.dbUser && socket.dbUser._id);
                    if (targetDbId) {
                        User.updateOne({ _id: targetDbId }, { $set: { "gameData.zone": lobbyZoneId } })
                            .catch(e => console.error("Error persistiendo warp automático:", e));
                    }
                        
                    socket.emit('changeZoneDone', lobbyZoneId);
                    socket.emit('authError', `FUISTE DEVUELTO AL LOBBY: ${reason}`);
                    socket.to(`zone_${oldZone}`).emit('playerDisconnected', socket.id);
                    const cleanAutoP = getCleanPlayerData(p, socket.id);
                    if (cleanAutoP) {
                        socket.to(`zone_${lobbyZoneId}`).emit('newPlayer', cleanAutoP);
                    }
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
}

module.exports = { runPlayerRegenTick };
