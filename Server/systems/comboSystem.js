/**
 * comboSystem.js
 * Sistema autoritativo de Combos y Sinergias ("Preparar -> Detonar") entre Skills y Municiones.
 * Totalmente configurable desde Server/config.json (combatCombosConfig) y Admin Dash.
 */

const { applyHealTalentBonus, calculateFinalStats } = require('./statCalculator');
const { applyDebuff } = require('../utils/debuffUtils');
const combatTracker = require('./combatTracker');

const DEFAULT_COMBOS_CONFIG = {
    ruptura: {
        enabled: true,
        name: 'Ruptura Criogénica',
        desc: 'Impactar con Misil o Melee sobre un objetivo ralentizado detona un burst extra y micro-stun.',
        triggerAmmos: ['missile', 'melee'],
        bonusDmgPct: 35,
        stunMs: 500,
        stunImmuneMs: 6000,
        consumeSlow: true
    },
    cortocircuito: {
        enabled: true,
        name: 'Cortocircuito EMP',
        desc: 'Impactar con Láser, Electrón o Misil a un objetivo silenciado rompe escudo extra y reduce CDs de esferas.',
        triggerAmmos: ['laser', 'electron', 'missile'],
        bonusDmgPct: 25,
        bonusShieldDmgPct: 40,
        cdRefundMs: 800
    },
    hemorragia: {
        enabled: true,
        name: 'Hemorragia Vampírica',
        desc: 'Impactar con Robo de Vida o Melee a un objetivo con sangrado o veneno cura vida adicional.',
        triggerAmmos: ['siphon', 'melee'],
        bonusDmgPct: 15,
        extraHealPct: 45
    },
    emboscada: {
        enabled: true,
        name: 'Emboscada Cinética',
        desc: 'Tras usar movilidad o sigilo, tu próximo disparo hace daño extra y ralentiza al objetivo.',
        triggerSkills: ['BLINK', 'HYPER-DASH', 'TURBO-IMPULSO', 'STEALTH', 'SMOKE-BOMB', 'ULT_FANTASMA'],
        triggerAmmos: ['laser', 'melee', 'missile', 'electron', 'siphon', 'emp'],
        windowMs: 3500,
        bonusDmgPct: 30,
        slowAmount: 35,
        slowMs: 1500
    }
};

function getCombosConfig(state) {
    const cfg = (state && state.SERVER_CONFIG && state.SERVER_CONFIG.combatCombosConfig)
        ? state.SERVER_CONFIG.combatCombosConfig
        : {};
    return {
        ruptura: { ...DEFAULT_COMBOS_CONFIG.ruptura, ...(cfg.ruptura || {}) },
        cortocircuito: { ...DEFAULT_COMBOS_CONFIG.cortocircuito, ...(cfg.cortocircuito || {}) },
        hemorragia: { ...DEFAULT_COMBOS_CONFIG.hemorragia, ...(cfg.hemorragia || {}) },
        emboscada: { ...DEFAULT_COMBOS_CONFIG.emboscada, ...(cfg.emboscada || {}) }
    };
}

function normalizeSkillKey(name) {
    return String(name || '').toUpperCase().trim()
        .replace(/Ó/g, 'O').replace(/É/g, 'E').replace(/Í/g, 'I')
        .replace(/Á/g, 'A').replace(/Ú/g, 'U').replace(/Ü/g, 'U');
}

function onSkillUsed(player, skillName, state, socket) {
    if (!player || !skillName) return;
    const combos = getCombosConfig(state);
    const emb = combos.emboscada;
    if (!emb.enabled) return;

    const triggers = Array.isArray(emb.triggerSkills) ? emb.triggerSkills : [];
    const normUsed = normalizeSkillKey(skillName);
    const matched = triggers.some(t => normalizeSkillKey(t) === normUsed);
    if (!matched) return;

    const windowMs = Math.max(500, Number(emb.windowMs) || 3500);
    player.ambushReadyUntil = Date.now() + windowMs;
    if (socket) {
        socket.emit('comboReady', { comboId: 'emboscada', label: emb.name, durationMs: windowMs });
        socket.emit('statusEffectsSync', { ambush: windowMs });
    }
}

