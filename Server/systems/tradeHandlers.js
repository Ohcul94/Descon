const User = require('../models/User');
const { getPlayerRAMAdapter } = require('../utils/ramAdapter'); // v6.02
const { getCategorizedInventory, checkCombatLock } = require('./inventoryHandlers');
const { calculateFinalStats } = require('./statCalculator');
const visibilityGuard = require('./visibilityGuard');
const { isSameZone } = require('../utils/zoneUtils');

const TRADE_MAX_DISTANCE_PX = 500;
const TRADE_INVITE_TTL_MS = 60 * 1000;

// Invitaciones de comercio válidas: targetSid -> Map<fromSid, expiresAt>
const pendingTradeInvites = new Map();

function registerTradeInvite(fromSid, targetSid) {
    if (!fromSid || !targetSid) return;
    let map = pendingTradeInvites.get(targetSid);
    if (!map) {
        map = new Map();
        pendingTradeInvites.set(targetSid, map);
    }
    map.set(fromSid, Date.now() + TRADE_INVITE_TTL_MS);
}

function consumeTradeInvite(fromSid, targetSid) {
    const map = pendingTradeInvites.get(targetSid);
    if (!map) return false;
    const exp = map.get(fromSid);
    map.delete(fromSid);
    if (map.size === 0) pendingTradeInvites.delete(targetSid);
    return !!(exp && exp > Date.now());
}

function isItemTradeBlocked(item, serverConfig) {
    if (!item || typeof item !== 'object') return true;
    if (item.soulbound || item.bound || item.questItem || item.untradable || item.type === 'quest') return true;
    const iid = item.id ? String(item.id) : '';
    if (iid && serverConfig) {
        const cats = ['weapons', 'shields', 'engines', 'extra', 'ammo', 'spheres', 'resources'];
        for (const c of cats) {
            if (visibilityGuard.isItemConfigHidden(serverConfig, c, iid)) return true;
        }
    }
    return false;
}

/**
 * Envía una invitación de comercio validando mismo sector, distancia máxima en píxeles,
 * disponibilidad y estado de combate.
 */
function sendTradeInvite(socket, io, state, targetSocketId) {
    const p1 = state.players[socket.id];
    const p2 = state.players[targetSocketId];

    if (!p1 || !p2) {
        return { ok: false, reason: 'not_found' };
    }
    if (socket.id === targetSocketId) {
        socket.emit('gameNotification', { msg: 'No podés invitarte a comerciar a vos mismo.', type: 'error' });
        return { ok: false, reason: 'self' };
    }
    if (p1.isDead || p2.isDead || p1.isExtracting || p2.isExtracting) {
        socket.emit('gameNotification', { msg: 'NO SE PUEDE COMERCIAR EN ESTE ESTADO', type: 'error' });
        return { ok: false, reason: 'invalid_state' };
    }
    if (!isSameZone(p1.zone, p2.zone)) {
        socket.emit('gameNotification', { msg: 'DEBÉS ESTAR EN EL MISMO SECTOR PARA COMERCIAR', type: 'error' });
        return { ok: false, reason: 'different_zone' };
    }

    const dist = Math.hypot(p1.x - p2.x, p1.y - p2.y);
    if (dist > TRADE_MAX_DISTANCE_PX) {
        socket.emit('gameNotification', { msg: `DEMASIADO LEJOS PARA COMERCIAR (máx. ${TRADE_MAX_DISTANCE_PX} px)`, type: 'error' });
        return { ok: false, reason: 'too_far' };
    }

    if (p1.inTrade || p2.inTrade) {
        socket.emit('gameNotification', { msg: 'JUGADOR OCUPADO', type: 'error' });
        return { ok: false, reason: 'busy' };
    }

    const lock1 = checkCombatLock(p1);
    if (lock1.locked) {
        socket.emit('gameNotification', { msg: `ESTÁS EN COMBATE (${lock1.remaining}s)`, type: 'error' });
        return { ok: false, reason: 'combat' };
    }
    const lock2 = checkCombatLock(p2);
    if (lock2.locked) {
        socket.emit('gameNotification', { msg: `${p2.user.toUpperCase()} ESTÁ EN COMBATE`, type: 'error' });
        return { ok: false, reason: 'target_combat' };
    }

    registerTradeInvite(socket.id, targetSocketId);
    console.log(`[TRADE] ${p1.user} invitó a ${p2.user}`);
    io.to(targetSocketId).emit('tradeInvitationReceived', {
        fromId: socket.id,
        fromName: p1.user
    });
    socket.emit('gameNotification', { msg: `INVITACIÓN ENVIADA A ${p2.user.toUpperCase()}`, type: 'info' });
    return { ok: true };
}

