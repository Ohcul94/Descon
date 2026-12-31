const User = require('../models/User');
const { getPlayerRAMAdapter } = require('../utils/ramAdapter'); // v6.02
const { calculateFinalStats } = require('./statCalculator'); // v266.135: Recalcular al equipar
const { getMasterItemConfig: getMasterItemConfigFull, getSkillMasterConfig, checkRequirements, normalizeSphereColor, sphereColorFromSkillType, validatePlayerSkillRequirements } = require('./equipRequirements'); // v400.0: Requisitos de equipamiento
const visibilityGuard = require('./visibilityGuard'); // v620.0: Ojito de visibilidad de ítems
const security = require('../utils/security'); // v6.03 - Centralización de Admin
const { resolveShipModel, getPlayerEffectiveSlots, canInstallSlotExpander, normalizeSlotLimits, getBaseShip, syncEquippedToRoleSlots } = require('../utils/shipUtils');
const { isSafeZone, checkCombatLock: checkCombatLockBase } = require('../utils/zoneUtils');
const { sanitizeBasicAttackSelection } = require('./basicAttackConfig');

/**
 * v262.450: HELPER DE CATEGORIZACIÓN ESTÁNDAR (Minúsculas para Godot)
 */
function getCategorizedInventory(inventory) {
    const categories = { weapons: [], modules: [], resources: [], others: [] };
    if (!inventory || !Array.isArray(inventory)) return categories;

    inventory.forEach(item => {
        const id = (item.id || "").toLowerCase();
        
        if (id.startsWith('las') || id.startsWith('w')) {
            item.type = "weapon"; 
            categories.weapons.push(item);
        } else if (id.startsWith('esfera_') || id.startsWith('sphere_') || id.startsWith('exp_slot_') || !!item.grantSlot) {
            // v760.0+: Esferas crafteadas y expansores de ranuras = consumibles instalables (no son motores aunque empiecen con 'e')
            item.type = "consumible";
            categories.others.push(item);
        } else if (id.startsWith('sh') || id.startsWith('s')) {
            item.type = "shield";
            categories.modules.push(item);
        } else if (id.startsWith('en') || id.startsWith('e')) {
            item.type = "engine";
            categories.modules.push(item);
        } else if (id.startsWith('mat_') || (item.type && item.type.toLowerCase() === 'resource')) {
            item.type = "resource";
            categories.resources.push(item);
        } else {
            if (!item.type) item.type = "utility";
            item.type = item.type.toLowerCase();
            categories.others.push(item);
        }
    });
    return categories;
}

function getMasterItemConfig(itemId, serverConfig) {
    const id = (itemId || "").toLowerCase();
    if (id.startsWith('mat_')) {
        return (serverConfig.shopItems?.resources || []).find(r => r.id === itemId);
    }
    if (id.startsWith('recipe_')) {
        return (serverConfig.craftingRecipes || []).find(r => r.id === itemId);
    }
    const allShopItems = [
        ...(serverConfig.shopItems?.weapons || []),
        ...(serverConfig.shopItems?.shields || []),
        ...(serverConfig.shopItems?.engines || []),
        ...(serverConfig.shopItems?.extra || []),
        ...(serverConfig.shopItems?.extras || []),
        ...(serverConfig.shopItems?.spheres || []),
        ...(serverConfig.shopItems?.slotExpanders || []),
        ...(serverConfig.shopItems?.resources || [])
    ];
    let found = allShopItems.find(item => item.id === itemId);
    if (found) return found;
    
    return (serverConfig.craftingRecipes || []).find(r => r.id === itemId);
}

function addItemToInventory(user, itemData, serverConfig, quantity = 1) {
    const master = getMasterItemConfig(itemData.id, serverConfig);
    const maxStack = master ? parseInt(master.maxStack) || 1 : 1;
    // v500.0: Propagación del flag soulbound desde el config maestro (Mercado)
    const soulbound = master ? master.soulbound === true : itemData.soulbound === true;
    
    if (maxStack > 1) {
        let remainingToAdd = quantity;
        for (let i = 0; i < user.gameData.inventory.length; i++) {
            const currentItem = user.gameData.inventory[i];
            if (currentItem.id === itemData.id) {
                const currentAmount = parseInt(currentItem.amount) || 1;
                if (currentAmount < maxStack) {
                    const spaceInStack = maxStack - currentAmount;
                    const toAdd = Math.min(spaceInStack, remainingToAdd);
                    currentItem.amount = currentAmount + toAdd;
                    remainingToAdd -= toAdd;
                    if (remainingToAdd <= 0) break;
                }
            }
        }
        
        while (remainingToAdd > 0) {
            const maxSlots = user.gameData.inventoryMaxSlots || serverConfig.inventoryConfig?.defaultMaxSlots || 30;
            if (user.gameData.inventory.length >= maxSlots) {
                return remainingToAdd;
            }
            
            const toAdd = Math.min(maxStack, remainingToAdd);
            user.gameData.inventory.push({
                ...JSON.parse(JSON.stringify(itemData)),
                instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                amount: toAdd,
                soulbound: soulbound
            });
            remainingToAdd -= toAdd;
        }
        return 0;
    } else {
        let remainingToAdd = quantity;
        while (remainingToAdd > 0) {
            const maxSlots = user.gameData.inventoryMaxSlots || serverConfig.inventoryConfig?.defaultMaxSlots || 30;
            if (user.gameData.inventory.length >= maxSlots) {
                return remainingToAdd;
            }
            user.gameData.inventory.push({
                ...JSON.parse(JSON.stringify(itemData)),
                instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                amount: 1,
                soulbound: soulbound
            });
            remainingToAdd--;
        }
        return 0;
    }
}

function getShipEquip(user, shipKey) {
    if (!user.gameData.equippedByShip) return { w: [], s: [], e: [], x: [] };
    let data = null;
    if (typeof user.gameData.equippedByShip.get === 'function') {
        data = user.gameData.equippedByShip.get(shipKey);
    } else {
        data = user.gameData.equippedByShip[shipKey];
    }
    return data || { w: [], s: [], e: [], x: [] };
}

let latestServerConfig = null;

// v262.700: Helper Global de Validación de Combate (configurable en AdminDash: Zona Segura vs Otras Zonas)
function checkCombatLock(p, serverConfig) {
    const cfg = serverConfig || latestServerConfig || global.__SERVER_CONFIG__;
    return checkCombatLockBase(p, cfg);
}

// v760.0: Etiqueta del tipo de habilidad permitido por color de esfera instalada
function sphereColorTypeLabel(color) {
    const c = String(color || '').toLowerCase();
    if (c === 'roja') return 'ATAQUE';
    if (c === 'azul') return 'DEFENSA';
    if (c === 'verde') return 'CURACIÓN';
    return 'UTILIDAD / MOVIMIENTO';
}

// v760.0: Definiciones de ítems de esfera para instalación/retirada
function sphereItemDef(color) {
    const c = String(color || '').toLowerCase();
    const defs = {
        'roja':     { id: 'esfera_roja',     name: 'Esfera Roja',     color: '#7d3531', icon: 'res://assets/Esferas/EsferaRoja1.png' },
        'azul':     { id: 'esfera_azul',     name: 'Esfera Azul',     color: '#389c99', icon: 'res://assets/Esferas/EsferaAzul1.png' },
        'verde':    { id: 'esfera_verde',    name: 'Esfera Verde',    color: '#4f902c', icon: 'res://assets/Esferas/EsferaVerde1.png' },
        'amarilla': { id: 'esfera_amarilla', name: 'Esfera Amarilla', color: '#e5fb3c', icon: 'res://assets/Esferas/EsferaAmarilla1.png' }
    };
    return defs[c] || null;
}

function sendInventoryData(socket, user, config) {
    if (!user) return;
    const eByShipObj = {};
    if (user.gameData.equippedByShip instanceof Map) {
        user.gameData.equippedByShip.forEach((v, k) => { eByShipObj[k] = v; });
    } else {
        Object.assign(eByShipObj, user.gameData.equippedByShip || {});
    }
    // Equipamiento compartido entre todas las skins de nave
    const sharedEquip = user.gameData.equipped || { w: [], s: [], e: [], x: [] };
    (user.gameData.ownedShips || [1]).forEach(sid => {
        eByShipObj[String(sid)] = JSON.parse(JSON.stringify(sharedEquip));
    });
    const isAdmin = security.isAdminSocket(socket);
    const sanitized = isAdmin ? {
        ...JSON.parse(JSON.stringify(user.gameData)),
        equipped: JSON.parse(JSON.stringify(sharedEquip)),
        equippedByShip: eByShipObj
    } : visibilityGuard.sanitizeGameDataForClient({
        ...JSON.parse(JSON.stringify(user.gameData)),
        equipped: JSON.parse(JSON.stringify(sharedEquip)),
        equippedByShip: eByShipObj
    }, config || global.__SERVER_CONFIG__);
    socket.emit('inventoryData', {
        player: { 
            ...sanitized, 
            inventoryByCategory: getCategorizedInventory(sanitized.inventory || []) 
        }
    });
}


