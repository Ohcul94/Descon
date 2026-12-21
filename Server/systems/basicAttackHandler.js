/**
 * basicAttackHandler.js
 * Sistema autoritativo de Ataques Básicos (4 arquetipos + Pasivas Únicas configurables desde AdminDash).
 * La autoridad siempre reside en el servidor: cooldowns, combo, daño, críticos, trayectorias
 * (melee/ranged/bumerán/tesla), colisiones en grid y efectos pasivos se calculan aquí.
 */

const User = require('../models/User');
const Logger = require('../utils/logger');
const { handleEnemyDeath } = require('./enemyLogic');
const { applyHealTalentBonus } = require('./statCalculator');
const { resolveShipModel } = require('../utils/shipUtils');
const { isSafeZone, normalizeZone, isSameZone, checkCombatLock } = require('../utils/zoneUtils');
const { checkAndProcessDeathDrop } = require('./deathDropHelper');
const { computeSplitDamage } = require('./deathRecap');
const combatTracker = require('./combatTracker');
const comboSystem = require('./comboSystem');
const { checkRequirements } = require('./equipRequirements');
const { areInSamePartyBySocket, isFriendlyFireEnabled, recordPlayerCombat } = require('../utils/partyUtils');
const { applyDebuff } = require('../utils/debuffUtils');
const { isPointInStructure, raycastStructureSegment } = require('../utils/spawnValidator');
const { getBasicAttacksConfig, sanitizeBasicAttackSelection } = require('./basicAttackConfig');
const StealthSkill = require('./skills/StealthSkill');

const AOI_CELL_SIZE = 500;
const AOI_CELL_RADIUS = 3;

function readDmgModFromItem(item, serverConfig, catHint = '') {
    if (!item) return { val: 0, type: 'percent' };
    const idLow = String(item.id || '').toLowerCase();
    const catKey = catHint === 'w' ? 'weapons'
        : (catHint === 'e' ? 'engines'
        : (catHint === 's' ? 'shields'
        : (idLow.startsWith('en') ? 'engines' : (idLow.startsWith('w') ? 'weapons' : 'shields'))));
    const list = serverConfig && serverConfig.shopItems && serverConfig.shopItems[catKey];
    if (Array.isArray(list)) {
        const master = list.find(sh => String(sh.id) === String(item.id));
        if (master && master.dmgMod !== undefined) {
            return { val: Number(master.dmgMod) || 0, type: master.dmgModType || 'percent' };
        }
    }
    if (item.dmgMod !== undefined) {
        return { val: Number(item.dmgMod) || 0, type: item.dmgModType || 'percent' };
    }
    return { val: 0, type: 'percent' };
}

function getEffectiveFireRateMult(player, now, styleCfg = null) {
    let red = 0;
    if (player && player._talentBonuses) {
        red += Math.abs(Number(player._talentBonuses.fire_rate_pct) || 0);
        if (styleCfg && styleCfg.id) {
            red += Number(player._talentBonuses[`basic:${styleCfg.id}:fireRate`]) || 0;
        }
        red += Number(player._talentBonuses.basic_fire_rate_pct) || 0;
    }
    if (player && player._basicAttackFrenzy && now < (player._basicAttackFrenzy.expiresAt || 0)) {
        const stacks = Math.max(0, Number(player._basicAttackFrenzy.stacks) || 0);
        const pctPer = Math.max(0, Number(player._basicAttackFrenzy.pctPerStack) || 0);
        red += (stacks * pctPer) / 100;
    }
    return Math.max(0.25, 1.0 - Math.min(0.75, red));
}

function getBasicCastTimeMs(styleCfg, player) {
    if (!styleCfg) return 0;
    const base = Math.max(0, Number(styleCfg.castTimeMs) || 0);
    if (base <= 0) return 0;
    let red = 0;
    if (player && player._talentBonuses) {
        red += Math.abs(Number(player._talentBonuses.cast_time_reduction) || 0);
        red += Math.abs(Number(player._talentBonuses[`basic:${styleCfg.id}:castTimeMs`]) || 0);
    }
    if (player && player.ultCastBuffUntil && player.ultCastBuffUntil > Date.now()) {
        red += 0.4;
    }
    return Math.max(25, Math.round(base * Math.max(0.1, 1.0 - Math.min(0.9, red))));
}

function clearBasicPendingCast(p) {
    if (p && p.pendingCast) {
        if (p.pendingCastTimeout) {
            try { clearTimeout(p.pendingCastTimeout); } catch (e) {}
        }
        p.pendingCast = null;
        p.pendingCastTimeout = null;
    }
}

function calculatePlayerBasicDamage(player, styleCfg, isFinisher, serverConfig, isCritRoll) {
    const shipId = player.currentShipId || 1;
    const model = resolveShipModel(shipId, serverConfig);
    let baseDamage = (model && model.baseDmg !== undefined) ? Number(model.baseDmg) : 100;

    if (player.equipped && Array.isArray(player.equipped.w)) {
        const masterWeapons = serverConfig && serverConfig.shopItems && serverConfig.shopItems.weapons;
        player.equipped.w.forEach(item => {
            if (!item) return;
            const master = Array.isArray(masterWeapons)
                ? masterWeapons.find(w => String(w.id) === String(item.id))
                : null;
            if (master && master.hidden && !player.isAdmin) return;
            let baseVal = Number(item.base) || 0;
            if (!baseVal && master) baseVal = Number(master.base) || 0;
            baseDamage += baseVal;
        });
    }

    let dmgModFlat = 0;
    let dmgModPct = 0;
    if (player.equipped) {
        ['w', 's', 'e'].forEach(cat => {
            if (Array.isArray(player.equipped[cat])) {
                player.equipped[cat].forEach(item => {
                    const mod = readDmgModFromItem(item, serverConfig, cat);
                    if (mod.type === 'flat') dmgModFlat += mod.val;
                    else dmgModPct += mod.val;
                });
            }
        });
    }
    const dmgModMult = 1.0 + (dmgModPct / 100);

    let weaponTalentBonus = Number(player._talentBonuses?.weapon_equip_pct) || 0;
    if (player._talentBonuses && player.equipped && Array.isArray(player.equipped.w)) {
        player.equipped.w.forEach(w => {
            if (w && w.id && player._talentBonuses[`weapon:${w.id}:base`]) {
                weaponTalentBonus += Number(player._talentBonuses[`weapon:${w.id}:base`]) || 0;
            }
        });
    }

    const talentMult = 1.0 + (Number(player._talentBonuses?.dmg_pct) || 0) + (Number(player._talentBonuses?.laser_dmg_pct) || 0) + weaponTalentBonus;
    const basicStyleBonus = 1.0
        + (Number(player._talentBonuses?.basic_dmg_pct) || 0)
        + (Number(player._talentBonuses?.[`basic:${styleCfg.id}:damage`]) || 0)
        + (isFinisher ? (Number(player._talentBonuses?.basic_finisher_dmg_pct) || 0) : 0);
    const ultDmgBuff = (player.ultDamageBuffUntil && player.ultDamageBuffUntil > Date.now()) ? ((Number(player.ultDamageBuffPct) || 25) / 100) : 0;

    const baseStylePct = Math.max(10, Number(styleCfg.damagePct) || 100);
    const finStylePct = (styleCfg.finisherDamagePct !== undefined && styleCfg.finisherDamagePct !== null && styleCfg.finisherDamagePct !== '')
        ? Math.max(10, Number(styleCfg.finisherDamagePct) || 100)
        : Math.round(baseStylePct * Math.max(1, Number(styleCfg.finisherMult) || 1));
    const activeStylePct = (isFinisher ? finStylePct : baseStylePct) / 100;

    // El porcentaje del ataque básico se aplica sobre el Ataque Total de la nave (incluye dmgMod de ítems, talentos y buffs)
    const totalShipAttack = ((baseDamage * talentMult * dmgModMult) + dmgModFlat) * (1 + ultDmgBuff);
    let dmg = totalShipAttack * activeStylePct * Math.max(0.25, basicStyleBonus);

    const critChance = Math.max(0, Math.min(0.95, (Number(player._talentBonuses?.crit_chance) || 0) + (Number(player._talentBonuses?.[`basic:${styleCfg.id}:critChance`]) || 0) + ((Number(styleCfg.critBonusPct) || 0) / 100)));
    const isCrit = typeof isCritRoll === 'boolean' ? isCritRoll : (Math.random() < critChance);
    if (isCrit) {
        const critMult = 1.5 + Math.max(0, Number(player._talentBonuses?.crit_dmg) || 0);
        dmg *= critMult;
    }

    return {
        damage: Math.max(1, Math.round(dmg)),
        isCrit
    };
}

