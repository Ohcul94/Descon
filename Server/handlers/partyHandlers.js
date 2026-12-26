const Logger = require('../utils/logger');

const PARTY_INVITE_TTL_MS = 60 * 1000;
// Invitaciones de party válidas: targetSid -> Map<leaderSid, expiresAt>
const pendingPartyInvites = new Map();

function registerPartyInvite(leaderSid, targetSid) {
    if (!leaderSid || !targetSid) return;
    let map = pendingPartyInvites.get(targetSid);
    if (!map) {
        map = new Map();
        pendingPartyInvites.set(targetSid, map);
    }
    map.set(leaderSid, Date.now() + PARTY_INVITE_TTL_MS);
}

function consumePartyInvite(leaderSid, targetSid) {
    const map = pendingPartyInvites.get(targetSid);
    if (!map) return false;
    const exp = map.get(leaderSid);
    map.delete(leaderSid);
    if (map.size === 0) pendingPartyInvites.delete(targetSid);
    return !!(exp && exp > Date.now());
}

function registerPartyHandlers(socket, io, state) {
    const { players, parties, playerParty } = state;

    // Envía el estado de la party SOLO a sus miembros online.
    // Antes se usaba io.emit y cada actualización de una party borraba el
    // estado local de los jugadores de otras parties.
    function getMemberSocketIds(party) {
        if (!party || !Array.isArray(party.members)) return [];
        const memberSet = new Set(party.members.map(m => String(m)));
        return Object.keys(players).filter(sid => {
            const p = players[sid];
            return p && p.dbId && memberSet.has(String(p.dbId));
        });
    }

    function emitPartyUpdate(party) {
        if (!party) return;
        const seen = new Set();
        getMemberSocketIds(party).forEach(sid => {
            if (seen.has(sid)) return;
            seen.add(sid);
            io.to(sid).emit('partyUpdate', party);
        });
    }

    function emitPartyCleared(uid) {
        if (!uid) return;
        const sid = Object.keys(players).find(s => players[s] && String(players[s].dbId) === String(uid));
        if (sid) io.to(sid).emit('partyUpdate', null);
    }

    // SISTEMA DE PARTIES (GRUPOS) v63.1 - Con guardas anti-crash
    socket.on('inviteToParty', (targetName) => {
        try {
            if (!targetName || typeof targetName !== 'string') return;
            const cleanTarget = targetName.trim().toLowerCase();
            
            // Buscar el piloto en la lista oficial de jugadores del juego
            const targetPlayer = Object.values(players).find(p => p.user && p.user.toLowerCase() === cleanTarget);
            if (!targetPlayer) return socket.emit('authError', 'PILOTO NO ENCONTRADO O FUERA DE LÍNEA');

            const targetSocket = io.sockets.sockets.get(targetPlayer.socketId);
            if (!targetSocket) return socket.emit('authError', 'PILOTO NO ENCONTRADO O FUERA DE LÍNEA');
            if (targetSocket.id === socket.id) return socket.emit('authError', 'NO PUEDES INVITARTE A TI MISMO');
            if (!players[socket.id]) return;

            registerPartyInvite(socket.id, targetSocket.id);
            targetSocket.emit('partyInvitation', {
                from: players[socket.id].user || 'Desconocido',
                fromId: socket.id
            });
        } catch (e) { console.error("Error en inviteToParty:", e); }
    });

    socket.on('acceptParty', (leaderSid) => {
        try {
            if (typeof leaderSid !== 'string' || !leaderSid) return;
            // SEGURIDAD: Exigir invitación real y vigente emitida por el líder
            if (!consumePartyInvite(leaderSid, socket.id)) {
                return socket.emit('authError', 'INVITACIÓN DE GRUPO INVÁLIDA O EXPIRADA');
            }

            const leaderSocket = io.sockets.sockets.get(leaderSid);
            if (!leaderSocket || !leaderSocket.dbUser || !socket.dbUser) return socket.emit('authError', 'PILOTO NO DISPONIBLE');

            const leaderUid = leaderSocket.dbUser._id.toString();
            const myUid = socket.dbUser._id.toString();

            let partyId = playerParty[leaderUid];
            if (!partyId) {
                // Crear nueva party
                partyId = leaderUid;
                parties[partyId] = { id: partyId, members: [leaderUid], names: [leaderSocket.dbUser.username.toUpperCase()], roles: {} };
                playerParty[leaderUid] = partyId;
            }

            if (parties[partyId].members.includes(myUid)) return;
            if (parties[partyId].members.length >= 8) return socket.emit('authError', 'EL GRUPO ESTÁ LLENO (MAX 8)');

            parties[partyId].members.push(myUid);
            parties[partyId].names.push(socket.dbUser.username.toUpperCase());
            playerParty[myUid] = partyId;

            emitPartyUpdate(parties[partyId]);
            // Avisar solo a los miembros de la party (no io.emit global)
            const joinMsg = {
                sender: 'SYSTEM', msg: `${socket.dbUser.username.toUpperCase()} se ha unido al grupo.`, channel: 'team', senderId: 'server'
            };
            getMemberSocketIds(parties[partyId]).forEach(sid => io.to(sid).emit('chatMessage', joinMsg));
        } catch (e) {
            console.error("Error en acceptParty:", e);
        }
    });

    socket.on('leaveParty', () => {
        try {
            if (!socket.dbUser) return;
            const myUid = socket.dbUser._id.toString();
            const partyId = playerParty[myUid];
            if (!partyId || !parties[partyId]) return;

            const name = socket.dbUser.username.toUpperCase();
            parties[partyId].members = parties[partyId].members.filter(m => m !== myUid);
            parties[partyId].names = parties[partyId].names.filter(n => n !== name);
            if (parties[partyId].roles) delete parties[partyId].roles[myUid];
            delete playerParty[myUid];
            socket.emit('partyUpdate', null);

            // Si queda 1 miembro o menos, el grupo se disuelve (no existen grupos de 1)
            if (parties[partyId].members.length <= 1) {
                const remaining = parties[partyId].members.slice();
                remaining.forEach(m => {
                    delete playerParty[m];
                    emitPartyCleared(m);
                });
                delete parties[partyId];
            } else {
                // Si el que salió era el líder, transferir liderazgo al primer miembro restante
                if (partyId === myUid) {
                    const newLeaderUid = parties[partyId].members[0];
                    const partyData = parties[partyId];
                    partyData.id = newLeaderUid;
                    parties[newLeaderUid] = partyData;
                    delete parties[partyId];
                    partyData.members.forEach(m => {
                        playerParty[m] = newLeaderUid;
                    });
                    emitPartyUpdate(partyData);
                } else {
                    emitPartyUpdate(parties[partyId]);
                }
            }
        } catch (e) {
            console.error("Error en leaveParty:", e);
        }
    });

    socket.on('kickFromParty', (targetUid) => {
        try {
            if (!socket.dbUser) return;
            const myUid = socket.dbUser._id.toString();
            const partyId = playerParty[myUid];
            
            // Solo el líder puede kickear (id de la party == líderUid)
            if (!partyId || partyId !== myUid || !parties[partyId]) return;
            if (targetUid === myUid) return; // No se puede kickear a sí mismo

            const targetIndex = parties[partyId].members.indexOf(targetUid);
            if (targetIndex === -1) return;

            parties[partyId].members.splice(targetIndex, 1);
            parties[partyId].names.splice(targetIndex, 1);
            if (parties[partyId].roles) delete parties[partyId].roles[targetUid];
            delete playerParty[targetUid];

            // Avisar específicamente al expulsado
            emitPartyCleared(targetUid);

            // Si queda 1 miembro o menos tras la expulsión, se disuelve el grupo
            if (parties[partyId].members.length <= 1) {
                const remaining = parties[partyId].members.slice();
                remaining.forEach(m => {
                    delete playerParty[m];
                    emitPartyCleared(m);
                });
                delete parties[partyId];
            } else {
                emitPartyUpdate(parties[partyId]);
            }
        } catch (e) {
            console.error("Error en kickFromParty:", e);
        }
    });

    // SISTEMA DE ROLES DE PARTY (Estilo WOW) v1.0
    const VALID_ROLES = ['tank', 'healer', 'buffer', 'dps'];

    socket.on('setPartyRole', (data) => {
        try {
            if (!socket.dbUser || !data) return;
            const myUid = socket.dbUser._id.toString();
            const partyId = playerParty[myUid];
            
            // Solo el líder puede asignar roles (id de la party == líderUid)
            if (!partyId || partyId !== myUid || !parties[partyId]) return;

            const targetUid = data.targetId;
            const role = data.role;

            if (!targetUid || typeof targetUid !== 'string') return;

            // Validar que el target esté en la party
            if (!parties[partyId].members.includes(targetUid)) return;

            // Si el role es vacío, limpiar el rol
            if (!role || role === '') {
                if (parties[partyId].roles) delete parties[partyId].roles[targetUid];
            } else {
                // Validar que el rol sea válido
                if (!VALID_ROLES.includes(role)) return;
                if (!parties[partyId].roles) parties[partyId].roles = {};
                parties[partyId].roles[targetUid] = role;
            }

            emitPartyUpdate(parties[partyId]);
        } catch (e) {
            console.error("Error en setPartyRole:", e);
        }
    });
}

module.exports = { registerPartyHandlers, registerPartyInvite };
