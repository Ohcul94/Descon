/**
 * statCalculator.js
 * Calcula las estadísticas finales de un jugador sumando base + ítems + talentos.
 * v2.0: Soporte dinámico para árbol visual de talentos.
 */
const security = require('../utils/security');
const { checkRequirements } = require('./equipRequirements');
const { resolveShipModel } = require('../utils/shipUtils');

/**
 * Calcula los bonuses de talentos desde el skillTree y talentsConfig.
 * Todos los valores se guardan como decimal (0.02 = 2% por nivel).
 */
function getTalentBonuses(skillTree, talentsConfig) {
    const bonuses = {
        hp_pct: 0, sh_pct: 0, dmg_pct: 0, speed_pct: 0,
        hp_regen: 0, shield_regen: 0, armor_pct: 0,
        energy_efficiency: 0, stability: 0,
        crit_chance: 0, crit_dmg: 0,
        fire_rate_pct: 0, evasion_pct: 0,
        cooldown_reduction: 0, cooldown_reduction_flat: 0,
        cast_time_reduction: 0, cast_time_reduction_flat: 0,
        ignore_shield_pct: 0, accuracy_pct: 0,
        ammo_bonus_pct: 0, laser_dmg_pct: 0,
        repair_cost_reduction: 0, minimap_range: 0,
        ohcu_kill_bonus: 0, shop_discount: 0,
        group_bonus: 0, boss_loot_bonus: 0,
        dash_distance: 0,
        heal_pct: 0, heal_pct_flat: 0,
        // Nuevos efectos PoE / Básicos / Equipamiento / Slots / Esferas
        sphere_stats_pct: 0,
        shield_equip_pct: 0,
        engine_equip_pct: 0,
        weapon_equip_pct: 0,
        ult_passive_pct: 0,
        basic_dmg_pct: 0,
        basic_finisher_dmg_pct: 0,
        basic_passive_power_pct: 0,
        combo_duration_pct: 0,
        bonus_slot_w: 0,
        bonus_slot_s: 0,
        bonus_slot_e: 0,
        keystone_battery_pct: 0
    };

    // Asegurar que skillTree tenga arrays para todas las categorías conocidas
    const talentsConfig2 = talentsConfig || {};
    const categories = talentsConfig2.categories || [];
    const tree = skillTree || {};
    const allTalents = Array.isArray(talentsConfig2.talents) ? talentsConfig2.talents : [];
    categories.forEach(c => {
        const count = allTalents.filter(t => t && t.category === c.id).length;
        if (!tree[c.id] || !Array.isArray(tree[c.id])) {
            tree[c.id] = Array(Math.max(count, 1)).fill(0);
        } else if (tree[c.id].length < count) {
            while (tree[c.id].length < count) tree[c.id].push(0);
        }
    });

    if (!talentsConfig2.talents || !Array.isArray(talentsConfig2.talents)) {
        return bonuses;
    }

    const talents = talentsConfig2.talents;
    for (const t of talents) {
        const cat = t.category || '';
        const branch = tree[cat] || [];
        const talentsInCat = talents.filter(x => x.category === cat);
        const idx = talentsInCat.indexOf(t);
        const maxLvl = Number(t.maxLevel) || 5;
        const rawLvl = Math.floor(Number(branch[idx]) || 0);
        const lvl = Math.min(Math.max(0, rawLvl), maxLvl);
        if (lvl <= 0) continue;
        const effects = t.effects || {};
        const effectsMeta = t.effectsMeta || {};
        for (const [key, val] of Object.entries(effects)) {
            const meta = effectsMeta[key] || {};
            const numVal = Number(val) || 0;
            if (meta.flat) {
                const flatKey = key + '_flat';
                if (bonuses.hasOwnProperty(flatKey)) {
                    bonuses[flatKey] += numVal * lvl;
                } else if (bonuses.hasOwnProperty(key)) {
                    bonuses[key] += numVal * lvl;
                } else {
                    bonuses[flatKey] = (bonuses[flatKey] || 0) + numVal * lvl;
                }
            } else if (bonuses.hasOwnProperty(key)) {
                bonuses[key] += numVal * lvl;
            } else {
                // Claves dinámicas de talentos (weapon:..., ammo:..., skill:...)
                bonuses[key] = (bonuses[key] || 0) + numVal * lvl;
            }
        }
    }

    return bonuses;
}

