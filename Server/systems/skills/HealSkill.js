const BaseSkill = require('./BaseSkill');
const combatTracker = require('../combatTracker');
const { applyHealTalentBonus } = require('../statCalculator');

function _applyMapHealPenalty(amount, target, state) {
    let finalPower = amount;
    const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
    const mapCfg = maps[target.zone] || maps[String(target.zone)];
    const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience))
        ? mapCfg.ambience.find(a => a.type === 'healing_penalty')
        : null;
    if (healPenaltyMech) {
        if (healPenaltyMech.penaltyPercentage !== undefined && healPenaltyMech.penaltyPercentage !== "") {
            const pct = parseFloat(healPenaltyMech.penaltyPercentage) || 0;
            finalPower = finalPower * (1 - pct / 100);
        }
        if (healPenaltyMech.penaltyFixed !== undefined && healPenaltyMech.penaltyFixed !== "") {
            const fixed = parseFloat(healPenaltyMech.penaltyFixed) || 0;
            finalPower = Math.max(0, finalPower - fixed);
        }
    }
    return finalPower;
}

class HealSkill extends BaseSkill {
    constructor(name) {
        super(name);
    }

    execute(p, data, { io, state, socket }) {
        const res = this.getTarget(p, data, state, socket);
        if (!res) return;
        const { target } = res;

        // Autoridad del servidor: obtener el poder de curación/escudo desde SERVER_CONFIG (nunca desde data.powerValue del cliente)
        const cfg = (state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData && state.SERVER_CONFIG.skillsData[this.name]) || {};
        const fallbackPower = (this.name === "ESCUDO CELULAR" || this.name === "FORTALEZA-X")
            ? 600
            : (this.name === "AUTO-REPARACIÓN" ? 400 : 300);
        const rawCfgAmount = Number(cfg.amount);
        const powerValue = (Number.isFinite(rawCfgAmount) && rawCfgAmount > 0) ? rawCfgAmount : fallbackPower;

        // Objetivo especial: totem verdadero del Oráculo. Solo ese totem es
        // targeteable y curable. La curación se delega al propio totem.
        if (target && target.isHealerTotem && typeof target.applyHeal === 'function') {
            console.log('[HealSkill] curando totem verdadero', target.id);
            const finalPower = _applyMapHealPenalty(applyHealTalentBonus(p, powerValue), target, state);
            const amount = target.applyHeal(finalPower, 'skill', p.socketId || socket.id, p.x, p.y) || 0;

            target.healEndTime = Date.now() + 5000;
            target.healStacks = Math.min((target.healStacks || 0) + 1, 5);

            if (amount > 0) {
                if (!state.pendingHeals) state.pendingHeals = [];
                state.pendingHeals.push({
                    socketId: p.socketId || socket.id,
                    amount: amount,
                    x: target.x,
                    y: target.y,
                    zone: target.zone,
                    time: Date.now(),
                    source: 'skill',
                    totemTargetId: target.id,
                    handledByTotem: true
                });
            }

            this.broadcastUsage(p, data, { io, socket }, amount);
            return;
        }

        if (this.name === "NANO-REGENERACIÓN") {
            const cfg = (state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData && state.SERVER_CONFIG.skillsData[this.name]) || {};
            const durationMs = Math.max(250, Number(cfg.durationMs) || 5000);
            const tickIntervalMs = Math.max(100, Number(cfg.tickIntervalMs) || 1000);
            const totalFallback = powerValue || Number(cfg.amount) || 300;
            const ticksCount = Math.max(1, Math.floor(durationMs / tickIntervalMs));
            const rawPerTick = (Number(cfg.healPerTick) > 0) ? Number(cfg.healPerTick) : (totalFallback / ticksCount);
            const healPerTick = applyHealTalentBonus(p, rawPerTick);
            const now = Date.now();

            target.nanoRegen = {
                casterId: p.socketId || socket.id,
                healPerTick,
                tickIntervalMs,
                nextTickAt: now + tickIntervalMs,
                endTime: now + durationMs + 50
            };
            target.healEndTime = Math.max(target.healEndTime || 0, now + durationMs);
            target.healStacks = Math.min((target.healStacks || 0) + 1, 5);

            this.broadcastUsage(p, data, { io, socket }, 0);
            return;
        }

        let actual_val = 0;

        if (this.name === "ESCUDO CELULAR" || this.name === "FORTALEZA-X") {
            const ms = target.maxShield || 2000;
            const oldS = target.shield || 0;
            target.shield = Math.min(oldS + powerValue, ms);
            actual_val = target.shield - oldS;
        } else {
            // HP: AUTO-REPARACIÓN (curación instantánea)
            const finalPower = _applyMapHealPenalty(applyHealTalentBonus(p, powerValue), target, state);

            const mh = target.maxHp || 3000;
            const oldH = target.hp || 0;
            target.hp = Math.min(oldH + finalPower, mh);
            actual_val = target.hp - oldH;
        }

        // Solo NANO-REGENERACIÓN (HoT) maneja healEndTime / healStacks; el burst instantáneo no deja estado continuo.

        if (actual_val > 0 && target.socketId) {
            combatTracker.trackHealingDone(p.socketId || socket.id, target.socketId, actual_val, 'skill_heal', state);
            if (!state.pendingHeals) state.pendingHeals = [];
            state.pendingHeals.push({ socketId: p.socketId || socket.id, amount: actual_val, x: p.x, y: p.y, zone: target.zone, time: Date.now(), source: 'skill' });
        }

        if (target.socketId) {
            const isSelfHeal = String(target.socketId) === String(p.socketId || socket.id);
            const isShieldSkill = (this.name === "ESCUDO CELULAR" || this.name === "FORTALEZA-X");
            const payload = {
                id: target.socketId,
                hp: Math.ceil(target.hp),
                shield: Math.ceil(target.shield),
                isDead: target.hp <= 0
            };
            if (isShieldSkill) {
                payload.suppressHealPopup = true;
                payload.suppressShieldPopup = true;
            } else if (isSelfHeal) {
                payload.suppressHealPopup = true;
            } else {
                payload.healPopup = actual_val > 0 ? Math.max(1, Math.round(actual_val)) : 0;
                payload.showZeroHealPopup = true;
            }
            io.to(`zone_${target.zone}`).emit('playerStatSync', payload);
        }

        this.broadcastUsage(p, data, { io, socket }, actual_val);
    }

