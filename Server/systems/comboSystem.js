/**
 * comboSystem.js
 * Sistema autoritativo de Combos y Sinergias (Servidor como única autoridad).
 * Incluye:
 *  1) Combos clásicos declarativos (ruptura, cortocircuito, hemorragia, emboscada).
 *  2) Pools de Cargas Dinámicas (chargePools): cualquier munición o habilidad puede
 *     generar cargas acumulables en el jugador y cualquier otra habilidad/munición puede
 *     detonarlas para activar curaciones, escudos, daño explosivo o CC táctico (root, stun,
 *     slow, silence, vulnerabilidad, knockback, CDR) configurable 100% desde AdminDash.
 */
const { applyDebuff } = require('../utils/debuffUtils');
const { applyHealTalentBonus } = require('./statCalculator');
const combatTracker = require('./combatTracker');
const { computeSplitDamage, emitDeathRecap } = require('./deathRecap');

const DEFAULT_CLASSIC_COMBOS = {
    ruptura: {
        enabled: true,
        name: 'Ruptura Criogénica',
        desc: 'Objetivo ralentizado (Slow) + impacto con Misil o Plasma: detona daño extra y micro-stun.',
        triggerAmmos: ['missile', 'plasma'],
        bonusDmgPct: 30,
        stunMs: 500,
        stunImmuneMs: 6000,
        consumeSlow: true,
        label: '❄️ RUPTURA!',
        color: '#6ecbff'
    },
    cortocircuito: {
        enabled: true,
        name: 'Cortocircuito',
        desc: 'Objetivo silenciado + impacto con Láser o Neutrón: daño aumentado contra escudos y reduce cooldown de tus esferas.',
        triggerAmmos: ['laser', 'neutron'],
        bonusDmgPct: 20,
        bonusShieldDmgPct: 40,
        cdRefundMs: 800,
        stunImmuneMs: 6000,
        label: '⚡ CORTOCIRCUITO!',
        color: '#ffd166'
    },
    hemorragia: {
        enabled: true,
        name: 'Drenaje Hemorrágico',
        desc: 'Objetivo sangrando + impacto con Sifón o Neutrón: multiplica la curación y añade daño extra.',
        triggerAmmos: ['siphon', 'neutron'],
        bonusDmgPct: 25,
        extraHealPct: 45,
        label: '🩸 HEMORRAGIA!',
        color: '#ff5964'
    },
    emboscada: {
        enabled: true,
        name: 'Golpe de Emboscada',
        desc: 'Tras activar Sigilo o Dash, tu siguiente disparo causa daño potenciado y ralentiza al objetivo.',
        triggerSkills: ['stealth', 'dash'],
        triggerAmmos: ['laser', 'missile', 'plasma', 'neutron', 'electron'],
        windowMs: 3500,
        bonusDmgPct: 35,
        slowAmount: 35,
        slowMs: 1500,
        label: '🗡️ EMBOSCADA!',
        color: '#c77dff'
    }
};

const DEFAULT_CHARGE_POOLS = {
    bastion: {
        id: 'bastion',
        enabled: true,
        name: 'Bastión de Cargas',
        desc: 'Genera cargas defensivas con Láser, EMP, Mina o habilidades de movilidad. Elegí detonar con Escudo Celular/Reflect para restaurar escudo o con Mina para aplicar Vulnerabilidad.',
        icon: '🛡️',
        color: '#4cc9f0',
        maxStacks: 5,
        durationMs: 9000,
        stacksPerHit: 1,
        generators: {
            ammos: ['laser', 'emp', 'mine'],
            skills: ['BLINK', 'HYPER-DASH', 'FROST-TRAIL', 'BARRERA DE VIENTO', 'ULT_BASTION']
        },
        detonators: [
            {
                id: 'det_bastion_shield',
                enabled: true,
                triggerType: 'skill',
                triggers: ['ESCUDO CELULAR', 'REFLECT-OMEGA'],
                minStacks: 1,
                consumeAll: true,
                effectType: 'shield_restore',
                pctPerStack: 5,
                flatPerStack: 0,
                label: '🛡️ ESCUDO CARGADO',
                color: '#4cc9f0'
            },
            {
                id: 'det_bastion_vuln',
                enabled: true,
                triggerType: 'ammo',
                triggers: ['mine'],
                minStacks: 3,
                consumeAll: true,
                effectType: 'apply_vulnerable',
                pctPerStack: 5,
                effectDurationMs: 4000,
                label: '💔 BRECHA TÁCTICA',
                color: '#f72585'
            }
        ]
    },
    sobrecarga: {
        id: 'sobrecarga',
        enabled: true,
        name: 'Sobrecarga Cinética',
        desc: 'Acumula cargas con Láser, Electrón o Melee. Elegí detonar con Misil/Melee para daño explosivo, o impactá con Hookshot / Esfera de Terror / Provocación para aturdir.',
        icon: '⚡',
        color: '#ffd166',
        maxStacks: 4,
        durationMs: 8000,
        stacksPerHit: 1,
        generators: {
            ammos: ['laser', 'electron', 'melee'],
            skills: ['TURBO-IMPULSO', 'ULT_SOBRECARGA', 'ULT_EJECUCION']
        },
        detonators: [
            {
                id: 'det_sobrecarga_dmg',
                enabled: true,
                triggerType: 'ammo',
                triggers: ['missile', 'melee'],
                minStacks: 2,
                consumeAll: true,
                effectType: 'bonus_damage_pct',
                pctPerStack: 12,
                label: '⚡ DETONACIÓN',
                color: '#ffd166'
            },
            {
                id: 'det_sobrecarga_stun',
                enabled: true,
                triggerType: 'skill',
                triggers: ['HOOKSHOT', 'ESFERA DE TERROR', 'PROVOCACION'],
                minStacks: 2,
                consumeAll: true,
                effectType: 'apply_stun',
                baseMs: 450,
                msPerStack: 250,
                stunImmuneMs: 6000,
                aoeRadius: 240,
                label: '⚡ ATURDIDO',
                color: '#ffbe0b'
            }
        ]
    },
    raiz_tactica: {
        id: 'raiz_tactica',
        enabled: true,
        name: 'Vínculo Gravitacional (CC)',
        desc: 'Disparos tácticos y sigilo acumulan cargas de anclaje. Detoná con EMP para enraizar al objetivo, o con Barrera de Viento / Hyper-Dash para empujar enemigos cercanos.',
        icon: '🌱',
        color: '#52b788',
        maxStacks: 4,
        durationMs: 8500,
        stacksPerHit: 1,
        generators: {
            ammos: ['electron', 'emp'],
            skills: ['FROST-TRAIL', 'STEALTH', 'SMOKE-BOMB', 'ULT_FANTASMA', 'ULT_VORTICE']
        },
        detonators: [
            {
                id: 'det_raiz_root',
                enabled: true,
                triggerType: 'ammo',
                triggers: ['emp'],
                minStacks: 3,
                consumeAll: true,
                effectType: 'apply_root',
                baseMs: 900,
                msPerStack: 350,
                label: '🌱 ENRAIZADO',
                color: '#52b788'
            },
            {
                id: 'det_raiz_knock',
                enabled: true,
                triggerType: 'skill',
                triggers: ['BARRERA DE VIENTO', 'HYPER-DASH'],
                minStacks: 2,
                consumeAll: true,
                effectType: 'knockback',
                flatPerStack: 45,
                aoeRadius: 240,
                label: '💨 ONDA EXPULSORA',
                color: '#74c69d'
            }
        ]
    },
    vitalidad: {
        id: 'vitalidad',
        enabled: true,
        name: 'Síntesis Vital',
        desc: 'Curar o robar vida genera cargas vitales. Detoná con Auto-Reparación/Invulnerabilidad para curación adicional, o con Sifón/Electrón para reducir cooldowns de esferas.',
        icon: '💚',
        color: '#80ed99',
        maxStacks: 5,
        durationMs: 10000,
        stacksPerHit: 1,
        generators: {
            ammos: ['heal', 'siphon'],
            skills: ['REGENERACIÓN ALFA', 'VÍNCULO VITAL', 'BALIZA DE CURACION', 'ULT_FLORECER', 'ULT_SANTUARIO']
        },
        detonators: [
            {
                id: 'det_vital_heal',
                enabled: true,
                triggerType: 'skill',
                triggers: ['AUTO-REPARACIÓN', 'NANO-REGENERACIÓN', 'INVULNERABILIDAD'],
                minStacks: 1,
                consumeAll: true,
                effectType: 'hp_heal',
                pctPerStack: 4,
                flatPerStack: 0,
                label: '💚 SÍNTESIS VITAL',
                color: '#80ed99'
            },
            {
                id: 'det_vital_cdr',
                enabled: true,
                triggerType: 'ammo',
                triggers: ['siphon', 'electron'],
                minStacks: 3,
                consumeAll: true,
                effectType: 'cd_refund',
                baseMs: 0,
                msPerStack: 450,
                label: '⏱️ FLUJO TÁCTICO',
                color: '#4ea8de'
            }
        ]
    }
};

