/**
 * shipUtils.js
 * Sistema centralizado de Nave Base + Herencia de Skins + Límites dinámicos de slots.
 */

const DEFAULT_BASE_SLOTS = { w: 1, s: 1, e: 1, x: 1 };
const DEFAULT_SLOT_LIMITS = {
    maxW: 1,
    maxS: 1,
    maxE: 1,
    maxTotal: 3,
    respecEnabled: false,
    respecCostHubs: 0,
    respecCostOhcu: 0,
    respecRefundItems: false
};

const ROLE_TO_INTERNAL_SPHERE = {
    ataque:   { id: 'esfera_roja',     name: 'Módulo de Ataque',   color: '#7d3531', type: 'ataque' },
    defensa:  { id: 'esfera_azul',     name: 'Módulo de Defensa',  color: '#389c99', type: 'defensa' },
    curacion: { id: 'esfera_verde',    name: 'Módulo de Curación', color: '#4f902c', type: 'curacion' },
    utilidad: { id: 'esfera_amarilla', name: 'Módulo de Utilidad', color: '#e5fb3c', type: 'utilidad' }
};

const SLOT_ORDER_MAP = [
    { idx: 0, equipKey: 'w', shopCat: 'weapons', slotLabel: 'Arma',       defaultRole: 'ataque' },
    { idx: 1, equipKey: 's', shopCat: 'shields', slotLabel: 'Escudo',     defaultRole: 'defensa' },
    { idx: 2, equipKey: 'e', shopCat: 'engines', slotLabel: 'Propulsión', defaultRole: 'utilidad' },
    { idx: 3, equipKey: 'x', shopCat: 'extras',  slotLabel: 'Módulo',     defaultRole: 'utilidad' }
];

/**
 * Obtiene la Nave Base desde config.shipModels (isBase === true, o id === 1, o la primera).
 */
function getBaseShip(config) {
    const list = (config && Array.isArray(config.shipModels)) ? config.shipModels : [];
    if (list.length === 0) return null;
    return list.find(s => s && s.isBase === true)
        || list.find(s => s && Number(s.id) === 1)
        || list[0];
}

/**
 * Normaliza los límites de slots de la Nave Base garantizando mínimos válidos:
 * Base fija: 1W + 1S + 1E = 3 slots (Extras X siempre es 1 fijo).
 */
function normalizeSlotLimits(rawLimits) {
    const src = (rawLimits && typeof rawLimits === 'object') ? rawLimits : {};
    const maxW = Math.max(1, parseInt(src.maxW) || DEFAULT_SLOT_LIMITS.maxW);
    const maxS = Math.max(1, parseInt(src.maxS) || DEFAULT_SLOT_LIMITS.maxS);
    const maxE = Math.max(1, parseInt(src.maxE) || DEFAULT_SLOT_LIMITS.maxE);
    const maxTotal = Math.max(3, parseInt(src.maxTotal) || DEFAULT_SLOT_LIMITS.maxTotal);
    const respecEnabled = src.respecEnabled !== false;
    const respecCostHubs = Math.max(0, parseInt(src.respecCostHubs) || 0);
    const respecCostOhcu = Math.max(0, parseInt(src.respecCostOhcu) || 0);
    const respecRefundItems = src.respecRefundItems === true;
    return {
        maxW,
        maxS,
        maxE,
        maxTotal,
        respecEnabled,
        respecCostHubs,
        respecCostOhcu,
        respecRefundItems
    };
}

/**
 * Normaliza config.shipModels in-place:
 * - Garantiza una única Nave Base con isBase: true, slots base {w:1, s:1, e:1, x:1} y slotLimits.
 * - Marca el resto de naves como skins (inheritsBase: true) limpiando stats/slots propios obsoletos.
 */
function normalizeShipConfig(config) {
    if (!config || !Array.isArray(config.shipModels) || config.shipModels.length === 0) return config;

    const base = getBaseShip(config);
    if (!base) return config;

    base.isBase = true;
    delete base.inheritsBase;
    base.hp = Math.max(1, Number(base.hp) || 3000);
    base.shield = Math.max(0, Number(base.shield) || 1000);
    base.speed = Math.max(1, Number(base.speed) || 250);
    base.vision = Math.max(100, Number(base.vision) || 1300);
    base.baseDmg = (base.baseDmg !== undefined) ? Number(base.baseDmg) : 100;
    base.slots = { ...DEFAULT_BASE_SLOTS };
    base.slotLimits = normalizeSlotLimits(base.slotLimits);
    if (!base.prices || typeof base.prices !== 'object') {
        base.prices = { hubs: 0, ohcu: 0 };
    }

    config.shipModels.forEach(ship => {
        if (!ship || ship === base) return;
        ship.isBase = false;
        ship.inheritsBase = true;
        delete ship.hp;
        delete ship.shield;
        delete ship.speed;
        delete ship.vision;
        delete ship.baseDmg;
        delete ship.base_damage;
        delete ship.slots;
        delete ship.slotLimits;
        if (!ship.prices || typeof ship.prices !== 'object') {
            ship.prices = { hubs: 0, ohcu: 0 };
        }
    });

    return config;
}

/**
 * Devuelve una vista resuelta de la nave indicada, combinando los datos visuales/comerciales
 * de la skin con las estadísticas, slots base y límites heredados de la Nave Base.
 */
