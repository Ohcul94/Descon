const BaseSkill = require('./BaseSkill');

class StealthSkill extends BaseSkill {
    constructor() {
        super("STEALTH");
    }

    static breakStealth(p, io, fallbackSocketId = null) {
        if (!p || (!p.isInvisible && !p.invisibleUntil && !p._stealthTimeout)) return false;

        if (p._stealthTimeout) {
            clearTimeout(p._stealthTimeout);
            p._stealthTimeout = null;
        }
        p.isInvisible = false;
        p.invisibleUntil = 0;
        p.hasStealthTimer = false;
        p._stealthToken = (p._stealthToken || 0) + 1;

        const targetId = p.socketId || fallbackSocketId;
        if (io && targetId) {
            io.to(targetId).emit('statusEffectsSync', { stealth: 0 });
            io.to(`zone_${p.zone}`).emit('remoteStatSync', {
                id: targetId,
                isInvisible: false
            });
        }
        return true;
    }

    execute(p, data, { io, state, socket }) {
        const config = (state.SERVER_CONFIG.skillsData) ? state.SERVER_CONFIG.skillsData["STEALTH"] : { duration: 8 };
        let durationSec = this.getEffectiveAttr(p, config, 'duration', 8);
        const duration = (durationSec >= 100 ? durationSec : durationSec * 1000);

        if (p._stealthTimeout) {
            clearTimeout(p._stealthTimeout);
            p._stealthTimeout = null;
        }
        const token = (p._stealthToken || 0) + 1;
        p._stealthToken = token;

        p.isInvisible = true;
        p.invisibleUntil = Date.now() + duration;
        socket.emit('statusEffectsSync', { stealth: duration });

        p._stealthTimeout = setTimeout(() => {
            const currentPlayer = state.players[socket.id];
            if (currentPlayer && currentPlayer._stealthToken === token) {
                StealthSkill.breakStealth(currentPlayer, io, socket.id);
            }
        }, duration);

        p.hasStealthTimer = true;
        io.to(`zone_${p.zone}`).emit('remoteStatSync', { id: socket.id, isInvisible: true });

        this.broadcastUsage(p, data, { io, socket });
    }
}

module.exports = StealthSkill;