function emitToZoneAOI(socket, io, state, originPlayer, eventName, payload) {
    const z = originPlayer.zone;
    const isSpecial = typeof z === 'string' && (z.startsWith('arena_') || z.startsWith('extract_') || z.startsWith('dungeon'));
    if (isSpecial) {
        io.to(`zone_${normalizeZone(z)}`).emit(eventName, payload);
        return;
    }
    const fCx = Math.floor((originPlayer.x || 0) / AOI_CELL_SIZE);
    const fCy = Math.floor((originPlayer.y || 0) / AOI_CELL_SIZE);
    const zonePlayers = (state.playersByZone && state.playersByZone[z]) || {};
    for (const other of Object.values(zonePlayers)) {
        if (!other || !other.socketId) continue;
        const oCx = Math.floor((other.x || 0) / AOI_CELL_SIZE);
        const oCy = Math.floor((other.y || 0) / AOI_CELL_SIZE);
        if (Math.abs(fCx - oCx) <= AOI_CELL_RADIUS && Math.abs(fCy - oCy) <= AOI_CELL_RADIUS) {
            io.to(other.socketId).emit(eventName, payload);
        }
    }
}

function isValidPvpBasicTarget(attacker, victim, state) {
    if (!attacker || !victim || victim.socketId === attacker.socketId) return false;
    if (!attacker.pvpEnabled || !victim.pvpEnabled) return false;
    if (!isSameZone(attacker.zone, victim.zone) || victim.isDead || victim.isInvulnerable || victim.inStrangeDimension) return false;

    const mapCfg = state.SERVER_CONFIG?.mapsConfig?.[String(victim.zone)] || state.SERVER_CONFIG?.mapsConfig?.[victim.zone] || null;
    const friendlyParty = isFriendlyFireEnabled(mapCfg);
    if (!friendlyParty && areInSamePartyBySocket(attacker.socketId, victim.socketId, state)) return false;

    const friendlyClan = !!(mapCfg && mapCfg.friendlyFireClan);
    if (!friendlyClan && attacker.clanId && victim.clanId && String(attacker.clanId) === String(victim.clanId)) return false;

    return true;
}

function collectValidTargetsInRadius(attacker, cx, cy, radius, state) {
    const targets = [];
    const r = Math.max(20, Number(radius) || 200);
    const cellRange = Math.max(1, Math.ceil((r + 90) / ((state.grid && state.grid.cellSize) || 500)));
    if (state.grid && typeof state.grid.getNearbyEnemies === 'function') {
        const nearbyEnemies = state.grid.getNearbyEnemies(cx, cy, attacker.zone, cellRange) || [];
        for (const e of nearbyEnemies) {
            if (!e || e.isDead || e.isDeadProcessed || e.hp <= 0) continue;
            if (!isSameZone(attacker.zone, e.zone)) continue;
            const d = Math.hypot((e.x || 0) - cx, (e.y || 0) - cy);
            if (d <= r + 40) {
                targets.push({ entity: e, isPvP: false, dist: d });
            }
        }
    } else if (state.grid && typeof state.grid.getNearbyEntities === 'function') {
        const res = state.grid.getNearbyEntities(cx, cy, attacker.zone, cellRange) || {};
        const nearbyEnemies = Array.isArray(res.enemies) ? res.enemies : [];
        for (const e of nearbyEnemies) {
            if (!e || e.isDead || e.isDeadProcessed || e.hp <= 0) continue;
            if (!isSameZone(attacker.zone, e.zone)) continue;
            const d = Math.hypot((e.x || 0) - cx, (e.y || 0) - cy);
            if (d <= r + 40) {
                targets.push({ entity: e, isPvP: false, dist: d });
            }
        }
    }
    if (attacker.pvpEnabled && state.playersByZone && state.playersByZone[attacker.zone]) {
        for (const other of Object.values(state.playersByZone[attacker.zone])) {
            if (!isValidPvpBasicTarget(attacker, other, state)) continue;
            const d = Math.hypot((other.x || 0) - cx, (other.y || 0) - cy);
            if (d <= r + 28) {
                targets.push({ entity: other, isPvP: true, dist: d });
            }
        }
    }
    targets.sort((a, b) => a.dist - b.dist);
    return targets;
}

function normalizeAngleDiff(a, b) {
    let diff = a - b;
    while (diff > Math.PI) diff -= Math.PI * 2;
    while (diff < -Math.PI) diff += Math.PI * 2;
    return Math.abs(diff);
}

function applyPreDamagePassiveModifiers(attacker, target, passiveCfg, isFinisher, isCrit) {
    if (!passiveCfg || passiveCfg.enabled === false) return 1.0;
    const eff = passiveCfg.effectType;
    const params = passiveCfg.effectParams || {};
    if (eff === 'bonus_vs_shield') {
        if ((Number(target.shield) || 0) > 0) {
            return 1.0 + (Math.max(0, Number(params.bonusPct) || 0) / 100);
        }
    } else if (eff === 'execute_bonus') {
        const maxHp = Math.max(1, Number(target.maxHp) || 1);
        const hpRatio = Math.max(0, Number(target.hp) || 0) / maxHp;
        const threshold = Math.max(1, Math.min(99, Number(passiveCfg.lowHpThresholdPct) || 35)) / 100;
        if (passiveCfg.trigger === 'target_low_hp') {
            if (hpRatio <= threshold) {
                return 1.0 + (Math.max(0, Number(params.bonusPct) || 0) / 100);
            }
        } else if (passiveCfg.trigger !== 'on_finisher' || isFinisher) {
            if (passiveCfg.trigger !== 'on_crit' || isCrit) {
                return 1.0 + ((1.0 - hpRatio) * (Math.max(0, Number(params.bonusPct) || 0) / 100));
            }
        }
    }
    return 1.0;
}

function checkPassiveTriggerMatches(attacker, target, passiveCfg, { isFinisher, isCrit, isKill, isMoving, now }) {
    if (!passiveCfg || passiveCfg.enabled === false) return false;
    const chance = passiveCfg.triggerChancePct !== undefined ? Number(passiveCfg.triggerChancePct) : 100;
    if (chance < 100 && Math.random() * 100 > chance) return false;

    const icdMs = Math.max(0, Number(passiveCfg.icdMs) || 0);
    if (icdMs > 0) {
        attacker._basicPassiveIcd = attacker._basicPassiveIcd || {};
        const lastIcd = Number(attacker._basicPassiveIcd[passiveCfg.id]) || 0;
        if (now - lastIcd < icdMs) return false;
    }

    const trig = passiveCfg.trigger || 'on_hit';
    let ok = false;
    switch (trig) {
        case 'on_hit':
            ok = true;
            break;
        case 'on_finisher':
            ok = !!isFinisher;
            break;
        case 'on_kill':
            ok = !!isKill;
            break;
        case 'while_moving':
            ok = !!isMoving;
            break;
        case 'on_crit':
            ok = !!isCrit;
            break;
        case 'target_shielded':
            ok = (Number(target && target.shield) || 0) > 0;
            break;
        case 'target_low_hp': {
            const maxHp = Math.max(1, Number(target && target.maxHp) || 1);
            const pct = ((Number(target && target.hp) || 0) / maxHp) * 100;
            ok = pct <= (Number(passiveCfg.lowHpThresholdPct) || 35);
            break;
        }
        case 'every_n_hits': {
            const need = Math.max(1, Number(passiveCfg.triggerEveryN) || 3);
            attacker._basicPassiveHitCounter = (Number(attacker._basicPassiveHitCounter) || 0) + 1;
            if (attacker._basicPassiveHitCounter >= need) {
                attacker._basicPassiveHitCounter = 0;
                ok = true;
            }
            break;
        }
        default:
            ok = true;
    }

    if (ok && icdMs > 0) {
        attacker._basicPassiveIcd[passiveCfg.id] = now;
    }
    return ok;
}

