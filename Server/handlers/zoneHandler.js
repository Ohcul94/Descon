const User = require('../models/User');
const { getPlayerRAMAdapter } = require('../utils/ramAdapter'); // v6.02
const Logger = require('../utils/logger');
const { onZoneChanged } = require('../systems/questHandlers');
const { applyZoneRules } = require('../systems/deathDropHelper');
const { resetDeathRecap } = require('../systems/deathRecap');
const { checkCombatLock } = require('../systems/inventoryHandlers');
const visibilityGuard = require('../systems/visibilityGuard');

// v410.6: Helper para limpiar todos los debuffs y estados alterados al saltar de sector o warp
const { clearAllDebuffs } = require('../utils/debuffUtils');

// Limpieza autoritativa de estados alterados (warp, cambio de zona, respawn)
// Incluye los nuevos ROOT y SILENCIO - ver utils/debuffUtils.js
const clearPlayerStatusEffects = (p) => {
    clearAllDebuffs(p);
};

const { getStatusEffects, getCleanPlayerData, getCleanEnemyData } = require('../utils/entitySanitizer');

const { normalizeZone, isSafeZone } = require('../utils/zoneUtils');

function registerZoneHandlers(socket, io, state) {
    const { players, enemies } = state;

    // v236.40: WARP ADMINISTRATIVO (Teletransporte Instantáneo)
    socket.on('warpToZone', async (data) => {
        if (!players[socket.id] || !socket.dbUser) return;
        const p = players[socket.id];
        if (!p.isAdmin) return; // Protección Admin

        // v410.6: Limpiar todos los debuffs y estados alterados al hacer warp admin
        clearPlayerStatusEffects(p);

        const newZone = data.zone || 1;
        const oldZone = p.zone;
        console.log(`[ADMIN-WARP] ${p.user} saltando a Zona ${newZone}`);

        socket.leave(`zone_${oldZone}`);
        socket.join(`zone_${newZone}`);
        p._lastSentEnemies = {};
        p._lastSentPlayers = {};

        // Update playersByZone index
        if (state.playersByZone[oldZone] && state.playersByZone[oldZone][socket.id]) {
            delete state.playersByZone[oldZone][socket.id];
        }
        if (!state.playersByZone[newZone]) {
            state.playersByZone[newZone] = {};
        }
        state.playersByZone[newZone][socket.id] = p;

        const destMapCfg = state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig ? state.SERVER_CONFIG.mapsConfig[String(newZone)] : null;

// 11 posiciones de spawn distintas alrededor del punto configurado
// para evitar que jugadores se acumulen en el mismo lugar al warpear simultáneamente
const spawnPositions = [
    { dx: 0,   dy: 0 },      // 1. Centro (posición original)
    { dx: 0,   dy: -150 }, // 2. Arriba
    { dx: 0,   dy: 150 },  // 3. Abajo
    { dx: -150, dy: 0 },   // 4. Izquierda
    { dx: 150, dy: 0 },    // 5. Derecha
    { dx: -106, dy: -106 }, // 6. Noroeste diagonal
    { dx: 106, dy: -106 },  // 7. Noreste diagonal
    { dx: -106, dy: 106 },  // 8. Suroeste diagonal
    { dx: 106, dy: 106 },   // 9. Sureste diagonal
    { dx: -150, dy: -150 },// 10. Arriba-izquierda diagonal
    { dx: 150, dy: 150 }   // 11. Abajo-derecha diagonal
];

// Seleccionar posición aleatoria de las 11 disponibles
const selectRandomSpawnPos = () => {
    const randomIdx = Math.floor(Math.random() * spawnPositions.length);
    return spawnPositions[randomIdx];
};

const selectedPos = selectRandomSpawnPos();
const baseX = destMapCfg && destMapCfg.spawnX !== undefined ? Number(destMapCfg.spawnX) : 2000;
const baseY = destMapCfg && destMapCfg.spawnY !== undefined ? Number(destMapCfg.spawnY) : 2000;
const warpX = baseX + selectedPos.dx;
const warpY = baseY + selectedPos.dy;

        p.zone = newZone;
        p.x = warpX;
        p.y = warpY;
        p.lastPos = { x: warpX, y: warpY };
        resetDeathRecap(p);
        p.lastMoveTime = Date.now();
        p.authorizedTeleport = { x: warpX, y: warpY, zone: newZone, timestamp: Date.now() };
        onZoneChanged(socket.id, newZone, state, io);
        applyZoneRules(p, socket, io, state);
        socket.emit('playerStatSync', {
            id: socket.id,
            pvpEnabled: !!p.pvpEnabled,
            isInvulnerable: !!p.isInvulnerable,
            hp: Math.ceil(p.hp || 0),
            shield: Math.ceil(p.shield || 0)
        });

        // v238.41: Persistencia Administrativa Instantánea
        try {
            await User.updateOne({ _id: socket.dbUser._id }, { $set: { "gameData.zone": newZone } });
        } catch (e) { console.error("Error persistiendo Warp:", e); }

        socket.emit('changeZoneDone', newZone);
        socket.to(`zone_${oldZone}`).emit('playerDisconnected', socket.id);
        
        // Enviar playerStatSync a toda la zona destino para limpiar estados en otros clientes
        io.to(`zone_${newZone}`).emit('playerStatSync', {
            id: socket.id,
            isDead: false,
            isPolymorphed: false,
            polymorphed: false,
            polyDuration: 0,
            polyCanMove: true,
            polyCanUseSkills: true,
            isStunned: false,
            isSlowed: false,
            isFrozen: false,
            isFeared: false,
            isRooted: false,
            isSilenced: false,
            hp: p.hp,
            shield: p.shield,
            maxHp: p.maxHp,
            maxShield: p.maxShield
        });
        
        // v410.7: Limpiar slow y stun en el cliente local del jugador al warpearse
        socket.emit('slowState', { active: false });
        socket.emit('stunState', { active: false });
        socket.emit('rootState', { active: false });
        socket.emit('silenceState', { active: false });
        
        socket.to(`zone_${newZone}`).emit('newPlayer', getCleanPlayerData(p, socket.id));

        // v268.66: Sincronización Unificada y Purga Administrativa
        // v2.3: Usar playersByZone en lugar de iterar todos los jugadores — O(N_zona) vs O(N_total)
        const currentPlayersInZone = {};
        const zonePlayersIndex = state.playersByZone[newZone] || {};
        Object.keys(zonePlayersIndex).forEach(pId => {
            if (pId !== socket.id) {
                currentPlayersInZone[pId] = getCleanPlayerData(zonePlayersIndex[pId], pId);
            }
        });

        const zoneEnemies = {};
        let purgeCount = 0;
        Object.keys(enemies).forEach(id => {
            const e = enemies[id];
            if (normalizeZone(e.zone) === normalizeZone(newZone)) {
                if (e.hp <= 0 || e.isDead || !e.ai) {
                    if (e.ai && typeof e.ai.cleanUp === 'function') e.ai.cleanUp(io);
                    if (state.grid) state.grid.remove(e, 'enemy');
                    delete enemies[id];
                    purgeCount++;
                } else {
                zoneEnemies[id] = getCleanEnemyData(e, id);
                }
            }
        });

        if (purgeCount > 0) Logger.debug('ADMIN-CLEANUP', `Zona ${newZone}: ${purgeCount} residuos purgados.`);

        setTimeout(() => {
            if (socket.connected && String(p.zone) === String(newZone)) {
                const freshPlayersInZone = {};
                const freshZonePlayersIndex = state.playersByZone[newZone] || {};
                Object.keys(freshZonePlayersIndex).forEach(pId => {
                    if (pId !== socket.id) {
                        const cleanP = getCleanPlayerData(freshZonePlayersIndex[pId], pId);
                        if (cleanP) freshPlayersInZone[pId] = cleanP;
                    }
                });
                socket.emit('currentPlayers', freshPlayersInZone);
                socket.emit('currentEnemies', zoneEnemies);
                
                // Sincronizar botines activos de la nueva zona
                if (state.lootDrops) {
                    Object.keys(state.lootDrops).forEach(lootId => {
                        const drop = state.lootDrops[lootId];
                        if (String(drop.zone) === String(newZone)) {
                            socket.emit('lootSpawned', {
                                id: drop.id,
                                x: drop.x,
                                y: drop.y,
                                zone: drop.zone,
                                expiresAt: drop.expiresAt
                            });
                        }
                    });
                }
                // Sincronizar nodos de recursos recolectables de la nueva zona
                if (state.resourceNodeManager) state.resourceNodeManager.sendZoneNodes(socket, newZone);
            }
        }, 300);
    });

    // CAMBIO DE ZONA TRADICIONAL
    socket.on('changeZone', async (data) => {
        if (!players[socket.id] || !socket.dbUser) return;
        const p = players[socket.id];

        let zoneId;
        let requestedX = null;
        let requestedY = null;
        if (data && typeof data === 'object') {
            zoneId = data.zoneId;
            requestedX = data.x;
            requestedY = data.y;
        } else {
            zoneId = data;
        }

        // v2.9: Si venía de una extracción activa, verificar si está cerca de un portal de escape para darle la victoria
        if (p.isExtracting) {
            const extractionManager = require('../systems/extractionManager');
            const match = extractionManager.matches.get(p.zone);
            let nearPortal = false;
            
            if (match) {
                for (const ep of match.extractionPoints) {
                    const dx = p.x - ep.x;
                    const dy = p.y - ep.y;
                    const distSq = dx * dx + dy * dy;
                    const checkRadius = ep.proximityRadius || ep.radius || 150;
                    
                    if (distSq < checkRadius * checkRadius) {
                        nearPortal = true;
                        break;
                    }
                }
            }
            
            if (nearPortal) {
                // Extracción exitosa hacia la zona/mapa seleccionada
                await extractionManager.handleExtractionSuccess(socket.id, p.zone, zoneId);
            } else {
                // Cancelado/Fuerza bruta: devuelto al lobby sin items de raid
                extractionManager.returnToHangar(socket.id, p.zone);
            }
            return;
        }

        // SEGURIDAD / AUTORIDAD: No permitir saltar de zona estando muerto ni en combate activo
        if (p.isDead && !p.isAdmin) {
            socket.emit('authError', 'No puedes cambiar de sector estando destruido.');
            return;
        }
        const combatLock = checkCombatLock(p);
        if (combatLock.locked && !p.isAdmin) {
            socket.emit('authError', `EN COMBATE: Espera ${combatLock.remaining}s para cambiar de sector.`);
            return;
        }

        const oldZone = (p.zone !== undefined ? p.zone : 1);
        const isSameZone = (Number(oldZone) === Number(zoneId));

        // Bloqueo de salto manual a mapas de evento (Extracción)
        if (Number(zoneId) === 10 || Number(zoneId) === 11) {
            socket.emit('authError', 'ACCESO RESTRINGIDO: Ingreso exclusivo mediante evento de extracción (F2)');
            return;
        }

        // Bloqueo de entrada a Housing (Hangar Privado) desde zonas no permitidas
        if (Number(zoneId) === 100) {
            const config = state.SERVER_CONFIG?.housingConfig || {};
            const allowedZones = config.allowedZones || [1]; // Por defecto solo lobby (1)
            if (!allowedZones.includes(Number(oldZone)) && !isSafeZone(oldZone, state.SERVER_CONFIG)) {
                socket.emit('authError', 'NO SE PERMITE EL ACCESO AL HANGAR PRIVADO DESDE ESTE SECTOR');
                return;
            }
        }

        try {
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            // Leer configuración de mapas (si existe)
            let COST = (Number(zoneId) > 2) ? 10 : 0;
            let minLevel = 1;
            
            if (state.SERVER_CONFIG.mapsConfig && state.SERVER_CONFIG.mapsConfig[zoneId]) {
                COST = state.SERVER_CONFIG.mapsConfig[zoneId].warpCost || 0;
                minLevel = state.SERVER_CONFIG.mapsConfig[zoneId].minLevel || 1;
                
                // Validar si el mapa está inactivo/invisible
                if (state.SERVER_CONFIG.mapsConfig[zoneId].visible === false) {
                    socket.emit('authError', `EL SECTOR SE ENCUENTRA INACTIVO O FUERA DE SERVICIO`);
                    return;
                }

                // Validar restricciones de horario
                const mapCfg = state.SERVER_CONFIG.mapsConfig[zoneId];
                if (mapCfg.timeRestrictionsEnabled && mapCfg.allowedHours && mapCfg.allowedHours.length > 0) {
                    const now = new Date();
                    const currentDay = now.getDay(); // 0=Dom, 1=Lun, ..., 6=Sáb
                    const currentHours = now.getHours();
                    const currentMinutes = now.getMinutes();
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
                            
                            if (startVal > endVal) { // Rango nocturno cruzando medianoche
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
                        const dayNames = ['DOMINGO','LUNES','MARTES','MIÉRCOLES','JUEVES','VIERNES','SÁBADO'];
                        const rangesStr = mapCfg.allowedHours
                            .filter(g => {
                                const days = g.days || [0,1,2,3,4,5,6];
                                return days.includes(currentDay);
                            })
                            .flatMap(g => {
                                const hrs = g.hours || [{ start: g.start, end: g.end }];
                                return hrs.map(r => `${r.start} a ${r.end}`);
                            })
                            .join(', ') || 'SIN HORARIOS PARA HOY';
                        socket.emit('authError', `ACCESO DENEGADO: Sector disponible en horarios: ${rangesStr} (Hoy: ${dayNames[currentDay]}, Hora actual: ${now.toTimeString().split(' ')[0]})`);
                        return;
                    }
                }
            }

            // Validar Nivel
            if (user.gameData.level < minLevel) {
                socket.emit('authError', `REQUIERES NIVEL ${minLevel} PARA ENTRAR A ESTE SECTOR`);
                return;
            }

            // v600.0: Validar desbloqueo del sector (portal requiere misión)
            const destMapCfg = state.SERVER_CONFIG.mapsConfig ? state.SERVER_CONFIG.mapsConfig[zoneId] : null;
            if (destMapCfg && destMapCfg.unlockRequired === true) {
                const unlockSystem = require('../systems/unlockSystem');
                if (!unlockSystem.hasUnlock(user, 'map:' + zoneId)) {
                    socket.emit('authError', `SECTOR BLOQUEADO: ${destMapCfg.name ? 'El sector ' + destMapCfg.name : 'Este sector'} está sellado. Completa la misión que otorga su desbloqueo.`);
                    return;
                }
            }

            // v600.3: Portal sellado por misión (portalGate)
            // El portal permanece SELLADO mientras exista una misión configurada que lo desbloquee,
            // sin importar si la misión está aceptada o en curso. Solo se abre al COMPLETAR la misión.
            // Formato "zona|etiqueta" (ej: "2|Puerta Norte"): sella SOLO ese portal físico.
            // Formato "zona" (legacy): sella TODO el acceso al sector.
            {
                const completedQuests = (user.gameData.quests && Array.isArray(user.gameData.quests.completed)) ? user.gameData.quests.completed : [];
                const questsConfig = (state.SERVER_CONFIG && Array.isArray(state.SERVER_CONFIG.questsConfig)) ? state.SERVER_CONFIG.questsConfig : [];
                const usedPortalLabel = (data && typeof data === 'object') ? String(data.portalLabel || '') : '';
                for (const qd of questsConfig) {
                    if (!qd) continue;
                    const pgRaw = String(qd.portalGate || '');
                    if (!pgRaw) continue;
                    // Misión completada → el portal que sella queda desbloqueado
                    if (completedQuests.includes(String(qd.id))) continue;
                    const pgParts = pgRaw.split('|');
                    const pgZone = pgParts[0];
                    const pgLabel = pgParts.length > 1 ? pgParts.slice(1).join('|') : '';

                    let blocked = false;
                    if (pgLabel) {
                        // Portal específico: solo bloquea el portal físico (source zone + etiqueta del portal usado)
                        if (String(oldZone) === pgZone && usedPortalLabel === pgLabel) blocked = true;
                        // Además bloquea saltar hacia el destino de ese portal (portal sellado = destino inaccesible)
                        const gateZoneCfg = state.SERVER_CONFIG.mapsConfig ? state.SERVER_CONFIG.mapsConfig[pgZone] : null;
                        const doors = (gateZoneCfg && Array.isArray(gateZoneCfg.objects)) ? gateZoneCfg.objects.filter(o => o && o.type === 'door' && String(o.label) === pgLabel) : [];
                        const gateDest = doors.length > 0 ? String(doors[0].targetZoneId || '') : '';
                        if (gateDest && String(zoneId) === gateDest) blocked = true;
                    } else {
                        // Legacy: sella todo el acceso al sector
                        if (String(pgZone) === String(zoneId)) blocked = true;
                    }

                    // Si el propio objetivo de la misión exige estar en el sector sellado, no se auto-bloquea
                    if (blocked && qd.targetType === 'explore' && String(qd.targetId) === String(zoneId)) blocked = false;

                    if (blocked) {
                        socket.emit('authError', `PORTAL SELLADO: Completa la misión "${qd.name || qd.id}" para abrir este portal.`);
                        return;
                    }
                }
            }

            // v215.50: Cobro dinámico por Salto de Sector
            if (user.gameData.ohcu < COST) {
                socket.emit('authError', 'OHCU INSUFICIENTES PARA EL SALTO');
                return;
            }

            user.gameData.ohcu -= COST;
            user.gameData.zone = zoneId; // v238.42: Persistencia de Sector en Salto
            user.markModified('gameData.ohcu');
            user.markModified('gameData.zone');
            await user.save();

            socket.dbUser = user;
            p.ohcu = user.gameData.ohcu;

            // v268.80: Clonación profunda + sanitización de visibilidad de ítems
            const inventoryCopy = visibilityGuard.sanitizeGameDataForClient(
                JSON.parse(JSON.stringify(user.gameData)),
                state.SERVER_CONFIG
            );
            socket.emit('inventoryData', { player: inventoryCopy });

            const newSize = (Number(zoneId) === 1 ? 2000 : 4000);

            // Gestión de Habitaciones v75.0 (Optimization)
            if (!isSameZone) {
                socket.leave(`zone_${oldZone}`);

                // Update playersByZone index
                if (state.playersByZone[oldZone] && state.playersByZone[oldZone][socket.id]) {
                    delete state.playersByZone[oldZone][socket.id];
                }
            }
            // Garantizar siempre la suscripción a la sala destino (idempotente en Socket.IO)
            socket.join(`zone_${zoneId}`);
            if (!state.playersByZone[zoneId]) {
                state.playersByZone[zoneId] = {};
            }
            state.playersByZone[zoneId][socket.id] = p;
            p._lastSentEnemies = {};
            p._lastSentPlayers = {};

            // v410.6: Limpiar todos los debuffs y estados alterados al saltar de sector tradicional
            clearPlayerStatusEffects(p);

            p.zone = zoneId;
            resetDeathRecap(p);
            // v4xx: Autoridad del Servidor - Si el salto fue por una puerta configurada en Cartografía (AdminDash),
            // usar las coordenadas targetX/targetY configuradas en el servidor para esa puerta.
            const oldZoneCfg = state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig && state.SERVER_CONFIG.mapsConfig[oldZone];
            const oldZoneDoors = (oldZoneCfg && Array.isArray(oldZoneCfg.objects))
                ? oldZoneCfg.objects.filter(o => o && (o.type === 'door' || o.type === 'portal') && String(o.targetZoneId) === String(zoneId))
                : [];
            let doorCfg = null;
            if (oldZoneDoors.length === 1) {
                doorCfg = oldZoneDoors[0];
            } else if (oldZoneDoors.length > 1) {
                const usedPortalLabel = (data && typeof data === 'object') ? String(data.portalLabel || '') : '';
                doorCfg = oldZoneDoors.find(o => String(o.label) === usedPortalLabel) || oldZoneDoors[0];
            }

            const destSpawnCfg = state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig && state.SERVER_CONFIG.mapsConfig[zoneId];

// 11 posiciones de spawn distintas alrededor del punto configurado
// para evitar que jugadores se acumulen en el mismo lugar al warpear simultáneamente
const spawnPositions = [
    { dx: 0,   dy: 0 },      // 1. Centro (posición original)
    { dx: 0,   dy: -150 }, // 2. Arriba
    { dx: 0,   dy: 150 },  // 3. Abajo
    { dx: -150, dy: 0 },   // 4. Izquierda
    { dx: 150, dy: 0 },    // 5. Derecha
    { dx: -106, dy: -106 }, // 6. Noroeste diagonal
    { dx: 106, dy: -106 },  // 7. Noreste diagonal
    { dx: -106, dy: 106 },  // 8. Suroeste diagonal
    { dx: 106, dy: 106 },   // 9. Sureste diagonal
    { dx: -150, dy: -150 },// 10. Arriba-izquierda diagonal
    { dx: 150, dy: 150 }   // 11. Abajo-derecha diagonal
];

// Seleccionar posición aleatoria de las 11 disponibles
const selectRandomSpawnPos = () => {
    const randomIdx = Math.floor(Math.random() * spawnPositions.length);
    return spawnPositions[randomIdx];
};

const selectedPos = selectRandomSpawnPos();
const baseX = destSpawnCfg && destSpawnCfg.spawnX !== undefined ? Number(destSpawnCfg.spawnX) : null;
const baseY = destSpawnCfg && destSpawnCfg.spawnY !== undefined ? Number(destSpawnCfg.spawnY) : null;

const hasSpawnCfg = baseX !== null && baseY !== null;

// Autoridad del Servidor: nunca aceptar requestedX/requestedY arbitrarios del cliente para teletransportar
if (doorCfg && doorCfg.targetX !== undefined && doorCfg.targetY !== undefined) {
    p.x = Number(doorCfg.targetX) + selectedPos.dx;
    p.y = Number(doorCfg.targetY) + selectedPos.dy;
} else if (hasSpawnCfg) {
    p.x = baseX + selectedPos.dx;
    p.y = baseY + selectedPos.dy;
} else {
    const newSize = (Number(zoneId) === 1 ? 2000 : 4000);
    p.x = newSize / 2 + selectedPos.dx;
    p.y = newSize / 2 + selectedPos.dy;
}

            p.lastPos = { x: p.x, y: p.y };
            p.lastMoveTime = Date.now();
            p.authorizedTeleport = { x: p.x, y: p.y, zone: zoneId, timestamp: Date.now() };

            socket.emit('changeZoneDone', { zoneId: zoneId, x: p.x, y: p.y });

            onZoneChanged(socket.id, zoneId, state, io);
            applyZoneRules(p, socket, io, state);
            socket.emit('playerStatSync', {
                id: socket.id,
                pvpEnabled: !!p.pvpEnabled,
                isInvulnerable: !!p.isInvulnerable,
                hp: Math.ceil(p.hp || 0),
                shield: Math.ceil(p.shield || 0)
            });

            Logger.info('ZONE', `Jugador [${p.user}] saltó al Sector [${zoneId}] - Costo: ${COST} OHCU`);

            // Avisar a la vieja zona que se fue si cambió de mapa
            if (!isSameZone) {
                socket.to(`zone_${oldZone}`).emit('playerDisconnected', socket.id);
            }
            
            // Enviar playerStatSync a toda la zona destino para limpiar estados en otros clientes
            io.to(`zone_${zoneId}`).emit('playerStatSync', {
                id: socket.id,
                isDead: false,
                isPolymorphed: false,
                polymorphed: false,
                polyDuration: 0,
                polyCanMove: true,
                polyCanUseSkills: true,
                isStunned: false,
                isSlowed: false,
                isFrozen: false,
                isFeared: false,
                isRooted: false,
                isSilenced: false,
                hp: p.hp,
                shield: p.shield,
                maxHp: p.maxHp,
                maxShield: p.maxShield
            });
            
            // v410.7: Limpiar slow y stun en el cliente local del jugador al cambiar de sector
            socket.emit('slowState', { active: false });
            socket.emit('stunState', { active: false });
            socket.emit('rootState', { active: false });
            socket.emit('silenceState', { active: false });
            
            socket.to(`zone_${zoneId}`).emit('newPlayer', getCleanPlayerData(p, socket.id));

            // v268.66: Sincronización Unificada y Purga de Entidades Muertas
            // v2.3: Usar playersByZone en lugar de iterar todos los jugadores — O(N_zona) vs O(N_total)
            const currentPlayersInZone = {};
            const destZoneIndex = state.playersByZone[zoneId] || {};
            Object.keys(destZoneIndex).forEach(pId => {
                if (pId !== socket.id) {
                    currentPlayersInZone[pId] = getCleanPlayerData(destZoneIndex[pId], pId);
                }
            });

            const zoneEnemies = {};
            let purgeCount = 0;
            Object.keys(enemies).forEach(id => {
                const e = enemies[id];
                if (normalizeZone(e.zone) === normalizeZone(zoneId)) {
                    if (e.hp <= 0 || e.isDead || !e.ai) {
                        delete enemies[id];
                        purgeCount++;
                    } else {
                        zoneEnemies[id] = getCleanEnemyData(e, id);
                    }
                }
            });

            if (purgeCount > 0) Logger.debug('CLEANUP', `Sector ${zoneId}: ${purgeCount} entidades muertas purgadas.`);
            Logger.debug('ZONE-SYNC', `${p.user} en zona ${zoneId}. Enviando ${Object.keys(currentPlayersInZone).length} pilotos y ${Object.keys(zoneEnemies).length} enemigos.`);
            
            setTimeout(() => {
                if (socket.connected && String(p.zone) === String(zoneId)) {
                    const freshPlayersInZone = {};
                    const freshDestIndex = state.playersByZone[zoneId] || {};
                    Object.keys(freshDestIndex).forEach(pId => {
                        if (pId !== socket.id) {
                            const cleanP = getCleanPlayerData(freshDestIndex[pId], pId);
                            if (cleanP) freshPlayersInZone[pId] = cleanP;
                        }
                    });
                    socket.emit('currentPlayers', freshPlayersInZone);
                    socket.emit('currentEnemies', zoneEnemies);
                    
                    // Sincronizar botines activos de la nueva zona
                    if (state.lootDrops) {
                        Object.keys(state.lootDrops).forEach(lootId => {
                            const drop = state.lootDrops[lootId];
                            if (String(drop.zone) === String(zoneId)) {
                                socket.emit('lootSpawned', {
                                    id: drop.id,
                                    x: drop.x,
                                    y: drop.y,
                                    zone: drop.zone,
                                    expiresAt: drop.expiresAt
                                });
                            }
                        });
                }
                // Sincronizar nodos de recursos recolectables de la nueva zona
                if (state.resourceNodeManager) state.resourceNodeManager.sendZoneNodes(socket, zoneId);
            }
        }, 500);

            socket.emit('gameNotification', { msg: `Salto exitoso a Sector ${zoneId}`, type: 'success' });
        } catch (e) {
            console.error("Error en changeZone:", e);
        }
    });

    // Sincronización bajo demanda cuando el cliente termina de montar el mapa tras login/carga
    socket.on('requestZoneSync', () => {
        const p = players[socket.id];
        if (!p || !p.zone) return;

        const now = Date.now();
        if (p._lastZoneSyncReq && (now - p._lastZoneSyncReq) < 500) return;
        p._lastZoneSyncReq = now;

        // Resetear caché AOI para que el gameLoop y este snapshot reenvíen entidades estáticas (ej. Bosses)
        p._lastSentEnemies = {};
        p._lastSentPlayers = {};

        const targetZone = p.zone;
        const normTarget = normalizeZone(targetZone);

        const currentPlayersInZone = {};
        const zonePlayersIndex = state.playersByZone[targetZone] || {};
        Object.keys(zonePlayersIndex).forEach(pId => {
            if (pId !== socket.id) {
                const cleanP = getCleanPlayerData(zonePlayersIndex[pId], pId);
                if (cleanP) currentPlayersInZone[pId] = cleanP;
            }
        });

        const zoneEnemies = {};
        Object.keys(enemies).forEach(id => {
            const e = enemies[id];
            if (e && normalizeZone(e.zone) === normTarget && !e.isDead && e.hp > 0) {
                const cleanE = getCleanEnemyData(e, id);
                if (cleanE) zoneEnemies[id] = cleanE;
            }
        });

        socket.emit('currentPlayers', currentPlayersInZone);
        socket.emit('currentEnemies', zoneEnemies);

        if (state.lootDrops) {
            Object.keys(state.lootDrops).forEach(lootId => {
                const drop = state.lootDrops[lootId];
                if (String(drop.zone) === String(targetZone)) {
                    socket.emit('lootSpawned', {
                        id: drop.id,
                        x: drop.x,
                        y: drop.y,
                        zone: drop.zone,
                        expiresAt: drop.expiresAt
                    });
                }
            });
        }
        if (state.resourceNodeManager) {
            try { state.resourceNodeManager.sendZoneNodes(socket, targetZone); } catch (e) {}
        }
    });
}
module.exports = {
    registerZoneHandlers
};
