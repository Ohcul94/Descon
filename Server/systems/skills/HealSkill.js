const BaseSkill = require('./BaseSkill');
const combatTracker = require('../combatTracker');
const { applyHealTalentBonus } = require('../statCalculator');

class HealSkill extends BaseSkill {
    constructor(name) {
        super(name);
    }

    execute(p, data, { io, state, socket }) {
        const res = this.getTarget(p, data, state, socket);
        if (!res) return;
        const { target } = res;

        const powerValue = data.powerValue || 0;

        // Objetivo especial: totem verdadero del Oráculo. Solo ese totem es
        // targeteable y curable. La curación se delega al propio totem.
        if (target && target.isHealerTotem && typeof target.applyHeal === 'function') {
            console.log('[HealSkill] curando totem verdadero', target.id);
            let finalPower = applyHealTalentBonus(p, powerValue);
            const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
            const mapCfg = maps[target.zone] || maps[target.zone.toString()];
            const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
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

        let actual_val = 0;

        if (this.name === "ESCUDO CELULAR" || this.name === "FORTALEZA-X") {
            const ms = target.maxShield || 2000;
            const oldS = target.shield || 0;
            target.shield = Math.min(oldS + powerValue, ms);
            actual_val = target.shield - oldS;
        } else {
            // HP: AUTO-REPARACIÓN, NANO-REGENERACIÓN
            let finalPower = applyHealTalentBonus(p, powerValue);
            const maps = (state.SERVER_CONFIG && state.SERVER_CONFIG.mapsConfig) ? state.SERVER_CONFIG.mapsConfig : {};
            const mapCfg = maps[target.zone] || maps[target.zone.toString()];
            const healPenaltyMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'healing_penalty') : null;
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

            const mh = target.maxHp || 3000;
            const oldH = target.hp || 0;
            target.hp = Math.min(oldH + finalPower, mh);
            actual_val = target.hp - oldH;
        }

        // v266.360: Stacks y temporizador de curación para el HUD de estados
        target.healEndTime = Date.now() + 5000;
        target.healStacks = Math.min((target.healStacks || 0) + 1, 5);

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
}

module.exports = HealSkill;