/**
 * v300.001: SISTEMA DE COMERCIO (TRADE) SEGURO
 * Gestiona intercambios directos entre jugadores.
 */

const activeTrades = {}; // Almacena el estado de los trades en curso: { tradeId: { p1, p2, items1, items2, ready1, ready2 } }

function cancelTradeById(tradeId, io, state, reason = "COMERCIO CANCELADO") {
    const trade = activeTrades[tradeId];
    if (!trade) return;

    [trade.p1, trade.p2].forEach(sid => {
        if (state.players[sid]) {
            state.players[sid].inTrade = null;
            io.to(sid).emit('tradeCancelled', { reason });
        }
    });

    delete activeTrades[tradeId];
}

function cancelPlayerTrade(socketId, io, state, reason = "COMERCIO CANCELADO") {
    pendingTradeInvites.delete(socketId);
    const p = state.players[socketId];
    if (p && p.inTrade) {
        cancelTradeById(p.inTrade, io, state, reason);
    }
    // También revisar si quedó alguna referencia en activeTrades
    for (const [tid, tr] of Object.entries(activeTrades)) {
        if (tr.p1 === socketId || tr.p2 === socketId) {
            cancelTradeById(tid, io, state, reason);
        }
    }
}

function registerTradeHandlers(socket, io, state) {

    // 1. SOLICITAR TRADE
    socket.on('tradeInvite', (targetSocketId) => {
        sendTradeInvite(socket, io, state, targetSocketId);
    });

    // 2. ACEPTAR INVITACIÓN
    socket.on('tradeAcceptInvite', (fromSocketId) => {
        if (typeof fromSocketId !== 'string' || !fromSocketId) return;
        // SEGURIDAD: Exigir que exista una invitación real y vigente
        if (!consumeTradeInvite(fromSocketId, socket.id)) {
            return socket.emit('gameNotification', { msg: 'LA INVITACIÓN DE COMERCIO NO EXISTE O EXPIRÓ', type: 'error' });
        }

        const p1 = state.players[fromSocketId];
        const p2 = state.players[socket.id];

        if (!p1 || !p2 || p1.inTrade || p2.inTrade) return;
        if (p1.isDead || p2.isDead || p1.isExtracting || p2.isExtracting) return;
        if (!isSameZone(p1.zone, p2.zone) || Math.hypot(p1.x - p2.x, p1.y - p2.y) > TRADE_MAX_DISTANCE_PX) {
            return socket.emit('gameNotification', { msg: `DEMASIADO LEJOS PARA COMERCIAR (máx. ${TRADE_MAX_DISTANCE_PX} px)`, type: 'error' });
        }

        // v300.002: BLOQUEO DE COMBATE (Ambos)
        const lock1 = checkCombatLock(p1);
        const lock2 = checkCombatLock(p2);
        if (lock1.locked || lock2.locked) {
            return socket.emit('gameNotification', { msg: "NO SE PUEDE COMERCIAR EN COMBATE", type: "error" });
        }

        const tradeId = `trade_${Date.now()}_${socket.id}`;
        activeTrades[tradeId] = {
            p1: fromSocketId,
            p2: socket.id,
            items1: [],
            items2: [],
            ready1: false,
            ready2: false,
            locked: false // Para evitar race conditions al procesar el final
        };

        p1.inTrade = tradeId;
        p2.inTrade = tradeId;

        io.to(fromSocketId).emit('tradeStarted', { tradeId, partnerName: p2.user, partnerId: socket.id });
        io.to(socket.id).emit('tradeStarted', { tradeId, partnerName: p1.user, partnerId: fromSocketId });
        
        console.log(`[TRADE] Sesión iniciada: ${tradeId} entre ${p1.user} y ${p2.user}`);

    });

    // 3. CANCELAR TRADE
    const cancelTrade = (tradeId, reason = "COMERCIO CANCELADO") => {
        cancelTradeById(tradeId, io, state, reason);
    };

    socket.on('tradeCancel', () => {
        const p = state.players[socket.id];
        if (p && p.inTrade) cancelTrade(p.inTrade);
    });

    // 4. ACTUALIZAR ITEMS EN LA MESA
    socket.on('tradeUpdateItems', (items) => {
        const p = state.players[socket.id];
        if (!p || !p.inTrade || !Array.isArray(items)) return;

        const tradeId = p.inTrade;
        const trade = activeTrades[tradeId];
        if (!trade || trade.locked) return;

        // Deduplicar IDs y limitar tamaño de oferta
        const uniqueIds = Array.from(new Set(items.filter(id => typeof id === 'string' && id.trim()).slice(0, 30)));
        const userRam = getPlayerRAMAdapter(p);

        // Validar contra RAM actual y filtrar ítems soulbound/hidden
        const validIds = [];
        const fullItems = [];
        for (const instId of uniqueIds) {
            const found = findItemAnywhere(userRam, instId);
            if (!found) continue;
            if (isItemTradeBlocked(found, state.SERVER_CONFIG) && !p.isAdmin) {
                socket.emit('gameNotification', { msg: `El ítem "${found.name || found.id}" no es comerciable.`, type: 'warning' });
                continue;
            }
            validIds.push(instId);
            fullItems.push(found);
        }

        // Resetear "Ready" si alguien cambia algo
        trade.ready1 = false;
        trade.ready2 = false;

        if (trade.p1 === socket.id) {
            trade.items1 = validIds;
        } else {
            trade.items2 = validIds;
        }

        console.log(`[TRADE-SYNC] ${p.user} actualizó oferta: ${validIds.length} items.`);

        // Sincronizar con el otro jugador
        const partnerId = (trade.p1 === socket.id) ? trade.p2 : trade.p1;
        io.to(partnerId).emit('tradePartnerUpdate', { items: fullItems, partnerReady: false });
        socket.emit('tradePartnerUpdate', { partnerReady: false });
    });

    // 5. CONFIRMAR (READY)
    socket.on('tradeConfirm', (isReady) => {
        const p = state.players[socket.id];
        if (!p || !p.inTrade) return;

        const tradeId = p.inTrade;
        const trade = activeTrades[tradeId];
        if (!trade || trade.locked) return;

        if (trade.p1 === socket.id) trade.ready1 = !!isReady;
        else trade.ready2 = !!isReady;

        const partnerId = (trade.p1 === socket.id) ? trade.p2 : trade.p1;
        io.to(partnerId).emit('tradePartnerReady', !!isReady);

        // Si AMBOS están listos, intentar ejecutar
        if (trade.ready1 && trade.ready2) {
            executeTrade(tradeId, io, state);
        }
    });

    // Sincronía de inventario gestionada centralmente en server.js para paridad con Hangar.

}

