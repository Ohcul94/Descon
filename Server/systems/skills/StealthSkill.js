const BaseSkill = require('./BaseSkill');

class StealthSkill extends BaseSkill {
    constructor() {
        super("STEALTH");
    }

    execute(p, data, { io, state, socket }) {
        const config = (state.SERVER_CONFIG.skillsData) ? state.SERVER_CONFIG.skillsData["STEALTH"] : { duration: 8 };
        let durationSec = this.getEffectiveAttr(p, config, 'duration', 8);
        const duration = (durationSec >= 100 ? durationSec : durationSec * 1000);
        
        p.isInvisible = true;
        p.invisibleUntil = Date.now() + duration;
        socket.emit('statusEffectsSync', { stealth: duration });
        socket.emit('gameNotification', { msg: "¡SIGILO ACTIVADO!", type: "info" });
        
        setTimeout(() => {
            const currentPlayer = state.players[socket.id];
            if (currentPlayer) {
                currentPlayer.isInvisible = false;
                currentPlayer.invisibleUntil = 0;
                io.to(socket.id).emit('statusEffectsSync', { stealth: 0 });
                io.to(`zone_${currentPlayer.zone}`).emit('remoteStatSync', {
                    id: socket.id,
                    isInvisible: false
                });
            }
        }, duration);
        
        p.hasStealthTimer = true; 
        io.to(`zone_${p.zone}`).emit('remoteStatSync', { id: socket.id, isInvisible: true });
        
        this.broadcastUsage(p, data, { io, socket });
    }
}

module.exports = StealthSkill;
