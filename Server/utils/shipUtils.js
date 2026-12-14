/**
 * shipUtils.js
 * Sistema centralizado de Nave Base + Herencia de Skins + Límites dinámicos de slots.
 */

const DEFAULT_BASE_SLOTS = { w: 1, s: 1, e: 1, x: 1 };
const DEFAULT_SLOT_LIMITS = {
    maxW: 5,
    maxS: 5,
    maxE: 5,
    maxTotal: 8,
    respecEnabled: true,
    respecCostHubs: 50000,
    respecCostOhcu: 0,
    respecRefundItems: false
};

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
 * Calcula los slots efectivos de un jugador sumando base (1W+1S+1E+1X) + extraSlots crafteados,
 * acotados por los límites configurados en la Nave Base.
 */
function getPlayerEffectiveSlots(userOrPlayer, config) {
    const base = getBaseShip(config);
    const limits = normalizeSlotLimits(base ? base.slotLimits : null);
    const rawExtra = (userOrPlayer && userOrPlayer.gameData)
        ? (userOrPlayer.gameData.extraSlots || {})
        : ((userOrPlayer && userOrPlayer.extraSlots) || {});

    let extraW = Math.max(0, parseInt(rawExtra.w) || 0);
    let extraS = Math.max(0, parseInt(rawExtra.s) || 0);
    let extraE = Math.max(0, parseInt(rawExtra.e) || 0);

    // Tope por categoría individual (incluye el 1 base)
    extraW = Math.min(extraW, Math.max(0, limits.maxW - 1));
    extraS = Math.min(extraS, Math.max(0, limits.maxS - 1));
    extraE = Math.min(extraE, Math.max(0, limits.maxE - 1));

    // Tope global (maxTotal incluye los 3 base: 1W + 1S + 1E)
    const maxCraftableTotal = Math.max(0, limits.maxTotal - 3);
    let sumExtra = extraW + extraS + extraE;
    if (sumExtra > maxCraftableTotal) {
        let excess = sumExtra - maxCraftableTotal;
        const reduceE = Math.min(extraE, excess); extraE -= reduceE; excess -= reduceE;
        const reduceS = Math.min(extraS, excess); extraS -= reduceS; excess -= reduceS;
        const reduceW = Math.min(extraW, excess); extraW -= reduceW;
    }

    // Slots extra otorgados por talentos (bonus_slot_w / bonus_slot_s / bonus_slot_e)
    let talentSlotW = 0, talentSlotS = 0, talentSlotE = 0;
    if (userOrPlayer && userOrPlayer._talentBonuses) {
        talentSlotW = Math.max(0, Math.floor(Number(userOrPlayer._talentBonuses.bonus_slot_w) || 0));
        talentSlotS = Math.max(0, Math.floor(Number(userOrPlayer._talentBonuses.bonus_slot_s) || 0));
        talentSlotE = Math.max(0, Math.floor(Number(userOrPlayer._talentBonuses.bonus_slot_e) || 0));
    } else if (config && config.talentsConfig && Array.isArray(config.talentsConfig.talents)) {
        const tree = (userOrPlayer && userOrPlayer.gameData)
            ? (userOrPlayer.gameData.skillTree || {})
            : ((userOrPlayer && userOrPlayer.skillTree) || {});
        const allT = config.talentsConfig.talents;
        const byCat = {};
        for (const t of allT) {
            if (!t || !t.category) continue;
            if (!byCat[t.category]) byCat[t.category] = [];
            byCat[t.category].push(t);
        }
        for (const [cat, list] of Object.entries(byCat)) {
            const branch = Array.isArray(tree[cat]) ? tree[cat] : [];
            for (let i = 0; i < list.length; i++) {
                const lvl = Math.min(Number(list[i].maxLevel) || 5, Math.max(0, Math.floor(Number(branch[i]) || 0)));
                if (lvl <= 0 || !list[i].effects) continue;
                talentSlotW += Math.floor((Number(list[i].effects.bonus_slot_w) || 0) * lvl);
                talentSlotS += Math.floor((Number(list[i].effects.bonus_slot_s) || 0) * lvl);
                talentSlotE += Math.floor((Number(list[i].effects.bonus_slot_e) || 0) * lvl);
            }
        }
    }

    return {
        w: 1 + extraW + Math.min(3, talentSlotW),
        s: 1 + extraS + Math.min(3, talentSlotS),
        e: 1 + extraE + Math.min(3, talentSlotE),
        x: 1 // Extras fijo en 1
    };
}

/**
 * Valida si el jugador puede instalar +1 slot en la categoría indicada ('w' | 's' | 'e').
 */
function canInstallSlotExpander(userOrPlayer, slotType, config) {
    const st = String(slotType || '').toLowerCase();
    if (!['w', 's', 'e'].includes(st)) {
        return { ok: false, msg: 'Tipo de ranura inválido.' };
    }
    const base = getBaseShip(config);
    const limits = normalizeSlotLimits(base ? base.slotLimits : null);
    const eff = getPlayerEffectiveSlots(userOrPlayer, config);

    const catMaxKey = st === 'w' ? 'maxW' : (st === 's' ? 'maxS' : 'maxE');
    const catLabel = st === 'w' ? 'Armas (W)' : (st === 's' ? 'Escudos (S)' : 'Motores (E)');
    const maxForCat = limits[catMaxKey];

    if (eff[st] >= maxForCat) {
        return { ok: false, msg: `Ya alcanzaste el máximo de ranuras en ${catLabel} (${eff[st]}/${maxForCat}).` };
    }

    const currentTotal = eff.w + eff.s + eff.e;
    if (currentTotal >= limits.maxTotal) {
        return { ok: false, msg: `Ya alcanzaste el máximo total de ranuras de la nave (${currentTotal}/${limits.maxTotal}).` };
    }

    return { ok: true, limits, effective: eff, catLabel };
}

module.exports = {
    DEFAULT_BASE_SLOTS,
    DEFAULT_SLOT_LIMITS,
    getBaseShip,
    normalizeSlotLimits,
    normalizeShipConfig,
    resolveShipModel,
    getPlayerEffectiveSlots,
    canInstallSlotExpander
};