function registerInventoryHandlers(socket, io, state) {
    global.__SERVER_CONFIG__ = state.SERVER_CONFIG; // v620.0: Config global para sanitización en sendInventoryData
    if (state && state.SERVER_CONFIG) latestServerConfig = state.SERVER_CONFIG;

    // CONSULTA DE EQUIPAMIENTO COMPARTIDO (cualquier skin usa el equipamiento del piloto)
    socket.on('getShipEquip', async (shipId) => {
        if (!socket.dbUser) return;
        try {
            const user = getPlayerRAMAdapter(state.players[socket.id]);
            if (!user) return;

            const targetId = parseInt(shipId) || (user.gameData.currentShipId || 1);
            let equip = user.gameData.equipped || { w: [], s: [], e: [], x: [] };

            const isAdmin = security.isAdminSocket(socket);
            if (!isAdmin) {
                equip = visibilityGuard.sanitizeEquipForClient(equip, state.SERVER_CONFIG);
            }
            socket.emit('shipEquipData', { shipId: targetId, equip });
        } catch (e) { console.error('[SHIP-EQUIP ERROR]', e); }
    });

    // INSPECCIÓN DE JUGADOR (Equipamiento y Habilidades)
    socket.on('inspectPlayer', async (data) => {
        if (!socket.dbUser) return;
        try {
            const searchName = typeof data === 'string' ? data : (data.username || data.name || '');
            const searchId = typeof data === 'object' ? (data.id || data.socketId || '') : '';
            if (!searchName && !searchId) return;

            let targetPlayer = null;
            let targetSocketId = null;

            // 1. Búsqueda directa por Socket ID si existe
            if (searchId && state.players[searchId]) {
                targetPlayer = state.players[searchId];
                targetSocketId = String(searchId);
            }

            // 2. Búsqueda en los jugadores conectados (RAM)
            if (!targetPlayer) {
                const searchLower = String(searchName || searchId).toLowerCase();
                for (const [sId, p] of Object.entries(state.players)) {
                    if (sId === String(searchId) || sId === String(searchName) ||
                        (p.socketId && (p.socketId === String(searchId) || p.socketId === String(searchName))) ||
                        (p.user && (p.user.toLowerCase() === searchLower || String(p.user).toLowerCase() === String(searchName).toLowerCase())) ||
                        (p.username && (p.username.toLowerCase() === searchLower || String(p.username).toLowerCase() === String(searchName).toLowerCase())) ||
                        (p.id && (String(p.id) === String(searchId) || String(p.id) === String(searchName))) ||
                        (p.dbId && (String(p.dbId) === String(searchId) || String(p.dbId) === String(searchName)))) {
                        targetPlayer = p;
                        targetSocketId = sId;
                        break;
                    }
                }
            }

            if (!targetPlayer) {
                socket.emit('playerInspectData', { success: false, msg: 'Jugador no encontrado o fuera de línea' });
                return;
            }

            const isAdmin = security.isAdminSocket(socket);
            const requester = state.players[socket.id];
            // SEGURIDAD: Solo permitir inspeccionar jugadores en el mismo sector (salvo admins o a sí mismo)
            if (!isAdmin && requester && targetSocketId !== socket.id && String(requester.zone) !== String(targetPlayer.zone)) {
                socket.emit('playerInspectData', { success: false, msg: 'El piloto debe estar en tu mismo sector para inspeccionarlo' });
                return;
            }

            const targetUser = getPlayerRAMAdapter(targetPlayer);
            if (!targetUser) {
                socket.emit('playerInspectData', { success: false, msg: 'Error al obtener datos del jugador' });
                return;
            }

            // Obtener nave activa del objetivo
            const targetShipId = Number(targetPlayer.currentShipId || targetUser.gameData.currentShipId || targetPlayer.type || 1);
            const shipKey = String(targetShipId);

            // Obtener el equipamiento compartido del objetivo
            let rawEquip = targetUser.gameData.equipped || targetPlayer.equipped;
            if (!rawEquip || (!rawEquip.w?.length && !rawEquip.s?.length && !rawEquip.e?.length && !rawEquip.x?.length)) {
                rawEquip = getShipEquip(targetUser, shipKey);
            }
            if (!rawEquip) {
                rawEquip = { w: [], s: [], e: [], x: [] };
            }

            let equip = rawEquip;
            if (!isAdmin) {
                equip = visibilityGuard.sanitizeEquipForClient(rawEquip, state.SERVER_CONFIG);
            }

            // Extraer habilidades equipadas en las esferas del piloto objetivo
            const rawSpheres = Array.isArray(targetPlayer.spheres) ? targetPlayer.spheres : (targetUser.gameData.spheres || []);
            const skillsList = [];
            for (const slot of rawSpheres) {
                if (slot && slot.equipped) {
                    skillsList.push(slot.equipped);
                }
            }

            const model = resolveShipModel(targetShipId, state.SERVER_CONFIG);
            const effectiveSlots = getPlayerEffectiveSlots(targetUser, state.SERVER_CONFIG);
            const rawBasic = (targetPlayer && targetPlayer.basicAttack) ? targetPlayer.basicAttack : (targetUser.gameData.basicAttack || {});
            const cleanBasic = sanitizeBasicAttackSelection(rawBasic, state.SERVER_CONFIG);

            const hpVal = (targetPlayer.hp !== undefined && targetPlayer.hp !== null) ? targetPlayer.hp : (targetUser.gameData.hp ?? model?.hp ?? 1000);
            const maxHpVal = (targetPlayer.maxHp !== undefined && targetPlayer.maxHp !== null) ? targetPlayer.maxHp : (targetUser.gameData.maxHp ?? model?.hp ?? 1000);
            const shieldVal = (targetPlayer.shield !== undefined && targetPlayer.shield !== null) ? targetPlayer.shield : (targetUser.gameData.shield ?? model?.shield ?? 500);
            const maxShieldVal = (targetPlayer.maxShield !== undefined && targetPlayer.maxShield !== null) ? targetPlayer.maxShield : (targetUser.gameData.maxShield ?? model?.shield ?? 500);

            socket.emit('playerInspectData', {
                success: true,
                username: targetPlayer.user || targetUser.username || searchName,
                clanTag: targetPlayer.clanTag || '',
                currentShipId: targetShipId,
                shipName: model ? model.name : `Nave #${targetShipId}`,
                shipSlots: effectiveSlots,
                level: targetPlayer.level || targetUser.gameData.level || 1,
                hp: hpVal,
                maxHp: maxHpVal,
                shield: shieldVal,
                maxShield: maxShieldVal,
                equipped: equip,
                skills: skillsList,
                basicAttack: cleanBasic
            });
        } catch (e) {
            console.error('[INSPECT-PLAYER ERROR]', e);
            socket.emit('playerInspectData', { success: false, msg: 'Error al inspeccionar jugador' });
        }
    });

    // COMPRA DE ÍTEMS (100% Autoritativa + Anti-Race + Validación de Moneda/Precio/Requisitos)
    socket.on('buyItem', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        if (!data || typeof data !== 'object') return;
        const p = state.players[socket.id];

        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }
        if (p.isDead) {
            return socket.emit('gameNotification', { msg: 'TIENDA BLOQUEADA: No puedes comprar estando destruido.', type: 'error' });
        }
        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'TIENDA BLOQUEADA: No puedes comprar durante una Raid.', type: 'error' });
        }

        const ALLOWED_BUY_CATEGORIES = new Set([
            'weapons', 'shields', 'engines', 'extra', 'extras',
            'spheres', 'slotExpanders', 'resources', 'ammo', 'ships', 'ship'
        ]);

        p.isProcessingInventory = true;
        try {
            const category = typeof data.category === 'string' ? data.category.trim() : '';
            const itemId = data.itemId;
            const currency = typeof data.currency === 'string' ? data.currency.trim().toLowerCase() : '';

            if (!ALLOWED_BUY_CATEGORIES.has(category)) {
                return socket.emit('authError', 'CATEGORÍA NO VÁLIDA');
            }
            if (currency !== 'hubs' && currency !== 'ohcu') {
                return socket.emit('authError', 'MONEDA NO VALIDA');
            }
            if (itemId === undefined || itemId === null || (typeof itemId !== 'string' && typeof itemId !== 'number')) {
                return socket.emit('authError', 'ITEM NO ENCONTRADO');
            }

            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            let itemConfig = null;
            let foundAmmoType = null;
            const isShip = category === 'ships' || category === 'ship';

            if (category === 'ammo') {
                const ammoCatalog = state.SERVER_CONFIG?.shopItems?.ammo || {};
                for (const type of Object.keys(ammoCatalog)) {
                    const list = ammoCatalog[type];
                    if (!Array.isArray(list)) continue;
                    const found = list.find(i => i && String(i.id) === String(itemId));
                    if (found) {
                        itemConfig = found;
                        foundAmmoType = type;
                        break;
                    }
                }
            } else if (isShip) {
                const targetShipId = parseInt(itemId, 10);
                if (!Number.isFinite(targetShipId)) {
                    return socket.emit('authError', 'ITEM NO ENCONTRADO');
                }
                itemConfig = (state.SERVER_CONFIG?.shipModels || []).find(s => s && Number(s.id) === targetShipId);
            } else {
                const catList = state.SERVER_CONFIG?.shopItems?.[category];
                if (Array.isArray(catList)) {
                    itemConfig = catList.find(i => i && String(i.id) === String(itemId));
                }
            }

            if (!itemConfig) {
                return socket.emit('authError', 'ITEM NO ENCONTRADO');
            }

            // v620.0: Ojito de visibilidad — ítems hidden son incomprables incluso por cliente hackeado
            const isAdmin = security.isAdminSocket(socket);
            if (itemConfig.hidden && !isAdmin) {
                return socket.emit('authError', 'ITEM NO ENCONTRADO');
            }
            if (itemConfig.inShop === false && !isAdmin) {
                return socket.emit('authError', 'ITEM NO DISPONIBLE EN TIENDA');
            }

            // Validación autoritativa de requisitos de desbloqueo/nivel/misión si aplica
            if (!isAdmin && Array.isArray(itemConfig.requirements) && itemConfig.requirements.length > 0) {
                const reqCheck = checkRequirements(p, itemConfig.requirements, state.SERVER_CONFIG);
                if (!reqCheck.ok) {
                    return socket.emit('gameNotification', { msg: `COMPRA BLOQUEADA: ${reqCheck.msg}`, type: 'error' });
                }
            }

            if (isShip) {
                const targetShipId = parseInt(itemId, 10);
                if (Array.isArray(user.gameData.ownedShips) && user.gameData.ownedShips.includes(targetShipId)) {
                    return socket.emit('gameNotification', { msg: 'ERROR: Ya posees esta nave.', type: 'error' });
                }
            }

            if (category === 'ammo') {
                if (!foundAmmoType) {
                    return socket.emit('authError', 'ITEM NO ENCONTRADO');
                }
                if (user.gameData.ammo && user.gameData.ammo[foundAmmoType] && (user.gameData.ammo[foundAmmoType][0] || 0) >= 1) {
                    return socket.emit('gameNotification', { msg: 'Ya posees esta munición.', type: 'warning' });
                }
            }

            // Validación autoritativa de precio y moneda (cierra bypass de moneda con precio 0)
            const pricesObj = (itemConfig.prices && typeof itemConfig.prices === 'object') ? itemConfig.prices : {};
            const hubsPrice = Number(pricesObj.hubs) || 0;
            const ohcuPrice = Number(pricesObj.ohcu) || 0;
            const rawPrice = Number(pricesObj[currency]);

            if (!Number.isFinite(rawPrice) || rawPrice < 0) {
                return socket.emit('authError', 'PRECIO INVALIDO');
            }
            if (!isAdmin) {
                if (rawPrice <= 0 && (hubsPrice > 0 || ohcuPrice > 0)) {
                    return socket.emit('gameNotification', {
                        msg: `Este ítem no se puede comprar con ${currency.toUpperCase()}.`,
                        type: 'error'
                    });
                }
                if (hubsPrice <= 0 && ohcuPrice <= 0 && itemConfig.isFree !== true) {
                    return socket.emit('authError', 'ITEM SIN PRECIO CONFIGURADO');
                }
            }

            const totalPrice = Math.round(rawPrice);
            if ((Number(user.gameData[currency]) || 0) < totalPrice) {
                return socket.emit('authError', 'FONDOS INSUFICIENTES');
            }

            user.gameData[currency] -= totalPrice;

            if (isShip) {
                const targetShipId = parseInt(itemId, 10);
                if (!Array.isArray(user.gameData.ownedShips)) user.gameData.ownedShips = [1];
                user.gameData.ownedShips.push(targetShipId);
                user.markModified('gameData.ownedShips');

                if (!user.gameData.equippedByShip) user.gameData.equippedByShip = {};
                let ebs = user.gameData.equippedByShip;

                let hasKey = false;
                if (typeof ebs.get === 'function') {
                    hasKey = ebs.has(String(targetShipId));
                } else {
                    hasKey = !!ebs[String(targetShipId)];
                }

                if (!hasKey) {
                    if (typeof ebs.set === 'function') {
                        ebs.set(String(targetShipId), { w: [], s: [], e: [], x: [] });
                    } else {
                        ebs[String(targetShipId)] = { w: [], s: [], e: [], x: [] };
                    }
                    user.markModified('gameData.equippedByShip');
                }
            } else if (category !== 'ammo') {
                let type = (itemConfig.type || "utility").toLowerCase();
                const id = String(itemConfig.id || '').toLowerCase();
                if (id.startsWith('las') || id.startsWith('w')) type = "weapon";
                else if (id.startsWith('esfera_') || id.startsWith('sphere_') || id.startsWith('exp_slot_') || category === 'spheres' || category === 'slotExpanders' || !!itemConfig.grantSlot) type = "consumible";
                else if (id.startsWith('sh') || id.startsWith('s')) type = "shield";
                else if (id.startsWith('en') || id.startsWith('e')) type = "engine";

                const newItem = {
                    id: itemConfig.id,
                    name: itemConfig.name,
                    type: type,
                    base: itemConfig.base || 0,
                    hpMod: itemConfig.hpMod || 0,
                    hpModType: itemConfig.hpModType || 'percent',
                    speedMod: itemConfig.speedMod || 0,
                    speedModType: itemConfig.speedModType || 'percent',
                    shieldMod: itemConfig.shieldMod || 0,
                    shieldModType: itemConfig.shieldModType || 'percent',
                    dmgMod: itemConfig.dmgMod || 0,
                    dmgModType: itemConfig.dmgModType || 'percent',
                    instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                    rarity: itemConfig.rarity || 0,
                    color: itemConfig.color || "#ffffff",
                    icon: itemConfig.icon || "",
                    sphereColor: itemConfig.sphereColor || "",
                    soulbound: itemConfig.soulbound === true
                };
                if (itemConfig.grantSlot) newItem.grantSlot = String(itemConfig.grantSlot).toLowerCase();

                const remaining = addItemToInventory(user, newItem, state.SERVER_CONFIG, 1);
                if (remaining > 0) {
                    user.gameData[currency] += totalPrice;
                    return socket.emit('gameNotification', { msg: `INVENTARIO LLENO: Desbloquea más slots.`, type: 'error' });
                }
                user.markModified('gameData.inventory');
            } else {
                const ammoType = foundAmmoType;
                if (!user.gameData.ammo) {
                    user.gameData.ammo = {
                        laser: [0],
                        missile: [0],
                        mine: [0],
                        melee: [0],
                        heal: [0],
                        siphon: [0],
                        emp: [0],
                        electron: [0]
                    };
                }
                if (!user.gameData.ammo[ammoType] || !Array.isArray(user.gameData.ammo[ammoType])) user.gameData.ammo[ammoType] = [0];

                user.gameData.ammo[ammoType] = [1];
                user.markModified(`gameData.ammo.${ammoType}`);
                user.markModified('gameData.ammo');
            }

            user.markModified('gameData.hubs');
            user.markModified('gameData.ohcu');
            user.markModified('gameData');

            await user.save();
            socket.dbUser = user;

            // v269.100: Sincronización crítica RAM <-> DB (incluye naves)
            p.ammo = JSON.parse(JSON.stringify(user.gameData.ammo));
            p.hubs = user.gameData.hubs;
            p.ohcu = user.gameData.ohcu;
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));
            if (isShip) {
                p.ownedShips = Array.isArray(user.gameData.ownedShips) ? [...user.gameData.ownedShips] : p.ownedShips;
                p.equippedByShip = user.gameData.equippedByShip;
            }

            sendInventoryData(socket, user);
        } catch (e) {
            console.error('[BUY-ITEM] Error:', e);
        } finally {
            p.isProcessingInventory = false;
        }
    });

    // EQUIPAR ÍTEM
    socket.on('equipItem', async (raw_data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];
        
        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }
        
        if (p.isExtracting) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { msg: 'EQUIPO BLOQUEADO: No puedes modificar tu nave en combate de extracción.', type: 'error' });
        }

        const lock = checkCombatLock(p);
        if (lock.locked) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { 
                msg: `ERROR: Sistemas calientes. Espera ${lock.remaining}s para equipar.`, 
                type: 'error' 
            });
        }

        try {
            p.isProcessingInventory = true;
            const data = (typeof raw_data === 'object' && raw_data.instanceId) ? raw_data : raw_data;
            const instanceId = data.instanceId;
            const shipId = (typeof data.shipId === 'object') ? (data.shipId.id || data.shipId.shipId) : data.shipId;            const user = getPlayerRAMAdapter(p);
            if (!user) return;
            const idx = user.gameData.inventory.findIndex(it => it.instanceId === instanceId);
            if (idx === -1) {
                sendInventoryData(socket, user);
                return;
            }

            const item = user.gameData.inventory[idx];
            const id = (item.id || "").toLowerCase();
            const itemType = (item.type || "").toLowerCase();

            const isResource = id.startsWith('mat_') || itemType === 'resource';
            const isRecipe = id.startsWith('recipe_') || itemType === 'recipe';
            const isObsolete = id.startsWith('esfera_') || id.startsWith('sphere_') || id.startsWith('exp_slot_') || itemType === 'sphere' || !!item.grantSlot;
            if (isResource || isRecipe || isObsolete) {
                sendInventoryData(socket, user);
                return socket.emit('authError', isObsolete ? 'ESTE ÍTEM OBSOLETO YA NO SE EQUIPA' : 'LOS MATERIALES Y RECETAS NO PUEDEN EQUIPARSE');
            }

            let slot = 'x';
            if (id.startsWith('las') || id.startsWith('w')) slot = 'w';
            else if (id.startsWith('sh') || id.startsWith('s')) slot = 's';
            else if (id.startsWith('en') || id.startsWith('e')) slot = 'e';

            const targetId = user.gameData.currentShipId || 1;
            const shipKey = targetId.toString();
            // Equipamiento compartido del piloto (1 slot único por categoría)
            const rawEquip = user.gameData.equipped || getShipEquip(user, shipKey);
            let shipEquip = JSON.parse(JSON.stringify({
                w: Array.isArray(rawEquip.w) ? rawEquip.w : [],
                s: Array.isArray(rawEquip.s) ? rawEquip.s : [],
                e: Array.isArray(rawEquip.e) ? rawEquip.e : [],
                x: Array.isArray(rawEquip.x) ? rawEquip.x : []
            }));

            const effectiveSlots = getPlayerEffectiveSlots(user, state.SERVER_CONFIG);
            const max = effectiveSlots[slot] || 1;

            // v400.0: Requisitos de equipamiento (nivel, misiones completadas, etc.)
            const masterItem = getMasterItemConfigFull(item.id, state.SERVER_CONFIG);
            // v620.0: Ojito de visibilidad — ítems hidden no pueden equiparse ni armarse
            const isAdmin = security.isAdminSocket(socket);
            if (masterItem && masterItem.hidden && !isAdmin) {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'EQUIPAMIENTO BLOQUEADO: Ítem no disponible.', type: 'error' });
            }
            if (masterItem && masterItem.requirements && masterItem.requirements.length > 0) {
                const reqCheck = checkRequirements(p, masterItem.requirements, state.SERVER_CONFIG);
                if (!reqCheck.ok) {
                    sendInventoryData(socket, user);
                    return socket.emit('gameNotification', { msg: `EQUIPAMIENTO BLOQUEADO: ${reqCheck.msg}`, type: 'error' });
                }
            }

            user.gameData.inventory.splice(idx, 1);
            // Swap automático estilo Albion: si el slot único está ocupado, la pieza anterior vuelve al inventario
            while (shipEquip[slot].length >= max) {
                const prevItem = shipEquip[slot].pop();
                if (prevItem) user.gameData.inventory.push(prevItem);
            }
            shipEquip[slot].push(item);

            user.gameData.equipped = shipEquip;
            if (!user.gameData.equippedByShip) user.gameData.equippedByShip = {};
            if (user.gameData.equippedByShip instanceof Map) user.gameData.equippedByShip.set(shipKey, shipEquip);
            else user.gameData.equippedByShip[shipKey] = shipEquip;

            // Proyectar las 4 piezas equipadas hacia los 4 slots de habilidades/roles internos
            syncEquippedToRoleSlots(user, state.SERVER_CONFIG);

            user.markModified('gameData.equippedByShip');
            user.markModified('gameData.equipped');
            user.markModified('gameData.spheres');
            user.markModified('gameData');
            await user.save();
            socket.dbUser = user;

            // Sincronizar RAM (p) para persistencia en desconexión (F5)
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));
            p.equipped = shipEquip;
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres || []));

            // Recalcular Stats en RAM e informar al cliente
            calculateFinalStats(p, state.SERVER_CONFIG);
            const _vl1 = {
                w: (p.equipped && Array.isArray(p.equipped.w)) ? p.equipped.w.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                s: (p.equipped && Array.isArray(p.equipped.s)) ? p.equipped.s.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                e: (p.equipped && Array.isArray(p.equipped.e)) ? p.equipped.e.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                x: (p.equipped && Array.isArray(p.equipped.x)) ? p.equipped.x.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : []
            };
            io.to(`zone_${p.zone}`).emit('playerStatSync', { 
                id: socket.id, 
                hp: p.hp, shield: p.shield, 
                maxHp: p.maxHp, maxShield: p.maxShield,
                speed: p.speed || 300,
                visualLoadout: _vl1,
                spheres: p.spheres
            });

            sendInventoryData(socket, user);
        } catch (e) { console.error(e); }
        finally {
            p.isProcessingInventory = false;
        }
    });

    // CAMBIAR NAVE
    socket.on('switchShip', async (raw_shipId) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];
        
        const lock = checkCombatLock(p);
        if (lock.locked) {
            return socket.emit('gameNotification', { 
                msg: `ERROR: Sistemas de armas calientes. Espera ${lock.remaining}s fuera de combate para cambiar.`, 
                type: 'error' 
            });
        }

        try {
            let shipId = raw_shipId;
            if (typeof raw_shipId === 'object' && raw_shipId !== null) {
                shipId = raw_shipId.shipId || raw_shipId.id || 1;
            }
            const user = getPlayerRAMAdapter(p);
            const targetId = parseInt(shipId);
            if (!user || !user.gameData.ownedShips.includes(targetId)) return;

            user.gameData.currentShipId = targetId;
            const shipKey = targetId.toString();
            // Mantener el equipamiento compartido del piloto al cambiar de skin
            const sharedEquip = user.gameData.equipped || getShipEquip(user, shipKey);
            const normalizedEquip = JSON.parse(JSON.stringify({
                w: Array.isArray(sharedEquip.w) ? sharedEquip.w : [],
                s: Array.isArray(sharedEquip.s) ? sharedEquip.s : [],
                e: Array.isArray(sharedEquip.e) ? sharedEquip.e : [],
                x: Array.isArray(sharedEquip.x) ? sharedEquip.x : []
            }));

            user.gameData.equipped = normalizedEquip;
            if (!user.gameData.equippedByShip) user.gameData.equippedByShip = {};
            if (user.gameData.equippedByShip instanceof Map) user.gameData.equippedByShip.set(shipKey, normalizedEquip);
            else user.gameData.equippedByShip[shipKey] = normalizedEquip;
            
            user.markModified('gameData.currentShipId');
            user.markModified('gameData.equipped');
            user.markModified('gameData.equippedByShip');
            user.markModified('gameData'); 

            await user.save();
            socket.dbUser = user;

            const model = resolveShipModel(targetId, state.SERVER_CONFIG);
            if (model && p) {
                p.type = targetId;
                p.currentShipId = targetId;
                p.equipped = user.gameData.equipped;

                // Recalcular stats (heredan de la Nave Base, manteniendo HP/Escudo actuales sin curar gratis)
                calculateFinalStats(p, state.SERVER_CONFIG);
                p.hp = Math.min(p.hp, p.maxHp);
                p.shield = Math.min(p.shield, p.maxShield);

                const _vlSw = {
                    w: (p.equipped && Array.isArray(p.equipped.w)) ? p.equipped.w.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                    s: (p.equipped && Array.isArray(p.equipped.s)) ? p.equipped.s.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                    e: (p.equipped && Array.isArray(p.equipped.e)) ? p.equipped.e.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : []
                };
                io.to(`zone_${p.zone}`).emit('playerStatSync', { id: socket.id, hp: p.hp, shield: p.shield, maxHp: p.maxHp, maxShield: p.maxShield, speed: p.speed || 300, visualLoadout: _vlSw });
                
                // v315.0: Emitir el payload completo de presentación a la zona para evitar desincronías y el bug de UNKNOWN
                const shipUpdatePayload = {
                    id:             socket.id,
                    type:           p.type,
                    currentShipId:  p.currentShipId,
                    visualLoadout:  _vlSw,
                    pvpEnabled:     !!p.pvpEnabled,
                    user:           p.user || 'Unknown',
                    username:       p.user || 'Unknown',
                    x:              Math.round(p.x),
                    y:              Math.round(p.y),
                    rotation:       Math.round((p.rotation || 0) * 100) / 100,
                    hp:             Math.ceil(p.hp || 0),
                    shield:         Math.ceil(p.shield || 0),
                    sh:             Math.ceil(p.shield || 0),
                    maxHp:          p.maxHp || 0,
                    maxShield:      p.maxShield || 0,
                    zone:           p.zone,
                    clanTag:        p.clanTag || '',
                    isInvisible:    !!p.isInvisible,
                    isInvulnerable: !!p.isInvulnerable,
                    isDead:         !!p.isDead,
                    spheres:        p.spheres || []
                };
                io.to(`zone_${p.zone}`).emit('playerUpdated', shipUpdatePayload);
            }

            sendInventoryData(socket, user);
        } catch (e) { console.error(e); }
    });

    socket.on('unequipItem', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];
        
        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }
        
        if (p.isExtracting) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { msg: 'BODEGA BLOQUEADA: Extrae primero para modificar tu equipo.', type: 'error' });
        }

        const lock = checkCombatLock(p);
        if (lock.locked) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { 
                msg: `ERROR: Sistemas calientes. Espera ${lock.remaining}s para desequipar.`, 
                type: 'error' 
            });
        }

        try {
            p.isProcessingInventory = true;
            const user = getPlayerRAMAdapter(p);
            if (!user) return;
            const targetId = user.gameData.currentShipId || 1;
            const shipKey = targetId.toString();
            const rawEquip = user.gameData.equipped || getShipEquip(user, shipKey);
            let shipEquip = JSON.parse(JSON.stringify({
                w: Array.isArray(rawEquip.w) ? rawEquip.w : [],
                s: Array.isArray(rawEquip.s) ? rawEquip.s : [],
                e: Array.isArray(rawEquip.e) ? rawEquip.e : [],
                x: Array.isArray(rawEquip.x) ? rawEquip.x : []
            }));
            
            if (!Array.isArray(shipEquip[data.category])) {
                sendInventoryData(socket, user);
                return;
            }
            const idx = shipEquip[data.category].findIndex(it => it.instanceId === data.instanceId);
            if (idx === -1) {
                sendInventoryData(socket, user);
                return;
            }
            
            const item = shipEquip[data.category].splice(idx, 1)[0];
            user.gameData.inventory.push(item);
            
            user.gameData.equipped = shipEquip;
            if (!user.gameData.equippedByShip) user.gameData.equippedByShip = {};
            if (user.gameData.equippedByShip instanceof Map) user.gameData.equippedByShip.set(shipKey, shipEquip);
            else user.gameData.equippedByShip[shipKey] = shipEquip;
            
            // Proyectar las 4 piezas equipadas hacia los 4 slots de habilidades/roles internos
            syncEquippedToRoleSlots(user, state.SERVER_CONFIG);

            user.markModified('gameData.equippedByShip');
            user.markModified('gameData.equipped');
            user.markModified('gameData.spheres');
            user.markModified('gameData');
            await user.save();
            socket.dbUser = user;

            // Sincronizar RAM (p) para persistencia en desconexión (F5)
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));
            p.equipped = shipEquip;
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres || []));
            
            calculateFinalStats(p, state.SERVER_CONFIG);
            const _vl1 = {
                w: (p.equipped && Array.isArray(p.equipped.w)) ? p.equipped.w.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                s: (p.equipped && Array.isArray(p.equipped.s)) ? p.equipped.s.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                e: (p.equipped && Array.isArray(p.equipped.e)) ? p.equipped.e.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : [],
                x: (p.equipped && Array.isArray(p.equipped.x)) ? p.equipped.x.map(it => typeof it === 'string' ? it : (it && (it.id || it.itemId) || '')).filter(Boolean) : []
            };
            io.to(`zone_${p.zone}`).emit('playerStatSync', { 
                id: socket.id, 
                hp: p.hp, shield: p.shield, 
                maxHp: p.maxHp, maxShield: p.maxShield,
                speed: p.speed || 300,
                visualLoadout: _vl1,
                spheres: p.spheres
            });

            sendInventoryData(socket, user);
        } catch (e) { console.error(e); }
        finally {
            p.isProcessingInventory = false;
        }
    });

    socket.on('sellItem', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }

        // v262.720: Candado de Combate también para Venta
        const lock = checkCombatLock(p);
        if (lock.locked) {
            return socket.emit('gameNotification', { 
                msg: `ERROR: Sistemas calientes. No puedes vender mientras estás en combate.`, 
                type: 'error' 
            });
        }

        try {
            p.isProcessingInventory = true;
            const { instanceId, quantity } = data;
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const idx = user.gameData.inventory.findIndex(it => it.instanceId === instanceId);
            if (idx === -1) return;

            const item = user.gameData.inventory[idx];
            const amount = parseInt(item.amount) || 1;

            // Blindaje de seguridad y sanitización contra Dupe Hacks con números negativos
            const requestedQty = parseInt(quantity);
            if (quantity !== undefined && (isNaN(requestedQty) || requestedQty <= 0)) {
                return socket.emit('gameNotification', { msg: 'CANTIDAD INVALIDA PARA VENTA', type: 'error' });
            }
            const quantityToSell = quantity !== undefined ? Math.max(1, Math.min(requestedQty, amount)) : amount;
            
            let originalPrice = 0;
            const configItem = getMasterItemConfig(item.id, state.SERVER_CONFIG);
            if (configItem && configItem.prices && configItem.prices.hubs) {
                originalPrice = configItem.prices.hubs;
            }

            const refund = Math.floor(originalPrice / 2) * quantityToSell;
            
            if (quantityToSell < amount) {
                item.amount = amount - quantityToSell;
            } else {
                user.gameData.inventory.splice(idx, 1);
            }
            user.gameData.hubs += refund;

            user.markModified('gameData');
            await user.save();
            socket.dbUser = user;

            // Sincronizar RAM (p) para persistencia en desconexión (F5)
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));
            p.hubs = user.gameData.hubs;

            sendInventoryData(socket, user);

            socket.emit('gameNotification', { msg: `VENDIDO POR ${refund} HUBS`, type: 'success' });
        } catch (e) { console.error(e); }
        finally {
            p.isProcessingInventory = false;
        }
    });

    socket.on('splitStack', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];
        
        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }

        const lock = checkCombatLock(p);
        if (lock.locked) {
            return socket.emit('gameNotification', { msg: 'Sistemas calientes. No puedes separar ítems en combate.', type: 'error' });
        }

        try {
            p.isProcessingInventory = true;
            const { instanceId, quantity } = data;
            const qtyToSplit = parseInt(quantity) || 1;
            if (qtyToSplit <= 0) return;

            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const idx = user.gameData.inventory.findIndex(it => it.instanceId === instanceId);
            if (idx === -1) return;

            const item = user.gameData.inventory[idx];
            const amount = parseInt(item.amount) || 1;

            if (qtyToSplit >= amount) {
                return socket.emit('gameNotification', { msg: 'Cantidad inválida para separar.', type: 'error' });
            }

            const maxSlots = user.gameData.inventoryMaxSlots || state.SERVER_CONFIG.inventoryConfig?.defaultMaxSlots || 30;
            if (user.gameData.inventory.length >= maxSlots) {
                return socket.emit('gameNotification', { msg: 'INVENTARIO LLENO: No hay espacio para crear un nuevo stack.', type: 'error' });
            }

            item.amount = amount - qtyToSplit;

            const newItem = {
                ...JSON.parse(JSON.stringify(item)),
                instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                amount: qtyToSplit
            };
            user.gameData.inventory.push(newItem);

            user.markModified('gameData.inventory');
            user.markModified('gameData');
            await user.save();
            socket.dbUser = user;

            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));

            sendInventoryData(socket, user);
            socket.emit('gameNotification', { msg: 'Ítem separado con éxito', type: 'success' });
        } catch (e) {
            console.error('[SPLIT-STACK-ERROR]', e);
        } finally {
            p.isProcessingInventory = false;
        }
    });

    // v262.730: GESTIÓN DE ESFERAS AUTORITATIVA + BLOQUEO DE COMBATE
    socket.on('equipSphere', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        const lock = checkCombatLock(p);
        if (lock.locked) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { 
                msg: `ERROR: Esferas calientes. Espera ${lock.remaining}s para cambiar habilidades.`, 
                type: 'error' 
            });
        }

        try {
            const { sphereId, skill: rawSkill } = data || {};
            if (!Number.isInteger(sphereId) || sphereId < 0 || sphereId > 3) return;
            if (!rawSkill || typeof rawSkill !== 'object') return;

            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            if (!user.gameData.spheres) user.gameData.spheres = [];

            // SEGURIDAD / AUTORIDAD: Reconstruir la habilidad desde SERVER_CONFIG.skillsData (nunca guardar el objeto crudo del cliente)
            const requestedSkillName = String(rawSkill.skill_name || rawSkill.name || '').trim();
            if (!requestedSkillName) return;
            const skillMaster = getSkillMasterConfig(requestedSkillName, state.SERVER_CONFIG);
            if (!skillMaster || !skillMaster.config) {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'HABILIDAD INVÁLIDA O NO CONFIGURADA.', type: 'error' });
            }
            if (skillMaster.config.isUltimate) {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'LAS DEFINITIVAS NO SE EQUIPAN EN ESFERAS.', type: 'error' });
            }
            const cfgS = skillMaster.config;
            const skill = {
                id: cfgS.id || skillMaster.key,
                skill_name: cfgS.name || skillMaster.key,
                name: cfgS.name || skillMaster.key,
                type: cfgS.type || 'Utilidad',
                desc: cfgS.desc || '',
                icon: cfgS.icon || '',
                cd: Number(cfgS.cd) || 0,
                amount: Number(cfgS.amount) || 0,
                power_value: Number(cfgS.amount) || 0,
                range: Number(cfgS.range) || 0
            };

            // v400.0: Requisitos de equipamiento de habilidades (nivel, misiones completadas, etc.)
            if (cfgS.requirements && cfgS.requirements.length > 0) {
                const reqCheck = checkRequirements(p, cfgS.requirements, state.SERVER_CONFIG);
                if (!reqCheck.ok) {
                    sendInventoryData(socket, user);
                    return socket.emit('gameNotification', { msg: `HABILIDAD BLOQUEADA: ${reqCheck.msg}`, type: 'error' });
                }
            }

            // v680.0: Desbloqueo de slots de esferas por requisitos (nivel, misiones, etc.)
            // El servidor es la fuente autoritativa: nadie puede equipar en un slot bloqueado.
            const pilotCfg = state.SERVER_CONFIG?.pilotConfig || {};
            const slotReqs = (Array.isArray(pilotCfg.sphereSlotRequirements) && pilotCfg.sphereSlotRequirements[sphereId])
                ? (pilotCfg.sphereSlotRequirements[sphereId].requirements || [])
                : [];
            if (slotReqs.length > 0) {
                const slotCheck = checkRequirements(p, slotReqs, state.SERVER_CONFIG);
                if (!slotCheck.ok) {
                    sendInventoryData(socket, user);
                    return socket.emit('gameNotification', { msg: `ESFERA BLOQUEADA: ${slotCheck.msg}`, type: 'error' });
                }
            }

            // v760.4: Validación de posesión de esfera y traslado/swap automático de slots
            const requiredColor = sphereColorFromSkillType(skill ? skill.type : '') || 'amarilla';
            const targetSlot = user.gameData.spheres[sphereId];
            
            // 1. ¿El slot destino ya tiene la esfera del color requerido?
            const targetHasColor = targetSlot && targetSlot.sphere && normalizeSphereColor(targetSlot.sphere.type || targetSlot.sphere.sphereColor || '') === requiredColor;

            if (targetHasColor) {
                targetSlot.equipped = skill;
            } else {
                // 2. Buscar si la esfera de ese color está en otro slot (0..3)
                const sourceSlotIdx = user.gameData.spheres.findIndex((s, idx) => 
                    idx !== sphereId && s.sphere && normalizeSphereColor(s.sphere.type || s.sphere.sphereColor || '') === requiredColor
                );

                if (sourceSlotIdx !== -1) {
                    // Traslado / Intercambio (Swap) entre sourceSlotIdx y sphereId
                    const sourceSlot = user.gameData.spheres[sourceSlotIdx];
                    
                    const movedSphere = sourceSlot.sphere;
                    const movedType = sourceSlot.type;
                    const movedColor = sourceSlot.color;
                    const sourcePrevSkill = sourceSlot.equipped;

                    const prevTargetSphere = targetSlot.sphere;
                    const prevTargetType = targetSlot.type;
                    const prevTargetColor = targetSlot.color;
                    const targetPrevSkill = targetSlot.equipped;

                    // Asignar esfera requerida y habilidad al targetSlot
                    targetSlot.sphere = movedSphere;
                    targetSlot.type = movedType;
                    targetSlot.color = movedColor;
                    targetSlot.equipped = skill;

                    // El slot de origen recibe lo que tenía el targetSlot
                    sourceSlot.sphere = prevTargetSphere;
                    sourceSlot.type = prevTargetType;
                    sourceSlot.color = prevTargetColor;

                    // Sincronía de habilidad en el slot de origen:
                    const newSourceColor = normalizeSphereColor(prevTargetType || (prevTargetSphere ? prevTargetSphere.type : ''));
                    if (targetPrevSkill && targetPrevSkill.type && sphereColorFromSkillType(targetPrevSkill.type) === newSourceColor) {
                        sourceSlot.equipped = targetPrevSkill;
                    } else if (sourcePrevSkill && sourcePrevSkill.type && sphereColorFromSkillType(sourcePrevSkill.type) === newSourceColor) {
                        sourceSlot.equipped = sourcePrevSkill;
                    } else {
                        sourceSlot.equipped = null;
                    }

                    console.log(`[SPHERE-SWAP] Esfera ${requiredColor} trasladada automáticamente del Slot ${sourceSlotIdx + 1} al Slot ${sphereId + 1}`);
                } else {
                    // 3. Buscar si tiene la esfera en el inventario
                    const inv = user.gameData.inventory || [];
                    const invIdx = inv.findIndex(it => 
                        String(it.id || '').startsWith('esfera_') && 
                        normalizeSphereColor(it.type || it.sphereColor || String(it.id || '').replace('esfera_', '')) === requiredColor
                    );

                    if (invIdx !== -1) {
                        // Consumir del inventario e instalar en targetSlot
                        const item = inv[invIdx];
                        inv.splice(invIdx, 1);

                        // Si el slot destino ya tenía una esfera física, devolverla al inventario
                        if (targetSlot.sphere && typeof targetSlot.sphere === 'object') {
                            const oldSphere = targetSlot.sphere;
                            const oldColor = normalizeSphereColor(oldSphere.type || oldSphere.sphereColor || '') || 'amarilla';
                            const defOld = sphereItemDef(oldColor);
                            inv.push({
                                id: oldSphere.id || (defOld ? defOld.id : 'esfera_' + oldColor),
                                name: oldSphere.name || (defOld ? defOld.name : 'Esfera ' + oldColor),
                                type: 'consumible',
                                base: 0,
                                instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                                rarity: 0,
                                color: oldSphere.color || (defOld ? defOld.color : '#ffffff'),
                                icon: oldSphere.icon || (defOld ? defOld.icon : ''),
                                sphereColor: oldColor,
                                soulbound: false
                            });
                        }

                        const defNew = sphereItemDef(requiredColor);
                        targetSlot.sphere = {
                            id: item.id || ('esfera_' + requiredColor),
                            name: item.name || (defNew ? defNew.name : 'Esfera ' + requiredColor),
                            type: requiredColor,
                            color: item.color || (defNew ? defNew.color : '#ffffff'),
                            icon: item.icon || (defNew ? defNew.icon : ''),
                            instanceId: item.instanceId || (Date.now() + Math.random().toString(36).substr(2, 5))
                        };
                        targetSlot.type = requiredColor;
                        targetSlot.color = targetSlot.sphere.color;
                        targetSlot.equipped = skill;

                        user.markModified('gameData.inventory');
                        console.log(`[SPHERE-AUTOINSTALL] Esfera ${requiredColor} tomada del inventario para el Slot ${sphereId + 1}`);
                    } else {
                        // 4. No tiene la esfera en ningún slot ni en inventario
                        sendInventoryData(socket, user);
                        return socket.emit('gameNotification', { 
                            msg: `REQUIERE ESFERA ${requiredColor.toUpperCase()}. No tienes ninguna instalada ni en tu inventario. Fabrícala en CRAFTEO.`, 
                            type: 'error' 
                        });
                    }
                }
            }
            user.markModified('gameData.spheres');
            await user.save();

            socket.dbUser = user;
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres)); // Sincronizar RAM (Safe Copy)

            // v760.5: Auto-desequipar habilidades que no cumplan requisitos
            if (validatePlayerSkillRequirements(p, user, state.SERVER_CONFIG, socket)) {
                await user.save();
                p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
            }

            sendInventoryData(socket, user);
            console.log(`[SPHERE] ${user.username} equipó ${skill.skill_name} en slot ${sphereId}`);
        } catch (e) { console.error("[SPHERE-ERROR]", e); }
    });

    socket.on('unequipSphere', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        const lock = checkCombatLock(p);
        if (lock.locked) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { 
                msg: `ERROR: Esferas bloqueadas en combate.`, 
                type: 'error' 
            });
        }

        try {
            const { sphereId } = data;
            const user = getPlayerRAMAdapter(p);
            if (!user || !user.gameData.spheres || !user.gameData.spheres[sphereId]) return;

            user.gameData.spheres[sphereId].equipped = null;
            user.markModified('gameData.spheres');
            await user.save();

            socket.dbUser = user;
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));

            sendInventoryData(socket, user);
        } catch (e) { console.error("[SPHERE-UNEQUIP-ERROR]", e); }
    });

    // v760.0 -> Reemplazado por Sistema Unificado de 4 Slots Modulares (las esferas físicas ya no se instalan manualmente)
    socket.on('equipSphereItem', async () => {
        if (socket.dbUser) sendInventoryData(socket, socket.dbUser);
        return socket.emit('gameNotification', { msg: 'Las esferas fueron reemplazadas: tu equipo (Arma, Escudo, Propulsión y Módulo) define tus roles y habilidades.', type: 'info' });
    });

    socket.on('unequipSphereItem', async () => {
        if (socket.dbUser) sendInventoryData(socket, socket.dbUser);
        return socket.emit('gameNotification', { msg: 'Para cambiar un rol, cambiá la pieza equipada en tu nave.', type: 'info' });
    });

    // Legacy handlers desactivados arriba
    const _legacyEquipSphereItem = (async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        const lock = checkCombatLock(p);
        if (lock.locked) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { 
                msg: `ERROR: Esferas calientes. Espera ${lock.remaining}s para instalar esferas.`, 
                type: 'error' 
            });
        }

        try {
            const { sphereId, instanceId } = data;
            if (sphereId < 0 || sphereId > 3) return;

            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            if (!user.gameData.spheres) user.gameData.spheres = [];

            // v680.0: Desbloqueo de slots de esferas por requisitos (el servidor es autoritativo)
            const pilotCfg = state.SERVER_CONFIG?.pilotConfig || {};
            const slotReqs = (Array.isArray(pilotCfg.sphereSlotRequirements) && pilotCfg.sphereSlotRequirements[sphereId])
                ? (pilotCfg.sphereSlotRequirements[sphereId].requirements || [])
                : [];
            if (slotReqs.length > 0) {
                const slotCheck = checkRequirements(p, slotReqs, state.SERVER_CONFIG);
                if (!slotCheck.ok) {
                    sendInventoryData(socket, user);
                    return socket.emit('gameNotification', { msg: `ESFERA BLOQUEADA: ${slotCheck.msg}`, type: 'error' });
                }
            }

            // Blindaje de datos: si el slot no existe, lo creamos
            while (user.gameData.spheres.length <= sphereId) {
                user.gameData.spheres.push({ name: `Slot ${user.gameData.spheres.length + 1}`, type: "any", color: "#ffffff", sphere: null, equipped: null });
            }

            const slot = user.gameData.spheres[sphereId];
            const inv = user.gameData.inventory || [];

            // Buscar el ítem de esfera en el inventario
            const idx = inv.findIndex(it => it.instanceId === instanceId && String(it.id || '').startsWith('esfera_'));
            if (idx === -1) {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'Ítem de esfera no encontrado en tu inventario.', type: 'error' });
            }
            const item = inv[idx];
            const color = normalizeSphereColor(item.sphereColor || item.type || '');
            if (!color) {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'Este ítem no es una esfera válida.', type: 'error' });
            }

            // Si el slot ya tiene una esfera instalada, devolverla al inventario (reemplazo/swap dinámico)
            if (slot.sphere && typeof slot.sphere === 'object') {
                const oldSphere = slot.sphere;
                const oldColor = normalizeSphereColor(oldSphere.type || oldSphere.sphereColor || '') || 'amarilla';
                const def = sphereItemDef(oldColor);
                inv.push({
                    id: oldSphere.id || (def ? def.id : 'esfera_' + oldColor),
                    name: oldSphere.name || (def ? def.name : 'Esfera ' + oldColor),
                    type: 'consumible',
                    base: 0,
                    instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                    rarity: 0,
                    color: oldSphere.color || (def ? def.color : '#ffffff'),
                    icon: oldSphere.icon || (def ? def.icon : ''),
                    sphereColor: oldColor,
                    soulbound: false
                });
            }

            // Consumir el nuevo ítem e instalar la esfera en el slot
            inv.splice(idx, 1);
            slot.sphere = {
                id: item.id || ('esfera_' + color),
                name: item.name || ('Esfera ' + color),
                type: color,
                color: item.color || '#ffffff',
                icon: item.icon || '',
                instanceId: item.instanceId
            };
            slot.type = color;
            slot.color = slot.sphere.color;
            // Preservar slot.equipped intacto

            user.markModified('gameData.spheres');
            user.markModified('gameData.inventory');
            await user.save();

            socket.dbUser = user;
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));

            // v760.5: Auto-desequipar habilidades que no cumplan requisitos
            if (validatePlayerSkillRequirements(p, user, state.SERVER_CONFIG, socket)) {
                await user.save();
                p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
            }

            sendInventoryData(socket, user);
            socket.emit('gameNotification', { msg: `ESFERA INSTALADA: ${slot.sphere.name} en ${slot.name}.`, type: 'success' });
        } catch (e) { console.error("[SPHERE-INSTALL-ERROR]", e); }
    });

    // Legacy handler desactivado arriba (reemplazado por 4 slots unificados)
    const _legacyUnequipSphereItem = (async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        const lock = checkCombatLock(p);
        if (lock.locked) {
            sendInventoryData(socket, socket.dbUser);
            return socket.emit('gameNotification', { 
                msg: `ERROR: Esferas bloqueadas en combate.`, 
                type: 'error' 
            });
        }

        try {
            const { sphereId } = data;
            const user = getPlayerRAMAdapter(p);
            if (!user || !user.gameData.spheres || !user.gameData.spheres[sphereId]) return;

            const slot = user.gameData.spheres[sphereId];
            if (!slot.sphere || typeof slot.sphere !== 'object') {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'Este slot no tiene una esfera instalada.', type: 'error' });
            }

            // Validar espacio en inventario
            const maxSlots = user.gameData.inventoryMaxSlots || state.SERVER_CONFIG.inventoryConfig?.defaultMaxSlots || 30;
            if ((user.gameData.inventory || []).length >= maxSlots) {
                sendInventoryData(socket, user);
                return socket.emit('gameNotification', { msg: 'INVENTARIO LLENO: Libera espacio para retirar la esfera.', type: 'error' });
            }

            // Devolver el ítem de esfera al inventario
            const sphereItem = slot.sphere;
            const color = normalizeSphereColor(sphereItem.type || sphereItem.sphereColor || '') || 'amarilla';
            const def = sphereItemDef(color);
            const newItem = {
                id: sphereItem.id || (def ? def.id : 'esfera_' + color),
                name: sphereItem.name || (def ? def.name : 'Esfera ' + color),
                type: 'consumible',
                base: 0,
                instanceId: Date.now() + Math.random().toString(36).substr(2, 5),
                rarity: 0,
                color: sphereItem.color || (def ? def.color : '#ffffff'),
                icon: sphereItem.icon || (def ? def.icon : ''),
                sphereColor: color,
                soulbound: false
            };
            user.gameData.inventory.push(newItem);

            // Al retirar la esfera del slot, la habilidad equipada en ese slot también se desequipa automáticamente
            slot.sphere = null;
            slot.equipped = null;
            slot.type = 'any';
            slot.color = '#ffffff';

            user.markModified('gameData.spheres');
            user.markModified('gameData.inventory');
            await user.save();

            socket.dbUser = user;
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));

            // v760.5: Auto-desequipar habilidades que no cumplan requisitos tras retirar una esfera
            if (validatePlayerSkillRequirements(p, user, state.SERVER_CONFIG, socket)) {
                await user.save();
                p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
            }

            sendInventoryData(socket, user);
            socket.emit('gameNotification', { msg: `ESFERA RETIRADA: ${newItem.name} devuelta a tu inventario.`, type: 'success' });
        } catch (e) { console.error("[SPHERE-REMOVE-ERROR]", e); }
    });

    // HANDLER DE CRAFTEO AUTORITATIVO
    socket.on('craftItem', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'BODEGA BLOQUEADA: No puedes craftear durante una Raid de extracción.', type: 'error' });
        }
        if (!isSafeZone(p.zone, state.SERVER_CONFIG)) {
            return socket.emit('gameNotification', { msg: 'CRAFTEO BLOQUEADO: Solo puedes craftear en una Zona Segura.', type: 'error' });
        }
        const lock = checkCombatLock(p, state.SERVER_CONFIG);
        if (lock.locked) {
            return socket.emit('gameNotification', { 
                msg: `ERROR: Sistemas calientes. Espera ${lock.remaining}s fuera de combate para craftear.`, 
                type: 'error' 
            });
        }

        try {
            const { recipeId } = data;
            const quantity = Math.max(1, Math.min(99, parseInt(data.quantity) || 1));
            const recipes = state.SERVER_CONFIG.craftingRecipes || [];
            const recipe = recipes.find(r => r.id === recipeId);
            
            if (!recipe) {
                return socket.emit('gameNotification', { msg: 'Error: Receta no encontrada.', type: 'error' });
            }

            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const hubsCost = (recipe.costHubs || 0) * quantity;
            const ohcuCost = (recipe.costOhcu || 0) * quantity;

            if ((user.gameData.hubs || 0) < hubsCost) {
                return socket.emit('gameNotification', { msg: 'FONDOS INSUFICIENTES: Faltan Hubs.', type: 'error' });
            }
            if ((user.gameData.ohcu || 0) < ohcuCost) {
                return socket.emit('gameNotification', { msg: 'FONDOS INSUFICIENTES: Faltan OHCU.', type: 'error' });
            }

            const inventory = user.gameData.inventory || [];
            const materialsCount = {};
            inventory.forEach(it => {
                const id = it.id;
                materialsCount[id] = (materialsCount[id] || 0) + (parseInt(it.amount) || 1);
            });

            const ingredients = recipe.ingredients || [];
            for (const ing of ingredients) {
                const ownedAmount = materialsCount[ing.itemId] || 0;
                if (ownedAmount < ing.amount * quantity) {
                    return socket.emit('gameNotification', { msg: `MATERIALES INSUFICIENTES: Requiere más cantidad de un ingrediente.`, type: 'error' });
                }
            }

            const resultCategory = recipe.resultCategory.toLowerCase();
            const resultItemId = recipe.resultItemId;
            const isShip = resultCategory === 'ships' || resultCategory === 'ship';
            const isAmmo = resultCategory === 'ammo';
            
            let craftedItemConfig = null;
            let shipItem = null;
            let craftItem = null;
            if (!isShip && !isAmmo) {
                const allItems = [
                    ...(state.SERVER_CONFIG.shopItems.weapons || []),
                    ...(state.SERVER_CONFIG.shopItems.shields || []),
                    ...(state.SERVER_CONFIG.shopItems.engines || []),
                    ...(state.SERVER_CONFIG.shopItems.extra || []),
                    ...(state.SERVER_CONFIG.shopItems.spheres || []),
                    ...(state.SERVER_CONFIG.shopItems.slotExpanders || []),
                    ...(state.SERVER_CONFIG.shopItems.resources || [])
                ];
                craftedItemConfig = allItems.find(i => i.id === resultItemId);
                if (!craftedItemConfig) {
                    return socket.emit('gameNotification', { msg: 'ERROR: Ítem resultante no configurado en el servidor.', type: 'error' });
                }
                // v620.0: Ojito de visibilidad — ítems hidden no se pueden fabricar
                if (craftedItemConfig.hidden) {
                    return socket.emit('gameNotification', { msg: 'ERROR: Receta no disponible.', type: 'error' });
                }
                
                let type = (craftedItemConfig.type || "utility").toLowerCase();
                const id = craftedItemConfig.id.toLowerCase();
                if (id.startsWith('esfera_') || id.startsWith('sphere_') || id.startsWith('exp_slot_') || !!craftedItemConfig.grantSlot || resultCategory === 'slotexpanders') {
                    type = "consumible";
                } else if (id.startsWith('las') || id.startsWith('w')) type = "weapon";
                else if (id.startsWith('sh') || id.startsWith('s')) type = "shield";
                else if (id.startsWith('en') || id.startsWith('e')) type = "engine";
                // v700.0: Esferas fabricadas = ítems consumibles (se pueden vender en el Mercado)
                if (type === "sphere") type = "consumible";

                craftItem = {
                    id: craftedItemConfig.id,
                    name: craftedItemConfig.name,
                    type: type,
                    base: craftedItemConfig.base || 0,
                    instanceId: "",
                    rarity: craftedItemConfig.rarity || 0,
                    color: craftedItemConfig.color || "#ffffff",
                    icon: craftedItemConfig.icon || "",
                    sphereColor: craftedItemConfig.sphereColor || "",
                    soulbound: craftedItemConfig.soulbound === true
                };
                if (craftedItemConfig.grantSlot) craftItem.grantSlot = String(craftedItemConfig.grantSlot).toLowerCase();
            } else if (isShip) {
                // v700.0: Las naves fabricadas llegan como ÍTEM CONSUMIBLE al inventario.
                // Se pueden vender/comprar en el Mercado y luego USAR para desbloquear la nave en el hangar.
                const shipId = parseInt(resultItemId);
                const shipMaster = (state.SERVER_CONFIG.shipModels || []).find(s => String(s.id) === String(shipId));
                if (!shipMaster || shipMaster.hidden) {
                    return socket.emit('gameNotification', { msg: 'ERROR: Receta no disponible.', type: 'error' });
                }
                shipItem = {
                    id: "ship_" + String(shipId),
                    name: shipMaster.name,
                    type: "consumible",
                    base: 0,
                    instanceId: "",
                    rarity: 0,
                    color: shipMaster.color || "#ffffff",
                    icon: shipMaster.icon || "",
                    grantShip: shipId,
                    soulbound: false
                };
            }

            // Dry run check (espacio en inventario) para ítems y naves
            if (!isAmmo) {
                const tempUser = { gameData: { inventory: JSON.parse(JSON.stringify(user.gameData.inventory)), inventoryMaxSlots: user.gameData.inventoryMaxSlots } };
                ingredients.forEach(ing => {
                    let toRemove = ing.amount * quantity;
                    for (let i = tempUser.gameData.inventory.length - 1; i >= 0; i--) {
                        if (tempUser.gameData.inventory[i].id === ing.itemId) {
                            const currentAmount = parseInt(tempUser.gameData.inventory[i].amount) || 1;
                            if (currentAmount <= toRemove) {
                                tempUser.gameData.inventory.splice(i, 1);
                                toRemove -= currentAmount;
                            } else {
                                tempUser.gameData.inventory[i].amount = currentAmount - toRemove;
                                toRemove = 0;
                            }
                            if (toRemove === 0) break;
                        }
                    }
                });

                const totalResult = (recipe.resultAmount || 1) * quantity;
                const remaining = addItemToInventory(tempUser, isShip ? shipItem : craftItem, state.SERVER_CONFIG, totalResult);
                if (remaining > 0) {
                    return socket.emit('gameNotification', { msg: `INVENTARIO LLENO: Libera espacio para recibir el ítem fabricado.`, type: 'error' });
                }
            }

            // v620.0: Validar visibilidad de munición ANTES de descontar dinero e ingredientes
            if (isAmmo && visibilityGuard.isItemConfigHidden(state.SERVER_CONFIG, 'ammo', resultItemId)) {
                return socket.emit('gameNotification', { msg: 'ERROR: Receta no disponible.', type: 'error' });
            }

            // Descontar dinero
            user.gameData.hubs = (user.gameData.hubs || 0) - hubsCost;
            user.gameData.ohcu = (user.gameData.ohcu || 0) - ohcuCost;

            // Consumir ingredientes
            ingredients.forEach(ing => {
                let toRemove = ing.amount * quantity;
                for (let i = user.gameData.inventory.length - 1; i >= 0; i--) {
                    if (user.gameData.inventory[i].id === ing.itemId) {
                        const currentAmount = parseInt(user.gameData.inventory[i].amount) || 1;
                        if (currentAmount <= toRemove) {
                            user.gameData.inventory.splice(i, 1);
                            toRemove -= currentAmount;
                        } else {
                            user.gameData.inventory[i].amount = currentAmount - toRemove;
                            toRemove = 0;
                        }
                        if (toRemove === 0) break;
                    }
                }
            });

            const resultAmount = (recipe.resultAmount || 1) * quantity;
            
            if (isShip) {
                // v700.0: Entrega como ítem consumible (vendible en el Mercado). El jugador
                // debe USARLO para desbloquear la nave en su hangar.
                const newShipItem = { ...shipItem, instanceId: Date.now() + Math.random().toString(36).substr(2, 5) };
                addItemToInventory(user, newShipItem, state.SERVER_CONFIG, resultAmount);
            } else if (isAmmo) {
                // v620.0: Ojito de visibilidad — munición hidden no se puede fabricar
                if (visibilityGuard.isItemConfigHidden(state.SERVER_CONFIG, 'ammo', resultItemId)) {
                    return socket.emit('gameNotification', { msg: 'ERROR: Receta no disponible.', type: 'error' });
                }
                let ammoType = "mine";
                if (resultItemId.startsWith("am_l")) ammoType = "laser";
                else if (resultItemId.startsWith("am_me")) ammoType = "melee";
                else if (resultItemId.startsWith("am_m")) ammoType = "missile";
                else if (resultItemId.startsWith("am_n")) ammoType = "mine";
                else if (resultItemId.startsWith("am_h")) ammoType = "heal";
                else if (resultItemId.startsWith("am_s")) ammoType = "siphon";
                else if (resultItemId.startsWith("am_e")) ammoType = "emp";

                const tierIndex = 0;
                
                if (!user.gameData.ammo) {
                    user.gameData.ammo = { 
                        laser: [0], 
                        missile: [0], 
                        mine: [0],
                        melee: [0],
                        heal: [0],
                        siphon: [0],
                        emp: [0],
                        electron: [0]
                    };
                }
                if (!user.gameData.ammo[ammoType] || !Array.isArray(user.gameData.ammo[ammoType])) user.gameData.ammo[ammoType] = [0];

                const oldAmmo = user.gameData.ammo[ammoType][0] || 0;
                const newArr = [oldAmmo + resultAmount];
                user.gameData.ammo[ammoType] = newArr;

                user.markModified(`gameData.ammo.${ammoType}`);
                user.markModified('gameData.ammo');
            } else {
                const newItem = { ...craftItem, instanceId: Date.now() + Math.random().toString(36).substr(2, 5) };
                addItemToInventory(user, newItem, state.SERVER_CONFIG, resultAmount);
            }

            user.markModified('gameData.inventory');
            user.markModified('gameData.hubs');
            user.markModified('gameData.ohcu');
            user.markModified('gameData');

            await user.save();
            socket.dbUser = user;

            p.ammo = JSON.parse(JSON.stringify(user.gameData.ammo));
            p.hubs = user.gameData.hubs;
            p.ohcu = user.gameData.ohcu;
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));

            sendInventoryData(socket, user);

            socket.emit('gameNotification', { msg: quantity > 1 ? `¡CRAFTEO EXITOSO: ${quantity}x ${recipe.name}!` : `¡CRAFTEO EXITOSO: ${recipe.name}!`, type: 'success' });
        } catch (e) {
            console.error('[CRAFTING-ERROR]', e);
            socket.emit('gameNotification', { msg: 'Error interno al procesar el crafteo.', type: 'error' });
        }
    });

    // Helper compartido: consume 1 expansor de ranura de inventario[idx] y desbloquea +1 slot
    async function applySlotExpanderConsumption(p, user, idx, slotType) {
        const inventory = user.gameData.inventory || [];
        const item = inventory[idx];
        if (!item) return;

        const isAdmin = security.isAdminSocket(socket);
        if (!isAdmin && visibilityGuard.isItemConfigHidden(state.SERVER_CONFIG, 'slotExpanders', item.id)) {
            return socket.emit('gameNotification', { msg: 'ERROR: Expansor no disponible.', type: 'error' });
        }

        const check = canInstallSlotExpander(user, slotType, state.SERVER_CONFIG);
        if (!check.ok) {
            return socket.emit('gameNotification', { msg: check.msg, type: 'error' });
        }

        const currentAmt = parseInt(item.amount) || 1;
        if (currentAmt > 1) {
            item.amount = currentAmt - 1;
        } else {
            inventory.splice(idx, 1);
        }

        if (!user.gameData.extraSlots || typeof user.gameData.extraSlots !== 'object') {
            user.gameData.extraSlots = { w: 0, s: 0, e: 0 };
        }
        user.gameData.extraSlots[slotType] = (parseInt(user.gameData.extraSlots[slotType]) || 0) + 1;

        user.markModified('gameData.inventory');
        user.markModified('gameData.extraSlots');
        user.markModified('gameData');
        await user.save();
        socket.dbUser = user;

        p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));
        p.extraSlots = JSON.parse(JSON.stringify(user.gameData.extraSlots));

        const updatedSlots = getPlayerEffectiveSlots(user, state.SERVER_CONFIG);
        sendInventoryData(socket, user);
        socket.emit('gameNotification', {
            msg: `🧩 ¡RANURA DESBLOQUEADA! Ahora tenés ${updatedSlots[slotType]} ranura(s) en ${check.catLabel}.`,
            type: 'success'
        });
    }

    // v700.0: USAR ÍTEM CONSUMIBLE (nave fabricada/comprada o expansor de ranura)
    socket.on('useConsumableItem', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }
        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'BODEGA BLOQUEADA: No puedes usar ítems durante una Raid de extracción.', type: 'error' });
        }
        const lock = checkCombatLock(p);
        if (lock.locked) {
            return socket.emit('gameNotification', {
                msg: `ERROR: Sistemas calientes. Espera ${lock.remaining}s fuera de combate para usar ítems.`,
                type: 'error'
            });
        }

        try {
            p.isProcessingInventory = true;
            const { instanceId } = data || {};
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const inventory = user.gameData.inventory || [];
            const idx = inventory.findIndex(it => it.instanceId === instanceId);
            if (idx === -1) {
                return socket.emit('gameNotification', { msg: 'Ítem no encontrado en tu inventario.', type: 'error' });
            }
            const item = inventory[idx];
            const itype = String(item.type || '').toLowerCase();

            // Caso A: Expansor de Ranuras de Nave
            const masterExp = (state.SERVER_CONFIG?.shopItems?.slotExpanders || []).find(x => String(x.id) === String(item.id));
            const grantSlot = String(item.grantSlot || (masterExp && masterExp.grantSlot) || '').toLowerCase();
            if (itype === 'consumible' && ['w', 's', 'e'].includes(grantSlot)) {
                await applySlotExpanderConsumption(p, user, idx, grantSlot);
                return;
            }

            // Caso B: Nave desbloqueable
            if (itype !== 'consumible' || item.grantShip === undefined) {
                return socket.emit('gameNotification', { msg: 'Este ítem no es utilizable.', type: 'error' });
            }

            const shipId = parseInt(item.grantShip);
            const shipMaster = (state.SERVER_CONFIG.shipModels || []).find(s => String(s.id) === String(shipId));
            if (!shipMaster || shipMaster.hidden) {
                return socket.emit('gameNotification', { msg: 'ERROR: Nave no disponible.', type: 'error' });
            }
            const ownedIds = (user.gameData.ownedShips || []).map(String);
            if (ownedIds.includes(String(shipId))) {
                return socket.emit('gameNotification', { msg: `Ya posees la nave ${shipMaster.name}. No la pierdas: vende el ítem a otro piloto.`, type: 'error' });
            }

            // Consumir el ítem y otorgar la nave al hangar
            inventory.splice(idx, 1);
            if (!user.gameData.ownedShips) user.gameData.ownedShips = [];
            user.gameData.ownedShips.push(shipId);
            user.markModified('gameData.ownedShips');
            if (!user.gameData.equippedByShip) user.gameData.equippedByShip = {};
            let ebs = user.gameData.equippedByShip;
            let hasKey = (ebs instanceof Map) ? ebs.has(String(shipId)) : ebs[String(shipId)];
            if (!hasKey) {
                if (ebs instanceof Map) ebs.set(String(shipId), { w: [], s: [], e: [], x: [] });
                else ebs[String(shipId)] = { w: [], s: [], e: [], x: [] };
                user.markModified('gameData.equippedByShip');
            }

            user.markModified('gameData.inventory');
            user.markModified('gameData');
            await user.save();
            socket.dbUser = user;

            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));

            sendInventoryData(socket, user);
            socket.emit('gameNotification', { msg: `🎉 ¡NAVE DESBLOQUEADA: ${shipMaster.name}! Ya está en tu hangar.`, type: 'success' });
        } catch (e) {
            console.error('[USE-CONSUMABLE-ERROR]', e);
            socket.emit('gameNotification', { msg: 'Error interno al usar el ítem.', type: 'error' });
        } finally {
            p.isProcessingInventory = false;
        }
    });

    // INSTALAR EXPANSOR DESDE BOTÓN '+' DE LA NAVE
    socket.on('installSlotExpander', async (_data) => {
        return socket.emit('gameNotification', { msg: 'Los expansores de ranuras han sido deshabilitados.', type: 'warning' });
    });

    socket.on('installSlotExpander_disabled_legacy', async (data) => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }
        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'BODEGA BLOQUEADA: No puedes modificar ranuras durante una Raid.', type: 'error' });
        }
        const lock = checkCombatLock(p);
        if (lock.locked) {
            return socket.emit('gameNotification', {
                msg: `ERROR: Sistemas calientes. Espera ${lock.remaining}s fuera de combate para ampliar ranuras.`,
                type: 'error'
            });
        }

        try {
            p.isProcessingInventory = true;
            const slotType = String(data?.slotType || '').toLowerCase();
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const check = canInstallSlotExpander(user, slotType, state.SERVER_CONFIG);
            if (!check.ok) {
                return socket.emit('gameNotification', { msg: check.msg, type: 'error' });
            }

            const expandersMaster = state.SERVER_CONFIG?.shopItems?.slotExpanders || [];
            const isAdmin = security.isAdminSocket(socket);
            const inventory = user.gameData.inventory || [];
            const idx = inventory.findIndex(it => {
                if (!it) return false;
                const master = expandersMaster.find(m => String(m.id) === String(it.id));
                if (master && master.hidden && !isAdmin) return false;
                const g = String(it.grantSlot || (master && master.grantSlot) || '').toLowerCase();
                return g === slotType;
            });

            if (idx === -1) {
                return socket.emit('gameNotification', {
                    msg: `No tenés un Expansor de ${check.catLabel} en la mochila. Fabricalo en Crafteo o compralo en el Mercado.`,
                    type: 'error'
                });
            }

            await applySlotExpanderConsumption(p, user, idx, slotType);
        } catch (e) {
            console.error('[INSTALL-SLOT-EXPANDER-ERROR]', e);
            socket.emit('gameNotification', { msg: 'Error interno al instalar expansor.', type: 'error' });
        } finally {
            p.isProcessingInventory = false;
        }
    });

    // RECONFIGURACIÓN DE CHASIS (RESPEC DE SLOTS A 1+1+1)
    socket.on('respecSlots', async () => {
        return socket.emit('gameNotification', { msg: 'Los expansores de ranuras han sido deshabilitados.', type: 'warning' });
    });

    socket.on('respecSlots_disabled_legacy', async () => {
        if (!socket.dbUser || !state.players[socket.id]) return;
        const p = state.players[socket.id];

        if (p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'error' });
        }
        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'BODEGA BLOQUEADA: No puedes reconfigurar tu nave durante una Raid.', type: 'error' });
        }
        const lock = checkCombatLock(p);
        if (lock.locked) {
            return socket.emit('gameNotification', {
                msg: `ERROR: Sistemas calientes. Espera ${lock.remaining}s fuera de combate para reconfigurar.`,
                type: 'error'
            });
        }

        try {
            p.isProcessingInventory = true;
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const baseShip = getBaseShip(state.SERVER_CONFIG);
            const limits = normalizeSlotLimits(baseShip ? baseShip.slotLimits : null);
            if (!limits.respecEnabled) {
                return socket.emit('gameNotification', { msg: 'La reconfiguración de ranuras está deshabilitada.', type: 'error' });
            }

            const curExtra = user.gameData.extraSlots || { w: 0, s: 0, e: 0 };
            const ew = Math.max(0, parseInt(curExtra.w) || 0);
            const es = Math.max(0, parseInt(curExtra.s) || 0);
            const ee = Math.max(0, parseInt(curExtra.e) || 0);
            if (ew + es + ee <= 0) {
                return socket.emit('gameNotification', { msg: 'Tu nave ya está en la configuración base (1W + 1S + 1E).', type: 'warning' });
            }

            if ((user.gameData.hubs || 0) < limits.respecCostHubs || (user.gameData.ohcu || 0) < limits.respecCostOhcu) {
                return socket.emit('gameNotification', {
                    msg: `FONDOS INSUFICIENTES: Requiere ${limits.respecCostHubs} Hubs y ${limits.respecCostOhcu} Ohcu.`,
                    type: 'error'
                });
            }

            // Calcular módulos excedentes (> 1 por categoría) que volverán a la mochila
            const rawEquip = user.gameData.equipped || { w: [], s: [], e: [], x: [] };
            const toUnequip = [];
            ['w', 's', 'e'].forEach(cat => {
                if (Array.isArray(rawEquip[cat]) && rawEquip[cat].length > 1) {
                    toUnequip.push(...rawEquip[cat].slice(1));
                }
            });

            // Dry-run de espacio en inventario antes de modificar nada
            const tempUser = {
                gameData: {
                    inventory: JSON.parse(JSON.stringify(user.gameData.inventory || [])),
                    inventoryMaxSlots: user.gameData.inventoryMaxSlots || state.SERVER_CONFIG.inventoryConfig?.defaultMaxSlots || 30
                }
            };
            const maxInvSlots = tempUser.gameData.inventoryMaxSlots;
            if (tempUser.gameData.inventory.length + toUnequip.length > maxInvSlots) {
                return socket.emit('gameNotification', {
                    msg: `MOCHILA LLENA: Necesitás al menos ${toUnequip.length} espacio(s) libre(s) para guardar tus módulos equipados antes de reconfigurar.`,
                    type: 'error'
                });
            }
            toUnequip.forEach(it => tempUser.gameData.inventory.push(JSON.parse(JSON.stringify(it))));

            const refundEntries = [];
            if (limits.respecRefundItems) {
                const expandersMaster = state.SERVER_CONFIG?.shopItems?.slotExpanders || [];
                [['w', ew], ['s', es], ['e', ee]].forEach(([cat, qty]) => {
                    if (qty <= 0) return;
                    const master = expandersMaster.find(x => String(x.grantSlot || '').toLowerCase() === cat);
                    if (master) {
                        const rem = addItemToInventory(tempUser, {
                            id: master.id,
                            name: master.name,
                            type: 'consumible',
                            grantSlot: cat,
                            base: 0,
                            rarity: master.rarity || 0,
                            color: master.color || '#ffffff',
                            icon: master.icon || '',
                            soulbound: master.soulbound === true
                        }, state.SERVER_CONFIG, qty);
                        if (rem > 0) refundEntries.push({ err: true });
                        else refundEntries.push({ master, cat, qty });
                    }
                });
                if (refundEntries.some(r => r.err)) {
                    return socket.emit('gameNotification', {
                        msg: 'MOCHILA LLENA: Libera más espacio en tu mochila para recibir los expansores reembolsados.',
                        type: 'error'
                    });
                }
            }

            // Aplicar cambios reales de forma atómica
            user.gameData.hubs = (user.gameData.hubs || 0) - limits.respecCostHubs;
            user.gameData.ohcu = (user.gameData.ohcu || 0) - limits.respecCostOhcu;

            const newEquip = {
                w: Array.isArray(rawEquip.w) ? rawEquip.w.slice(0, 1) : [],
                s: Array.isArray(rawEquip.s) ? rawEquip.s.slice(0, 1) : [],
                e: Array.isArray(rawEquip.e) ? rawEquip.e.slice(0, 1) : [],
                x: Array.isArray(rawEquip.x) ? rawEquip.x : []
            };
            toUnequip.forEach(it => user.gameData.inventory.push(it));
            refundEntries.forEach(({ master, cat, qty }) => {
                addItemToInventory(user, {
                    id: master.id,
                    name: master.name,
                    type: 'consumible',
                    grantSlot: cat,
                    base: 0,
                    rarity: master.rarity || 0,
                    color: master.color || '#ffffff',
                    icon: master.icon || '',
                    soulbound: master.soulbound === true
                }, state.SERVER_CONFIG, qty);
            });

            user.gameData.extraSlots = { w: 0, s: 0, e: 0 };
            user.gameData.equipped = newEquip;
            const shipKey = String(user.gameData.currentShipId || 1);
            if (!user.gameData.equippedByShip) user.gameData.equippedByShip = {};
            if (user.gameData.equippedByShip instanceof Map) user.gameData.equippedByShip.set(shipKey, newEquip);
            else user.gameData.equippedByShip[shipKey] = newEquip;

            user.markModified('gameData.inventory');
            user.markModified('gameData.equipped');
            user.markModified('gameData.equippedByShip');
            user.markModified('gameData.extraSlots');
            user.markModified('gameData.hubs');
            user.markModified('gameData.ohcu');
            user.markModified('gameData');
            await user.save();
            socket.dbUser = user;

            p.hubs = user.gameData.hubs;
            p.ohcu = user.gameData.ohcu;
            p.inventory = JSON.parse(JSON.stringify(user.gameData.inventory));
            p.equipped = newEquip;
            p.extraSlots = { w: 0, s: 0, e: 0 };

            calculateFinalStats(p, state.SERVER_CONFIG);
            p.hp = Math.min(p.hp, p.maxHp);
            p.shield = Math.min(p.shield, p.maxShield);

            io.to(`zone_${p.zone}`).emit('playerStatSync', {
                id: socket.id,
                hp: p.hp, shield: p.shield,
                maxHp: p.maxHp, maxShield: p.maxShield,
                speed: p.speed || 300
            });
            sendInventoryData(socket, user);
            socket.emit('gameNotification', {
                msg: '🔄 ¡CHASIS RECONFIGURADO! Tus ranuras volvieron a 1W + 1S + 1E.',
                type: 'success'
            });
        } catch (e) {
            console.error('[RESPEC-SLOTS-ERROR]', e);
            socket.emit('gameNotification', { msg: 'Error interno al reconfigurar ranuras.', type: 'error' });
        } finally {
            p.isProcessingInventory = false;
        }
    });
}

module.exports = { registerInventoryHandlers, getCategorizedInventory, checkCombatLock, getMasterItemConfig, addItemToInventory, sendInventoryData };