const DEFAULT_COMBOS_CONFIG = {
    ...DEFAULT_CLASSIC_COMBOS,
    chargePools: DEFAULT_CHARGE_POOLS
};

const DEFERRED_HIT_SKILLS = new Set(['hookshot', 'esfera de terror']);

const SKILL_HIT_WINDOW_MS = {
    hookshot: 2500,
    'esfera de terror': 4500
};

function _cleanupExpiredArmed(mapObj, now) {
    if (!mapObj || typeof mapObj !== 'object') return;
    for (const [key, list] of Object.entries(mapObj)) {
        if (!Array.isArray(list)) {
            delete mapObj[key];
            continue;
        }
        const alive = list.filter(item => item && item.expiresAt && now < item.expiresAt);
        if (alive.length > 0) mapObj[key] = alive;
        else delete mapObj[key];
    }
}

function _armAmmoShot(player, ammoKey, entry) {
    if (!player || !ammoKey || !entry) return;
    if (!player._armedAmmoShots || typeof player._armedAmmoShots !== 'object') {
        player._armedAmmoShots = {};
    }
    const list = Array.isArray(player._armedAmmoShots[ammoKey]) ? player._armedAmmoShots[ammoKey] : [];
    const now = Date.now();
    const alive = list.filter(item => item && item.expiresAt && now < item.expiresAt);
    // Mantener como máximo los últimos 6 disparos armados por tipo de munición
    if (alive.length >= 6) alive.shift();
    alive.push(entry);
    player._armedAmmoShots[ammoKey] = alive;
}

function _popArmedAmmoShot(player, ammoKey, now) {
    if (!player || !player._armedAmmoShots || !Array.isArray(player._armedAmmoShots[ammoKey])) return null;
    const list = player._armedAmmoShots[ammoKey];
    while (list.length > 0) {
        const item = list.shift();
        if (item && item.expiresAt && now < item.expiresAt) {
            if (list.length === 0) delete player._armedAmmoShots[ammoKey];
            return item;
        }
    }
    delete player._armedAmmoShots[ammoKey];
    return null;
}

function _armSkillHit(player, skillKey, entry) {
    if (!player || !skillKey || !entry) return;
    if (!player._armedSkillHits || typeof player._armedSkillHits !== 'object') {
        player._armedSkillHits = {};
    }
    const list = Array.isArray(player._armedSkillHits[skillKey]) ? player._armedSkillHits[skillKey] : [];
    const now = Date.now();
    const alive = list.filter(item => item && item.expiresAt && now < item.expiresAt);
    if (alive.length >= 4) alive.shift();
    alive.push(entry);
    player._armedSkillHits[skillKey] = alive;
}

function _popArmedSkillHit(player, skillKey, now) {
    if (!player || !player._armedSkillHits || !Array.isArray(player._armedSkillHits[skillKey])) return null;
    const list = player._armedSkillHits[skillKey];
    while (list.length > 0) {
        const item = list.shift();
        if (item && item.expiresAt && now < item.expiresAt) {
            if (list.length === 0) delete player._armedSkillHits[skillKey];
            return item;
        }
    }
    delete player._armedSkillHits[skillKey];
    return null;
}

function _resolveClampedTarget(player, targetPos, skillName, state) {
    if (!player || !targetPos || !Number.isFinite(Number(targetPos.x)) || !Number.isFinite(Number(targetPos.y))) {
        return null;
    }
    const px = Number(player.x) || 0;
    const py = Number(player.y) || 0;
    const tx = Number(targetPos.x);
    const ty = Number(targetPos.y);
    const skillsData = state && state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData;
    let maxRange = 450;
    if (skillsData && typeof skillsData === 'object') {
        const normTarget = normalizeSkillKey(skillName);
        for (const [k, cfg] of Object.entries(skillsData)) {
            if (normalizeSkillKey(k) === normTarget && cfg && Number(cfg.range) > 0) {
                maxRange = Number(cfg.range);
                break;
            }
        }
    }
    const dx = tx - px;
    const dy = ty - py;
    const dist = Math.hypot(dx, dy);
    if (dist > maxRange) {
        const angle = Math.atan2(dy, dx);
        return { x: px + Math.cos(angle) * maxRange, y: py + Math.sin(angle) * maxRange };
    }
    return { x: tx, y: ty };
}

function _getAmmoWindowMs(ammoKey, lifetimeMs = 0) {
    const lt = Number(lifetimeMs) || 0;
    if (ammoKey === 'mine') {
        return Math.max(4000, Math.min(20000, (lt > 0 ? lt : 12000) + 1500));
    }
    return Math.max(1500, Math.min(8000, (lt > 0 ? lt : 3500) + 1000));
}

function normalizeSkillKey(key) {
    if (!key) return '';
    return String(key)
        .trim()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .toLowerCase();
}

function normalizeTriggerList(list) {
    if (!Array.isArray(list)) return [];
    return list.map(normalizeSkillKey).filter(Boolean);
}

function matchesTrigger(list, candidateKey) {
    const clean = normalizeSkillKey(candidateKey);
    if (!clean) return false;
    const norm = normalizeTriggerList(list);
    return norm.includes('*') || norm.includes(clean);
}

function getCombosConfig(state) {
    const raw = (state && state.SERVER_CONFIG && state.SERVER_CONFIG.combatCombosConfig) || {};
    const merged = {};
    for (const k of Object.keys(DEFAULT_CLASSIC_COMBOS)) {
        merged[k] = { ...DEFAULT_CLASSIC_COMBOS[k], ...(raw[k] || {}) };
    }
    const hasCustomPools = raw && Object.prototype.hasOwnProperty.call(raw, 'chargePools') && raw.chargePools && typeof raw.chargePools === 'object';
    merged.chargePools = hasCustomPools ? raw.chargePools : DEFAULT_CHARGE_POOLS;
    return merged;
}

function resolveIo(io, socket) {
    return io || (socket && socket.server) || null;
}

function syncComboCharges(player, socket, state, io) {
    if (!player) return;
    const now = Date.now();
    const cfg = getCombosConfig(state);
    const poolsCfg = cfg.chargePools || {};
    if (!player._comboCharges || typeof player._comboCharges !== 'object') {
        player._comboCharges = {};
    }

    const activePools = [];
    for (const [poolId, entry] of Object.entries(player._comboCharges)) {
        const pool = poolsCfg[poolId];
        const minReady = _getPlayerMinReadyStacks(player, pool);
        if (!entry || entry.stacks <= 0 || !entry.expiresAt || now >= entry.expiresAt || !pool || pool.enabled === false || minReady <= 0) {
            delete player._comboCharges[poolId];
            continue;
        }
        const maxStacks = Math.max(1, Number(pool.maxStacks) || 5);
        activePools.push({
            id: poolId,
            name: String(pool.name || poolId),
            icon: String(pool.icon || '⚡'),
            color: String(pool.color || '#ffe066'),
            stacks: entry.stacks,
            maxStacks,
            minReadyStacks: minReady,
            isReady: entry.stacks >= minReady,
            isMax: entry.stacks >= maxStacks,
            durationMs: Math.max(0, entry.expiresAt - now),
            totalMs: Math.max(500, Number(pool.durationMs) || 8000),
            expiresAt: entry.expiresAt
        });
    }

    const snapshot = activePools.map(p => `${p.id}:${p.stacks}:${p.expiresAt}`).join('|');
    if (snapshot === (player._lastChargeSyncKey || '')) return;
    player._lastChargeSyncKey = snapshot;

    const payload = { pools: activePools };
    const emitter = socket || (resolveIo(io, socket) && player.socketId ? resolveIo(io, socket).to(player.socketId) : null);
    if (emitter) {
        emitter.emit('comboChargesSync', payload);
    }
}

