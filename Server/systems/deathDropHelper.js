const User = require('../models/User');
const { getPlayerRAMAdapter } = require('../utils/ramAdapter'); // v6.02
const { sendInventoryData } = require('./inventoryHandlers');
const { calculateFinalStats } = require('./statCalculator');
const { resolveShipModel } = require('../utils/shipUtils');
const { isSafeZone } = require('../utils/zoneUtils');
const { emitDeathRecap, resetDeathRecap } = require('./deathRecap');

/**
 * Procesa la pérdida de todos los ítems equipados e inventario si el mapa tiene activado 'full_drop',
 * o solo inventario si es 'partial_drop'. Lee directamente de la base de datos para asegurar consistencia.
 * @param {Object} p Objeto del jugador en memoria (state.players[socket.id])
 * @param {Object} io Objeto global de socket.io
 * @param {Object} state Estado global del servidor
 */
async function checkAndProcessDeathDrop(p, io, state) {
    if (!p || p.isDeadDropProcessed) return;

    const mapCfg = state.SERVER_CONFIG?.mapsConfig?.[String(p.zone)];
    const isFullDrop = mapCfg?.pvpMode === 'full_drop';
    const isPartialDrop = mapCfg?.pvpMode === 'partial_drop';
    const isInferno = mapCfg?.pvpMode === 'inferno';

    if (isFullDrop || isPartialDrop || isInferno) {
        p.isDeadDropProcessed = true; // Evitar procesamiento duplicado

        try {
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const droppedItems = [];
            
            // 1. Recolectar del inventario del usuario (Siempre)
            if (user.gameData.inventory && Array.isArray(user.gameData.inventory)) {
                user.gameData.inventory.forEach(item => {
                    if (item) droppedItems.push(item);
                });
            }
            
            // 2. Recolectar de ítems equipados compartidos (full_drop e inferno)
            const dropEquipped = isFullDrop || isInferno;
            if (dropEquipped) {
                const currentShipIdStr = String(user.gameData.currentShipId || 1);
                let shipEquip = user.gameData.equipped;
                const hasMainEquip = shipEquip && (
                    (Array.isArray(shipEquip.w) && shipEquip.w.length > 0) ||
                    (Array.isArray(shipEquip.s) && shipEquip.s.length > 0) ||
                    (Array.isArray(shipEquip.e) && shipEquip.e.length > 0) ||
                    (Array.isArray(shipEquip.x) && shipEquip.x.length > 0)
                );

                if (!hasMainEquip && user.gameData.equippedByShip) {
                    if (typeof user.gameData.equippedByShip.get === 'function') {
                        shipEquip = user.gameData.equippedByShip.get(currentShipIdStr) || shipEquip;
                    } else {
                        shipEquip = user.gameData.equippedByShip[currentShipIdStr] || shipEquip;
                    }
                }
                if (!shipEquip) shipEquip = { w: [], s: [], e: [], x: [] };

                const slots = ['w', 's', 'e', 'x'];
                slots.forEach(slot => {
                    if (shipEquip[slot] && Array.isArray(shipEquip[slot])) {
                        shipEquip[slot].forEach(item => {
                            if (item) droppedItems.push(item);
                        });
                    }
                });
            }

            // 2b. Pérdida de ranuras extra instaladas (extraSlots)
            // - En inferno: por defecto activo (salvo dropExtraSlots === false)
            // - En full_drop: activo si el mapa tiene mapCfg.dropExtraSlots === true
            const shouldDropExtraSlots = isInferno
                ? (mapCfg?.dropExtraSlots !== false)
                : (isFullDrop && mapCfg?.dropExtraSlots === true);

            let lostExtraSlots = false;
            if (shouldDropExtraSlots) {
                const curExtra = user.gameData.extraSlots || { w: 0, s: 0, e: 0 };
                const ew = Math.max(0, parseInt(curExtra.w) || 0);
                const es = Math.max(0, parseInt(curExtra.s) || 0);
                const ee = Math.max(0, parseInt(curExtra.e) || 0);
                if (ew + es + ee > 0) {
                    lostExtraSlots = true;
                    if (mapCfg?.dropExtraSlotsToLoot === true) {
                        const expandersMaster = state.SERVER_CONFIG?.shopItems?.slotExpanders || [];
                        [['w', ew], ['s', es], ['e', ee]].forEach(([cat, qty]) => {
                            if (qty <= 0) return;
                            const master = expandersMaster.find(x => String(x.grantSlot || '').toLowerCase() === cat);
                            if (master) {
                                droppedItems.push({
                                    id: master.id,
                                    name: master.name,
                                    type: 'consumible',
                                    grantSlot: cat,
                                    base: 0,
                                    amount: qty,
                                    instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                                    rarity: master.rarity || 0,
                                    color: master.color || '#ffffff',
                                    icon: master.icon || '',
                                    soulbound: master.soulbound === true
                                });
                            }
                        });
                    }
                }
            }

            // 3. Si hay ítems, spawnearlos en el suelo como un cofre físico interactivo
            if (droppedItems.length > 0) {
                const lootId = `loot_${Date.now()}_${Math.random().toString(36).substr(2, 5)}`;
                const expirationMs = state.SERVER_CONFIG?.lootConfig?.expirationMs || 300000;
                const expiresAt = Date.now() + expirationMs;

                const lootDrop = {
                    id: lootId,
                    zone: p.zone,
                    x: Math.floor(p.x),
                    y: Math.floor(p.y),
                    items: JSON.parse(JSON.stringify(droppedItems)),
                    createdAt: Date.now(),
                    expiresAt: expiresAt
                };

                state.lootDrops[lootId] = lootDrop;
                
                io.to(`zone_${p.zone}`).emit('lootSpawned', {
                    id: lootId,
                    x: lootDrop.x,
                    y: lootDrop.y,
                    zone: lootDrop.zone,
                    expiresAt: expiresAt
                });
                
                console.log(`[PVP-DROP] Jugador ${p.user} dropeó ${droppedItems.length} ítems en zona ${p.zone} (${mapCfg.pvpMode})`);
            }

            p._lastDeathDropSummary = {
                pvpMode: mapCfg?.pvpMode || 'safe',
                lostExtraSlots: !!lostExtraSlots,
                shipDestroyed: isInferno,
                items: droppedItems.map(it => ({
                    name: it.name || it.id || 'Ítem',
                    amount: Number(it.amount) || 1,
                    rarity: Number(it.rarity) || 0,
                    color: it.color || '#ffffff',
                    type: it.type || 'utility'
                }))
            };
            emitDeathRecap(p, io, state);

            // 4. Vaciar en RAM
            p.inventory = [];
            if (shouldDropExtraSlots) {
                p.extraSlots = { w: 0, s: 0, e: 0 };
            }
            if (dropEquipped) {
                p.equipped = { w: [], s: [], e: [], x: [] };
                const currentShipIdStr = String(p.currentShipId || user.gameData.currentShipId || 1);
                if (p.equippedByShip) {
                    p.equippedByShip[currentShipIdStr] = { w: [], s: [], e: [], x: [] };
                }
                // v309.2: Recalcular stats tras perder equipamiento y sincronizar con la zona
                calculateFinalStats(p, state.SERVER_CONFIG);
                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                    id: p.socketId,
                    hp: p.hp,
                    shield: p.shield,
                    maxHp: p.maxHp,
                    maxShield: p.maxShield,
                    isDead: !!p.isDead
                });
            }

            // 5. Vaciar en la Base de Datos (MongoDB) de forma autoritativa
            user.gameData.inventory = [];
            if (shouldDropExtraSlots) {
                user.gameData.extraSlots = { w: 0, s: 0, e: 0 };
                user.markModified('gameData.extraSlots');
                if (lostExtraSlots && !isInferno) {
                    const sockDrop = io.sockets.sockets.get(p.socketId);
                    if (sockDrop) {
                        sockDrop.emit('gameNotification', {
                            msg: '🧩 Tus ranuras extra instaladas se han perdido al morir (ranuras reiniciadas a 1W+1S+1E).',
                            type: 'error'
                        });
                    }
                }
            }
            if (dropEquipped) {
                user.gameData.equipped = { w: [], s: [], e: [], x: [] };
                
                const currentShipIdStr = String(user.gameData.currentShipId || 1);
                if (user.gameData.equippedByShip) {
                    if (user.gameData.equippedByShip instanceof Map) {
                        user.gameData.equippedByShip.set(currentShipIdStr, { w: [], s: [], e: [], x: [] });
                    } else {
                        user.gameData.equippedByShip[currentShipIdStr] = { w: [], s: [], e: [], x: [] };
                    }
                    user.markModified('gameData.equippedByShip');
                }
                user.markModified('gameData.equipped');
            }

            // 6. MODO INFIERNO: destruir la nave actual y forzar respawn al lobby
            if (isInferno) {
                const defaultShipId = state.SERVER_CONFIG?.pilotConfig?.startingShipId ?? 1;
                const currentShip = user.gameData.currentShipId || defaultShipId;
                const shipModel = resolveShipModel(currentShip, state.SERVER_CONFIG);
                const shipName = shipModel?.name || `Nave #${currentShip}`;

                // Remover la nave actual de ownedShips (excepto si es la default)
                if (currentShip !== defaultShipId && user.gameData.ownedShips.includes(currentShip)) {
                    user.gameData.ownedShips = user.gameData.ownedShips.filter(id => id !== currentShip);
                    user.markModified('gameData.ownedShips');

                    // Limpiar equipamiento asociado a esa nave
                    if (user.gameData.equippedByShip) {
                        if (user.gameData.equippedByShip instanceof Map) {
                            user.gameData.equippedByShip.delete(String(currentShip));
                        } else {
                            delete user.gameData.equippedByShip[String(currentShip)];
                        }
                        user.markModified('gameData.equippedByShip');
                    }

                    console.log(`[INFERNO] Nave ${shipName} (ID: ${currentShip}) destruida permanentemente a ${p.user}`);
                }

                // Reset a la nave por defecto (manteniendo equipamiento compartido según reglas de drop)
                user.gameData.currentShipId = defaultShipId;
                p.currentShipId = defaultShipId;
                p.type = defaultShipId;
                const defaultShipKey = String(defaultShipId);
                user.markModified('gameData.currentShipId');

                const sharedEq = user.gameData.equipped || { w: [], s: [], e: [], x: [] };
                if (user.gameData.equippedByShip) {
                    if (user.gameData.equippedByShip instanceof Map) {
                        user.gameData.equippedByShip.set(defaultShipKey, JSON.parse(JSON.stringify(sharedEq)));
                    } else {
                        user.gameData.equippedByShip[defaultShipKey] = JSON.parse(JSON.stringify(sharedEq));
                    }
                    user.markModified('gameData.equippedByShip');
                }

                // Forzar respawn al lobby
                const lobbyZone = state.SERVER_CONFIG?.pilotConfig?.startingMapId ?? 1;
                const oldZone = p.zone;

                user.gameData.zone = lobbyZone;
                p.zone = lobbyZone;
                p.x = 2000;
                p.y = 2000;
                p.authorizedTeleport = { x: 2000, y: 2000, zone: lobbyZone, timestamp: Date.now() };
                p.lastMoveTime = Date.now();

                // Aplicar stats de la nave default
                p.currentShipId = defaultShipId;
                p.type = defaultShipId;
                calculateFinalStats(p, state.SERVER_CONFIG);

                // Emitir eventos de destrucción de nave al cliente y teletransportar
                const sock = io.sockets.sockets.get(p.socketId);
                if (sock) {
                    // Notificar destrucción de nave
                    sock.emit('shipDestroyed', {
                        shipId: currentShip,
                        shipName: shipName,
                        newShipId: defaultShipId
                    });
                    sock.emit('gameNotification', {
                        msg: `💀 ¡INFIERNO! Tu nave ${shipName} ha sido DESTRUIDA. Has perdido todo.`,
                        type: 'error'
                    });

                    // Teletransportar al lobby
                    sock.leave(`zone_${oldZone}`);
                    sock.join(`zone_${lobbyZone}`);

                    if (state.playersByZone[oldZone] && state.playersByZone[oldZone][p.socketId]) {
                        delete state.playersByZone[oldZone][p.socketId];
                    }
                    if (!state.playersByZone[lobbyZone]) {
                        state.playersByZone[lobbyZone] = {};
                    }
                    state.playersByZone[lobbyZone][p.socketId] = p;

                    sock.emit('changeZoneDone', { zoneId: lobbyZone, x: p.x, y: p.y });
                    sock.to(`zone_${oldZone}`).emit('playerDisconnected', p.socketId);
                    sock.to(`zone_${lobbyZone}`).emit('newPlayer', {
                        id: p.socketId,
                        user: p.user,
                        x: p.x,
                        y: p.y,
                        hp: p.hp,
                        maxHp: p.maxHp,
                        sh: p.shield,
                        maxSh: p.maxShield,
                        zone: lobbyZone
                    });

                    // Resetear estado de muerte
                    p.isDead = false;
                    p.isDeadDropProcessed = false;
                    resetDeathRecap(p);
                }
            }
            
            user.markModified('gameData.inventory');
            user.markModified('gameData');
            await user.save();

            // Sincronizar visualmente al cliente local su inventario vacío
            const socket = io.sockets.sockets.get(p.socketId);
            if (socket) {
                sendInventoryData(socket, user, state.SERVER_CONFIG);
            }
        } catch (err) {
            console.error("[PVP-DROP] Error al procesar muerte y vaciar base de datos:", err);
        }
    } else {
        emitDeathRecap(p, io, state);
    }
}

