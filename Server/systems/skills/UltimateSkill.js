const BaseSkill = require('./BaseSkill');
const { handleEnemyDeath } = require('../enemyLogic');
const { applyHealTalentBonus, calculateFinalStats } = require('../statCalculator');
const { areInSamePartyBySocket, isFriendlyFireEnabled, recordPlayerCombat } = require('../../utils/partyUtils');
const { applyDebuff } = require('../../utils/debuffUtils');
const combatTracker = require('../combatTracker');

class UltimateSkill extends BaseSkill {
    constructor(name = 'ULTIMATE') {
        super(name);
    }

    _syncPlayer(p, io, extra = {}) {
        io.to(`zone_${p.zone}`).emit('playerStatSync', {
            id: p.socketId,
            hp: Math.ceil(p.hp),
            shield: Math.ceil(p.shield),
            maxHp: p.maxHp,
            maxShield: p.maxShield,
            isDead: p.isDead,
            isInvulnerable: p.isInvulnerable,
            isInvisible: p.isInvisible,
            ...extra
        });
    }

    _isAlly(p, other, state) {
        if (!other || other.socketId === p.socketId) return true;
        const sameClan = !!(p.clanId && other.clanId && String(p.clanId) === String(other.clanId));
        const sameParty = areInSamePartyBySocket(p.socketId, other.socketId, state);
        return sameClan || sameParty;
    }

    _canDamagePlayer(p, victim, state) {
        if (!victim || victim.socketId === p.socketId || victim.isDead || victim.isInvulnerable || victim.inStrangeDimension) return false;
        if (!p.pvpEnabled || !victim.pvpEnabled) return false;
        const mapCfg = state.SERVER_CONFIG?.mapsConfig?.[String(p.zone)] || state.SERVER_CONFIG?.mapsConfig?.[p.zone] || null;
        if (areInSamePartyBySocket(p.socketId, victim.socketId, state) && !isFriendlyFireEnabled(mapCfg)) return false;
        const friendlyClan = mapCfg && mapCfg.friendlyFireClan !== undefined ? !!mapCfg.friendlyFireClan : false;
        if (p.clanId && victim.clanId && String(p.clanId) === String(victim.clanId) && !friendlyClan) return false;
        return true;
    }

    _applyAreaDamage(p, radius, damage, slowAmount, slowDurationMs, io, state) {
        const now = Date.now();
        Object.values(state.enemies || {}).forEach(enemy => {
            if (!enemy || enemy.zone !== p.zone || enemy.isDeadProcessed || enemy.hp <= 0) return;
            const dist = Math.hypot(enemy.x - p.x, enemy.y - p.y);
            if (dist <= radius) {
                enemy.hp = Math.max(0, enemy.hp - damage);
                enemy.lastHitter = p.socketId;
                if (slowAmount > 0) {
                    applyDebuff(enemy, 'slow', slowDurationMs, { amount: slowAmount * 100 });
                }
                io.to(`zone_${p.zone}`).emit('enemyHpSync', {
                    id: enemy.id, hp: Math.ceil(enemy.hp), maxHp: enemy.maxHp, damagePopup: Math.round(damage)
                });
                combatTracker.trackDamageDealt(p.socketId, enemy.id, damage, 'ultimate', state);
                if (enemy.hp <= 0) {
                    handleEnemyDeath(enemy.id, io, state, p.socketId);
                }
            }
        });

        Object.values(state.players || {}).forEach(victim => {
            if (!victim || victim.zone !== p.zone) return;
            if (!this._canDamagePlayer(p, victim, state)) return;
            const dist = Math.hypot(victim.x - p.x, victim.y - p.y);
            if (dist <= radius) {
                let rem = damage;
                if (victim.shield >= rem) {
                    victim.shield -= rem;
                } else {
                    rem -= victim.shield;
                    victim.shield = 0;
                    victim.hp = Math.max(0, victim.hp - rem);
                }
                if (slowAmount > 0) {
                    applyDebuff(victim, 'slow', slowDurationMs, { amount: slowAmount * 100 });
                }
                recordPlayerCombat(victim, state);
                recordPlayerCombat(p, state);
                if (victim.hp <= 0 && !victim.isDead) {
                    victim.isDead = true;
                    const { checkAndProcessDeathDrop } = require('../deathDropHelper');
                    checkAndProcessDeathDrop(victim, io, state);
                }
                this._syncPlayer(victim, io, { damagePopup: Math.round(damage), slowUntil: now + slowDurationMs });
                combatTracker.trackDamageDealt(p.socketId, victim.socketId, damage, 'ultimate', state);
            }
        });
    }

