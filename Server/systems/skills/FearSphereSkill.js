const BaseSkill = require('./BaseSkill');

class FearSphereSkill extends BaseSkill {
    constructor() {
        super("ESFERA DE TERROR");
    }

    execute(p, data, { io, state, socket }) {
        const config = (state.SERVER_CONFIG.skillsData && state.SERVER_CONFIG.skillsData[this.name])
            ? state.SERVER_CONFIG.skillsData[this.name]
            : { cd: 15000, amount: 500, range: 600, radius: 150, duration: 3000, speed: 800 };

        // Al ser apuntable (Directional), data contiene el ángulo de apuntado
        const angle = (Number.isFinite(Number(data?.angle))) ? Number(data.angle) : (p.rotation || 0);
        const speed = Math.max(100, Number(config.speed) || 800);
        const range = Math.max(100, Number(config.range) || 800);
        const radius = Math.max(50, Number(config.radius) || 150);
        const travelMs = Math.ceil((range / speed) * 1000);
        const now = Date.now();

        // Registrar ventana autoritativa de impacto en el servidor (evita falsificación de fearSphereHit)
        p._activeFearSphere = {
            castAt: now,
            expiresAt: now + Math.max(4000, travelMs + 2500),
            damage: Math.max(0, Number(config.amount) || 500),
            duration: Math.max(250, Math.min(15000, Number(config.duration) || 3000)),
            maxRange: range + radius + 300,
            hitIds: new Set()
        };

        this.broadcastUsage(p, { ...data, angle, posX: p.x, posY: p.y }, { io, socket }, p._activeFearSphere.damage);
    }

    broadcastUsage(p, data, { io, socket }, powerValue = 0) {
        const payload = {
            id: socket.id,
            skillName: this.name,
            targetId: data.targetId || socket.id,
            powerValue: powerValue,
            angle: data.angle !== undefined ? data.angle : p.rotation,
            posX: data.posX || p.x,
            posY: data.posY || p.y
        };

        io.to(`zone_${p.zone}`).emit('remotePlayerUsedSkill', payload);
    }
}

module.exports = FearSphereSkill;