function calculateFinalStats(player, config) {
    if (!player || !config) return;

    const isAdmin = !!(player.isAdmin || security.isAdmin(player.user));

    // 1. Obtener Base de la Nave (heredado desde la Nave Base)
    const shipId = player.currentShipId || 1;
    const model = resolveShipModel(shipId, config);
    
    let baseHp = 2000;
    let baseShield = 1000;
    let baseSpeed = 400;

    if (model) {
        baseHp = model.hp || 2000;
        baseShield = model.shield || 1000;
        baseSpeed = model.speed || 400;
    }

    // 1b. Bonificaciones de Talentos (calculadas antes para amplificar equipo, esferas y definitiva)
    const talentsConfig = config?.talentsConfig;
    const skillTree = player.skillTree || {};
    const talentBonuses = getTalentBonuses(skillTree, talentsConfig);
    const shieldEquipMult = Math.max(0.1, 1.0 + (Number(talentBonuses.shield_equip_pct) || 0));
    const engineEquipMult = Math.max(0.1, 1.0 + (Number(talentBonuses.engine_equip_pct) || 0));
    const sphereStatsMult = Math.max(0.1, 1.0 + (Number(talentBonuses.sphere_stats_pct) || 0));
    const ultPassiveMult = Math.max(0.1, 1.0 + (Number(talentBonuses.ult_passive_pct) || 0));

    // 2. Sumar ítems equipados y modificadores
    let itemHp = 0;
    let itemShield = 0;
    let itemSpeed = 0;
    let hpModFlat = 0;
    let hpModPct = 0;
    let speedModFlat = 0;
    let speedModPct = 0;
    let shieldModFlat = 0;
    let shieldModPct = 0;

    function readMod(item, fieldName, masterList) {
        if (masterList) {
            const master = masterList.find(m => String(m.id) === String(item.id));
            if (master && master.hidden && !isAdmin) return { val: 0, type: 'percent' };
            if (master && master[fieldName] !== undefined) {
                return {
                    val: Number(master[fieldName]) || 0,
                    type: master[fieldName + 'Type'] || 'percent'
                };
            }
        }
        if (item.hasOwnProperty(fieldName) || item[fieldName] !== undefined) {
            return {
                val: Number(item[fieldName]) || 0,
                type: item[fieldName + 'Type'] || 'percent'
            };
        }
        return { val: 0, type: 'percent' };
    }

    function isHiddenItem(item, masterList) {
        if (!masterList) return false;
        const master = masterList.find(m => String(m.id) === String(item.id));
        return !!(master && master.hidden && !isAdmin);
    }

    if (player.equipped) {
        if (Array.isArray(player.equipped.w)) {
            const masterWeapons = config?.shopItems?.weapons;
            player.equipped.w.forEach(item => {
                if (isHiddenItem(item, masterWeapons)) return;
                const sp = readMod(item, 'speedMod', masterWeapons);
                if (sp.type === 'flat') speedModFlat += sp.val;
                else speedModPct += sp.val;
                const hp = readMod(item, 'hpMod', masterWeapons);
                if (hp.type === 'flat') hpModFlat += hp.val;
                else hpModPct += hp.val;
                const sh = readMod(item, 'shieldMod', masterWeapons);
                if (sh.type === 'flat') shieldModFlat += sh.val;
                else shieldModPct += sh.val;
            });
        }
        if (Array.isArray(player.equipped.s)) {
            const masterShields = config?.shopItems?.shields;
            player.equipped.s.forEach(item => {
                if (isHiddenItem(item, masterShields)) return;
                itemShield += (Number(item.base) || 0) * shieldEquipMult;
                const hp = readMod(item, 'hpMod', masterShields);
                if (hp.type === 'flat') hpModFlat += hp.val * shieldEquipMult;
                else hpModPct += hp.val * shieldEquipMult;
                const sh = readMod(item, 'shieldMod', masterShields);
                if (sh.type === 'flat') shieldModFlat += sh.val * shieldEquipMult;
                else shieldModPct += sh.val * shieldEquipMult;
                const sp = readMod(item, 'speedMod', masterShields);
                if (sp.type === 'flat') speedModFlat += sp.val * shieldEquipMult;
                else speedModPct += sp.val * shieldEquipMult;
            });
        }
        if (Array.isArray(player.equipped.e)) {
            const masterEngines = config?.shopItems?.engines;
            player.equipped.e.forEach(item => {
                if (isHiddenItem(item, masterEngines)) return;
                itemSpeed += (Number(item.base) || 0) * engineEquipMult;
                const sh = readMod(item, 'shieldMod', masterEngines);
                if (sh.type === 'flat') shieldModFlat += sh.val * engineEquipMult;
                else shieldModPct += sh.val * engineEquipMult;
                const hp = readMod(item, 'hpMod', masterEngines);
                if (hp.type === 'flat') hpModFlat += hp.val * engineEquipMult;
                else hpModPct += hp.val * engineEquipMult;
                const sp = readMod(item, 'speedMod', masterEngines);
                if (sp.type === 'flat') speedModFlat += sp.val * engineEquipMult;
                else speedModPct += sp.val * engineEquipMult;
            });
        }
        if (Array.isArray(player.equipped.x)) {
            const masterExtras = config?.shopItems?.extra;
            player.equipped.x.forEach(item => {
                if (isHiddenItem(item, masterExtras)) return;
                itemHp += (Number(item.base) || 0);
            });
        }
    }

    // 2b. Bonificaciones de Esferas equipadas (sistema dinámico)
    let sphereDmgPct = 0;
    const masterSpheres = config?.shopItems?.spheres || [];
    if (Array.isArray(player.spheres)) {
        player.spheres.forEach(slot => {
            const sphereItem = slot.sphere;
            if (!sphereItem || typeof sphereItem !== 'object') return;
            const master = masterSpheres.find(m => String(m.id) === String(sphereItem.id));
            if (master && master.hidden && !isAdmin) return;
            const src = master || sphereItem;
            const rawStats = src.stats || {};
            const sphereStats = Array.isArray(rawStats)
                ? rawStats
                : Object.entries(rawStats).map(([k, v]) => ({ key: k, val: v }));
            sphereStats.forEach(e => {
                const key = e.key;
                const numVal = (Number(e.val) || 0) * sphereStatsMult;
                if (key === 'hpMod') hpModFlat += numVal;
                else if (key === 'shieldMod') shieldModFlat += numVal;
                else if (key === 'speedMod') speedModFlat += numVal;
                else if (key === 'hpPct') hpModPct += numVal * 100;
                else if (key === 'shieldPct') shieldModPct += numVal * 100;
                else if (key === 'speedPct') speedModPct += numVal * 100;
                else if (key === 'dmgPct' || key === 'dmg_pct') sphereDmgPct += (Math.abs(numVal) < 1 ? numVal : numVal / 100);
                else if (key === 'dmgMod' && Math.abs(numVal) < 1) sphereDmgPct += numVal;
            });
        });
    }

    // 3. Sumar daño de Esferas a Talentos
    talentBonuses.dmg_pct = (talentBonuses.dmg_pct || 0) + sphereDmgPct;

    // 3b. Pasiva de Especialización de la Definitiva (Slot 3)
    player.ultimatePassiveActive = false;
    player._ultExecuteDmgPct = 0;
    player._ultCcReductionPct = 0;
    player._ultHealSpeedBuffPct = 0;
    const ultKey = player.equippedUltimate ? String(player.equippedUltimate) : '';
    const ultCfg = (ultKey && config && config.skillsData) ? config.skillsData[ultKey] : null;
    if (ultCfg && ultCfg.isUltimate) {
        const activeReq = checkRequirements(player, ultCfg.requirements || [], config);
        if (activeReq.ok) {
            const passive = ultCfg.passive || {};
            const passiveReq = checkRequirements(player, passive.requirements || [], config);
            if (passiveReq.ok) {
                player.ultimatePassiveActive = true;
                const ps = passive.stats || {};
                hpModPct += (Number(ps.hpPct) || 0) * ultPassiveMult;
                shieldModPct += (Number(ps.shieldPct) || 0) * ultPassiveMult;
                speedModPct += (Number(ps.speedPct) || 0) * ultPassiveMult;
                talentBonuses.dmg_pct += ((Number(ps.dmgPct) || 0) / 100) * ultPassiveMult;
                talentBonuses.fire_rate_pct += ((Number(ps.fireRatePct) || 0) / 100) * ultPassiveMult;
                talentBonuses.heal_pct += ((Number(ps.healPct) || 0) / 100) * ultPassiveMult;
                talentBonuses.cooldown_reduction += ((Number(ps.cooldownReduction) || 0) / 100) * ultPassiveMult;
                talentBonuses.cast_time_reduction += ((Number(ps.castTimeReductionPct) || 0) / 100) * ultPassiveMult;
                player._ultExecuteDmgPct = (Number(ps.executeDmgPct) || 0) * ultPassiveMult;
                player._ultCcReductionPct = (Number(ps.ccReductionPct) || 0) * ultPassiveMult;
                player._ultHealSpeedBuffPct = (Number(ps.healSpeedBuffPct) || 0) * ultPassiveMult;
            }
        }
    }

    // 4. Aplicar Modificadores de Equipamiento
    const hpModMult = Math.max(0.1, 1.0 + (hpModPct / 100));
    const speedModMult = Math.max(0.2, 1.0 + (speedModPct / 100));
    const shieldModMult = Math.max(0.1, 1.0 + (shieldModPct / 100));

    // 5. Calcular Totales Finales (base + items) * (1 + talent_bonus) * (1 + item_mod)
    let rawMaxHp = Math.round((baseHp + itemHp + hpModFlat) * Math.max(0.15, 1.0 + talentBonuses.hp_pct) * hpModMult);
    let rawMaxShield = Math.round((baseShield + itemShield + shieldModFlat) * Math.max(0.15, 1.0 + talentBonuses.sh_pct) * shieldModMult);

    // Keystone Batería Viva: convierte parte de la vida máxima en escudo máximo extra
    const batteryPct = Math.max(0, Math.min(0.8, Number(talentBonuses.keystone_battery_pct) || 0));
    if (batteryPct > 0) {
        const converted = Math.round(rawMaxHp * batteryPct);
        rawMaxHp = Math.max(100, rawMaxHp - converted);
        rawMaxShield += Math.round(converted * 1.5);
    }

    player.maxHp = rawMaxHp;
    player.maxShield = rawMaxShield;

    let currentSpeed = (baseSpeed + itemSpeed + speedModFlat) * speedModMult * Math.max(0.3, 1.0 + talentBonuses.speed_pct);
    if (player.electronSpeedBuffEndTime && player.electronSpeedBuffEndTime > Date.now()) {
        const bonusPct = (player.electronSpeedBuffPct || 0) / 100;
        const stacks = player.electronSpeedBuffStacks || 1;
        currentSpeed = currentSpeed * (1.0 + (bonusPct * stacks));
    }
    if (player.ultSpeedBuffUntil && player.ultSpeedBuffUntil > Date.now() && Number(player.ultSpeedBuffPct) > 0) {
        currentSpeed = currentSpeed * (1.0 + (Number(player.ultSpeedBuffPct) / 100));
    }
    player.speed = Math.round(currentSpeed);

    // 6. Guardar talent bonuses para uso en gameLoop (regen, etc.)
    player._talentBonuses = talentBonuses;

    // Sanity Check
    if (player.hp > player.maxHp) player.hp = player.maxHp;
    if (player.shield > player.maxShield) player.shield = player.maxShield;

    player.baseHp = baseHp;
    player.baseShield = baseShield;
}