function tickPlayerCharges(player, io, state, now) {
    if (!player) return;
    let dirty = false;
    const cfg = getCombosConfig(state);
    const poolsCfg = cfg.chargePools || {};
    if (player._comboCharges && typeof player._comboCharges === 'object') {
        for (const [poolId, entry] of Object.entries(player._comboCharges)) {
            const pool = poolsCfg[poolId];
            if (!entry || entry.stacks <= 0 || !entry.expiresAt || now >= entry.expiresAt || !pool || pool.enabled === false || !_playerCanDetonatePool(player, pool)) {
                delete player._comboCharges[poolId];
                dirty = true;
            }
        }
    }
    if (player._comboEmpoweredNext && now >= (player._comboEmpoweredNext.expiresAt || 0)) {
        player._comboEmpoweredNext = null;
    }
    _cleanupExpiredArmed(player._armedAmmoShots, now);
    _cleanupExpiredArmed(player._armedSkillHits, now);
    if (dirty || (player._lastChargeSyncKey && (!player._comboCharges || Object.keys(player._comboCharges).length === 0))) {
        syncComboCharges(player, null, state, io);
    }
}

function _applyTargetSlow(target, isPvP, amount, durationMs, io, attackerName) {
    if (!target || durationMs <= 0) return;
    const now = Date.now();
    if (isPvP) {
        applyDebuff(target, { type: 'slow', amount, isPercentage: true, duration: durationMs }, io, attackerName);
    } else {
        target.isSlowed = true;
        target.slowEndTime = Math.max(target.slowEndTime || 0, now + durationMs);
        target.slowAmount = Math.max(target.slowAmount || 0, amount);
        target.slowMultiplier = Math.min(target.slowMultiplier || 1.0, Math.max(0.1, 1 - (Math.min(90, target.slowAmount) / 100)));
        target.lastSlowTime = now;
    }
}

function _applyTargetRoot(target, isPvP, durationMs, io, attackerName) {
    if (!target || durationMs <= 0) return;
    const now = Date.now();
    if (isPvP) {
        applyDebuff(target, { type: 'root', duration: durationMs }, io, attackerName);
    } else {
        target.isRooted = true;
        target.rootEndTime = Math.max(target.rootEndTime || 0, now + durationMs);
        target.lastRootTime = now;
    }
}

function _applyTargetSilence(target, isPvP, durationMs, io, attackerName) {
    if (!target || durationMs <= 0) return;
    const now = Date.now();
    if (isPvP) {
        applyDebuff(target, { type: 'silence', duration: durationMs }, io, attackerName);
    } else {
        target.isSilenced = true;
        target.silencedUntil = Math.max(target.silencedUntil || 0, now + durationMs);
        target.lastSilenceTime = now;
    }
}

function _applyTargetMicroStun(target, isPvP, stunMs, immuneMs, io, attackerName) {
    if (!target || stunMs <= 0) return false;
    const now = Date.now();
    if (target._comboStunImmuneUntil && now < target._comboStunImmuneUntil) return false;
    target._comboStunImmuneUntil = now + Math.max(1000, immuneMs || 6000);
    if (isPvP) {
        applyDebuff(target, { type: 'stun', duration: stunMs }, io, attackerName);
    } else {
        target.isStunned = true;
        target.stunEndTime = Math.max(target.stunEndTime || 0, now + stunMs);
        target.lastStunTime = now;
    }
    return true;
}

function _applyTargetVulnerable(target, durationMs, mult) {
    if (!target || durationMs <= 0 || mult <= 1) return;
    const now = Date.now();
    target.vulnerabilityUntil = Math.max(target.vulnerabilityUntil || 0, now + durationMs);
    target.vulnerabilityMult = Math.max(target.vulnerabilityMult || 1, mult);
}

function _isValidPvpTarget(attacker, other) {
    if (!attacker || !other || other.socketId === attacker.socketId) return false;
    if (!attacker.pvpEnabled || !other.pvpEnabled) return false;
    if (other.zone !== attacker.zone || other.isDead || other.isInvulnerable || other.inStrangeDimension) return false;
    if (attacker.partyId && other.partyId && attacker.partyId === other.partyId) return false;
    if (attacker.clan && other.clan && String(attacker.clan) === String(other.clan)) return false;
    return true;
}

function _findDetonationTargets(player, primaryTarget, isPvP, radius, state, centerOverride = null) {
    const cx = (centerOverride && Number.isFinite(Number(centerOverride.x)))
        ? Number(centerOverride.x)
        : ((primaryTarget && Number.isFinite(Number(primaryTarget.x))) ? Number(primaryTarget.x) : (Number(player.x) || 0));
    const cy = (centerOverride && Number.isFinite(Number(centerOverride.y)))
        ? Number(centerOverride.y)
        : ((primaryTarget && Number.isFinite(Number(primaryTarget.y))) ? Number(primaryTarget.y) : (Number(player.y) || 0));
    const r = Math.max(40, Number(radius) || 220);
    const out = [];

    if (state && state.enemies) {
        for (const e of Object.values(state.enemies)) {
            if (!e || e.isDead || e.isDeadProcessed || e.zone !== player.zone) continue;
            if (Math.hypot((e.x || 0) - cx, (e.y || 0) - cy) <= r) {
                out.push({ entity: e, isPvP: false });
            }
        }
    }

    if (state && state.players && player.pvpEnabled) {
        for (const other of Object.values(state.players)) {
            if (!_isValidPvpTarget(player, other)) continue;
            if (Math.hypot((other.x || 0) - cx, (other.y || 0) - cy) <= r) {
                out.push({ entity: other, isPvP: true });
            }
        }
    }

    // Asegurar que si hay un primaryTarget válido en rango o de impacto directo esté cubierto
    if (primaryTarget && !out.some(t => t.entity === primaryTarget) && !(isPvP && !_isValidPvpTarget(player, primaryTarget))) {
        if (!primaryTarget.isDead && !primaryTarget.isDeadProcessed) {
            out.push({ entity: primaryTarget, isPvP: !!isPvP });
        }
    }
    return out;
}

function _applyKnockback(player, target, isPvP, pushDist, state, io) {
    if (!target || pushDist <= 0) return;
    const dx = (target.x || 0) - (player.x || 0);
    const dy = (target.y || 0) - (player.y || 0);
    const len = Math.hypot(dx, dy);
    const angle = len > 1 ? Math.atan2(dy, dx) : (Number(player.rotation) || 0) - Math.PI / 2;
    const mapCfg = state && state.SERVER_CONFIG && state.SERVER_CONFIG.maps && state.SERVER_CONFIG.maps[target.zone];
    const maxW = Math.max(600, Number(mapCfg && mapCfg.width) || 5000);
    const maxH = Math.max(600, Number(mapCfg && mapCfg.height) || 5000);

    target.x = Math.max(60, Math.min(maxW - 60, (target.x || 0) + Math.cos(angle) * pushDist));
    target.y = Math.max(60, Math.min(maxH - 60, (target.y || 0) + Math.sin(angle) * pushDist));

    if (isPvP && target.socketId) {
        target.justBlinked = true;
        target.authorizedTeleport = { x: target.x, y: target.y, zone: target.zone, timestamp: Date.now() };
        const realIo = resolveIo(io, null);
        if (realIo) {
            realIo.to(`zone_${target.zone}`).emit('playerStatSync', {
                id: target.socketId,
                x: target.x,
                y: target.y,
                hp: Math.ceil(target.hp),
                shield: Math.ceil(target.shield),
                maxHp: target.maxHp,
                maxShield: target.maxShield
            });
        }
    }
}

