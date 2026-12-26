const { isAdmin } = require('../utils/security');
const { getChatConfig, checkChatAntiSpam } = require('../utils/chatUtils');
const { sendTradeInvite } = require('../systems/tradeHandlers');
const { registerPartyInvite } = require('./partyHandlers');

const isLocalServer = () => {
    if (process.platform === 'win32') return true;
    return !__dirname.includes('/home/ubuntu');
};

const isChatGlobalActive = (state) => {
    if (isLocalServer()) return true;
    const adminOnline = Object.values(state.players).some(p => p.user && isAdmin(p.user));
    const enabledInConfig = state.SERVER_CONFIG?.chatConfig?.globalChatEnabled ?? false;
    return enabledInConfig || adminOnline;
};

const registerChatHandler = (socket, io, state) => {
    const { players, parties, playerParty } = state;

    // SISTEMA DE CHAT v60.0 + Anti-Spam & Límite Dinámico
    socket.on('chatMessage', (data) => {
        const p = players[socket.id];
        if (!p) return;
        const sender = p.user;
        const channel = data?.channel || 'global';
        const chatCfg = getChatConfig(state.SERVER_CONFIG);
        const rawIncomingMsg = String(data?.msg || '');
        const msg = rawIncomingMsg.substring(0, chatCfg.maxMessageLength);
        if (!rawIncomingMsg.trim()) return;

        const rawTrimmed = rawIncomingMsg.trim();
        const lowerTrimmed = rawTrimmed.toLowerCase();

        // v300.080: COMANDOS DE CHAT (se procesan antes de canal global, pero con anti-spam)
        if (lowerTrimmed === '/trade' || lowerTrimmed.startsWith('/trade ')) {
            const cmdSpam = checkChatAntiSpam(p, 'normal', isAdmin(sender), state.SERVER_CONFIG);
            if (!cmdSpam.allowed) return socket.emit('chatMessage', { sender: 'SYSTEM', msg: cmdSpam.msg, channel });
            const targetName = rawTrimmed.substring(6).trim().toLowerCase();
            if (!targetName) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'Uso: /trade <Jugador>', channel });
            }
            const targetP = Object.values(state.players).find(pl => pl.user && pl.user.toLowerCase() === targetName);
            if (targetP) {
                const targetId = targetP.socketId || Object.keys(state.players).find(k => state.players[k] === targetP);
                sendTradeInvite(socket, io, state, targetId);
                return;
            }
            return socket.emit('chatMessage', { sender: 'SYSTEM', msg: `ERROR: Piloto '${targetName}' no encontrado o desconectado.`, channel });
        }

        if (lowerTrimmed === '/party' || lowerTrimmed.startsWith('/party ')) {
            const cmdSpam = checkChatAntiSpam(p, 'normal', isAdmin(sender), state.SERVER_CONFIG);
            if (!cmdSpam.allowed) return socket.emit('chatMessage', { sender: 'SYSTEM', msg: cmdSpam.msg, channel });
            const targetName = rawTrimmed.substring(6).trim().toLowerCase();
            if (!targetName) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'Uso: /party <Jugador>', channel });
            }
            const targetPlayer = Object.values(state.players).find(pl => pl.user && pl.user.toLowerCase() === targetName);
            if (targetPlayer) {
                const targetSocket = io.sockets.sockets.get(targetPlayer.socketId);
                if (targetSocket) {
                    if (targetSocket.id === socket.id) {
                        return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'ERROR: No puedes invitarte a ti mismo.', channel });
                    }
                    registerPartyInvite(socket.id, targetSocket.id);
                    targetSocket.emit('partyInvitation', {
                        from: players[socket.id].user || 'Desconocido',
                        fromId: socket.id
                    });
                    socket.emit('gameNotification', { msg: `INVITACIÓN DE GRUPO ENVIADA A ${targetPlayer.user.toUpperCase()}`, type: 'info' });
                    return;
                }
            }
            return socket.emit('chatMessage', { sender: 'SYSTEM', msg: `ERROR: Piloto '${targetName}' no encontrado o fuera de línea.`, channel });
        }

        if (channel === 'global') {
            if (!isChatGlobalActive(state)) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'El Chat Global está desactivado temporalmente.', channel: 'global' });
            }
        }

        // Susurro privado (/w Jugador mensaje)
        if (channel === 'whisper' || lowerTrimmed.startsWith('/w ') || lowerTrimmed === '/w') {
            const whisperSpam = checkChatAntiSpam(p, 'whisper', isAdmin(sender), state.SERVER_CONFIG);
            if (!whisperSpam.allowed) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: whisperSpam.msg, channel: 'whisper' });
            }
            const payload = rawTrimmed.toLowerCase().startsWith('/w ') ? rawTrimmed.substring(3).trim() : (rawTrimmed.toLowerCase() === '/w' ? '' : rawTrimmed);
            const spaceIdx = payload.indexOf(' ');
            if (!payload || spaceIdx === -1) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'Uso: /w <Jugador> <mensaje>', channel: 'whisper' });
            }
            const targetName = payload.substring(0, spaceIdx).trim().substring(0, 40);
            const whisperText = payload.substring(spaceIdx + 1).trim().substring(0, chatCfg.maxMessageLength);
            if (!targetName || !whisperText) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'Uso: /w <Jugador> <mensaje>', channel: 'whisper' });
            }

            const targetId = Object.keys(players).find(id => players[id]?.user && players[id].user.toLowerCase() === targetName.toLowerCase());
            if (!targetId || !players[targetId]) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: `El piloto '${targetName}' no está en línea.`, channel: 'whisper' });
            }

            const targetP = players[targetId];
            io.to(targetId).emit('chatMessage', {
                sender: sender,
                senderId: '',
                msg: whisperText,
                channel: 'whisper',
                whisperDirection: 'in'
            });
            if (targetId !== socket.id) {
                socket.emit('chatMessage', {
                    sender: targetP.user,
                    senderId: '',
                    msg: whisperText,
                    channel: 'whisper',
                    whisperDirection: 'out'
                });
            }
            return;
        }

        const spamCheck = checkChatAntiSpam(p, channel, isAdmin(sender), state.SERVER_CONFIG);
        if (!spamCheck.allowed) {
            return socket.emit('chatMessage', { sender: 'SYSTEM', msg: spamCheck.msg, channel });
        }

        const responseData = {
            sender: sender,
            senderId: socket.id,
            msg: msg,
            channel: channel
        };

        if (channel === 'global') {
            io.emit('chatMessage', responseData);
        } else if (channel === 'region') {
            const zone = p.zone || 1;
            Object.keys(players).forEach(id => {
                if (players[id].zone === zone) {
                    io.to(id).emit('chatMessage', responseData);
                }
            });
        } else if (channel === 'team') {
            const myUid = p.dbId ? String(p.dbId) : null;
            const partyId = myUid ? playerParty[myUid] : null;
            const party = (partyId && parties[partyId]) ? parties[partyId] : null;
            const memberSet = new Set((party && Array.isArray(party.members) ? party.members : []).map(m => String(m)));
            const targetSids = Object.keys(players).filter(id => players[id] && players[id].dbId && memberSet.has(String(players[id].dbId)));

            if (targetSids.length > 1) {
                targetSids.forEach(id => io.to(id).emit('chatMessage', responseData));
            } else {
                socket.emit('chatMessage', { ...responseData, msg: `${msg} (Sin compañeros activos)` });
            }
        } else if (channel === 'clan') {
            const myClanId = p.clanId ? String(p.clanId) : '';
            if (!myClanId) {
                return socket.emit('chatMessage', { sender: 'SYSTEM', msg: 'No perteneces a ningún Clan.', channel: 'clan' });
            }
            Object.keys(players).forEach(id => {
                const targetP = players[id];
                if (targetP && targetP.clanId && String(targetP.clanId) === myClanId) {
                    io.to(id).emit('chatMessage', responseData);
                }
            });
        }
    });
};

module.exports = { registerChatHandler };