function triggerBasicPassiveEffect({ attacker, target, isPvP, dealtDamage, isFinisher, isCrit, isKill, isMoving, passiveCfg, styleCfg, io, state, socket, allowSecondaryDamage = true }) {
    if (!passiveCfg || passiveCfg.enabled === false) return null;
    if (Array.isArray(passiveCfg.allowedCategories) && passiveCfg.allowedCategories.length > 0) {
        if (!styleCfg || !passiveCfg.allowedCategories.includes(styleCfg.category)) return null;
    }

    const now = Date.now();
    // Los modificadores puramente de daño (bonus_vs_shield, execute_bonus) ya se aplicaron antes del impacto
    if (passiveCfg.effectType === 'bonus_vs_shield' || passiveCfg.effectType === 'execute_bonus') {
        return null;
    }

    const matched = checkPassiveTriggerMatches(attacker, target, passiveCfg, { isFinisher, isCrit, isKill, isMoving, now });
    if (!matched) return null;

    const eff = passiveCfg.effectType;
    const params = passiveCfg.effectParams || {};
    const passivePowerMult = Math.max(0.5, 1.0 + (Number(attacker._talentBonuses?.basic_passive_power_pct) || 0));
    let notifyPayload = null;

    switch (eff) {
        case 'refresh_charge_pools': {
            const refreshed = comboSystem.refreshChargePools(attacker, {
                poolId: params.poolId || '*',
                resetDuration: params.resetDuration !== false,
                bonusMs: Number(params.bonusMs) || 2000
            }, state, socket, io);
            if (refreshed) {
                notifyPayload = { passiveId: passiveCfg.id, icon: passiveCfg.icon || '⏳', label: '⏳ CARGAS MANTENIDAS', color: passiveCfg.color || '#38bdf8' };
            }
            break;
        }
        case 'generate_charge_pool': {
            const poolId = String(params.poolId || '').trim();
            const stacks = Math.max(1, Number(params.stacks) || 1);
            const durOverride = Math.max(0, Number(params.durationMs) || 0);
            if (poolId && comboSystem.grantChargePoolStacks(attacker, poolId, stacks, state, socket, io, durOverride)) {
                notifyPayload = { passiveId: passiveCfg.id, icon: passiveCfg.icon || '⚡', label: `${passiveCfg.icon || '⚡'} +${stacks} CARGA`, color: passiveCfg.color || '#ffd166' };
            }
            break;
        }
        case 'cdr_spheres': {
            const refundMs = Math.round(Math.max(0, Number(params.refundMs) || 0) * passivePowerMult);
            if (refundMs > 0) {
                comboSystem.refundPlayerCooldowns(attacker, socket, refundMs, {
                    includeSpheres: true,
                    includeUltimate: !!params.includeUltimate,
                    includeAmmo: false
                });
            }
            break;
        }
        case 'cdr_ammo': {
            const refundMs = Math.round(Math.max(0, Number(params.refundMs) || 0) * passivePowerMult);
            if (refundMs > 0) {
                comboSystem.refundPlayerCooldowns(attacker, socket, refundMs, {
                    includeSpheres: false,
                    includeUltimate: false,
                    includeAmmo: true
                });
            }
            break;
        }
        case 'shield_restore': {
            if ((attacker.maxShield || 0) <= 0) break;
            const raw = Math.round((((attacker.maxShield || 0) * ((Number(params.pct) || 0) / 100)) + (Number(params.flat) || 0)) * passivePowerMult);
            if (raw <= 0) break;
            const before = attacker.shield || 0;
            attacker.shield = Math.min(attacker.maxShield, before + raw);
            const gained = Math.max(0, Math.round(attacker.shield - before));
            if (gained > 0) {
                io.to(`zone_${normalizeZone(attacker.zone)}`).emit('playerStatSync', {
                    id: attacker.socketId,
                    hp: Math.ceil(attacker.hp),
                    shield: Math.ceil(attacker.shield),
                    maxHp: attacker.maxHp,
                    maxShield: attacker.maxShield,
                    shieldPopup: gained
                });
            }
            break;
        }
        case 'hp_heal': {
            const rawFromDmg = Math.max(0, dealtDamage) * ((Number(params.dmgPct) || 0) / 100);
            const rawFromMax = (Number(attacker.maxHp) || 0) * ((Number(params.maxHpPct) || 0) / 100);
            const raw = Math.round((rawFromDmg + rawFromMax + (Number(params.flat) || 0)) * passivePowerMult);
            const healTotal = Math.round(applyHealTalentBonus(attacker, raw));
            if (healTotal <= 0) break;
            const before = attacker.hp || 0;
            attacker.hp = Math.min(attacker.maxHp, before + healTotal);
            const actual = Math.max(0, Math.round(attacker.hp - before));
            if (actual > 0) {
                combatTracker.trackHealingDone(attacker.socketId, attacker.socketId, actual, 'basic_passive_heal', state);
                io.to(`zone_${normalizeZone(attacker.zone)}`).emit('playerStatSync', {
                    id: attacker.socketId,
                    hp: Math.ceil(attacker.hp),
                    shield: Math.ceil(attacker.shield),
                    maxHp: attacker.maxHp,
                    maxShield: attacker.maxShield,
                    healPopup: actual
                });
            }
            break;
        }
        case 'speed_buff': {
            const maxStacks = Math.max(1, Number(params.maxStacks) || 4);
            const dur = Math.max(250, Number(params.durationMs) || 3000);
            const pctPerStack = Math.max(1, Number(params.speedPct) || 5);
            const prev = attacker._basicAttackSpeedBuff;
            const curStacks = (prev && now < prev.expiresAt) ? prev.stacks : 0;
            const nextStacks = Math.min(maxStacks, curStacks + 1);
            attacker._basicAttackSpeedBuff = { stacks: nextStacks, pctPerStack, expiresAt: now + dur };
            break;
        }
        case 'attack_speed_ramp': {
            const maxStacks = Math.max(1, Number(params.maxStacks) || 5);
            const dur = Math.max(500, Number(params.durationMs) || 3500);
            const pctPerStack = Math.max(1, Number(params.fireRatePct) || 8);
            const prev = attacker._basicAttackFrenzy;
            const curStacks = (prev && now < prev.expiresAt) ? prev.stacks : 0;
            const nextStacks = Math.min(maxStacks, curStacks + 1);
            attacker._basicAttackFrenzy = { stacks: nextStacks, pctPerStack, expiresAt: now + dur };
            break;
        }
        case 'apply_vulnerable': {
            if (!target || target.isDead || target.isDeadProcessed) break;
            const dur = Math.max(500, Number(params.durationMs) || 3500);
            const mult = 1.0 + (Math.max(1, Number(params.vulnPct) || 15) / 100);
            target.vulnerabilityUntil = Math.max(target.vulnerabilityUntil || 0, now + dur);
            target.vulnerabilityMult = Math.max(target.vulnerabilityMult || 1, mult);
            break;
        }
        case 'apply_slow': {
            if (!target || target.isDead || target.isDeadProcessed) break;
            const dur = Math.max(300, Number(params.durationMs) || 1500);
            const pct = Math.min(85, Math.max(5, Number(params.slowPct) || 25));
            if (isPvP) {
                applyDebuff(target, { type: 'slow', amount: pct, isPercentage: true, duration: dur }, io, attacker.user);
            } else {
                target.isSlowed = true;
                target.slowEndTime = Math.max(target.slowEndTime || 0, now + dur);
                target.slowAmount = Math.max(target.slowAmount || 0, pct);
                target.slowMultiplier = Math.min(target.slowMultiplier || 1.0, Math.max(0.15, 1 - (pct / 100)));
                target.lastSlowTime = now;
            }
            break;
        }
        case 'apply_bleed': {
            if (!target || target.isDead || target.isDeadProcessed) break;
            const dur = Math.max(1000, Number(params.durationMs) || 3000);
            const interval = Math.max(250, Number(params.tickIntervalMs) || 1000);
            const dps = Math.max(1, Math.round(((Math.max(0, dealtDamage) * ((Number(params.dpsDmgPct) || 0) / 100)) + (Number(params.dpsFlat) || 0)) * passivePowerMult));
            if (isPvP) {
                applyDebuff(target, { type: 'bleed', duration: dur, dps, tickInterval: interval }, io, attacker.user);
            } else {
                target.isBleeding = true;
                target.bleedEndTime = Math.max(target.bleedEndTime || 0, now + dur);
                target.bleedDps = dps;
                target.bleedInterval = interval;
                target.lastBleedTick = now;
                target.bleedOwnerSocketId = attacker.socketId;
            }
            break;
        }
        case 'echo_strike': {
            if (!allowSecondaryDamage || !target || target.isDead || target.isDeadProcessed || dealtDamage <= 0) break;
            const echoDmg = Math.max(1, Math.round(dealtDamage * ((Number(params.echoPct) || 40) / 100)));
            applyBasicDamageToTarget({
                attacker,
                target,
                isPvP,
                rawDamage: echoDmg,
                isCrit: false,
                isFinisher: false,
                isMoving,
                styleCfg,
                passiveCfg: null,
                allowSecondaryDamage: false,
                bulletTag: 'basic_echo',
                io,
                state,
                socket
            });
            notifyPayload = { passiveId: passiveCfg.id, icon: '✨', label: `✨ ECO +${echoDmg}`, color: passiveCfg.color || '#c084fc' };
            break;
        }
        case 'aoe_splash': {
            if (!allowSecondaryDamage || !target || dealtDamage <= 0) break;
            const radius = Math.max(40, Number(params.aoeRadius) || 160);
            const splashDmg = Math.max(1, Math.round(dealtDamage * ((Number(params.aoePct) || 50) / 100)));
            const areaTargets = collectValidTargetsInRadius(attacker, target.x || attacker.x, target.y || attacker.y, radius, state);
            for (const entry of areaTargets) {
                if (entry.entity === target) continue;
                applyBasicDamageToTarget({
                    attacker,
                    target: entry.entity,
                    isPvP: entry.isPvP,
                    rawDamage: splashDmg,
                    isCrit: false,
                    isFinisher: false,
                    isMoving,
                    styleCfg,
                    passiveCfg: null,
                    allowSecondaryDamage: false,
                    bulletTag: 'basic_splash',
                    io,
                    state,
                    socket
                });
            }
            notifyPayload = { passiveId: passiveCfg.id, icon: '💥', label: '💥 ONDA EXPANSIVA', color: passiveCfg.color || '#f59e0b', aoeX: target.x, aoeY: target.y, aoeRadius: radius };
            break;
        }
    }

    if (notifyPayload && socket) {
        socket.emit('basicAttackHit', notifyPayload);
    }
    return notifyPayload;
}

