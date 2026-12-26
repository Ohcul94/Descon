const BaseSkill = require('./BaseSkill');

class HookshotSkill extends BaseSkill {
    constructor() {
        super("HOOKSHOT");
    }

    execute(p, data, { io, state, socket }) {
        const skillConfig = (state.SERVER_CONFIG?.skillsData?.[this.name] || {});
        const damage = this.getEffectiveAttr(p, skillConfig, 'amount', skillConfig.amount || 300);
        const rawPullSpeed = this.getEffectiveAttr(p, skillConfig, 'pull_speed', skillConfig.pull_speed || 1500);
        const pullSpeed = Math.max(1200, Number(rawPullSpeed) || 1500);

        const rawRange = this.getEffectiveAttr(p, skillConfig, 'range', skillConfig.range || 1400);
        const range = Math.max(800, Number(rawRange) || 1400);

        p._hookshotDamage = damage;
        p._hookshotPullSpeed = pullSpeed;
        p._hookshotActive = {
            castAt: Date.now(),
            expiresAt: Date.now() + 4500,
            zone: p.zone,
            range
        };

        this.broadcastUsage(p, data, { io, socket }, damage);
        return true;
    }
}

module.exports = HookshotSkill;
