const BaseSkill = require('./BaseSkill');
const { handleEnemyDeath, wakeEnemy } = require('../enemyLogic');
const { applyHealTalentBonus, calculateFinalStats } = require('../statCalculator');
const { areInSamePartyBySocket, isFriendlyFireEnabled, recordPlayerCombat } = require('../../utils/partyUtils');
const { applyDebuff } = require('../../utils/debuffUtils');
const combatTracker = require('../combatTracker');
const { computeSplitDamage } = require('../deathRecap');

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

    _damageEnemy(p, enemy, damage, io, state) {
        let rem = Math.max(0, Number(damage) || 0);
        if ((enemy.shield || 0) >= rem) {
            enemy.shield -= rem;
        } else {
            rem -= (enemy.shield || 0);
            enemy.shield = 0;
            enemy.hp = Math.max(0, enemy.hp - rem);
        }
        enemy.lastHit = Date.now();
        enemy.lastHitter = p.socketId;
        if (!enemy.playerDamage) enemy.playerDamage = {};
        enemy.playerDamage[p.socketId] = (enemy.playerDamage[p.socketId] || 0) + damage;
        if (enemy.threatTable && damage > 0) {
            enemy.threatTable.addDamageThreat(p.socketId, damage, p);
        }
        io.to(`zone_${p.zone}`).emit('enemyDamaged', {
            id: enemy.id, hp: Math.max(0, enemy.hp), shield: Math.max(0, enemy.shield),
            maxHp: enemy.maxHp, damage: Math.round(damage)
        });
        combatTracker.trackDamageDealt(p.socketId, enemy.id, damage, 'ultimate', state);
        if (enemy.hp <= 0 && !enemy.isDeadProcessed) {
            handleEnemyDeath(enemy.id, io, state, p.socketId);
        }
    }

    _damagePlayer(p, victim, damage, io, state) {
        const split = computeSplitDamage(victim, damage);
        let rem = damage;
        if (victim.shield >= rem) {
            victim.shield -= rem;
        } else {
            rem -= victim.shield;
            victim.shield = 0;
            victim.hp = Math.max(0, victim.hp - rem);
        }
        recordPlayerCombat(victim, state);
        recordPlayerCombat(p, state);
        combatTracker.trackDamageTaken(victim.socketId, p.socketId, damage, 'ultimate', state, {
            attackerName: p.user,
            attackerKind: 'player',
            sourceId: this.id || 'ultimate',
            sourceName: this.name || 'Habilidad Definitiva',
            sourceCategory: 'ultimate',
            shieldDmg: split.shieldDmg,
            hpDmg: split.hpDmg
        });
        if (victim.hp <= 0 && !victim.isDead) {
            victim.isDead = true;
            const { checkAndProcessDeathDrop } = require('../deathDropHelper');
            checkAndProcessDeathDrop(victim, io, state);
        }
        this._syncPlayer(victim, io, { damagePopup: Math.round(damage) });
        combatTracker.trackDamageDealt(p.socketId, victim.socketId, damage, 'ultimate', state);
    }

    _applyAreaEffects(p, radius, damage, { slowAmount = 0, silenceMs = 0, durationMs = 3000, targetFilters = null }, io, state) {
        const now = Date.now();
        const filters = targetFilters || { enemies: true, bosses: true, players: true };
        const allowEnemies = !!filters.enemies;
        const allowBosses = !!filters.bosses;
        const allowPlayers = !!filters.players;
        const slowedEnemyIds = [];
        const slowedPlayerIds = [];

        if (allowEnemies || allowBosses) {
            Object.values(state.enemies || {}).forEach(enemy => {
                if (!enemy || enemy.zone !== p.zone || enemy.isDeadProcessed || enemy.hp <= 0) return;
                const isBoss = !!(enemy.isBoss || enemy.type === 4 || enemy.type === 10 || enemy.type === 11 || Number(enemy.type) >= 101);
                if (isBoss && !allowBosses) return;
                if (!isBoss && !allowEnemies) return;
                const dist = Math.hypot(enemy.x - p.x, enemy.y - p.y);
                if (dist <= radius) {
                    if (slowAmount > 0 && durationMs > 0) {
                        const slowPct = Math.min(90, Math.max(0, slowAmount * 100));
                        enemy.isSlowed = true;
                        enemy.slowEndTime = Math.max(enemy.slowEndTime || 0, now + durationMs);
                        enemy.slowAmount = Math.max(enemy.slowAmount || 0, slowPct);
                        enemy.slowMultiplier = Math.min(enemy.slowMultiplier || 1.0, Math.max(0.1, 1 - (Math.min(90, enemy.slowAmount) / 100)));
                        enemy.lastSlowTime = now;
                        slowedEnemyIds.push(String(enemy.id));
                        if (damage <= 0) {
                            wakeEnemy(enemy, p.socketId, p, state, now, { addPullThreat: true, preserveHitterIfInCombat: true });
                        }
                    }
                    if (silenceMs > 0) {
                        enemy.isSilenced = true;
                        enemy.silencedUntil = Math.max(enemy.silencedUntil || 0, now + silenceMs);
                        enemy.lastSilenceTime = now;
                        if (damage <= 0) {
                            wakeEnemy(enemy, p.socketId, p, state, now, { addPullThreat: true, preserveHitterIfInCombat: true });
                        }
                    }
                    if (damage > 0) {
                        this._damageEnemy(p, enemy, damage, io, state);
                    }
                }
            });
        }

        if (allowPlayers) {
            Object.values(state.players || {}).forEach(victim => {
                if (!victim || victim.zone !== p.zone) return;
                if (!this._canDamagePlayer(p, victim, state)) return;
                const dist = Math.hypot(victim.x - p.x, victim.y - p.y);
                if (dist <= radius) {
                    if (slowAmount > 0 && durationMs > 0) {
                        applyDebuff(victim, { type: 'slow', duration: durationMs, amount: slowAmount * 100, isPercentage: true }, io, p.user || 'Definitiva');
                        slowedPlayerIds.push(String(victim.socketId));
                    }
                    if (silenceMs > 0) {
                        applyDebuff(victim, { type: 'silence', duration: silenceMs }, io, p.user || 'Definitiva');
                    }
                    if (damage > 0) {
                        this._damagePlayer(p, victim, damage, io, state);
                    }
                }
            });
        }

        return { slowedEnemyIds, slowedPlayerIds };
    }

    _cleansePlayerDebuffs(ally, io) {
        ally.isBleeding = false; ally.bleedEndTime = 0;
        ally.isPoisoned = false; ally.poisonEndTime = 0;
        ally.isSlowed = false; ally.slowEndTime = 0;
        ally.isSilenced = false; ally.silencedUntil = 0;
        ally.isRooted = false; ally.rootEndTime = 0;
        ally.isStunned = false; ally.stunEndTime = 0;
        if (io && ally.socketId) {
            io.to(ally.socketId).emit('slowState', { active: false });
            io.to(ally.socketId).emit('stunState', { active: false });
            io.to(ally.socketId).emit('rootState', { active: false });
            io.to(ally.socketId).emit('silenceState', { active: false });
            io.to(ally.socketId).emit('statusEffectsSync', { bleed: 0, poison: 0 });
        }
    }

    execute(p, data, { io, state, socket }) {
        const ultKey = data.skillName || p.equippedUltimate;
        const cfg = (state.SERVER_CONFIG?.skillsData && ultKey) ? state.SERVER_CONFIG.skillsData[ultKey] : null;
        if (!cfg || !cfg.isUltimate) return;

        const ultEffect = cfg.ultEffect || 'overload_burst';
        const amount = Number(cfg.amount) || 300;
        const range = Number(cfg.range) || 260;
        const duration = Number(cfg.duration) || 5000;
        const slowAmount = Number(cfg.slow_amount !== undefined ? cfg.slow_amount : 0.4);
        const now = Date.now();
        let visualPos = { x: p.x, y: p.y };
        let allyDrTargetIds = [];
        let allyShieldTargetIds = [];
        let allySpeedTargetIds = [];
        let slowedTargetIds = [];
        let slowDurationMs = 0;
        let execTargetId = '';
        let execMissingPct = 0;

        if (ultEffect === 'overload_burst') {
            const dmgBuffPct = Number(cfg.dmgBuffPct !== undefined ? cfg.dmgBuffPct : 25);
            p.ultDamageBuffPct = dmgBuffPct;
            p.ultDamageBuffUntil = now + duration;
            socket.emit('statusEffectsSync', { ult_dmg: duration, ultDmgPct: dmgBuffPct });
            this._applyAreaEffects(p, range, amount, {}, io, state);
        } else if (ultEffect === 'execution_strike') {
            // Busca objetivo válido más cercano en rango (prioriza targetId si viene válido)
            let bestTarget = null;
            let bestIsPvP = false;
            let bestDist = Infinity;

            const tryCandidate = (cand, isPvP) => {
                if (!cand || cand.zone !== p.zone) return;
                if (isPvP ? !this._canDamagePlayer(p, cand, state) : (cand.isDeadProcessed || cand.hp <= 0)) return;
                const d = Math.hypot(cand.x - p.x, cand.y - p.y);
                if (d <= range && d < bestDist) {
                    bestDist = d;
                    bestTarget = cand;
                    bestIsPvP = isPvP;
                }
            };

            Object.values(state.players || {}).forEach(v => tryCandidate(v, true));
            Object.values(state.enemies || {}).forEach(e => tryCandidate(e, false));

            if (bestTarget) {
                const maxHp = Math.max(1, Number(bestTarget.maxHp) || Number(bestTarget.hp) || 1);
                const missingPct = Math.max(0, Math.min(1, 1 - (bestTarget.hp / maxHp)));
                const bonusCapPct = Number(cfg.executeBonusPct !== undefined ? cfg.executeBonusPct : 75) / 100;
                const finalDmg = Math.round(amount * (1 + missingPct * bonusCapPct));
                visualPos = { x: bestTarget.x, y: bestTarget.y };
                execTargetId = String(bestIsPvP ? bestTarget.socketId : bestTarget.id);
                execMissingPct = Number(missingPct.toFixed(3));
                if (bestIsPvP) {
                    this._damagePlayer(p, bestTarget, finalDmg, io, state);
                } else {
                    this._damageEnemy(p, bestTarget, finalDmg, io, state);
                }
            } else {
                socket.emit('gameNotification', { msg: 'SIN OBJETIVO EN RANGO PARA EJECUCIÓN.', type: 'warning' });
                return;
            }
        } else if (ultEffect === 'fortress_pulse') {
            p.shield = Math.min(p.maxShield, p.shield + amount);
            this._syncPlayer(p, io);

            const filters = cfg.targetFilters || { allies: true, enemies: true, bosses: false, players: true, clan: false };
            const allowAllies = !!filters.allies;
            const allowClan = !!filters.clan;
            if (allowAllies || allowClan) {
                const allyShieldAmt = Math.max(0, Number(cfg.allyShieldAmount !== undefined ? cfg.allyShieldAmount : amount));
                if (allyShieldAmt > 0) {
                    Object.values(state.players || {}).forEach(ally => {
                        if (!ally || ally.socketId === p.socketId || ally.zone !== p.zone || ally.isDead) return;
                        const sameClan = !!(p.clanId && ally.clanId && String(p.clanId) === String(ally.clanId));
                        const isValidAlly = (allowAllies && this._isAlly(p, ally, state)) || (allowClan && sameClan);
                        if (!isValidAlly) return;
                        if (Math.hypot(ally.x - p.x, ally.y - p.y) <= range) {
                            ally.shield = Math.min(ally.maxShield, ally.shield + allyShieldAmt);
                            this._syncPlayer(ally, io);
                            allyShieldTargetIds.push(ally.socketId);
                        }
                    });
                }
            }

            const areaRes = this._applyAreaEffects(p, range, 0, { slowAmount, durationMs: duration, targetFilters: filters }, io, state);
            slowedTargetIds = [...areaRes.slowedEnemyIds, ...areaRes.slowedPlayerIds];
            if (slowAmount > 0 && duration > 0) {
                slowDurationMs = duration;
            }
        } else if (ultEffect === 'disruptor_pulse') {
            const silenceMs = Number(cfg.silenceMs !== undefined ? cfg.silenceMs : 1500);
            const dmgRedPct = Number(cfg.dmgReductionPct !== undefined ? cfg.dmgReductionPct : 30);
            p.ultDmgReductionPct = dmgRedPct;
            p.ultDmgReductionUntil = now + duration;
            socket.emit('statusEffectsSync', { ult_dr: duration });

            const filters = cfg.targetFilters || {};
            const allowAllies = !!filters.allies;
            const allowClan = !!filters.clan;
            if (allowAllies || allowClan) {
                const allyDrPct = Math.max(0, Number(cfg.allyDrPct !== undefined ? cfg.allyDrPct : dmgRedPct));
                const allyDrMaxTargets = Math.max(0, parseInt(cfg.allyDrMaxTargets, 10) || 0);
                if (allyDrPct > 0) {
                    const candidates = [];
                    Object.values(state.players || {}).forEach(ally => {
                        if (!ally || ally.socketId === p.socketId || ally.zone !== p.zone || ally.isDead) return;
                        const sameClan = !!(p.clanId && ally.clanId && String(p.clanId) === String(ally.clanId));
                        const isValidAlly = (allowAllies && this._isAlly(p, ally, state)) || (allowClan && sameClan);
                        if (!isValidAlly) return;
                        const dist = Math.hypot(ally.x - p.x, ally.y - p.y);
                        if (dist <= range) {
                            candidates.push({ ally, dist });
                        }
                    });
                    candidates.sort((a, b) => a.dist - b.dist);
                    const selected = allyDrMaxTargets > 0 ? candidates.slice(0, allyDrMaxTargets) : candidates;
                    selected.forEach(({ ally }) => {
                        ally.ultDmgReductionPct = allyDrPct;
                        ally.ultDmgReductionUntil = now + duration;
                        allyDrTargetIds.push(ally.socketId);
                        io.to(ally.socketId).emit('statusEffectsSync', { ult_dr: duration });
                    });
                }
            }

            const disruptRes = this._applyAreaEffects(p, range, 0, { slowAmount, silenceMs, durationMs: duration }, io, state);
            slowedTargetIds = [...disruptRes.slowedEnemyIds, ...disruptRes.slowedPlayerIds];
            if (slowAmount > 0 && duration > 0) {
                slowDurationMs = duration;
            }
        } else if (ultEffect === 'phantom_surge') {
            const speedPct = Math.max(0, Number(amount) || 0);
            const applyPhantomSurge = (target) => {
                target.slowUntil = 0;
                target.isSlowed = false;
                target.slowEndTime = 0;
                target.slowAmount = 0;
                target.slowMultiplier = 1;
                target.ultSpeedBuffPct = speedPct;
                target.ultSpeedBuffUntil = now + duration;
                target.ultSpeedBuffActive = speedPct > 0 && duration > 0;
                calculateFinalStats(target, state.SERVER_CONFIG);
                this._syncPlayer(target, io, {
                    speed: target.speed,
                    isSlowed: false,
                    ultSpeedBuff: { duration, pct: speedPct }
                });
                io.to(target.socketId).emit('statusEffectsSync', {
                    ult_speed: duration,
                    ultSpeedPct: speedPct,
                    slow: 0
                });
            };

            // 1. Siempre aplica al caster
            applyPhantomSurge(p);

            // 2. Aplica a todos los aliados dentro del área configurada en AdminDash
            const filters = cfg.targetFilters || { allies: true, clan: false };
            const allowAllies = !!filters.allies;
            const allowClan = !!filters.clan;
            if (range > 0 && (allowAllies || allowClan)) {
                Object.values(state.players || {}).forEach(ally => {
                    if (!ally || ally.socketId === p.socketId || ally.zone !== p.zone || ally.isDead) return;
                    const sameClan = !!(p.clanId && ally.clanId && String(p.clanId) === String(ally.clanId));
                    const isValidAlly = (allowAllies && this._isAlly(p, ally, state)) || (allowClan && sameClan);
                    if (!isValidAlly) return;
                    if (Math.hypot(ally.x - p.x, ally.y - p.y) <= range) {
                        applyPhantomSurge(ally);
                        allySpeedTargetIds.push(ally.socketId);
                    }
                });
            }
        } else if (ultEffect === 'temporal_overclock') {
            const resetPct = Math.max(10, Math.min(100, Number(cfg.cdResetPct !== undefined ? cfg.cdResetPct : 100)));
            const isFullReset = resetPct >= 100;

            // 1. Resetear cooldowns de las 4 Esferas (sin tocar la Definitiva)
            if (Array.isArray(p.sphereCooldowns)) {
                for (let i = 0; i < p.sphereCooldowns.length; i++) {
                    if (p.sphereCooldowns[i] > 0) {
                        if (isFullReset) {
                            p.sphereCooldowns[i] = 0;
                        } else {
                            const sName = (p.spheres && p.spheres[i] && p.spheres[i].equipped) ? (p.spheres[i].equipped.skill_name || '') : '';
                            const skillCfg = state.SERVER_CONFIG?.skillsData?.[sName];
                            const fullCd = Number(skillCfg?.cd || 8000);
                            const elapsed = now - p.sphereCooldowns[i];
                            const remaining = Math.max(0, fullCd - elapsed);
                            const reducedRem = remaining * (1 - resetPct / 100);
                            p.sphereCooldowns[i] = now - (fullCd - reducedRem);
                        }
                    }
                }
            }

            // 2. Resetear cooldowns de habilidades de munición / disparo (sin tocar la Definitiva)
            if (p.lastFireTimes && typeof p.lastFireTimes === 'object') {
                for (const k of Object.keys(p.lastFireTimes)) {
                    const lastFire = Number(p.lastFireTimes[k]) || 0;
                    if (lastFire > 0) {
                        if (isFullReset) {
                            p.lastFireTimes[k] = 0;
                        } else {
                            const ammoCfg = state.SERVER_CONFIG?.ammoTypes?.[k];
                            const fullCd = Number(ammoCfg?.cooldown || 2000);
                            const elapsed = now - lastFire;
                            const remaining = Math.max(0, fullCd - elapsed);
                            const reducedRem = remaining * (1 - resetPct / 100);
                            p.lastFireTimes[k] = now - (fullCd - reducedRem);
                        }
                    }
                }
            }

            // 3. Resetear cooldown del ataque básico si estaba en recarga
            if (p._basicAttackNextAt && p._basicAttackNextAt > now) {
                if (isFullReset) {
                    p._basicAttackNextAt = 0;
                } else {
                    const remBasic = p._basicAttackNextAt - now;
                    p._basicAttackNextAt = now + Math.round(remBasic * (1 - resetPct / 100));
                }
            }

            // Limpiar cualquier buff viejo de ultCastSpeedBuffUntil (esta definitiva ahora es solo reset 100% CD)
            p.ultCastSpeedBuffUntil = 0;
            socket.emit('ultimateCdRefund', {
                cdResetPct: resetPct,
                includeSpheres: true,
                includeAmmo: true,
                includeBasic: true,
                includeUltimate: false
            });
        } else if (ultEffect === 'vital_bloom') {
            const healBase = applyHealTalentBonus(p, amount);
            Object.values(state.players || {}).forEach(ally => {
                if (!ally || ally.zone !== p.zone || ally.isDead) return;
                if (!this._isAlly(p, ally, state)) return;
                if (Math.hypot(ally.x - p.x, ally.y - p.y) <= range) {
                    const oldHp = ally.hp;
                    const oldSh = ally.shield;
                    ally.hp = Math.min(ally.maxHp, ally.hp + healBase);
                    ally.shield = Math.min(ally.maxShield, ally.shield + Math.round(healBase * 0.5));
                    const actual = Math.ceil((ally.hp - oldHp) + (ally.shield - oldSh));
                    this._syncPlayer(ally, io, { healPopup: actual });
                    combatTracker.trackHealingDone(p.socketId, ally.socketId, actual, 'ultimate', state);
                }
            });
        } else if (ultEffect === 'purify_sanctuary') {
            const healBase = applyHealTalentBonus(p, amount);
            Object.values(state.players || {}).forEach(ally => {
                if (!ally || ally.zone !== p.zone || ally.isDead) return;
                if (!this._isAlly(p, ally, state)) return;
                if (Math.hypot(ally.x - p.x, ally.y - p.y) <= range) {
                    this._cleansePlayerDebuffs(ally, io);
                    const oldHp = ally.hp;
                    const oldSh = ally.shield;
                    ally.hp = Math.min(ally.maxHp, ally.hp + healBase);
                    ally.shield = Math.min(ally.maxShield, ally.shield + Math.round(healBase * 0.35));
                    const actual = Math.ceil((ally.hp - oldHp) + (ally.shield - oldSh));
                    this._syncPlayer(ally, io, { healPopup: actual });
                    combatTracker.trackHealingDone(p.socketId, ally.socketId, actual, 'ultimate', state);
                }
            });
        }

        io.to(`zone_${p.zone}`).emit('remotePlayerUsedSkill', {
            id: socket.id,
            skillName: ultKey,
            isUltimate: true,
            ultEffect: ultEffect,
            range: range,
            duration: duration,
            targetId: socket.id,
            allyDrTargetIds: allyDrTargetIds,
            allyShieldTargetIds: allyShieldTargetIds,
            allySpeedTargetIds: allySpeedTargetIds,
            slowedTargetIds: slowedTargetIds,
            slowDurationMs: slowDurationMs,
            execTargetId: execTargetId,
            execMissingPct: execMissingPct,
            powerValue: amount,
            posX: visualPos.x,
            posY: visualPos.y
        });

        try {
            const comboSystem = require('../comboSystem');
            comboSystem.onSkillUsed(p, ultKey, state, socket, { io });
        } catch (e) {}
    }
}

module.exports = UltimateSkill;