async function executeTrade(tradeId, io, state) {
    const trade = activeTrades[tradeId];
    if (!trade || trade.locked) return;
    trade.locked = true;

    const p1 = state.players[trade.p1];
    const p2 = state.players[trade.p2];
    if (!p1 || !p2 || p1.isDead || p2.isDead || p1.isExtracting || p2.isExtracting || p1.isProcessingInventory || p2.isProcessingInventory) {
        cancelTradeById(tradeId, io, state, 'COMERCIO CANCELADO POR ESTADO INVÁLIDO');
        return;
    }

    p1.isProcessingInventory = true;
    p2.isProcessingInventory = true;
    try {
        const user1 = getPlayerRAMAdapter(p1);
        const user2 = getPlayerRAMAdapter(p2);
        if (!user1 || !user2) throw new Error("USUARIO NO ENCONTRADO EN MEMORIA");

        // Deduplicar y validar existencia + comerciabilidad de todos los ítems
        const items1Ids = Array.from(new Set(trade.items1 || []));
        const items2Ids = Array.from(new Set(trade.items2 || []));

        const validateItems = (user, playerObj, itemInstances) => {
            return itemInstances.every(instId => {
                const it = findItemAnywhere(user, instId);
                if (!it) return false;
                if (isItemTradeBlocked(it, state.SERVER_CONFIG) && !playerObj.isAdmin) return false;
                return true;
            });
        };

        if (!validateItems(user1, p1, items1Ids) || !validateItems(user2, p2, items2Ids)) {
            throw new Error("ÍTEMS NO ENCONTRADOS O NO COMERCIABLES");
        }

        // Validar espacio en inventario de ambos receptores antes de extraer nada
        const maxSlots1 = user1.gameData.inventoryMaxSlots || state.SERVER_CONFIG?.inventoryConfig?.defaultMaxSlots || 30;
        const maxSlots2 = user2.gameData.inventoryMaxSlots || state.SERVER_CONFIG?.inventoryConfig?.defaultMaxSlots || 30;
        const inv1Removed = items1Ids.filter(id => user1.gameData.inventory.some(it => it.instanceId === id)).length;
        const inv2Removed = items2Ids.filter(id => user2.gameData.inventory.some(it => it.instanceId === id)).length;
        if ((user1.gameData.inventory.length - inv1Removed + items2Ids.length) > maxSlots1) {
            cancelTradeById(tradeId, io, state, `INVENTARIO DE ${p1.user.toUpperCase()} LLENO`);
            return;
        }
        if ((user2.gameData.inventory.length - inv2Removed + items1Ids.length) > maxSlots2) {
            cancelTradeById(tradeId, io, state, `INVENTARIO DE ${p2.user.toUpperCase()} LLENO`);
            return;
        }

        // PROCESAR INTERCAMBIO
        const itemsFrom1 = [];
        items1Ids.forEach(instId => {
            const item = extractItemAnywhere(user1, instId);
            if (item) itemsFrom1.push(item);
        });

        const itemsFrom2 = [];
        items2Ids.forEach(instId => {
            const item = extractItemAnywhere(user2, instId);
            if (item) itemsFrom2.push(item);
        });

        // Entregar
        user1.gameData.inventory.push(...itemsFrom2);
        user2.gameData.inventory.push(...itemsFrom1);

        user1.markModified('gameData.inventory');
        user2.markModified('gameData.inventory');

        // Recalcular stats en RAM por si alguno entregó un ítem que tenía equipado
        p1.inventory = user1.gameData.inventory;
        p2.inventory = user2.gameData.inventory;
        p1.equipped = user1.gameData.equipped;
        p2.equipped = user2.gameData.equipped;
        calculateFinalStats(p1, state.SERVER_CONFIG);
        calculateFinalStats(p2, state.SERVER_CONFIG);

        await user1.save();
        await user2.save();

        // Informar éxito con datos sanitizados de visibilidad
        [trade.p1, trade.p2].forEach(sid => {
            const u = sid === trade.p1 ? user1 : user2;
            const p = state.players[sid];
            p.inTrade = null;
            
            const eByShipObj = {};
            if (u.gameData.equippedByShip instanceof Map) u.gameData.equippedByShip.forEach((v, k) => { eByShipObj[k] = v; });
            else Object.assign(eByShipObj, u.gameData.equippedByShip);

            const sanitizedGD = visibilityGuard.sanitizeGameDataForClient(
                JSON.parse(JSON.stringify(u.gameData)),
                state.SERVER_CONFIG
            );

            io.to(sid).emit('tradeSuccess', {
                msg: "¡COMERCIO COMPLETADO CON ÉXITO!",
                inventoryData: {
                    player: { ...sanitizedGD, equippedByShip: eByShipObj, inventoryByCategory: getCategorizedInventory(sanitizedGD.inventory) }
                }
            });
            io.to(`zone_${p.zone}`).emit('playerStatSync', {
                id: sid,
                hp: Math.ceil(p.hp),
                shield: Math.ceil(p.shield),
                maxHp: p.maxHp,
                maxShield: p.maxShield,
                speed: p.speed
            });
        });

        delete activeTrades[tradeId];
        console.log(`[TRADE] Éxito: ${tradeId}`);

    } catch (e) {
        console.error("[TRADE EXECUTE ERROR]", e);
        cancelTradeById(tradeId, io, state, "ERROR CRÍTICO EN EL PROCESO");
    } finally {
        if (state.players[trade.p1]) state.players[trade.p1].isProcessingInventory = false;
        if (state.players[trade.p2]) state.players[trade.p2].isProcessingInventory = false;
    }
}