const entryInvulTimeouts = new Map();

/**
 * Aplica reglas de zona al entrar a un mapa (PvP forzado, invulnerabilidad al ingresar).
 * @param {Object} p Objeto del jugador en memoria
 * @param {Object} socket Socket del jugador
 * @param {Object} io Objeto global de socket.io
 * @param {Object} state Estado global del servidor
 */
function applyZoneRules(p, socket, io, state) {
    if (!p || !state.SERVER_CONFIG) return;

    const mapCfg = state.SERVER_CONFIG.mapsConfig?.[p.zone];
    if (isSafeZone(p.zone, state.SERVER_CONFIG)) {
        p.pvpEnabled = false;
    }
    if (mapCfg) {
        // A. Forzar PvP si es obligatorio (si no es zona segura)
        const isPvPMandatory = !isSafeZone(p.zone, state.SERVER_CONFIG) && (mapCfg.pvpMode === 'mandatory' || mapCfg.pvpMode === 'full_drop' || mapCfg.pvpMode === 'partial_drop' || mapCfg.pvpMode === 'inferno');
        if (isPvPMandatory) {
            p.pvpEnabled = true;
            console.log(`[PVP-RULES] PvP forzado a ACTIVO para ${p.user} en zona ${p.zone}`);
        }

        // B. Aplicar invulnerabilidad al entrar si está configurado
        if (mapCfg.giveInvulnerabilityOnEntry) {
            const durationMs = parseInt(mapCfg.invulnerabilityDuration) || 5000;
            p.isInvulnerable = true;
            
            // Enviamos notificación informativa al jugador local
            socket.emit('gameNotification', {
                msg: `🔒 Invulnerabilidad activada por ${(durationMs / 1000).toFixed(1)}s`,
                type: 'info'
            });

            if (entryInvulTimeouts.has(socket.id)) {
                clearTimeout(entryInvulTimeouts.get(socket.id));
            }

            const timeoutRef = setTimeout(() => {
                p.isInvulnerable = false;
                
                // Emitimos actualización correctiva mediante playerStatSync para no crear ghost players
                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                    id: socket.id,
                    isInvulnerable: false
                });
                
                socket.emit('gameNotification', {
                    msg: `🔓 Invulnerabilidad desactivada`,
                    type: 'warning'
                });
                entryInvulTimeouts.delete(socket.id);
            }, durationMs);

            entryInvulTimeouts.set(socket.id, timeoutRef);
        }
    }
}

module.exports = {
    checkAndProcessDeathDrop,
    applyZoneRules
};