function _dealAoeDamageToTarget(player, entry, dmg, io, state, socket) {
    const { entity, isPvP } = entry;
    if (!entity || entity.isDead || entity.isDeadProcessed || dmg <= 0) return;

    const realIo = resolveIo(io, socket);
    if (isPvP) {
        const splitCombo = computeSplitDamage(entity, dmg);
        if (entity.shield >= dmg) entity.shield -= dmg;
        else {
            entity.hp -= (dmg - entity.shield);
            entity.shield = 0;
        }
        combatTracker.trackDamageTaken(entity.socketId, player.socketId, dmg, 'combo_aoe', state, {
            attackerName: player.user,
            attackerKind: 'player',
            sourceId: 'combo_aoe',
            sourceName: 'Combo Elemental',
            sourceCategory: 'combo',
            shieldDmg: splitCombo.shieldDmg,
            hpDmg: splitCombo.hpDmg
        });
        if (entity.hp <= 0) {
            entity.hp = 0;
            if (!entity.isDead) {
                entity.isDead = true;
                emitDeathRecap(entity, realIo, state);
            }
        }
        if (realIo) {
            realIo.to(`zone_${entity.zone}`).emit('playerStatSync', {
                id: entity.socketId,
                hp: Math.ceil(entity.hp),
                shield: Math.ceil(entity.shield),
                maxHp: entity.maxHp,
                maxShield: entity.maxShield,
                isDead: !!entity.isDead
            });
        }
    } else {
        if (entity.shield >= dmg) entity.shield -= dmg;
        else {
            entity.hp -= (dmg - entity.shield);
            entity.shield = 0;
        }
        entity.lastHit = Date.now();
        entity.lastHitter = player.socketId;
        if (!entity.playerDamage) entity.playerDamage = {};
        entity.playerDamage[player.socketId] = (entity.playerDamage[player.socketId] || 0) + dmg;
        if (entity.threatTable) entity.threatTable.addDamageThreat(player.socketId, dmg, player);

        const targetSock = socket || (realIo && player.socketId ? realIo.to(player.socketId) : null);
        if (targetSock) {
            targetSock.emit('enemyDamaged', {
                id: entity.id,
                hp: Math.max(0, entity.hp),
                shield: entity.shield,
                bulletId: 'combo_aoe',
                damage: dmg
            });
        }
        if (entity.hp <= 0 && !entity.isDeadProcessed) {
            const { handleEnemyDeath } = require('./enemyLogic');
            handleEnemyDeath(entity.id, realIo, state, player.socketId);
        }
    }
}

function _refundSphereCooldowns(player, socket, refundMs, { includeUltimate = true, includeSpheres = true, includeAmmo = false } = {}) {
    if (!player || refundMs <= 0) return;
    let refundedAny = false;
    if (includeSpheres && Array.isArray(player.sphereCooldowns)) {
        for (let i = 0; i < player.sphereCooldowns.length; i++) {
            const lastUse = Number(player.sphereCooldowns[i]) || 0;
            if (lastUse > 0) {
                player.sphereCooldowns[i] = Math.max(0, lastUse - refundMs);
                refundedAny = true;
            }
        }
    }
    if (includeUltimate && Number(player.lastUltimateUse) > 0) {
        player.lastUltimateUse = Math.max(0, Number(player.lastUltimateUse) - refundMs);
        refundedAny = true;
    }
    if (includeAmmo && player.lastFireTimes && typeof player.lastFireTimes === 'object') {
        for (const k of Object.keys(player.lastFireTimes)) {
            const lastFire = Number(player.lastFireTimes[k]) || 0;
            if (lastFire > 0) {
                player.lastFireTimes[k] = Math.max(0, lastFire - refundMs);
                refundedAny = true;
            }
        }
    }
    if (refundedAny && socket) {
        socket.emit('comboCooldownRefund', { refundMs, includeSpheres, includeUltimate, includeAmmo });
    }
}

function _getPlayerEquippedSets(player) {
    const ammos = new Set();
    const skills = new Set();

    if (player) {
        if (Array.isArray(player.clientAmmoSlots) && player.clientAmmoSlots.length > 0) {
            for (const a of player.clientAmmoSlots) {
                const k = normalizeSkillKey(a);
                if (k) ammos.add(k);
            }
        } else if (player.ammo && typeof player.ammo === 'object') {
            for (const [aKey, arr] of Object.entries(player.ammo)) {
                const qty = Array.isArray(arr) ? (Number(arr[0]) || 0) : (Number(arr) || 0);
                if (qty > 0) ammos.add(normalizeSkillKey(aKey));
            }
        }
        if (player.selectedAmmo) {
            const sel = normalizeSkillKey(player.selectedAmmo);
            if (sel) ammos.add(sel);
        }

        if (Array.isArray(player.spheres)) {
            for (const slot of player.spheres) {
                if (!slot || !slot.equipped) continue;
                const sk = normalizeSkillKey(slot.equipped.skill_name || slot.equipped.skillName || slot.equipped.name);
                if (sk) skills.add(sk);
            }
        }
        if (player.equippedUltimate) {
            const ult = normalizeSkillKey(player.equippedUltimate);
            if (ult) skills.add(ult);
        }
    }

    return { ammos, skills };
}

function _getPlayerMinReadyStacks(player, poolCfg) {
    if (!player || !poolCfg || poolCfg.enabled === false) return 0;
    const detonators = Array.isArray(poolCfg.detonators) ? poolCfg.detonators : [];
    if (detonators.length === 0) return 0;

    const { ammos, skills } = _getPlayerEquippedSets(player);
    let minReady = Infinity;

    for (const det of detonators) {
        if (!det || det.enabled === false) continue;
        if (det.effectType === 'shield_restore' && (Number(player.maxShield) || 0) <= 0) continue;

        const tt = det.triggerType || 'any';
        const trigs = normalizeTriggerList(det.triggers);
        if (trigs.length === 0) continue;

        const hasWildcard = trigs.includes('*');
        let usable = false;
        if (tt === 'ammo') {
            usable = hasWildcard ? ammos.size > 0 : trigs.some(t => ammos.has(t));
        } else if (tt === 'skill') {
            usable = hasWildcard ? skills.size > 0 : trigs.some(t => skills.has(t));
        } else {
            const anyAmmo = hasWildcard ? ammos.size > 0 : trigs.some(t => ammos.has(t));
            const anySkill = hasWildcard ? skills.size > 0 : trigs.some(t => skills.has(t));
            usable = anyAmmo || anySkill;
        }
        if (usable) {
            minReady = Math.min(minReady, Math.max(1, Number(det.minStacks) || 1));
        }
    }
    return Number.isFinite(minReady) ? minReady : 0;
}

function _playerCanDetonatePool(player, poolCfg) {
    return _getPlayerMinReadyStacks(player, poolCfg) > 0;
}

function _addChargeStack(player, poolId, poolCfg, now) {
    if (!player || !poolCfg || poolCfg.enabled === false) return false;
    if (!player._comboCharges || typeof player._comboCharges !== 'object') {
        player._comboCharges = {};
    }
    const maxStacks = Math.max(1, Math.min(20, Number(poolCfg.maxStacks) || 5));
    const comboDurMult = Math.max(0.5, 1.0 + (Number(player?._talentBonuses?.combo_duration_pct) || 0));
    const durationMs = Math.round(Math.max(500, Number(poolCfg.durationMs) || 8000) * comboDurMult);
    const inc = Math.max(1, Number(poolCfg.stacksPerHit) || 1);

    const prev = player._comboCharges[poolId];
    const currentStacks = (prev && now < prev.expiresAt) ? prev.stacks : 0;
    const nextStacks = Math.min(maxStacks, currentStacks + inc);

    player._comboCharges[poolId] = {
        stacks: nextStacks,
        expiresAt: now + durationMs
    };
    return true;
}