    execute(p, data, { io, state, socket }) {
        const ultKey = data.skillName || p.equippedUltimate;
        const cfg = (state.SERVER_CONFIG?.skillsData && ultKey) ? state.SERVER_CONFIG.skillsData[ultKey] : null;
        if (!cfg || !cfg.isUltimate) return;

        const ultEffect = cfg.ultEffect || 'overload_burst';
        const amount = Number(cfg.amount) || 300;
        const range = Number(cfg.range) || 260;
        const duration = Number(cfg.duration) || 5000;
        const slowAmount = Number(cfg.slow_amount) || 0.4;
        const now = Date.now();

        if (ultEffect === 'overload_burst') {
            // Explosión ofensiva alrededor + buff temporal de daño
            p.ultDamageBuffPct = 25;
            p.ultDamageBuffUntil = now + duration;
            this._applyAreaDamage(p, range, amount, 0, 0, io, state);
        } else if (ultEffect === 'fortress_pulse') {
            // Escudo instantáneo + onda que ralentiza alrededor
            p.shield = Math.min(p.maxShield, p.shield + amount);
            this._syncPlayer(p, io, { healPopup: Math.round(amount) });
            this._applyAreaDamage(p, range, Math.round(amount * 0.25), slowAmount, duration, io, state);
        } else if (ultEffect === 'phantom_surge') {
            // Impulso de velocidad temporal + limpia slows propios
            p.electronSpeedBuffPct = Math.max(p.electronSpeedBuffPct || 0, amount);
            p.electronSpeedBuffStacks = 1;
            p.electronSpeedBuffEndTime = now + duration;
            p.slowUntil = 0;
            calculateFinalStats(p, state.SERVER_CONFIG);
            this._syncPlayer(p, io, { speed: p.speed });
        } else if (ultEffect === 'vital_bloom') {
            // Pulso de curación en área para sí mismo y aliados en rango
            const healBase = applyHealTalentBonus(p, amount);
            Object.values(state.players || {}).forEach(ally => {
                if (!ally || ally.zone !== p.zone || ally.isDead) return;
                if (!this._isAlly(p, ally, state)) return;
                const dist = Math.hypot(ally.x - p.x, ally.y - p.y);
                if (dist <= range) {
                    const oldHp = ally.hp;
                    const oldSh = ally.shield;
                    ally.hp = Math.min(ally.maxHp, ally.hp + healBase);
                    ally.shield = Math.min(ally.maxShield, ally.shield + Math.round(healBase * 0.5));
                    const actual = Math.ceil((ally.hp - oldHp) + (ally.shield - oldSh));
                    this._syncPlayer(ally, io, { healPopup: actual });
                    combatTracker.trackHealingDone(p.socketId, ally.socketId, actual, 'ultimate', state);
                }
            });
        }

        // Broadcast visual estándar para que todos vean la activación
        io.to(`zone_${p.zone}`).emit('remotePlayerUsedSkill', {
            id: socket.id,
            skillName: ultKey,
            isUltimate: true,
            ultEffect: ultEffect,
            range: range,
            duration: duration,
            targetId: socket.id,
            powerValue: amount,
            posX: p.x,
            posY: p.y
        });

        try {
            const comboSystem = require('../comboSystem');
            comboSystem.onSkillUsed(p, ultKey, state, socket);
        } catch (e) {}
    }
}

module.exports = UltimateSkill;