function _applyTargetSlow(target, isPvP, amount, durationMs, io, attackerName) {
    const now = Date.now();
    if (isPvP) {
        applyDebuff(target, { type: 'slow', duration: durationMs, amount: amount, isPercentage: true }, io, attackerName || 'Emboscada');
    } else {
        target.isSlowed = true;
        target.slowEndTime = Math.max(target.slowEndTime || 0, now + durationMs);
        target.slowAmount = amount;
        target.lastSlowTime = now;
    }
}

function _applyTargetMicroStun(target, isPvP, stunMs, immuneMs, io, attackerName) {
    const now = Date.now();
    if (target._comboStunImmuneUntil && target._comboStunImmuneUntil > now) return false;
    target._comboStunImmuneUntil = now + Math.max(1000, immuneMs || 6000);
    if (isPvP) {
        applyDebuff(target, { type: 'stun', duration: stunMs }, io, attackerName || 'Ruptura');
    } else {
        target.isStunned = true;
        target.stunEndTime = Math.max(target.stunEndTime || 0, now + stunMs);
        target.lastStunTime = now;
    }
    return true;
}

function _refundSphereCooldowns(player, refundMs) {
    if (!player || !Array.isArray(player.sphereCooldowns) || refundMs <= 0) return;
    for (let i = 0; i < player.sphereCooldowns.length; i++) {
        if (player.sphereCooldowns[i] > 0) {
            player.sphereCooldowns[i] = Math.max(0, player.sphereCooldowns[i] - refundMs);
        }
    }
}

/**
 * Procesa combos al impactar con munición en PvE o PvP.
 * Retorna { bonusDamage, comboTags }
 */