function _resolveDetonatorDuration(det, stacks, defaultMs = 2000) {
    const base = Number(det.baseMs) || 0;
    const per = Number(det.msPerStack) || 0;
    const total = base + (per * stacks);
    return total > 0 ? total : (Number(det.effectDurationMs) || defaultMs);
}

function _executeChargeDetonator({ player, target, isPvP, currentDamage, actionKey, poolId, poolCfg, det, stacks, io, state, socket, detonationCenter = null }) {
    const now = Date.now();
    const realIo = resolveIo(io, socket);
    const effectType = String(det.effectType || 'bonus_damage_pct');
    const flatPer = Number(det.flatPerStack) || 0;
    const pctPer = Number(det.pctPerStack) || 0;
    const label = String(det.label || `${poolCfg.icon || '⚡'} ${(poolCfg.name || poolId).toUpperCase()}!`);
    const color = String(det.color || poolCfg.color || '#ffe066');
    const poolIcon = String(poolCfg.icon || '⚡');
    const maxStacks = Math.max(1, Number(poolCfg.maxStacks) || 5);
    const isMaxStacks = stacks >= maxStacks;

    let bonusDamage = 0;
    let extraHeal = 0;
    let applied = true;

    const singleOrAreaTargets = () => {
        if (target) return [{ entity: target, isPvP: !!isPvP }];
        return _findDetonationTargets(player, null, false, det.aoeRadius || 240, state, detonationCenter);
    };

    switch (effectType) {
        case 'bonus_damage_pct': {
            const pctTotal = pctPer * stacks;
            if (currentDamage > 0) {
                bonusDamage = Math.max(1, Math.round(currentDamage * (pctTotal / 100)));
            } else {
                const durMs = Math.max(1500, Number(det.effectDurationMs) || 6000);
                player._comboEmpoweredNext = { pct: pctTotal, flat: flatPer * stacks, expiresAt: now + durMs, label, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks };
                if (socket) socket.emit('comboReady', { combo: poolId, label, color, pct: pctTotal, durationMs: durMs, actionKey, poolIcon, stacks, maxStacks, isMaxStacks });
                return { bonusDamage: 0, extraHeal: 0, applied: true, triggerMeta: null };
            }
            break;
        }
        case 'bonus_damage_flat': {
            const flatTotal = Math.round(flatPer * stacks);
            if (currentDamage > 0) {
                bonusDamage = Math.max(0, flatTotal);
            } else {
                const durMs = Math.max(1500, Number(det.effectDurationMs) || 6000);
                player._comboEmpoweredNext = { pct: 0, flat: flatTotal, expiresAt: now + durMs, label, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks };
                if (socket) socket.emit('comboReady', { combo: poolId, label, color, flat: flatTotal, durationMs: durMs, actionKey, poolIcon, stacks, maxStacks, isMaxStacks });
                return { bonusDamage: 0, extraHeal: 0, applied: true, triggerMeta: null };
            }
            break;
        }
        case 'shield_restore': {
            if ((player.maxShield || 0) <= 0 || (pctPer <= 0 && flatPer <= 0)) {
                applied = false;
                break;
            }
            const rawShield = Math.max(1, Math.round(((player.maxShield || 0) * ((pctPer * stacks) / 100)) + (flatPer * stacks)));
            const before = player.shield || 0;
            player.shield = Math.min(player.maxShield, before + rawShield);
            const gained = Math.max(0, Math.round(player.shield - before));
            if (realIo) {
                const syncPayload = {
                    id: player.socketId,
                    hp: Math.ceil(player.hp),
                    shield: Math.ceil(player.shield),
                    maxHp: player.maxHp,
                    maxShield: player.maxShield
                };
                if (gained > 0) syncPayload.shieldPopup = gained;
                realIo.to(`zone_${player.zone}`).emit('playerStatSync', syncPayload);
            }
            return {
                bonusDamage: 0,
                extraHeal: 0,
                applied: true,
                triggerMeta: { key: `${poolId}:${det.id || 'det'}`, label, bonusDamage: 0, effectValue: gained, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks, targetIdOverride: player.socketId }
            };
        }
        case 'hp_heal': {
            if ((player.maxHp || 0) <= 0 || (pctPer <= 0 && flatPer <= 0)) {
                applied = false;
                break;
            }
            const rawHeal = Math.max(1, Math.round(((player.maxHp || 0) * ((pctPer * stacks) / 100)) + (flatPer * stacks)));
            const healTotal = Math.max(1, Math.round(applyHealTalentBonus(player, rawHeal)));
            const beforeHp = player.hp || 0;
            player.hp = Math.min(player.maxHp, beforeHp + healTotal);
            const actual = Math.max(0, Math.round(player.hp - beforeHp));
            if (actual > 0) {
                combatTracker.trackHealingDone(player.socketId, player.socketId, actual, 'combo_heal', state);
            }
            if (realIo) {
                const syncPayload = {
                    id: player.socketId,
                    hp: Math.ceil(player.hp),
                    shield: Math.ceil(player.shield),
                    maxHp: player.maxHp,
                    maxShield: player.maxShield
                };
                if (actual > 0) syncPayload.healPopup = actual;
                realIo.to(`zone_${player.zone}`).emit('playerStatSync', syncPayload);
            }
            extraHeal = actual;
            return {
                bonusDamage: 0,
                extraHeal,
                applied: true,
                triggerMeta: { key: `${poolId}:${det.id || 'det'}`, label, bonusDamage: 0, effectValue: actual, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks, targetIdOverride: player.socketId }
            };
        }
        case 'aoe_burst': {
            const baseRef = currentDamage > 0 ? currentDamage : (Number(player.damage) || 10);
            const aoeDmg = Math.max(1, Math.round((baseRef * ((pctPer * stacks) / 100)) + (flatPer * stacks)));
            const targets = _findDetonationTargets(player, target, isPvP, det.aoeRadius || 220, state, detonationCenter);
            targets.forEach(entry => _dealAoeDamageToTarget(player, entry, aoeDmg, realIo, state, socket));
            return {
                bonusDamage: 0,
                extraHeal: 0,
                applied: targets.length > 0,
                triggerMeta: { key: `${poolId}:${det.id || 'det'}`, label, bonusDamage: 0, effectValue: aoeDmg, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks }
            };
        }
        case 'apply_root': {
            const durMs = _resolveDetonatorDuration(det, stacks, 1800);
            const targets = singleOrAreaTargets();
            targets.forEach(t => _applyTargetRoot(t.entity, t.isPvP, durMs, realIo, player.user));
            applied = targets.length > 0;
            break;
        }
        case 'apply_stun': {
            const durMs = _resolveDetonatorDuration(det, stacks, 1000);
            const immuneMs = Math.max(1000, Number(det.stunImmuneMs) || 6000);
            const targets = singleOrAreaTargets();
            let hitCount = 0;
            targets.forEach(t => {
                if (_applyTargetMicroStun(t.entity, t.isPvP, durMs, immuneMs, realIo, player.user)) hitCount++;
            });
            applied = hitCount > 0;
            break;
        }
        case 'apply_slow': {
            const durMs = _resolveDetonatorDuration(det, stacks, 2500);
            const slowPct = Math.min(85, Math.max(5, Math.round((pctPer || 12) * stacks)));
            const targets = singleOrAreaTargets();
            targets.forEach(t => _applyTargetSlow(t.entity, t.isPvP, slowPct, durMs, realIo, player.user));
            applied = targets.length > 0;
            break;
        }
        case 'apply_silence': {
            const durMs = _resolveDetonatorDuration(det, stacks, 2000);
            const targets = singleOrAreaTargets();
            targets.forEach(t => _applyTargetSilence(t.entity, t.isPvP, durMs, realIo, player.user));
            applied = targets.length > 0;
            break;
        }
        case 'apply_vulnerable': {
            const durMs = Math.max(500, Number(det.effectDurationMs) || 4000);
            const mult = 1 + Math.max(0.05, ((pctPer || 5) * stacks) / 100);
            const targets = singleOrAreaTargets();
            targets.forEach(t => _applyTargetVulnerable(t.entity, durMs, mult));
            applied = targets.length > 0;
            break;
        }
        case 'knockback': {
            const pushDist = Math.max(20, Math.round((flatPer || 40) * stacks));
            const targets = singleOrAreaTargets();
            targets.forEach(t => _applyKnockback(player, t.entity, t.isPvP, pushDist, state, realIo));
            applied = targets.length > 0;
            break;
        }
        case 'cd_refund': {
            const refundMs = _resolveDetonatorDuration(det, stacks, 1000);
            _refundSphereCooldowns(player, socket, refundMs);
            return { bonusDamage: 0, extraHeal: 0, applied: true, triggerMeta: { key: `${poolId}:${det.id || 'det'}`, label, bonusDamage: 0, effectValue: 0, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks, targetIdOverride: player.socketId } };
        }
        default:
            applied = false;
            break;
    }

    return {
        bonusDamage,
        extraHeal,
        applied,
        triggerMeta: applied ? { key: `${poolId}:${det.id || 'det'}`, label, bonusDamage, effectValue: bonusDamage, color, actionKey, poolIcon, stacks, maxStacks, isMaxStacks } : null
    };
}