module.exports = {
    calculateFinalStats,
    getTalentBonuses,
    applyHealTalentBonus,
    evaluateProgressiveSpeedBonus,
    getSkillSpeedBonus
};

function applySpeedCurveRatio(ratio, curve) {
    const r = Math.max(0, Math.min(1, ratio));
    if (curve === 'smooth') {
        return r * r * (3 - 2 * r);
    }
    return r;
}

/**
 * Evalúa el bono de velocidad extra (px/s) de una curva progresiva en el instante elapsedMs.
 */
function evaluateProgressiveSpeedBonus(cfg, elapsedMs) {
    if (!cfg || elapsedMs < 0) return 0;
    const startSpeed = Math.max(0, Number(cfg.startSpeed) || 0);
    const maxSpeed = Math.max(0, Number(cfg.maxSpeed) || 0);
    const rampUpMs = Math.max(0, Number(cfg.rampUpMs) || 0);
    const holdMaxMs = Math.max(0, Number(cfg.holdMaxMs) || 0);
    const rampDownMs = Math.max(0, Number(cfg.rampDownMs) || 0);
    const curve = cfg.speedCurve === 'smooth' ? 'smooth' : 'linear';

    if (elapsedMs < rampUpMs && rampUpMs > 0) {
        const r = applySpeedCurveRatio(elapsedMs / rampUpMs, curve);
        return startSpeed + (maxSpeed - startSpeed) * r;
    }
    const afterHold = rampUpMs + holdMaxMs;
    if (elapsedMs < afterHold) {
        return maxSpeed;
    }
    const totalMs = afterHold + rampDownMs;
    if (elapsedMs < totalMs && rampDownMs > 0) {
        const downElapsed = elapsedMs - afterHold;
        const r = applySpeedCurveRatio(downElapsed / rampDownMs, curve);
        return maxSpeed * (1 - r);
    }
    return 0;
}