function processAmmoCombos({ attacker, target, isPvP, ammoType, currentDamage, io, state, attackerSocket }) {
    if (!attacker || !target || currentDamage <= 0) {
        return { bonusDamage: 0, comboTags: [] };
    }

    const combos = getCombosConfig(state);
    const now = Date.now();
    const ammoKey = String(ammoType || 'laser').toLowerCase();
    let bonusDamage = 0;
    const comboTags = [];

    // 1. RUPTURA CRIOGÉNICA (Objetivo ralentizado + Misil/Melee)
    const rup = combos.ruptura;
    const isTargetSlowed = !!(target.isSlowed && (!target.slowEndTime || target.slowEndTime > now)) || (target.slowEndTime && target.slowEndTime > now);
    if (rup.enabled && isTargetSlowed && Array.isArray(rup.triggerAmmos) && rup.triggerAmmos.includes(ammoKey)) {
        const extra = Math.round(currentDamage * ((Number(rup.bonusDmgPct) || 0) / 100));
        bonusDamage += extra;
        if (rup.consumeSlow) {
            target.isSlowed = false;
            target.slowEndTime = 0;
            if (isPvP && io && target.socketId) {
                io.to(target.socketId).emit('slowState', { active: false });
            }
        }
        let stunned = false;
        if (Number(rup.stunMs) > 0) {
            stunned = _applyTargetMicroStun(target, isPvP, Number(rup.stunMs), Number(rup.stunImmuneMs) || 6000, io, attacker.user);
        }
        comboTags.push({
            comboId: 'ruptura',
            label: stunned ? '💥 RUPTURA + STUN' : '💥 RUPTURA',
            color: '#55ddff',
            bonusDamage: extra
        });
    }

    // 2. CORTOCIRCUITO EMP (Objetivo silenciado + Láser/Electrón/Misil)
    const cort = combos.cortocircuito;
    const isTargetSilenced = !!(target.isSilenced && (!target.silencedUntil || target.silencedUntil > now)) || (target.silencedUntil && target.silencedUntil > now);
    if (cort.enabled && isTargetSilenced && Array.isArray(cort.triggerAmmos) && cort.triggerAmmos.includes(ammoKey)) {
        const hasShield = (Number(target.shield) || 0) > 0;
        const pct = hasShield ? (Number(cort.bonusShieldDmgPct) || Number(cort.bonusDmgPct) || 0) : (Number(cort.bonusDmgPct) || 0);
        const extra = Math.round(currentDamage * (pct / 100));
        bonusDamage += extra;
        if (Number(cort.cdRefundMs) > 0) {
            _refundSphereCooldowns(attacker, Number(cort.cdRefundMs));
        }
        comboTags.push({
            comboId: 'cortocircuito',
            label: '⚡ CORTOCIRCUITO',
            color: '#ffe066',
            bonusDamage: extra
        });
    }

    // 3. HEMORRAGIA VAMPÍRICA (Objetivo con Sangrado o Veneno + Siphon/Melee)
    const hem = combos.hemorragia;
    const isTargetBleeding = !!(target.isBleeding && (!target.bleedEndTime || target.bleedEndTime > now))
        || !!(target.isPoisoned && (!target.poisonEndTime || target.poisonEndTime > now));
    if (hem.enabled && isTargetBleeding && Array.isArray(hem.triggerAmmos) && hem.triggerAmmos.includes(ammoKey)) {
        const extra = Math.round(currentDamage * ((Number(hem.bonusDmgPct) || 0) / 100));
        bonusDamage += extra;
        const healPct = (Number(hem.extraHealPct) || 0) / 100;
        if (healPct > 0) {
            const rawHeal = applyHealTalentBonus(attacker, (currentDamage + extra) * healPct);
            const oldHp = attacker.hp;
            const oldSh = attacker.shield;
            attacker.hp = Math.min(attacker.maxHp, attacker.hp + rawHeal);
            attacker.shield = Math.min(attacker.maxShield, attacker.shield + Math.round(rawHeal * 0.5));
            const actualHeal = Math.ceil((attacker.hp - oldHp) + (attacker.shield - oldSh));
            if (actualHeal > 0 && io) {
                io.to(`zone_${attacker.zone}`).emit('playerStatSync', {
                    id: attacker.socketId,
                    hp: Math.ceil(attacker.hp),
                    shield: Math.ceil(attacker.shield),
                    maxHp: attacker.maxHp,
                    maxShield: attacker.maxShield,
                    isDead: attacker.isDead,
                    healPopup: actualHeal
                });
                combatTracker.trackHealingDone(attacker.socketId, attacker.socketId, actualHeal, 'combo_hemorragia', state);
            }
        }
        comboTags.push({
            comboId: 'hemorragia',
            label: '🩸 HEMORRAGIA',
            color: '#ff5566',
            bonusDamage: extra
        });
    }

    // 4. EMBOSCADA CINÉTICA (Buff tras movilidad/sigilo + Próximo impacto)
    const emb = combos.emboscada;
    if (emb.enabled && attacker.ambushReadyUntil && attacker.ambushReadyUntil > now && Array.isArray(emb.triggerAmmos) && emb.triggerAmmos.includes(ammoKey)) {
        attacker.ambushReadyUntil = 0;
        if (attackerSocket) {
            attackerSocket.emit('statusEffectsSync', { ambush: 0 });
        }
        const extra = Math.round(currentDamage * ((Number(emb.bonusDmgPct) || 0) / 100));
        bonusDamage += extra;
        if (Number(emb.slowMs) > 0 && Number(emb.slowAmount) > 0) {
            _applyTargetSlow(target, isPvP, Number(emb.slowAmount), Number(emb.slowMs), io, attacker.user);
        }
        comboTags.push({
            comboId: 'emboscada',
            label: '🗡️ EMBOSCADA',
            color: '#c77dff',
            bonusDamage: extra
        });
    }

    if (comboTags.length > 0 && attackerSocket) {
        attackerSocket.emit('comboTriggered', {
            targetId: isPvP ? target.socketId : target.id,
            isPvP: !!isPvP,
            totalBonusDamage: bonusDamage,
            combos: comboTags
        });
    }

    return { bonusDamage, comboTags };
}

module.exports = {
    DEFAULT_COMBOS_CONFIG,
    getCombosConfig,
    onSkillUsed,
    processAmmoCombos
};