function resolveShipModel(shipOrId, config) {
    const list = (config && Array.isArray(config.shipModels)) ? config.shipModels : [];
    const base = getBaseShip(config);

    let target = null;
    if (shipOrId && typeof shipOrId === 'object') {
        target = shipOrId;
    } else if (shipOrId !== undefined && shipOrId !== null) {
        const sid = Number(shipOrId);
        target = list.find(s => s && Number(s.id) === sid) || null;
    }
    const source = target || base;
    if (!source && !base) return null;

    const baseStats = base || source;
    const limits = normalizeSlotLimits(baseStats.slotLimits);

    return {
        ...(source || {}),
        id: source ? source.id : baseStats.id,
        name: source ? source.name : baseStats.name,
        isBase: !!(source && base && Number(source.id) === Number(base.id)),
        inheritsBase: !(source && base && Number(source.id) === Number(base.id)),
        hp: Number(baseStats.hp) || 2000,
        shield: Number(baseStats.shield) || 1000,
        speed: Number(baseStats.speed) || 250,
        vision: Number(baseStats.vision) || 1300,
        baseDmg: (baseStats.baseDmg !== undefined) ? Number(baseStats.baseDmg) : 100,
        slots: { ...DEFAULT_BASE_SLOTS },
        slotLimits: limits,
        prices: (source && source.prices) ? { ...source.prices } : { hubs: 0, ohcu: 0 }
    };
}

/**
 * Sistema unificado de 4 slots únicos: siempre 1 Arma, 1 Escudo, 1 Motor/Alas y 1 Módulo/Proa.
 */
function getPlayerEffectiveSlots(_userOrPlayer, _config) {
    return { w: 1, s: 1, e: 1, x: 1 };
}

/**
 * Los expansores de slots están deshabilitados en el sistema unificado de 4 slots.
 */
function canInstallSlotExpander(_userOrPlayer, _slotType, _config) {
    return { ok: false, msg: 'La nave utiliza 4 ranuras fijas (1 por categoría).' };
}

function _resolveItemRole(itemId, shopCat, defaultRole, config) {
    if (!itemId) return defaultRole;
    const list = (config && config.shopItems && Array.isArray(config.shopItems[shopCat])) ? config.shopItems[shopCat] : [];
    const found = list.find(it => it && it.id === itemId);
    const rawRole = String((found && found.role) || defaultRole || 'utilidad').toLowerCase().trim();
    if (rawRole === 'curación') return 'curacion';
    return ROLE_TO_INTERNAL_SPHERE[rawRole] ? rawRole : defaultRole;
}

/**
 * Adaptador transparente: proyecta los 4 ítems equipados (w[0], s[0], e[0], x[0])
 * hacia los 4 slots internos de habilidades/sinergias (gameData.spheres[0..3]).
 * Mantiene 100% compatibles Combos, Talentos, Aggro, Bosses, Ataques Básicos y Skills.
 */
function syncEquippedToRoleSlots(userOrPlayer, config) {
    const isUser = !!(userOrPlayer && userOrPlayer.gameData);
    const eq = isUser ? (userOrPlayer.gameData.equipped || {}) : ((userOrPlayer && userOrPlayer.equipped) || {});
    let spheres = isUser ? userOrPlayer.gameData.spheres : (userOrPlayer && userOrPlayer.spheres);
    if (!Array.isArray(spheres)) spheres = [];

    const nextSpheres = [];
    for (const def of SLOT_ORDER_MAP) {
        const prev = (spheres[def.idx] && typeof spheres[def.idx] === 'object') ? spheres[def.idx] : {};
        const arr = Array.isArray(eq[def.equipKey]) ? eq[def.equipKey] : [];
        const equippedItem = arr.length > 0 ? arr[0] : null;
        const itemId = equippedItem ? (typeof equippedItem === 'string' ? equippedItem : (equippedItem.id || equippedItem.itemId || '')) : '';

        if (!itemId) {
            nextSpheres.push({
                name: def.slotLabel,
                type: 'any',
                color: '#ffffff',
                sphere: null,
                equipped: null
            });
            continue;
        }

        const role = _resolveItemRole(itemId, def.shopCat, def.defaultRole, config);
        const meta = ROLE_TO_INTERNAL_SPHERE[role] || ROLE_TO_INTERNAL_SPHERE.utilidad;

        // Conservar la skill equipada en el slot si es compatible con el nuevo rol
        let keptSkill = prev.equipped || null;
        if (keptSkill && typeof keptSkill === 'object') {
            const skType = String(keptSkill.type || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
            if (skType && skType !== meta.type) {
                keptSkill = null;
            }
        }

        nextSpheres.push({
            name: def.slotLabel,
            type: meta.type,
            color: meta.color,
            sphere: {
                id: meta.id,
                name: meta.name,
                color: meta.color,
                role: meta.type,
                sourceItemId: itemId
            },
            equipped: keptSkill
        });
    }

    if (isUser) {
        userOrPlayer.gameData.spheres = nextSpheres;
    } else if (userOrPlayer) {
        userOrPlayer.spheres = nextSpheres;
    }
    return nextSpheres;
}

module.exports = {
    DEFAULT_BASE_SLOTS,
    DEFAULT_SLOT_LIMITS,
    ROLE_TO_INTERNAL_SPHERE,
    SLOT_ORDER_MAP,
    getBaseShip,
    normalizeSlotLimits,
    normalizeShipConfig,
    resolveShipModel,
    getPlayerEffectiveSlots,
    canInstallSlotExpander,
    syncEquippedToRoleSlots
};