function applyBasicDamageToTarget({ attacker, target, isPvP, rawDamage, isCrit, isFinisher, isMoving, styleCfg, passiveCfg, allowSecondaryDamage = true, bulletTag = 'basic_attack', io, state, socket }) {
    if (!attacker || !target || target.isDead || target.isDeadProcessed) return { applied: false, damage: 0 };
    const now = Date.now();

    if (isPvP) {
        if (!isValidPvpBasicTarget(attacker, target, state)) return { applied: false, damage: 0 };
        let dmg = Math.max(1, Math.round(rawDamage));
        const mod = applyPreDamagePassiveModifiers(attacker, target, passiveCfg, isFinisher, isCrit);
        dmg = Math.max(1, Math.round(dmg * mod));

        if (target.vulnerabilityUntil && now < Number(target.vulnerabilityUntil)) {
            const vm = Math.max(1, Number(target.vulnerabilityMult) || 1);
            if (vm > 1) dmg = Math.max(dmg + 1, Math.round(dmg * vm));
        }
        if (target.ultDmgReductionUntil && target.ultDmgReductionUntil > now) {
            dmg = Math.round(dmg * Math.max(0.2, 1.0 - ((Number(target.ultDmgReductionPct) || 30) / 100)));
        }
        if (attacker._ultExecuteDmgPct > 0 && target.maxHp > 0 && (target.hp / target.maxHp) < 0.4) {
            dmg = Math.round(dmg * (1 + attacker._ultExecuteDmgPct / 100));
        }
        if (target.isAsleep && target.sleepWakeOnDamage !== false) {
            dmg = Math.round(dmg * (target.nightmareMultiplier || 2.0));
            target.isAsleep = false;
            target.isStunned = false;
            target.sleepEndTime = 0;
            target.sleepDmgPerSecond = 0;
            io.to(target.socketId).emit('stunState', { active: false });
        }

        const splitBasicPvp = computeSplitDamage(target, dmg);
        if (target.shield >= dmg) target.shield -= dmg;
        else { target.hp -= (dmg - target.shield); target.shield = 0; }

        combatTracker.trackDamageDealt(attacker.socketId, target.socketId, dmg, 'pvp', state);
        combatTracker.trackDamageTaken(target.socketId, attacker.socketId, dmg, 'pvp', state, {
            attackerName: attacker.user,
            attackerKind: 'player',
            sourceId: styleCfg?.id || 'basic',
            sourceName: (styleCfg?.name || 'Ataque Básico') + (isFinisher ? ' (Remate)' : ''),
            sourceCategory: 'basic',
            shieldDmg: splitBasicPvp.shieldDmg,
            hpDmg: splitBasicPvp.hpDmg,
            isCrit: !!isCrit
        });

        let isKill = false;
        if (target.hp <= 0) {
            target.hp = 0;
            target.isDead = true;
            isKill = true;
            checkAndProcessDeathDrop(target, io, state);
        }
        recordPlayerCombat(target, state, now);
        recordPlayerCombat(attacker, state, now);
        target.lastPvpCombatTime = now;
        attacker.lastPvpCombatTime = now;
        target.regenDelay = 15000;

        io.to(`zone_${normalizeZone(target.zone)}`).emit('playerStatSync', {
            id: target.socketId,
            hp: Math.ceil(target.hp),
            shield: Math.ceil(target.shield),
            maxHp: target.maxHp,
            maxShield: target.maxShield,
            isDead: target.isDead,
            isInvisible: target.isInvisible,
            isInvulnerable: !!target.isInvulnerable
        });

        triggerBasicPassiveEffect({
            attacker, target, isPvP: true, dealtDamage: dmg, isFinisher, isCrit, isKill, isMoving,
            passiveCfg, styleCfg, io, state, socket, allowSecondaryDamage
        });
        return { applied: true, damage: dmg, isKill };
    }

    // PvE
    const enemy = target;
    let isBlocked = !!enemy.isInvulnerable;
    if (!isBlocked && enemy.ai && enemy.ai._isDefenseSkillActive) {
        if (enemy.colorState) {
            if (attacker.colorState !== enemy.colorState.bossColor) {
                isBlocked = true;
                if (socket) socket.emit('combatLog', `⚠️ La barrera del Boss es ${String(enemy.colorState.bossColor || '').toUpperCase()}.`);
            }
        } else {
            isBlocked = true;
        }
    }
    if (!isBlocked && enemy.defState) {
        const dist = Math.hypot((attacker.x || 0) - (enemy.x || 0), (attacker.y || 0) - (enemy.y || 0));
        for (const mId of Object.keys(enemy.defState)) {
            const s = enemy.defState[mId];
            if (s && s.isActive && s.type === 'wall_dome' && dist > (Number(s.radius) || 300)) {
                isBlocked = true;
                if (socket) socket.emit('combatLog', `⚠️ El enemigo está protegido por un Muro de Energía.`);
                break;
            }
        }
    }
    if (isBlocked) {
        enemy.lastHit = now;
        recordPlayerCombat(attacker, state, now);
        return { applied: false, damage: 0 };
    }

    let dmg = Math.max(1, Math.round(rawDamage));
    const mod = applyPreDamagePassiveModifiers(attacker, enemy, passiveCfg, isFinisher, isCrit);
    dmg = Math.max(1, Math.round(dmg * mod));

    let isEnemyVulnerable = false;
    let activeVulnMult = 1;
    if (enemy.vulnerabilityUntil && now < Number(enemy.vulnerabilityUntil)) {
        activeVulnMult = Math.max(1, Number(enemy.vulnerabilityMult) || 1);
        if (activeVulnMult > 1) {
            isEnemyVulnerable = true;
            dmg = Math.max(dmg + 1, Math.round(dmg * activeVulnMult));
        }
    }
    if (attacker._ultExecuteDmgPct > 0 && enemy.maxHp > 0 && (enemy.hp / enemy.maxHp) < 0.4) {
        dmg = Math.round(dmg * (1 + attacker._ultExecuteDmgPct / 100));
    }

    if (enemy.reflectActive) {
        const reflectMult = enemy.reflectMult !== undefined ? Number(enemy.reflectMult) : 0.8;
        const reflectedDmg = Math.round(dmg * reflectMult);
        if (reflectedDmg > 0 && !attacker.isInvulnerable && !attacker.inStrangeDimension) {
            const splitBasicRef = computeSplitDamage(attacker, reflectedDmg);
            if (attacker.shield >= reflectedDmg) attacker.shield -= reflectedDmg;
            else { attacker.hp -= (reflectedDmg - attacker.shield); attacker.shield = 0; }
            combatTracker.trackDamageTaken(attacker.socketId, enemy.id, reflectedDmg, 'reflect', state, {
                attackerKind: 'enemy',
                sourceId: 'reflect',
                sourceName: 'Reflejo de Daño',
                sourceCategory: 'reflect',
                shieldDmg: splitBasicRef.shieldDmg,
                hpDmg: splitBasicRef.hpDmg
            });
            if (attacker.hp <= 0) {
                attacker.hp = 0;
                if (!attacker.isDead) {
                    attacker.isDead = true;
                    checkAndProcessDeathDrop(attacker, io, state);
                }
            }
            if (socket) socket.emit('environmentDamage', { damage: reflectedDmg });
            io.to(`zone_${normalizeZone(attacker.zone)}`).emit('playerStatSync', {
                id: attacker.socketId, hp: Math.ceil(attacker.hp), shield: Math.ceil(attacker.shield),
                maxHp: attacker.maxHp, maxShield: attacker.maxShield, isDead: attacker.isDead,
                isInvulnerable: !!attacker.isInvulnerable, isInvisible: !!attacker.isInvisible
            });
        }
    }

    if (enemy.shield >= dmg) enemy.shield -= dmg;
    else { enemy.hp -= (dmg - enemy.shield); enemy.shield = 0; }

    combatTracker.trackDamageDealt(attacker.socketId, enemy.id, dmg, 'pve', state);
    if (!enemy.playerDamage) enemy.playerDamage = {};
    enemy.playerDamage[attacker.socketId] = (enemy.playerDamage[attacker.socketId] || 0) + dmg;
    if (enemy.threatTable) enemy.threatTable.addDamageThreat(attacker.socketId, dmg, attacker);

    enemy.lastHit = now;
    enemy.lastHitter = attacker.socketId;
    if (enemy.isAsleep) {
        enemy.isAsleep = false;
        enemy.sleepEndTime = 0;
        enemy.sleepDmgPerSecond = 0;
    }
    recordPlayerCombat(attacker, state, now);

    if (socket) {
        socket.emit('enemyDamaged', {
            id: enemy.id,
            hp: Math.max(0, enemy.hp),
            shield: enemy.shield,
            bulletId: bulletTag,
            damage: dmg,
            isCrit: !!isCrit,
            vulnerable: isEnemyVulnerable,
            vulnerabilityMult: activeVulnMult
        });
    }

    let isKill = false;
    if (enemy.hp <= 0 && !enemy.isDeadProcessed) {
        isKill = true;
        handleEnemyDeath(enemy.id, io, state, attacker.socketId);
    }

    triggerBasicPassiveEffect({
        attacker, target: enemy, isPvP: false, dealtDamage: dmg, isFinisher, isCrit, isKill, isMoving,
        passiveCfg, styleCfg, io, state, socket, allowSecondaryDamage
    });
    return { applied: true, damage: dmg, isKill };
}