function findItemAnywhere(user, instId) {
    if (!user || !user.gameData) return null;
    
    // 1. Buscar en inventario
    const invItem = user.gameData.inventory.find(it => it.instanceId === instId);
    if (invItem) return invItem;

    // 2. Buscar en equipamiento compartido
    if (user.gameData.equipped) {
        for (const cat of ['w', 's', 'e', 'x']) {
            if (Array.isArray(user.gameData.equipped[cat])) {
                const found = user.gameData.equipped[cat].find(it => it.instanceId === instId);
                if (found) return found;
            }
        }
    }
    
    // 3. Buscar en naves (equippedByShip) por compatibilidad
    if (user.gameData.equippedByShip) {
        const ebs = user.gameData.equippedByShip;
        const ships = (ebs instanceof Map) ? Array.from(ebs.values()) : Object.values(ebs);
        for (const shipEq of ships) {
            for (const cat in shipEq) {
                if (Array.isArray(shipEq[cat])) {
                    const found = shipEq[cat].find(it => it.instanceId === instId);
                    if (found) return found;
                }
            }
        }
    }
    return null;
}

function extractItemAnywhere(user, instId) {
    // Buscar en inventario y sacarlo
    const idx = user.gameData.inventory.findIndex(it => it.instanceId === instId);
    if (idx !== -1) return user.gameData.inventory.splice(idx, 1)[0];

    // Buscar en equipamiento compartido
    if (user.gameData.equipped) {
        for (const cat of ['w', 's', 'e', 'x']) {
            if (Array.isArray(user.gameData.equipped[cat])) {
                const eidx = user.gameData.equipped[cat].findIndex(it => it.instanceId === instId);
                if (eidx !== -1) {
                    const item = user.gameData.equipped[cat].splice(eidx, 1)[0];
                    user.markModified('gameData.equipped');
                    // Sincronizar en equippedByShip si existe
                    if (user.gameData.equippedByShip) {
                        const curKey = String(user.gameData.currentShipId || 1);
                        const ebs = user.gameData.equippedByShip;
                        const shipEq = (ebs instanceof Map) ? ebs.get(curKey) : ebs[curKey];
                        if (shipEq && Array.isArray(shipEq[cat])) {
                            shipEq[cat] = shipEq[cat].filter(it => it.instanceId !== instId);
                            user.markModified('gameData.equippedByShip');
                        }
                    }
                    return item;
                }
            }
        }
    }
    
    // Si no está en inventario ni en equipped, buscar en equippedByShip y sacarlo de ahí
    if (user.gameData.equippedByShip) {
        const ebs = user.gameData.equippedByShip;
        const keys = (ebs instanceof Map) ? Array.from(ebs.keys()) : Object.keys(ebs);
        for (const k of keys) {
            const shipEq = (ebs instanceof Map) ? ebs.get(k) : ebs[k];
            for (const cat in shipEq) {
                if (Array.isArray(shipEq[cat])) {
                    const sidx = shipEq[cat].findIndex(it => it.instanceId === instId);
                    if (sidx !== -1) {
                        const item = shipEq[cat].splice(sidx, 1)[0];
                        user.markModified('gameData.equippedByShip');
                        
                        // v313.0: Limpiar también del equipamiento plano de la nave activa si coincide
                        if (String(k) === String(user.gameData.currentShipId)) {
                            if (user.gameData.equipped && user.gameData.equipped[cat]) {
                                user.gameData.equipped[cat] = user.gameData.equipped[cat].filter(it => it.instanceId !== instId);
                                user.markModified('gameData.equipped');
                            }
                        }
                        
                        return item;
                    }
                }
            }
        }
    }
    return null;
}