    static processNanoRegen(target, now, io, state) {
        const hot = target.nanoRegen;
        if (!hot || target.hp <= 0 || target.isDead) {
            target.nanoRegen = null;
            target.healEndTime = 0;
            target.healStacks = 0;
            return;
        }
        if (now < hot.nextTickAt) return;
        if (now > hot.endTime) {
            target.nanoRegen = null;
            target.healEndTime = 0;
            target.healStacks = 0;
            return;
        }

        hot.nextTickAt = Math.max(hot.nextTickAt + hot.tickIntervalMs, now + hot.tickIntervalMs);

        const finalHeal = _applyMapHealPenalty(hot.healPerTick, target, state);
        const mh = target.maxHp || 3000;
        const oldH = target.hp || 0;
        target.hp = Math.min(oldH + finalHeal, mh);
        const actualVal = target.hp - oldH;

        if (actualVal > 0 && target.socketId) {
            combatTracker.trackHealingDone(hot.casterId, target.socketId, actualVal, 'skill_heal', state);
            if (!state.pendingHeals) state.pendingHeals = [];
            state.pendingHeals.push({
                socketId: hot.casterId,
                amount: actualVal,
                x: target.x,
                y: target.y,
                zone: target.zone,
                time: now,
                source: 'skill'
            });
        }

        if (target.socketId) {
            io.to(`zone_${target.zone}`).emit('playerStatSync', {
                id: target.socketId,
                hp: Math.ceil(target.hp),
                shield: Math.ceil(target.shield),
                maxHp: target.maxHp,
                maxShield: target.maxShield,
                isDead: target.hp <= 0,
                healPopup: actualVal > 0 ? Math.max(1, Math.round(actualVal)) : 0,
                showZeroHealPopup: true
            });

            io.to(`zone_${target.zone}`).emit('remotePlayerUsedSkill', {
                id: hot.casterId,
                skillName: 'NANO-REGENERACIÓN',
                targetId: target.socketId,
                powerValue: actualVal,
                isHotTick: true
            });
        }

        if (hot.nextTickAt > hot.endTime) {
            target.nanoRegen = null;
            target.healEndTime = 0;
            target.healStacks = 0;
        }
    }
}

module.exports = HealSkill;