function _resetBasicComboState(p) {
    if (!p) return;
    p._basicComboAttempts = 0;
    p._basicComboHits = 0;
    p._basicComboStep = 0;
    p._basicComboLastAt = 0;
    p._basicComboFinisherReady = false;
    p._basicComboEpoch = (Number(p._basicComboEpoch) || 0) + 1;
}

function _emitBasicComboSync(owner, ownerSock, opts = {}) {
    if (!ownerSock || typeof ownerSock.emit !== 'function') return;
    ownerSock.emit('basicAttackHit', {
        comboSync: true,
        step: owner._basicComboStep || 0,
        requiredHits: opts.requiredHits || 1,
        comboLength: opts.comboLength || 3,
        finisherReady: !!owner._basicComboFinisherReady,
        comboResetMs: opts.comboResetMs || 2500,
        comboFailed: !!opts.comboFailed,
        cooldownMs: opts.cooldownMs || 0
    });
}

function _registerBasicHitForCombo(owner, proj, now, ownerSock) {
    if (!owner || !proj || !proj.countsForCombo || proj.comboHitRegistered) return;
    if ((Number(owner._basicComboEpoch) || 0) !== (Number(proj.comboEpoch) || 0)) return;
    proj.comboHitRegistered = true;
    owner._basicComboHits = Math.min(proj.comboReqHits, (Number(owner._basicComboHits) || 0) + 1);
    owner._basicComboStep = owner._basicComboHits;
    owner._basicComboLastAt = now;
    if ((Number(owner._basicComboAttempts) || 0) >= proj.comboPrepNeed && owner._basicComboHits >= proj.comboReqHits) {
        owner._basicComboFinisherReady = true;
    }
    _emitBasicComboSync(owner, ownerSock, {
        requiredHits: proj.comboReqHits,
        comboLength: proj.comboLength,
        comboResetMs: proj.comboResetMs
    });
}

function _finalizeMissedComboProjectile(owner, proj, now, ownerSock) {
    if (!owner || !proj || !proj.countsForCombo || proj.comboHitRegistered) return;
    if ((Number(owner._basicComboEpoch) || 0) !== (Number(proj.comboEpoch) || 0)) return;
    if (proj.comboPrepIdx >= proj.comboPrepNeed && !owner._basicComboFinisherReady && (Number(owner._basicComboHits) || 0) < proj.comboReqHits) {
        const finCdTarget = (Number(proj.firedAt) || now) + (Number(proj.finisherCooldownMs) || 700);
        owner._basicAttackNextAt = Math.max(Number(owner._basicAttackNextAt) || 0, finCdTarget);
        const remCdMs = Math.max(0, owner._basicAttackNextAt - now);
        _resetBasicComboState(owner);
        _emitBasicComboSync(owner, ownerSock, {
            requiredHits: proj.comboReqHits,
            comboLength: proj.comboLength,
            comboResetMs: proj.comboResetMs,
            comboFailed: true,
            cooldownMs: remCdMs
        });
    }
}

function _resolveImmediateComboHit(p, didHit, ctx) {
    if (!ctx || !ctx.trackHitsOnMiss) return;
    if (didHit) {
        p._basicComboHits = Math.min(ctx.reqHits, (Number(p._basicComboHits) || 0) + 1);
        p._basicComboStep = p._basicComboHits;
    }
    if ((Number(p._basicComboAttempts) || 0) >= ctx.prepNeed) {
        if ((Number(p._basicComboHits) || 0) >= ctx.reqHits) {
            p._basicComboFinisherReady = true;
            ctx.broadcastPayload.finisherReady = true;
        } else {
            _resetBasicComboState(p);
            p._basicAttackNextAt = ctx.now + ctx.finCdMs;
            ctx.broadcastPayload.comboFailed = true;
            ctx.broadcastPayload.finisherReady = false;
            ctx.broadcastPayload.cooldownMs = ctx.finCdMs;
        }
    } else if (didHit && (Number(p._basicComboHits) || 0) >= ctx.reqHits && ctx.prepNeed <= 1) {
        p._basicComboFinisherReady = true;
        ctx.broadcastPayload.finisherReady = true;
    }
    ctx.broadcastPayload.step = p._basicComboStep || 0;
}

function _checkBoomerangCollisions(projId, proj, owner, ownerSock, phase, hitSet, dmgAmount, bulletSuffix, io, state, now) {
    const candidates = collectValidTargetsInRadius(owner, proj.x, proj.y, proj.hitRadius, state);
    for (const cand of candidates) {
        const tid = cand.isPvP ? cand.entity.socketId : cand.entity.id;
        if (hitSet.has(tid) || hitSet.size >= proj.maxTargetsPerLeg) continue;
        hitSet.add(tid);

        const res = applyBasicDamageToTarget({
            attacker: owner,
            target: cand.entity,
            isPvP: cand.isPvP,
            rawDamage: dmgAmount,
            isCrit: proj.isCrit,
            isFinisher: proj.isFinisher,
            isMoving: proj.isMoving,
            styleCfg: proj.styleCfg,
            passiveCfg: proj.passiveCfg,
            bulletTag: `${projId}_${bulletSuffix}`,
            io,
            state,
            socket: ownerSock
        });
        if (res.applied) {
            _registerBasicHitForCombo(owner, proj, now, ownerSock);
        }

        emitToZoneAOI(ownerSock, io, state, owner, 'basicAttackHit', {
            projId,
            styleId: proj.styleCfg.id,
            category: 'boomerang',
            phase,
            x: Math.round(cand.entity.x || proj.x),
            y: Math.round(cand.entity.y || proj.y),
            isCrit: proj.isCrit,
            color: proj.styleCfg.color || '#ffd166'
        });
    }
}

