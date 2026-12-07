const BaseSkill = require('./BaseSkill');

class BuffSkill extends BaseSkill {
    constructor(name) {
        super(name);
    }

    execute(p, data, { io, state, socket }) {
        // En este MMO, habilidades como REFLECT, TURBO o DASH 
        // dependen fuertemente de la sincronización visual para que otros las vean.

        // v262.50 / v266.70: REFLECT aplica al objetivo resuelto (self o aliado/enemigo)
        if (this.name === "REFLECT-OMEGA") {
            const res = this.getTarget(p, data, state, socket);
            if (!res) return;
            const { target } = res;

            const skillConfig = (state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData)
                ? state.SERVER_CONFIG.skillsData[this.name]
                : {};
            let durationMs = this.getEffectiveAttr(p, skillConfig, 'duration', 3000);
            if (durationMs < 1000) durationMs = durationMs * 1000;

            const baseMult = skillConfig.reflect_mult !== undefined ? skillConfig.reflect_mult : 0.8;
            const mult = this.getEffectiveAttr(p, skillConfig, 'amount', baseMult);

            target.reflectActive = true;
            target.reflectMult = mult;
            target.reflectEndTime = Date.now() + durationMs;
            if (target.socketId) {
                io.to(target.socketId).emit('statusEffectsSync', { reflect: durationMs });
            }
            if (target._reflectTimeout) clearTimeout(target._reflectTimeout);
            target._reflectTimeout = setTimeout(() => {
                target.reflectActive = false;
                target.reflectMult = undefined;
                target.reflectEndTime = 0;
                target._reflectTimeout = null;
                if (target.socketId) {
                    io.to(target.socketId).emit('statusEffectsSync', { reflect: 0 });
                }
            }, durationMs);

            // Broadcast con el target resuelto (no el raw data.targetId)
            const resolvedTargetId = (target === p)
                ? socket.id
                : (target.socketId || target.id || data.targetId || socket.id);
            this.broadcastUsage(p, { ...data, targetId: resolvedTargetId }, { io, socket });
            return;
        }

        if (this.name === "HYPER-DASH") {
            const res = this.getTarget(p, data, state, socket);
            if (!res) return;
            const { target } = res;
            const skillConfig = (state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData)
                ? state.SERVER_CONFIG.skillsData[this.name]
                : {};
            let durationMs = this.getEffectiveAttr(p, skillConfig, 'duration', 600);
            if (durationMs > 0 && durationMs < 50) durationMs = durationMs * 1000;
            durationMs = Math.max(50, Math.round(durationMs));
            const speedBonus = Math.max(0, Math.round(this.getEffectiveAttr(p, skillConfig, 'speed', 500)));

            const now = Date.now();
            target.dashSpeedBuff = {
                speedBonus,
                startTime: now,
                endTime: now + durationMs
            };
            if (target.socketId) {
                io.to(target.socketId).emit('statusEffectsSync', { hyper_dash: durationMs });
            }

            const resolvedTargetId = (target === p)
                ? socket.id
                : (target.socketId || target.id || data.targetId || socket.id);
            this.broadcastUsage(p, { ...data, targetId: resolvedTargetId }, { io, socket }, speedBonus, {
                skillParams: { speed: speedBonus, duration: durationMs }
            });
            return;
        }

        if (this.name === "TURBO-IMPULSO") {
            const res = this.getTarget(p, data, state, socket);
            if (!res) return;
            const { target } = res;
            const skillConfig = (state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData)
                ? state.SERVER_CONFIG.skillsData[this.name]
                : {};

            const maxSpeed = Math.max(0, Math.round(this.getEffectiveAttr(p, skillConfig, 'speed', 280)));
            const startSpeed = Math.max(0, Math.round(Number(skillConfig.startSpeed !== undefined ? skillConfig.startSpeed : 0)));
            let rampUpMs = Math.max(0, Math.round(this.getEffectiveAttr(p, skillConfig, 'rampUpMs', 1500)));
            let holdMaxMs = Math.max(0, Math.round(this.getEffectiveAttr(p, skillConfig, 'holdMaxMs', 500)));
            let rampDownMs = Math.max(0, Math.round(this.getEffectiveAttr(p, skillConfig, 'rampDownMs', 2000)));
            const speedCurve = (skillConfig.speedCurve === 'smooth') ? 'smooth' : 'linear';

            let totalDurationMs = rampUpMs + holdMaxMs + rampDownMs;
            if (totalDurationMs <= 0) {
                let fallbackDur = Number(skillConfig.duration) || 3000;
                if (fallbackDur < 50) fallbackDur *= 1000;
                totalDurationMs = Math.max(200, Math.round(fallbackDur));
                rampDownMs = totalDurationMs;
            }

            const now = Date.now();
            target.turboSpeedBuff = {
                startSpeed,
                maxSpeed,
                rampUpMs,
                holdMaxMs,
                rampDownMs,
                speedCurve,
                startTime: now,
                endTime: now + totalDurationMs
            };
            if (target.socketId) {
                io.to(target.socketId).emit('statusEffectsSync', { turbo: totalDurationMs });
            }

            const resolvedTargetId = (target === p)
                ? socket.id
                : (target.socketId || target.id || data.targetId || socket.id);
            this.broadcastUsage(p, { ...data, targetId: resolvedTargetId }, { io, socket }, maxSpeed, {
                skillParams: {
                    startSpeed,
                    maxSpeed,
                    speed: maxSpeed,
                    rampUpMs,
                    holdMaxMs,
                    rampDownMs,
                    speedCurve,
                    duration: totalDurationMs
                }
            });
            return;
        }

        // Otros buffs: solo broadcast visual
        this.broadcastUsage(p, data, { io, socket });
    }
}

module.exports = BuffSkill;
