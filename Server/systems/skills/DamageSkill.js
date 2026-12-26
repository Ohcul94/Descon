const BaseSkill = require('./BaseSkill');
const { isSameZone, isSafeZone } = require('../../utils/zoneUtils');
const { areInSamePartyBySocket } = require('../../utils/partyUtils');

class DamageSkill extends BaseSkill {
    constructor(name) {
        super(name);
    }

    execute(p, data, { io, state, socket }) {
        const res = this.getTarget(p, data, state, socket);
        if (!res) return;
        const { target } = res;
        if (target.isInvulnerable || target.inStrangeDimension) return;
        if (!isSameZone(p.zone, target.zone)) return;
        if (isSafeZone(p.zone, state.SERVER_CONFIG)) return;

        // Si el objetivo es otro jugador, exigir reglas PvP / no fuego amigo
        if (target !== p && target.socketId) {
            const mapCfg = state.SERVER_CONFIG?.mapsConfig?.[String(target.zone)] || state.SERVER_CONFIG?.mapsConfig?.[target.zone] || null;
            const isMandatory = mapCfg && ['mandatory', 'full_drop', 'partial_drop', 'inferno'].includes(mapCfg.pvpMode);
            if (!isMandatory && (!p.pvpEnabled || !target.pvpEnabled)) return;
            const friendlyFire = !!(mapCfg && mapCfg.friendlyFire);
            if (!friendlyFire && areInSamePartyBySocket(socket.id, target.socketId, state)) return;
            const friendlyFireClan = !!(mapCfg && mapCfg.friendlyFireClan);
            if (!friendlyFireClan && p.clanId && target.clanId && String(p.clanId) === String(target.clanId)) return;
        }

        // Autoridad del servidor: tomar el daño desde SERVER_CONFIG (nunca desde data.powerValue del cliente)
        const cfg = (state.SERVER_CONFIG && state.SERVER_CONFIG.skillsData && state.SERVER_CONFIG.skillsData[this.name]) || {};
        const rawCfgAmount = Number(cfg.amount);
        const powerValue = (Number.isFinite(rawCfgAmount) && rawCfgAmount > 0) ? rawCfgAmount : 300;
        let actual_val = 0;

        if (this.name === "PLASMA BLAST") {
            if (target !== p) {
                const oldH = target.hp || 0;
                target.hp -= powerValue;
                if (target.hp < 0) target.hp = 0;
                actual_val = oldH - target.hp;
            }
        }

        if (target.socketId) {
            io.to(`zone_${target.zone}`).emit('playerStatSync', {
                id: target.socketId,
                hp: Math.ceil(target.hp),
                shield: Math.ceil(target.shield),
                isDead: target.hp <= 0
            });
        }
        
        this.broadcastUsage(p, data, { io, socket }, actual_val);
    }
}

module.exports = DamageSkill;