function unequipFromAllShips(user, instId) {
    // 1. Limpiar de nave activa
    const eq = user.gameData.equipped;
    if (eq) {
        Object.keys(eq).forEach(cat => {
            if (Array.isArray(eq[cat])) {
                user.gameData.equipped[cat] = eq[cat].filter(it => it.instanceId !== instId);
            }
        });
    }

    // 2. Limpiar de equippedByShip (Mapa o Objeto)
    if (user.gameData.equippedByShip) {
        if (typeof user.gameData.equippedByShip.get === 'function') {
            user.gameData.equippedByShip.forEach((shipEq, shipId) => {
                Object.keys(shipEq).forEach(cat => {
                    if (Array.isArray(shipEq[cat])) {
                        shipEq[cat] = shipEq[cat].filter(it => it.instanceId !== instId);
                    }
                });
            });
        } else {
            Object.keys(user.gameData.equippedByShip).forEach(shipId => {
                const shipEq = user.gameData.equippedByShip[shipId];
                Object.keys(shipEq).forEach(cat => {
                    if (Array.isArray(shipEq[cat])) {
                        shipEq[cat] = shipEq[cat].filter(it => it.instanceId !== instId);
                    }
                });
            });
        }
    }
    user.markModified('gameData.equipped');
    user.markModified('gameData.equippedByShip');
}

module.exports = { registerTradeHandlers, sendTradeInvite, cancelPlayerTrade };