function _advanceSingleBasicProjectile(projId, proj, io, state, now, dt) {
    const owner = state.players[proj.ownerId];
    if (!owner || owner.isDead || !isSameZone(owner.zone, proj.zone)) {
        delete state.activeBasicProjectiles[projId];
        return;
    }
    const ownerSock = (io && io.sockets && io.sockets.sockets && typeof io.sockets.sockets.get === 'function')
        ? (io.sockets.sockets.get(owner.socketId) || null)
        : null;

    if (proj.kind === 'ranged') {
        const totalStep = proj.speed * dt;
        const subSteps = Math.max(1, Math.ceil(totalStep / 14));
        const step = totalStep / subSteps;

        for (let s = 0; s < subSteps; s++) {
            const prevX = proj.x;
            const prevY = proj.y;
            proj.x += Math.cos(proj.angle) * step;
            proj.y += Math.sin(proj.angle) * step;
            proj.traveled += step;

            if (isPointInStructure(proj.x, proj.y, proj.zone, state, 4, true)) {
                const wallHitPt = raycastStructureSegment(prevX, prevY, proj.x, proj.y, proj.zone, state, 4, 4);
                const hx = wallHitPt.hit ? wallHitPt.x : proj.x;
                const hy = wallHitPt.hit ? wallHitPt.y : proj.y;
                emitToZoneAOI(ownerSock, io, state, owner, 'basicAttackHit', {
                    projId,
                    styleId: proj.styleCfg.id,
                    category: 'ranged',
                    finished: true,
                    wallHit: true,
                    x: Math.round(hx),
                    y: Math.round(hy),
                    isCrit: false,
                    isFinisher: proj.isFinisher,
                    color: proj.styleCfg.color || '#00e5ff'
                });
                _finalizeMissedComboProjectile(owner, proj, now, ownerSock);
                delete state.activeBasicProjectiles[projId];
                return;
            }

            const candidates = collectValidTargetsInRadius(owner, proj.x, proj.y, proj.hitRadius, state);
            let finished = false;
            for (const cand of candidates) {
                const tid = cand.isPvP ? cand.entity.socketId : cand.entity.id;
                if (proj.hitIds.has(tid)) continue;
                proj.hitIds.add(tid);

                const hitRes = applyBasicDamageToTarget({
                    attacker: owner,
                    target: cand.entity,
                    isPvP: cand.isPvP,
                    rawDamage: proj.damage,
                    isCrit: proj.isCrit,
                    isFinisher: proj.isFinisher,
                    isMoving: proj.isMoving,
                    styleCfg: proj.styleCfg,
                    passiveCfg: proj.passiveCfg,
                    bulletTag: projId,
                    io,
                    state,
                    socket: ownerSock
                });
                if (hitRes.applied) {
                    _registerBasicHitForCombo(owner, proj, now, ownerSock);
                }

                const projFinished = proj.hitIds.size >= proj.maxHits;
                emitToZoneAOI(ownerSock, io, state, owner, 'basicAttackHit', {
                    projId,
                    styleId: proj.styleCfg.id,
                    category: 'ranged',
                    finished: projFinished,
                    x: Math.round(cand.entity.x || proj.x),
                    y: Math.round(cand.entity.y || proj.y),
                    isCrit: proj.isCrit,
                    isFinisher: proj.isFinisher,
                    color: proj.styleCfg.color || '#00e5ff'
                });

                if (projFinished) {
                    delete state.activeBasicProjectiles[projId];
                    finished = true;
                    break;
                }
            }
            if (finished) return;
        }

        if (state.activeBasicProjectiles[projId] && (proj.traveled >= proj.range || now >= proj.expiresAt)) {
            _finalizeMissedComboProjectile(owner, proj, now, ownerSock);
            delete state.activeBasicProjectiles[projId];
        }
        return;
    }

    if (proj.kind === 'boomerang') {
        let remDt = dt;
        if (proj.phase === 'out') {
            const totalOut = proj.outSpeed * remDt;
            const remainRange = Math.max(0, proj.range - proj.traveled);
            const usedOut = Math.min(totalOut, remainRange);
            const outSub = Math.max(1, Math.ceil(usedOut / 14));
            const outStep = usedOut / outSub;
            let bouncedOnWall = false;

            for (let s = 0; s < outSub; s++) {
                if (outStep > 0) {
                    const prevX = proj.x;
                    const prevY = proj.y;
                    const nx = proj.x + Math.cos(proj.angle) * outStep;
                    const ny = proj.y + Math.sin(proj.angle) * outStep;
                    if (isPointInStructure(nx, ny, proj.zone, state, 6, true)) {
                        const wallPt = raycastStructureSegment(prevX, prevY, nx, ny, proj.zone, state, 6, 4);
                        proj.x = wallPt.hit ? wallPt.x : prevX;
                        proj.y = wallPt.hit ? wallPt.y : prevY;
                        proj.phase = 'return';
                        bouncedOnWall = true;
                        emitToZoneAOI(ownerSock, io, state, owner, 'basicAttackHit', {
                            projId,
                            styleId: proj.styleCfg.id,
                            category: 'boomerang',
                            bounceWall: true,
                            x: Math.round(proj.x),
                            y: Math.round(proj.y),
                            color: proj.styleCfg.color || '#ffd166'
                        });
                        const fracDone = (s + (wallPt.hit ? wallPt.t : 0)) / outSub;
                        const usedWallTime = proj.outSpeed > 0 ? ((usedOut * fracDone) / proj.outSpeed) : 0;
                        remDt = Math.max(0, remDt - usedWallTime);
                        break;
                    }
                    proj.x = nx;
                    proj.y = ny;
                    proj.traveled += outStep;
                }
                _checkBoomerangCollisions(projId, proj, owner, ownerSock, 'out', proj.outHitIds, proj.outDamage, 'out', io, state, now);
            }

            if (!bouncedOnWall) {
                if (proj.traveled >= proj.range) {
                    proj.phase = 'return';
                    const usedTime = proj.outSpeed > 0 ? (usedOut / proj.outSpeed) : remDt;
                    remDt = Math.max(0, remDt - usedTime);
                } else {
                    remDt = 0;
                }
            }
        }

        if (proj.phase === 'return' && remDt >= 0) {
            const totalRet = proj.returnSpeed * remDt;
            const retSub = Math.max(1, Math.ceil(Math.max(1, totalRet) / 24));
            const retStep = totalRet / retSub;

            for (let s = 0; s < retSub; s++) {
                const dx = (owner.x || 0) - proj.x;
                const dy = (owner.y || 0) - proj.y;
                const distToOwner = Math.hypot(dx, dy);

                if (distToOwner <= Math.max(55, retStep + 18)) {
                    const refundPct = Math.max(0, Math.min(80, Number(proj.styleCfg.catchCdRefundPct) || 0));
                    let refundMs = 0;
                    if (refundPct > 0 && owner._basicAttackNextAt && owner._basicAttackNextAt > now) {
                        const rem = owner._basicAttackNextAt - now;
                        refundMs = Math.round(rem * (refundPct / 100));
                        owner._basicAttackNextAt = Math.max(now, owner._basicAttackNextAt - refundMs);
                    }
                    if (ownerSock) {
                        ownerSock.emit('basicAttackHit', {
                            projId,
                            styleId: proj.styleCfg.id,
                            category: 'boomerang',
                            caught: true,
                            refundMs,
                            x: Math.round(owner.x),
                            y: Math.round(owner.y),
                            color: proj.styleCfg.color || '#ffd166'
                        });
                    }
                    _finalizeMissedComboProjectile(owner, proj, now, ownerSock);
                    delete state.activeBasicProjectiles[projId];
                    return;
                }

                if (retStep > 0) {
                    const retAngle = Math.atan2(dy, dx);
                    proj.x += Math.cos(retAngle) * retStep;
                    proj.y += Math.sin(retAngle) * retStep;
                }
                _checkBoomerangCollisions(projId, proj, owner, ownerSock, 'return', proj.retHitIds, proj.returnDamage, 'ret', io, state, now);
            }

            if (now >= proj.expiresAt) {
                _finalizeMissedComboProjectile(owner, proj, now, ownerSock);
                delete state.activeBasicProjectiles[projId];
            }
        }
    }
}

function tickBasicProjectiles(io, state, now) {
    if (!state.activeBasicProjectiles) return;
    const keys = Object.keys(state.activeBasicProjectiles);
    if (keys.length === 0) return;

    for (const projId of keys) {
        const proj = state.activeBasicProjectiles[projId];
        if (!proj) { delete state.activeBasicProjectiles[projId]; continue; }
        const elapsedMs = proj.lastTickAt ? Math.max(1, now - proj.lastTickAt) : 33;
        proj.lastTickAt = now;
        const dt = Math.min(0.12, elapsedMs / 1000);
        _advanceSingleBasicProjectile(projId, proj, io, state, now, dt);
    }
}