function _findReadyDetonator(player, actionKind, normKey, state, now) {
    const cfg = getCombosConfig(state);
    const poolsCfg = cfg.chargePools || {};
    if (!player || !normKey || !player._comboCharges || typeof player._comboCharges !== 'object') return null;

    for (const [poolId, poolCfg] of Object.entries(poolsCfg)) {
        if (!poolCfg || poolCfg.enabled === false) continue;
        const entry = player._comboCharges[poolId];
        if (!entry || entry.stacks <= 0 || now >= entry.expiresAt) continue;

        const detonators = Array.isArray(poolCfg.detonators) ? poolCfg.detonators : [];
        for (const det of detonators) {
            if (!det || det.enabled === false) continue;
            const detType = det.triggerType || 'any';
            if (detType !== 'any' && detType !== actionKind) continue;
            if (!matchesTrigger(det.triggers, normKey)) continue;

            const minStacks = Math.max(1, Number(det.minStacks) || 1);
            if (entry.stacks < minStacks) continue;

            return { poolId, poolCfg, det, stacks: entry.stacks };
        }
    }
    return null;
}

function _processChargePoolsForAction({ actionKind, actionKey, player, target, isPvP, currentDamage, io, state, socket, skipDetonators = false, skipGenerators = false, consumeOnMiss = false, detonationCenter = null }) {
    const cfg = getCombosConfig(state);
    const poolsCfg = cfg.chargePools || {};
    const normKey = normalizeSkillKey(actionKey);
    if (!player || !normKey) return { bonusDamage: 0, extraHeal: 0, triggered: [] };

    const now = Date.now();
    if (!player._comboCharges || typeof player._comboCharges !== 'object') {
        player._comboCharges = {};
    }

    let totalBonusDamage = 0;
    let totalExtraHeal = 0;
    const triggered = [];
    let detonatedAnyPool = false;
    let chargesDirty = false;

    // 1) Evaluar primero DETONADORES (EXCLUSIVO: solo se detona 1 combo por ciclo y limpia las cargas de los demás pools no usados)
    if (!skipDetonators) {
        const ready = _findReadyDetonator(player, actionKind, normKey, state, now);
        if (ready) {
            const { poolId, poolCfg, det, stacks: usedStacks } = ready;
            const res = _executeChargeDetonator({
                player, target, isPvP, currentDamage, actionKey: normKey, poolId, poolCfg, det, stacks: usedStacks, io, state, socket, detonationCenter
            });

            if (res.applied || consumeOnMiss) {
                if (res.applied) {
                    totalBonusDamage += res.bonusDamage || 0;
                    totalExtraHeal += res.extraHeal || 0;
                    if (res.triggerMeta) triggered.push(res.triggerMeta);
                }
                detonatedAnyPool = true;

                // Exclusividad: al intentar detonar 1 combo (acierte o erre), se limpian TODOS los stacks acumulados
                player._comboCharges = {};
                chargesDirty = true;
            }
        }
    }

    // 2) Evaluar GENERADORES (si no acaba de detonar un combo en esta misma acción y el jugador tiene detonador usable)
    if (!skipGenerators && !detonatedAnyPool) {
        for (const [poolId, poolCfg] of Object.entries(poolsCfg)) {
            if (!poolCfg || poolCfg.enabled === false) continue;
            if (!_playerCanDetonatePool(player, poolCfg)) continue;
            const gens = poolCfg.generators || {};
            const genList = actionKind === 'ammo' ? gens.ammos : gens.skills;
            if (matchesTrigger(genList, normKey)) {
                if (_addChargeStack(player, poolId, poolCfg, now)) {
                    chargesDirty = true;
                }
            }
        }
    }

    if (chargesDirty) {
        syncComboCharges(player, socket, state, io);
    }

    return { bonusDamage: totalBonusDamage, extraHeal: totalExtraHeal, triggered };
}

/**
 * Se llama cuando la munición SALE en playerFire.
 * Consume inmediatamente detonadores de chargePools, _comboEmpoweredNext y emboscada
 * para penalizar si el jugador erra el disparo. El efecto solo se aplica si el proyectil impacta.
 */
function onAmmoFired({ player, ammoType, state, socket, io, bulletId = null, lifetimeMs = 0 }) {
    if (!player || !ammoType) return false;
    const norm = normalizeSkillKey(ammoType);
    if (!norm) return false;

    const now = Date.now();
    const cfg = getCombosConfig(state);
    const expiresAt = now + _getAmmoWindowMs(norm, lifetimeMs);

    let armedEntry = null;
    let chargesDirty = false;

    // 1) Consumir golpe potenciado si está activo (en municiones de daño)
    if (norm !== 'heal' && player._comboEmpoweredNext && now < (player._comboEmpoweredNext.expiresAt || 0)) {
        armedEntry = armedEntry || { expiresAt, bulletId: bulletId || null };
        armedEntry.empowered = player._comboEmpoweredNext;
        player._comboEmpoweredNext = null;
    }

    // 2) Consumir emboscada clásica si está activa y coincide con el tipo de munición
    const cEmb = cfg.emboscada;
    const ambushUntil = player._comboBuffs && player._comboBuffs.ambushUntil;
    if (norm !== 'heal' && cEmb && cEmb.enabled !== false && ambushUntil && now < ambushUntil && matchesTrigger(cEmb.triggerAmmos, norm)) {
        player._comboBuffs.ambushUntil = 0;
        armedEntry = armedEntry || { expiresAt, bulletId: bulletId || null };
        armedEntry.emboscada = { ...cEmb };
    }

    // 3) Consumir detonador de chargePool para esta munición al salir el disparo
    const ready = _findReadyDetonator(player, 'ammo', norm, state, now);
    if (ready) {
        armedEntry = armedEntry || { expiresAt, bulletId: bulletId || null };
        armedEntry.poolDetonator = {
            poolId: ready.poolId,
            poolCfg: ready.poolCfg,
            det: ready.det,
            stacks: ready.stacks,
            actionKey: norm
        };
        player._comboCharges = {};
        chargesDirty = true;
    }

    if (armedEntry) {
        _armAmmoShot(player, norm, armedEntry);
    }

    if (chargesDirty) {
        syncComboCharges(player, socket, state, io);
    }

    return !!armedEntry;
}