/**
 * Devuelve la velocidad extra (px/s) activa de Hyper-Dash y Turbo-Impulso en el instante `now`.
 */
function getSkillSpeedBonus(player, now = Date.now()) {
    if (!player) return 0;
    let bonus = 0;
    if (player.dashSpeedBuff && now >= player.dashSpeedBuff.startTime && now < player.dashSpeedBuff.endTime) {
        bonus += Math.max(0, Number(player.dashSpeedBuff.speedBonus) || 0);
    }
    if (player.turboSpeedBuff && now >= player.turboSpeedBuff.startTime && now < player.turboSpeedBuff.endTime) {
        bonus += evaluateProgressiveSpeedBonus(player.turboSpeedBuff, now - player.turboSpeedBuff.startTime);
    }
    if (player._basicAttackSpeedBuff && now < (player._basicAttackSpeedBuff.expiresAt || 0)) {
        const stacks = Math.max(0, Number(player._basicAttackSpeedBuff.stacks) || 0);
        const pctPerStack = Math.max(0, Number(player._basicAttackSpeedBuff.pctPerStack) || 0);
        if (stacks > 0 && pctPerStack > 0) {
            bonus += (Number(player.speed) || 300) * ((stacks * pctPerStack) / 100);
        }
    }
    return bonus;
}

/**
 * Aplica el bonus de talentos de Curación (heal_pct / heal_pct_flat) a una cantidad de curación.
 * heal_pct es porcentual (0.02 = +2%); heal_pct_flat suma puntos fijos.
 */
function applyHealTalentBonus(player, amount) {
    const base = Math.max(0, Number(amount) || 0);
    const b = (player && player._talentBonuses) || {};
    const pct = Number(b.heal_pct) || 0;
    const flat = Number(b.heal_pct_flat) || 0;
    return Math.max(0, base * (1 + pct) + flat);
}