function registerBasicAttackHandlers(socket, io, state) {
    if (!state.activeBasicProjectiles) state.activeBasicProjectiles = {};

    socket.on('equipBasicAttack', async (data = {}) => {
        try {
            const p = state.players[socket.id];
            if (!p) return;

            const cfg = getBasicAttacksConfig(state.SERVER_CONFIG);
            const lock = checkCombatLock(p, state.SERVER_CONFIG);
            if (lock.locked) {
                socket.emit('gameNotification', { msg: `⚠️ No podés cambiar tu Ataque Básico en combate (${lock.remaining}s).`, type: 'warning' });
                return;
            }

            const reqStyleId = data.styleId ? String(data.styleId).trim() : (p.basicAttack?.styleId || cfg.defaultStyleId);
            const reqPassiveId = data.passiveId !== undefined ? String(data.passiveId).trim() : (p.basicAttack?.passiveId || '');

            const styleCfg = cfg.styles[reqStyleId];
            if (!styleCfg || styleCfg.enabled === false) {
                socket.emit('gameNotification', { msg: 'ESTILO DE ATAQUE BÁSICO INVÁLIDO.', type: 'error' });
                return;
            }
            if (Array.isArray(styleCfg.requirements) && styleCfg.requirements.length > 0 && !p.isAdmin) {
                const rStyle = checkRequirements(p, styleCfg.requirements, state.SERVER_CONFIG);
                if (!rStyle.ok) {
                    socket.emit('gameNotification', { msg: `REQUISITO NO CUMPLIDO: ${rStyle.msg}`, type: 'error' });
                    return;
                }
            }

            if (reqPassiveId !== '') {
                const pasCfg = cfg.passives[reqPassiveId];
                if (!pasCfg || pasCfg.enabled === false) {
                    socket.emit('gameNotification', { msg: 'PASIVA DE ATAQUE BÁSICO INVÁLIDA.', type: 'error' });
                    return;
                }
                if (Array.isArray(pasCfg.allowedCategories) && pasCfg.allowedCategories.length > 0 && !pasCfg.allowedCategories.includes(styleCfg.category)) {
                    socket.emit('gameNotification', { msg: `Esa pasiva no es compatible con ${styleCfg.name}.`, type: 'warning' });
                    return;
                }
                if (Array.isArray(pasCfg.requirements) && pasCfg.requirements.length > 0 && !p.isAdmin) {
                    const rPas = checkRequirements(p, pasCfg.requirements, state.SERVER_CONFIG);
                    if (!rPas.ok) {
                        socket.emit('gameNotification', { msg: `REQUISITO NO CUMPLIDO: ${rPas.msg}`, type: 'error' });
                        return;
                    }
                }
            }

            const clean = sanitizeBasicAttackSelection({ styleId: reqStyleId, passiveId: reqPassiveId, modifierId: '' }, state.SERVER_CONFIG);

            const user = await User.findById(p.id);
            if (user) {
                user.gameData.basicAttack = clean;
                user.markModified('gameData.basicAttack');
                await user.save();
            }
            if (socket.dbUser && socket.dbUser.gameData) {
                socket.dbUser.gameData.basicAttack = clean;
            }
            p.basicAttack = clean;
            _resetBasicComboState(p);
            p._basicPassiveHitCounter = 0;

            socket.emit('basicAttackUpdated', { basicAttack: clean });
            socket.emit('gameNotification', { msg: `⚔️ Ataque Básico actualizado: ${styleCfg.name}`, type: 'success' });
        } catch (err) {
            Logger.error('BASIC_ATTACK', 'Error en equipBasicAttack:', err);
        }
    });

    socket.on('playerBasicAttack', (data = {}) => {
        const p = state.players[socket.id];
        if (!p || p.isDead || p.inStrangeDimension || !state.SERVER_CONFIG) return;
        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        const now = Date.now();
        if (p.isStunned && now < (p.stunEndTime || 0)) return;
        if (p.isFrozen && now < (p.freezeEndTime || 0)) return;
        if (p.isAsleep && now < (p.sleepEndTime || 0)) return;
        if (p.isPolymorphed && now < (p.polyEndTime || 0) && p.polyCanUseSkills === false) return;

        const cfg = getBasicAttacksConfig(state.SERVER_CONFIG);
        const sel = sanitizeBasicAttackSelection(p.basicAttack, state.SERVER_CONFIG);
        p.basicAttack = sel;

        const styleCfg = cfg.styles[sel.styleId];
        if (!styleCfg || styleCfg.enabled === false) return;
        const passiveCfg = sel.passiveId ? cfg.passives[sel.passiveId] : null;

        const fireRateMult = getEffectiveFireRateMult(p, now, styleCfg);
        const rawCdMs = Math.max(100, Number(styleCfg.cooldownMs) || 450);
        const rawFinCdMs = Math.max(100, Number(styleCfg.finisherCooldownMs !== undefined ? styleCfg.finisherCooldownMs : rawCdMs) || rawCdMs);
        const preCheckCdMs = Math.max(90, Math.round(rawCdMs * fireRateMult));
        const toleranceMs = Math.min(80, Math.round(preCheckCdMs * 0.12));

        if (p._basicAttackNextAt && now + toleranceMs < p._basicAttackNextAt && !p.isAdmin) {
            return;
        }

        // Gate de casteo autoritativo cuando el estilo tiene castTimeMs > 0 en AdminDash
        const requiredCastMs = getBasicCastTimeMs(styleCfg, p);
        if (requiredCastMs > 0) {
            if (!p.pendingCast || p.pendingCast.type !== 'basic' || p.pendingCast.styleId !== styleCfg.id) {
                if (!p.isAdmin) {
                    socket.emit('castRejected', { reason: 'cast_required', type: 'basic', styleId: styleCfg.id, required: requiredCastMs });
                    return;
                }
            } else {
                const elapsed = now - p.pendingCast.startTime;
                const TOL = 120;
                if (elapsed + TOL < requiredCastMs && !p.isAdmin) {
                    socket.emit('castRejected', { reason: 'cast_time', type: 'basic', elapsed, required: requiredCastMs });
                    return;
                }
                const distMoved = Math.hypot(p.x - p.pendingCast.x, p.y - p.pendingCast.y);
                if (distMoved > 150 && !p.isAdmin) {
                    socket.emit('castRejected', { reason: 'moved_during_cast', type: 'basic' });
                    clearBasicPendingCast(p);
                    return;
                }
                clearBasicPendingCast(p);
            }
        } else if (p.pendingCast && p.pendingCast.type === 'basic') {
            clearBasicPendingCast(p);
        }

        const comboLength = Math.max(1, Number(styleCfg.comboLength) || 3);
        const prepNeed = Math.max(0, comboLength - 1);
        const comboResetMs = Math.max(250, Number(styleCfg.comboResetMs) || 2500);
        const comboChargeOnMiss = styleCfg.comboChargeOnMiss === true;
        const reqHits = (comboLength <= 1) ? 1 : (comboChargeOnMiss
            ? prepNeed
            : Math.max(1, Math.min(prepNeed, Number(styleCfg.comboRequiredHits !== undefined ? styleCfg.comboRequiredHits : prepNeed) || 1)));

        const normCdScaledMs = Math.max(90, Math.round(rawCdMs * fireRateMult));
        const finCdScaledMs = Math.max(90, Math.round(rawFinCdMs * fireRateMult));

        recordPlayerCombat(p, state, now);
        StealthSkill.breakStealth(p, io, socket.id);

        if (!p._basicComboLastAt || (now - p._basicComboLastAt) > comboResetMs) {
            _resetBasicComboState(p);
        }

        let step = 0;
        let isFinisher = false;
        let finisherReady = false;
        let trackHitsOnMiss = false;
        let attemptIdx = 0;

        if (comboLength <= 1) {
            isFinisher = true;
            _resetBasicComboState(p);
        } else if (comboChargeOnMiss) {
            const nextAtt = (Number(p._basicComboAttempts) || 0) + 1;
            isFinisher = nextAtt >= comboLength;
            if (isFinisher) {
                step = reqHits;
                _resetBasicComboState(p);
            } else {
                p._basicComboAttempts = nextAtt;
                p._basicComboHits = nextAtt;
                p._basicComboStep = nextAtt;
                p._basicComboLastAt = now;
                p._basicComboFinisherReady = nextAtt >= prepNeed;
                step = nextAtt;
                finisherReady = p._basicComboFinisherReady;
            }
        } else if (p._basicComboFinisherReady) {
            isFinisher = true;
            step = reqHits;
            _resetBasicComboState(p);
        } else {
            if ((Number(p._basicComboAttempts) || 0) >= prepNeed) {
                // Ciclo anterior terminó intentos sin lograr los aciertos requeridos -> iniciar nuevo ciclo
                _resetBasicComboState(p);
            }
            attemptIdx = (Number(p._basicComboAttempts) || 0) + 1;
            p._basicComboAttempts = attemptIdx;
            p._basicComboLastAt = now;
            isFinisher = false;
            step = Number(p._basicComboHits) || 0;
            p._basicComboStep = step;
            finisherReady = attemptIdx >= prepNeed && step >= reqHits;
            p._basicComboFinisherReady = finisherReady;
            trackHitsOnMiss = true;
        }

        const effectiveCdMs = isFinisher ? finCdScaledMs : normCdScaledMs;
        p._basicAttackNextAt = now + effectiveCdMs;
        const angle = Number.isFinite(Number(data.angle)) ? Number(data.angle) : (Number(p.rotation) || 0);
        const isMoving = !!data.isMoving;

        const dmgRoll = calculatePlayerBasicDamage(p, styleCfg, isFinisher, state.SERVER_CONFIG);
        const projId = `ba_${socket.id}_${now}_${Math.floor(Math.random() * 10000)}`;

        const broadcastPayload = {
            id: socket.id,
            projId,
            styleId: styleCfg.id,
            category: styleCfg.category,
            x: Math.round(p.x),
            y: Math.round(p.y),
            angle: Math.round(angle * 1000) / 1000,
            step,
            requiredHits: reqHits,
            comboLength,
            isFinisher,
            finisherReady,
            isCrit: dmgRoll.isCrit,
            cooldownMs: effectiveCdMs,
            comboResetMs,
            color: styleCfg.color || '#00e5ff',
            finisherColor: styleCfg.finisherColor || '#ffd166',
            finisherVfxScene: isFinisher ? (styleCfg.finisherVfxScene || '') : '',
            passiveId: passiveCfg ? passiveCfg.id : ''
        };

        const basicRangeMult = Math.max(0.5, 1.0 + (Number(p._talentBonuses?.[`basic:${styleCfg.id}:range`]) || 0));
        if (styleCfg.category === 'melee') {
            const effRange = Math.round((Number(styleCfg.range) || 210) * (isFinisher ? (Number(styleCfg.finisherRangeMult) || 1.15) : 1.0) * basicRangeMult);
            const effArcDeg = isFinisher ? (Number(styleCfg.finisherArcDeg) || Number(styleCfg.arcDeg) || 160) : (Number(styleCfg.arcDeg) || 120);
            const halfArcRad = (Math.min(360, Math.max(15, effArcDeg)) * Math.PI / 180) * 0.5;
            const maxTargets = Math.max(1, Number(styleCfg.maxTargets) || 6);

            const candidates = collectValidTargetsInRadius(p, p.x, p.y, effRange, state);
            const hitTargets = [];
            for (const cand of candidates) {
                if (hitTargets.length >= maxTargets) break;
                if (effArcDeg < 359) {
                    const angTo = Math.atan2((cand.entity.y || 0) - p.y, (cand.entity.x || 0) - p.x);
                    if (normalizeAngleDiff(angTo, angle) > halfArcRad && cand.dist > 55) continue;
                }
                const res = applyBasicDamageToTarget({
                    attacker: p,
                    target: cand.entity,
                    isPvP: cand.isPvP,
                    rawDamage: dmgRoll.damage,
                    isCrit: dmgRoll.isCrit,
                    isFinisher,
                    isMoving,
                    styleCfg,
                    passiveCfg,
                    bulletTag: projId,
                    io,
                    state,
                    socket
                });
                if (res.applied) {
                    hitTargets.push({
                        id: cand.isPvP ? cand.entity.socketId : cand.entity.id,
                        x: Math.round(cand.entity.x),
                        y: Math.round(cand.entity.y),
                        damage: res.damage
                    });
                    if (isFinisher && !cand.isPvP && !cand.entity.isBoss && Number(styleCfg.finisherPushPx) > 0 && !cand.entity.isDead) {
                        const pushPx = Number(styleCfg.finisherPushPx) || 0;
                        const pAng = Math.atan2((cand.entity.y || 0) - p.y, (cand.entity.x || 0) - p.x);
                        cand.entity.x += Math.cos(pAng) * pushPx;
                        cand.entity.y += Math.sin(pAng) * pushPx;
                    }
                }
            }
            broadcastPayload.range = effRange;
            broadcastPayload.arcDeg = effArcDeg;
            broadcastPayload.hitTargets = hitTargets;
            _resolveImmediateComboHit(p, hitTargets.length > 0, {
                trackHitsOnMiss, prepNeed, reqHits, normCdMs: normCdScaledMs, finCdMs: finCdScaledMs, now, broadcastPayload
            });
        } else if (styleCfg.category === 'tesla') {
            const effRange = Math.round(Math.max(100, Number(styleCfg.range) || 460) * basicRangeMult);
            const lineWidth = Math.max(4, Number(styleCfg.lineWidth) || 32);
            const halfWidth = lineWidth * 0.5;
            const bounceRadius = Math.max(40, Number(styleCfg.bounceRadius) || 260);
            const extraBounces = Math.max(0, Math.floor(Number(p._talentBonuses?.[`basic:${styleCfg.id}:bounces`]) || 0));
            const totalBounces = Math.max(0, (Number(styleCfg.bounceCount) || 2) + extraBounces + (isFinisher ? (Number(styleCfg.finisherExtraBounce) || 0) : 0));
            const decayPct = Math.max(0, Math.min(80, Number(styleCfg.bounceDmgDecayPct) || 15)) / 100;

            // Apuntado estrictamente en línea recta de ancho lineWidth px y largo effRange px (detenido por estructuras)
            const ux = Math.cos(angle);
            const uy = Math.sin(angle);
            const wallRay = raycastStructureSegment(p.x, p.y, p.x + ux * effRange, p.y + uy * effRange, p.zone, state, 4, 12);
            const maxLineDist = wallRay.hit ? wallRay.dist : effRange;
            const candidates = collectValidTargetsInRadius(p, p.x, p.y, maxLineDist, state);
            const inLine = [];
            for (const cand of candidates) {
                const dx = (cand.entity.x || 0) - p.x;
                const dy = (cand.entity.y || 0) - p.y;
                const along = dx * ux + dy * uy;
                const entRadius = Math.min(22, Math.max(0, Number(cand.entity.radius) || 12));
                if (along < -entRadius || along > maxLineDist + entRadius) continue;
                const perp = Math.abs(dx * (-uy) + dy * ux);
                if (perp <= halfWidth + entRadius) {
                    // Verificar que no haya pared justo entre la nave y el enemigo encontrado
                    if (wallRay.hit && along > maxLineDist + 4) continue;
                    inLine.push({ cand, along, perp });
                }
            }
            inLine.sort((a, b) => a.along - b.along);
            const primary = inLine.length > 0 ? inLine[0].cand : null;

            const chainTargets = [];
            if (primary) {
                const visited = new Set();
                let curr = primary;
                let curDamage = dmgRoll.damage;
                for (let hop = 0; hop <= totalBounces && curr; hop++) {
                    const tid = curr.isPvP ? curr.entity.socketId : curr.entity.id;
                    visited.add(tid);
                    const res = applyBasicDamageToTarget({
                        attacker: p,
                        target: curr.entity,
                        isPvP: curr.isPvP,
                        rawDamage: curDamage,
                        isCrit: dmgRoll.isCrit,
                        isFinisher,
                        isMoving,
                        styleCfg,
                        passiveCfg,
                        bulletTag: `${projId}_hop${hop}`,
                        io,
                        state,
                        socket
                    });
                    chainTargets.push({
                        id: tid,
                        x: Math.round(curr.entity.x),
                        y: Math.round(curr.entity.y),
                        damage: res.damage,
                        hop
                    });

                    if (hop >= totalBounces) break;
                    // collectValidTargetsInRadius ya ordena por distancia ascendente desde curr.entity; evitar rebotes a través de muros
                    const nextCands = collectValidTargetsInRadius(p, curr.entity.x, curr.entity.y, bounceRadius, state);
                    curr = nextCands.find(nc => {
                        const nid = nc.isPvP ? nc.entity.socketId : nc.entity.id;
                        if (visited.has(nid)) return false;
                        return !raycastStructureSegment(curr.entity.x, curr.entity.y, nc.entity.x, nc.entity.y, p.zone, state, 4, 14).hit;
                    }) || null;
                    curDamage = Math.max(1, Math.round(curDamage * (1.0 - decayPct)));
                }
            } else {
                broadcastPayload.missed = true;
                if (wallRay.hit) {
                    broadcastPayload.wallHit = true;
                    broadcastPayload.wallX = Math.round(wallRay.x);
                    broadcastPayload.wallY = Math.round(wallRay.y);
                }
            }
            broadcastPayload.range = wallRay.hit && !primary ? Math.max(16, Math.round(wallRay.dist)) : effRange;
            broadcastPayload.lineWidth = lineWidth;
            broadcastPayload.chainTargets = chainTargets;
            _resolveImmediateComboHit(p, chainTargets.length > 0, {
                trackHitsOnMiss, prepNeed, reqHits, normCdMs: normCdScaledMs, finCdMs: finCdScaledMs, now, broadcastPayload
            });
        } else if (styleCfg.category === 'boomerang') {
            const effRange = Math.round(Math.max(120, Number(styleCfg.range) || 540) * basicRangeMult);
            const outSpeed = Math.max(200, Number(styleCfg.bulletSpeed) || 980);
            const returnSpeed = Math.max(250, Number(styleCfg.returnSpeed) || 1180);
            const hitRadius = Math.max(20, Number(styleCfg.hitRadius) || 56);
            const retMult = Math.max(0.2, Number(styleCfg.returnDamageMult) || 1.15);

            state.activeBasicProjectiles[projId] = {
                id: projId,
                kind: 'boomerang',
                ownerId: socket.id,
                zone: p.zone,
                x: p.x,
                y: p.y,
                angle,
                traveled: 0,
                range: effRange,
                outSpeed,
                returnSpeed,
                hitRadius,
                phase: 'out',
                outDamage: dmgRoll.damage,
                returnDamage: Math.max(1, Math.round(dmgRoll.damage * retMult)),
                isCrit: dmgRoll.isCrit,
                isFinisher,
                isMoving,
                maxTargetsPerLeg: Math.max(1, Number(styleCfg.maxTargetsPerLeg) || 8),
                outHitIds: new Set(),
                retHitIds: new Set(),
                styleCfg,
                passiveCfg,
                countsForCombo: trackHitsOnMiss,
                comboEpoch: p._basicComboEpoch || 0,
                comboPrepIdx: attemptIdx,
                comboPrepNeed: prepNeed,
                comboReqHits: reqHits,
                comboLength,
                comboResetMs,
                firedAt: now,
                normalCooldownMs: normCdScaledMs,
                finisherCooldownMs: finCdScaledMs,
                comboHitRegistered: false,
                lastTickAt: now,
                expiresAt: now + 5500
            };
            broadcastPayload.range = effRange;
            broadcastPayload.bulletSpeed = outSpeed;
            broadcastPayload.returnSpeed = returnSpeed;
        } else {
            // ranged (por defecto)
            const effRange = Math.round(Math.max(150, Number(styleCfg.range) || 640) * basicRangeMult);
            const speedMult = isFinisher ? Math.max(1, Number(styleCfg.finisherSpeedMult) || 1.25) : 1.0;
            const effSpeed = Math.max(300, (Number(styleCfg.bulletSpeed) || 1400) * speedMult);
            const canPierce = isFinisher && styleCfg.finisherPierce !== false;
            const maxHits = canPierce ? Math.max(1, Number(styleCfg.pierceCount) || 2) : 1;

            state.activeBasicProjectiles[projId] = {
                id: projId,
                kind: 'ranged',
                ownerId: socket.id,
                zone: p.zone,
                x: p.x,
                y: p.y,
                angle,
                traveled: 0,
                range: effRange,
                speed: effSpeed,
                hitRadius: Math.max(18, Number(styleCfg.hitRadius) || 34),
                damage: dmgRoll.damage,
                isCrit: dmgRoll.isCrit,
                isFinisher,
                isMoving,
                maxHits,
                hitIds: new Set(),
                styleCfg,
                passiveCfg,
                countsForCombo: trackHitsOnMiss,
                comboEpoch: p._basicComboEpoch || 0,
                comboPrepIdx: attemptIdx,
                comboPrepNeed: prepNeed,
                comboReqHits: reqHits,
                comboLength,
                comboResetMs,
                firedAt: now,
                normalCooldownMs: normCdScaledMs,
                finisherCooldownMs: finCdScaledMs,
                comboHitRegistered: false,
                lastTickAt: now,
                expiresAt: now + Math.ceil((effRange / effSpeed) * 1000) + 400
            };
            broadcastPayload.range = effRange;
            broadcastPayload.bulletSpeed = effSpeed;
            broadcastPayload.pierce = canPierce;
        }

        emitToZoneAOI(socket, io, state, p, 'basicAttackPerformed', broadcastPayload);

        // Evaluar colisión inmediata a quemarropa en 0ms para que no espere al siguiente tick
        if (state.activeBasicProjectiles[projId]) {
            _advanceSingleBasicProjectile(projId, state.activeBasicProjectiles[projId], io, state, now, 0);
        }
    });
}

module.exports = {
    registerBasicAttackHandlers,
    tickBasicProjectiles,
    getBasicCastTimeMs
};