function onSkillHit({ attacker, target, isPvP = false, skillName, damage = 0, io, state, attackerSocket }) {
    if (!attacker || !target || !skillName) {
        return { bonusDamage: 0, extraHeal: 0, triggered: [] };
    }
    const norm = normalizeSkillKey(skillName);
    const now = Date.now();
    const realIo = resolveIo(io, attackerSocket);

    let totalBonusDamage = 0;
    let totalExtraHeal = 0;
    const triggered = [];

    // Ejecutar detonador que fue consumido al lanzar el skill proyectil (HOOKSHOT / ESFERA DE TERROR)
    const armedSkill = _popArmedSkillHit(attacker, norm, now);
    if (armedSkill && armedSkill.poolDetonator) {
        const pd = armedSkill.poolDetonator;
        const res = _executeChargeDetonator({
            player: attacker,
            target,
            isPvP,
            currentDamage: Number(damage) || 0,
            actionKey: pd.actionKey || norm,
            poolId: pd.poolId,
            poolCfg: pd.poolCfg,
            det: pd.det,
            stacks: pd.stacks,
            io: realIo,
            state,
            socket: attackerSocket
        });
        if (res.applied) {
            totalBonusDamage += res.bonusDamage || 0;
            totalExtraHeal += res.extraHeal || 0;
            if (res.triggerMeta) triggered.push(res.triggerMeta);
        }
    }

    if (triggered.length > 0 && attackerSocket) {
        const targetId = triggered[0].targetIdOverride || (isPvP ? target.socketId : target.id);
        attackerSocket.emit('comboTriggered', {
            targetId,
            combos: triggered.map(c => ({
                key: c.key,
                label: c.label,
                bonusDamage: c.bonusDamage || 0,
                effectValue: c.effectValue || 0,
                color: c.color,
                actionKey: c.actionKey || norm,
                isAmmo: false,
                poolIcon: c.poolIcon || '',
                stacks: c.stacks || 0,
                maxStacks: c.maxStacks || 0,
                isMaxStacks: !!c.isMaxStacks
            }))
        });
    }

    return {
        bonusDamage: totalBonusDamage,
        extraHeal: totalExtraHeal,
        triggered
    };
}

function onSkillUsed(player, skillName, state, socket, extraCtx = null) {
    if (!player || !skillName) return;
    const cfg = getCombosConfig(state);
    const norm = normalizeSkillKey(skillName);
    const now = Date.now();
    const io = resolveIo(extraCtx && extraCtx.io, socket);

    // 1) Emboscada clásica
    if (cfg.emboscada && cfg.emboscada.enabled !== false) {
        const triggers = (cfg.emboscada.triggerSkills || []).map(normalizeSkillKey);
        if (triggers.includes(norm)) {
            const windowMs = Math.max(500, Number(cfg.emboscada.windowMs) || 3500);
            player._comboBuffs = player._comboBuffs || {};
            player._comboBuffs.ambushUntil = now + windowMs;
            if (socket) {
                socket.emit('comboReady', {
                    combo: 'emboscada',
                    label: cfg.emboscada.label || '🗡️ GOLPE POTENCIADO',
                    durationMs: windowMs,
                    actionKey: norm,
                    poolIcon: '🗡️'
                });
            }
        }
    }

    // 2) Skills de proyectil diferido (HOOKSHOT, ESFERA DE TERROR):
    //    CONSUMEN las cargas al salir; si impactan se ejecuta en onSkillHit, si erran se pierden.
    if (DEFERRED_HIT_SKILLS.has(norm)) {
        const ready = _findReadyDetonator(player, 'skill', norm, state, now);
        if (ready) {
            const hitWinMs = SKILL_HIT_WINDOW_MS[norm] || 3500;
            _armSkillHit(player, norm, {
                expiresAt: now + hitWinMs,
                poolDetonator: {
                    poolId: ready.poolId,
                    poolCfg: ready.poolCfg,
                    det: ready.det,
                    stacks: ready.stacks,
                    actionKey: norm
                }
            });
            player._comboCharges = {};
            syncComboCharges(player, socket, state, io);
            return;
        }
        // Si no tenía detonador listo, igual corre generadores (sin detonar)
        _processChargePoolsForAction({
            actionKind: 'skill',
            actionKey: norm,
            player,
            target: null,
            isPvP: false,
            currentDamage: 0,
            io,
            state,
            socket,
            skipDetonators: true
        });
        return;
    }

    // 3) Skills instantáneas / área: usan la posición apuntada (clampeada al rango) y SIEMPRE consumen cargas aunque no haya enemigos en rango.
    const detonationCenter = _resolveClampedTarget(player, extraCtx && extraCtx.targetPos, skillName, state);
    const poolRes = _processChargePoolsForAction({
        actionKind: 'skill',
        actionKey: norm,
        player,
        target: null,
        isPvP: false,
        currentDamage: 0,
        io,
        state,
        socket,
        consumeOnMiss: true,
        detonationCenter
    });

    if (poolRes.triggered.length > 0 && socket) {
        const selfCombos = poolRes.triggered.map(c => ({
            key: c.key,
            label: c.label,
            bonusDamage: c.bonusDamage || 0,
            effectValue: c.effectValue || 0,
            color: c.color,
            actionKey: c.actionKey || norm,
            isAmmo: false,
            poolIcon: c.poolIcon || '',
            stacks: c.stacks || 0,
            maxStacks: c.maxStacks || 0,
            isMaxStacks: !!c.isMaxStacks
        }));
        socket.emit('comboTriggered', {
            targetId: poolRes.triggered[0].targetIdOverride || player.socketId,
            combos: selfCombos
        });
    }
}

function processAmmoCombos({ attacker, target, isPvP, ammoType, currentDamage, io, state, attackerSocket }) {
    if (!attacker || !target || !ammoType) {
        return { bonusDamage: 0, extraHeal: 0, triggered: [] };
    }

    const cfg = getCombosConfig(state);
    const ammo = normalizeSkillKey(ammoType);
    const now = Date.now();
    const realIo = resolveIo(io, attackerSocket);

    let totalBonusDamage = 0;
    let totalExtraHeal = 0;
    const triggered = [];

    // Recuperar lo que el disparo armó/consumió al salir en playerFire
    const armedShot = _popArmedAmmoShot(attacker, ammo, now);

    // 0) Aplicar golpe potenciado si este disparo lo consumió al salir
    if (currentDamage > 0 && armedShot && armedShot.empowered) {
        const emp = armedShot.empowered;
        const empDmg = Math.max(1, Math.round(currentDamage * ((Number(emp.pct) || 0) / 100) + (Number(emp.flat) || 0)));
        totalBonusDamage += empDmg;
        triggered.push({ key: 'empowered_strike', label: emp.label || '⚡ GOLPE POTENCIADO!', bonusDamage: empDmg, effectValue: empDmg, color: emp.color || '#ffd166', actionKey: emp.actionKey || ammo, poolIcon: emp.poolIcon || '⚡', stacks: emp.stacks || 0, maxStacks: emp.maxStacks || 0, isMaxStacks: !!emp.isMaxStacks });
    }

    // 1) Combos clásicos (requieren impacto con daño > 0)
    if (currentDamage > 0) {
        // RUPTURA CRIOGÉNICA (Slow + Misil/Plasma) — depende del estado del objetivo al impactar
        const cRup = cfg.ruptura;
        const targetIsSlowed = !!(target.isSlowed && (!target.slowEndTime || now < target.slowEndTime));
        if (cRup && cRup.enabled !== false && targetIsSlowed && matchesTrigger(cRup.triggerAmmos, ammo)) {
            const bonus = Math.round(currentDamage * ((Number(cRup.bonusDmgPct) || 0) / 100));
            if (bonus > 0) {
                totalBonusDamage += bonus;
                const stunApplied = _applyTargetMicroStun(target, isPvP, Number(cRup.stunMs) || 500, Number(cRup.stunImmuneMs) || 6000, realIo, attacker.user);
                if (cRup.consumeSlow !== false) {
                    target.isSlowed = false;
                    target.slowEndTime = 0;
                }
                triggered.push({
                    key: 'ruptura',
                    label: stunApplied ? (cRup.label || '❄️ RUPTURA!') : `${cRup.label || '❄️ RUPTURA!'}`,
                    bonusDamage: bonus,
                    color: cRup.color || '#6ecbff'
                });
            }
        }

        // CORTOCIRCUITO (Silence + Láser/Neutrón) — depende del estado del objetivo al impactar
        const cCor = cfg.cortocircuito;
        const targetIsSilenced = !!(target.isSilenced || (target.silencedUntil && now < target.silencedUntil));
        if (cCor && cCor.enabled !== false && targetIsSilenced && matchesTrigger(cCor.triggerAmmos, ammo)) {
            const hasShield = (target.shield || 0) > 0;
            const pct = (Number(cCor.bonusDmgPct) || 0) + (hasShield ? (Number(cCor.bonusShieldDmgPct) || 0) : 0);
            const bonus = Math.round(currentDamage * (pct / 100));
            totalBonusDamage += bonus;
            const refundMs = Number(cCor.cdRefundMs) || 0;
            if (refundMs > 0) _refundSphereCooldowns(attacker, attackerSocket, refundMs);
            triggered.push({
                key: 'cortocircuito',
                label: cCor.label || '⚡ CORTOCIRCUITO!',
                bonusDamage: bonus,
                color: cCor.color || '#ffd166'
            });
        }

        // HEMORRAGIA DRENANTE (Bleed + Sifón/Neutrón) — depende del estado del objetivo al impactar
        const cHem = cfg.hemorragia;
        const targetIsBleeding = !!(target.isBleeding && (!target.bleedEndTime || now < target.bleedEndTime));
        if (cHem && cHem.enabled !== false && targetIsBleeding && matchesTrigger(cHem.triggerAmmos, ammo)) {
            const bonus = Math.round(currentDamage * ((Number(cHem.bonusDmgPct) || 0) / 100));
            const healPct = (Number(cHem.extraHealPct) || 0) / 100;
            const extraHeal = Math.round((currentDamage + bonus) * healPct);
            totalBonusDamage += bonus;
            if (extraHeal > 0 && attacker.hp < attacker.maxHp) {
                attacker.hp = Math.min(attacker.maxHp, attacker.hp + extraHeal);
                totalExtraHeal += extraHeal;
                if (realIo) {
                    realIo.to(`zone_${attacker.zone}`).emit('playerStatSync', {
                        id: attacker.socketId,
                        hp: Math.ceil(attacker.hp),
                        shield: Math.ceil(attacker.shield),
                        maxHp: attacker.maxHp,
                        maxShield: attacker.maxShield,
                        healPopup: extraHeal
                    });
                }
            }
            triggered.push({
                key: 'hemorragia',
                label: extraHeal > 0 ? `${cHem.label || '🩸 HEMORRAGIA!'} +${extraHeal}💚` : (cHem.label || '🩸 HEMORRAGIA!'),
                bonusDamage: bonus,
                color: cHem.color || '#ff5964'
            });
        }

        // EMBOSCADA (Tras Sigilo / Dash) — consumida al disparar en onAmmoFired
        if (armedShot && armedShot.emboscada) {
            const cEmb = armedShot.emboscada;
            const bonus = Math.round(currentDamage * ((Number(cEmb.bonusDmgPct) || 0) / 100));
            totalBonusDamage += bonus;
            _applyTargetSlow(target, isPvP, Number(cEmb.slowAmount) || 35, Number(cEmb.slowMs) || 1500, realIo, attacker.user);
            triggered.push({
                key: 'emboscada',
                label: cEmb.label || '🗡️ EMBOSCADA!',
                bonusDamage: bonus,
                color: cEmb.color || '#c77dff'
            });
        }
    }

    // 2) Ejecutar detonador de chargePool que este disparo consumió al salir en playerFire
    if (armedShot && armedShot.poolDetonator) {
        const pd = armedShot.poolDetonator;
        const detRes = _executeChargeDetonator({
            player: attacker,
            target,
            isPvP,
            currentDamage,
            actionKey: pd.actionKey || ammo,
            poolId: pd.poolId,
            poolCfg: pd.poolCfg,
            det: pd.det,
            stacks: pd.stacks,
            io: realIo,
            state,
            socket: attackerSocket
        });
        if (detRes.applied) {
            totalBonusDamage += detRes.bonusDamage || 0;
            totalExtraHeal += detRes.extraHeal || 0;
            if (detRes.triggerMeta) triggered.push(detRes.triggerMeta);
        }
    } else {
        // Solo GENERADORES al impactar (para premiar acertar, no disparar al aire)
        _processChargePoolsForAction({
            actionKind: 'ammo',
            actionKey: ammo,
            player: attacker,
            target,
            isPvP,
            currentDamage,
            io: realIo,
            state,
            socket: attackerSocket,
            skipDetonators: true
        });
    }

    if (triggered.length > 0 && attackerSocket) {
        const targetId = triggered[0].targetIdOverride || (isPvP ? target.socketId : target.id);
        attackerSocket.emit('comboTriggered', {
            targetId,
            combos: triggered.map(c => ({
                key: c.key,
                label: c.label,
                bonusDamage: c.bonusDamage || 0,
                effectValue: c.effectValue || 0,
                color: c.color,
                actionKey: c.actionKey || ammo,
                isAmmo: true,
                poolIcon: c.poolIcon || '',
                stacks: c.stacks || 0,
                maxStacks: c.maxStacks || 0,
                isMaxStacks: !!c.isMaxStacks
            }))
        });
    }

    return {
        bonusDamage: totalBonusDamage,
        extraHeal: totalExtraHeal,
        triggered
    };
}

function refreshChargePools(player, { poolId = '*', resetDuration = true, bonusMs = 2000 } = {}, state, socket, io) {
    if (!player || !player._comboCharges || typeof player._comboCharges !== 'object') return false;
    const now = Date.now();
    const cfg = getCombosConfig(state);
    const poolsCfg = cfg.chargePools || {};
    let refreshed = false;

    for (const [id, entry] of Object.entries(player._comboCharges)) {
        if (poolId && poolId !== '*' && id !== poolId) continue;
        const poolCfg = poolsCfg[id];
        if (!entry || entry.stacks <= 0 || !entry.expiresAt || now >= entry.expiresAt || !poolCfg || poolCfg.enabled === false) continue;
        const durationMs = Math.max(250, Number(poolCfg.durationMs) || 8000);
        if (resetDuration) {
            entry.expiresAt = Math.max(entry.expiresAt, now + durationMs);
        } else {
            entry.expiresAt = entry.expiresAt + Math.max(0, Number(bonusMs) || 0);
        }
        refreshed = true;
    }

    if (refreshed) {
        syncComboCharges(player, socket, state, io);
    }
    return refreshed;
}

function grantChargePoolStacks(player, poolId, stacks = 1, state, socket, io, durationOverrideMs = 0) {
    if (!player || !poolId) return false;
    const cfg = getCombosConfig(state);
    const poolCfg = (cfg.chargePools || {})[poolId];
    if (!poolCfg || poolCfg.enabled === false) return false;
    if (!_playerCanDetonatePool(player, poolCfg)) return false;

    if (!player._comboCharges || typeof player._comboCharges !== 'object') {
        player._comboCharges = {};
    }
    const now = Date.now();
    const maxStacks = Math.max(1, Math.min(20, Number(poolCfg.maxStacks) || 5));
    const comboDurMult = Math.max(0.5, 1.0 + (Number(player?._talentBonuses?.combo_duration_pct) || 0));
    const baseDuration = Math.round(Math.max(250, Number(poolCfg.durationMs) || 8000) * comboDurMult);
    const customDur = Number(durationOverrideMs) || 0;
    const durationMs = customDur > 0 ? Math.max(250, customDur) : baseDuration;
    const inc = Math.max(1, Number(stacks) || 1);

    const prev = player._comboCharges[poolId];
    const currentStacks = (prev && now < prev.expiresAt) ? prev.stacks : 0;
    const nextStacks = Math.min(maxStacks, currentStacks + inc);

    player._comboCharges[poolId] = {
        stacks: nextStacks,
        expiresAt: now + durationMs
    };
    syncComboCharges(player, socket, state, io);
    return true;
}

module.exports = {
    DEFAULT_COMBOS_CONFIG,
    DEFAULT_CHARGE_POOLS,
    getCombosConfig,
    normalizeSkillKey,
    onAmmoFired,
    onSkillUsed,
    onSkillHit,
    processAmmoCombos,
    syncComboCharges,
    tickPlayerCharges,
    refreshChargePools,
    grantChargePoolStacks,
    refundPlayerCooldowns: _refundSphereCooldowns
};
