const Logger = require('../utils/logger');
const { isAdminSocket, checkRateLimit } = require('../utils/security');
const bugReports = require('../systems/bugReportManager');
const User = require('../models/User');

// v1.0: Filtrar mensajes de soporte expirados de más de 72 horas
const cleanExpiredSupportMail = (mailbox) => {
    if (!Array.isArray(mailbox)) return [];
    const now = Date.now();
    const LIMIT = 72 * 60 * 60 * 1000; // 72 horas en ms
    return mailbox.filter(m => {
        const repliedTime = new Date(m.repliedAt).getTime();
        return (now - repliedTime) < LIMIT;
    });
};

const registerBugReportHandlers = (socket, io, state) => {
    const { players } = state;

    // v1.0: REPORTE DE BUGS (Desde el menú ESC del juego)
    socket.on('reportBug', (data) => {
        try {
            if (typeof data === 'string') {
                try {
                    data = JSON.parse(data);
                } catch (e) {
                    console.error("[BUG-DEBUG] Error parseando data:", e);
                }
            }
            console.log("[BUG-DEBUG] Datos recibidos:", data);
            const p = players[socket.id];
            if (!p) return;

            // Anti-spam: máximo 1 reporte cada 30 segundos por jugador
            if (bugReports.isRateLimited(p.user || socket.id)) {
                return socket.emit('gameNotification', { msg: 'REPORTE RECHAZADO: ESPERÁ 30 SEGUNDOS ENTRE REPORTES.', type: 'warn' });
            }

            const email = bugReports.sanitizeText(data && data.email, 200);
            const phone = bugReports.sanitizeText(data && data.phone, 40);
            const description = bugReports.sanitizeText(data && data.description, 1000);

            if (!bugReports.isValidEmail(email)) {
                return socket.emit('gameNotification', { msg: 'REPORTE RECHAZADO: EMAIL INVÁLIDO.', type: 'warn' });
            }
            if (!description) {
                return socket.emit('gameNotification', { msg: 'REPORTE RECHAZADO: LA DESCRIPCIÓN ES OBLIGATORIA.', type: 'warn' });
            }
            const imgCheck = bugReports.validateImages(data && data.images);
            if (!imgCheck.ok) {
                return socket.emit('gameNotification', { msg: imgCheck.error, type: 'warn' });
            }

            const report = bugReports.addReport({
                nick: p.user || 'Desconocido',
                email,
                phone,
                description,
                images: imgCheck.images,
                zone: p.zone || 1,
                level: p.level || 1,
                ip: (socket.handshake && socket.handshake.address) || ''
            });

            Logger.success('BUG-REPORT', `Reporte #${report.id} recibido de ${report.nick}: ${description.substring(0, 60)}...`);
            socket.emit('gameNotification', { msg: 'REPORTE ENVIADO. ¡GRACIAS POR AYUDAR A MEJORAR LA GALAXIA!', type: 'success' });

            // Notificar a los Command Centers conectados
            io.sockets.sockets.forEach(s => {
                if (isAdminSocket(s)) s.emit('bugReportReceived', report);
            });
        } catch (e) {
            console.error('[BUG-REPORT] Error procesando reporte:', e);
            socket.emit('gameNotification', { msg: 'ERROR AL ENVIAR EL REPORTE. INTENTÁ DE NUEVO.', type: 'warn' });
        }
    });

    // v1.0: Responder a un reporte de bug (Admin o Jugador creador)
    socket.on('replyToBugReport', async (data) => {
        try {
            const { id, replyText } = data || {};
            if (!id || !replyText) return;

            const report = bugReports.getById(id);
            if (!report) {
                return socket.emit('gameNotification', { msg: 'REPORTE NO ENCONTRADO.', type: 'warn' });
            }

            const p = players[socket.id];
            const isAdminFlag = isAdminSocket(socket);

            // Validar pertenencia e inmutabilidad + rate limit
            if (!isAdminFlag) {
                if (!p || report.nick.toLowerCase() !== p.user.toLowerCase()) {
                    return socket.emit('gameNotification', { msg: 'NO TIENES PERMISOS PARA RESPONDER A ESTE REPORTE.', type: 'warn' });
                }
                const replyRl = checkRateLimit('bug_reply', p.user.toLowerCase(), 3, 60 * 1000);
                if (!replyRl.allowed) {
                    return socket.emit('gameNotification', { msg: `DEMASIADAS RESPUESTAS SEGUIDAS. ESPERÁ ${replyRl.retryAfterSec}s.`, type: 'warn' });
                }
                if (report.status === 'closed') {
                    return socket.emit('gameNotification', { msg: 'EL REPORTE YA HA SIDO FINALIZADO Y CERRADO.', type: 'warn' });
                }
            }

            const senderRole = isAdminFlag ? 'admin' : 'user';
            const updatedReport = bugReports.addReply(id, senderRole, replyText);
            if (!updatedReport) {
                return socket.emit('gameNotification', { msg: 'ERROR AL GUARDAR LA RESPUESTA.', type: 'warn' });
            }

            if (isAdminFlag) {
                bugReports.setStatus(id, 'resolved');
                updatedReport.status = 'resolved';
            }

            const targetUser = await User.findOne({ username: report.nick.toLowerCase() });
            if (targetUser) {
                if (!targetUser.gameData.supportMailbox) {
                    targetUser.gameData.supportMailbox = [];
                }

                const existingIdx = targetUser.gameData.supportMailbox.findIndex(m => Number(m.bugId) === Number(id));
                if (existingIdx >= 0) {
                    targetUser.gameData.supportMailbox[existingIdx].status = updatedReport.status;
                    targetUser.gameData.supportMailbox[existingIdx].replies = updatedReport.replies;
                    targetUser.gameData.supportMailbox[existingIdx].repliedAt = new Date().toISOString();
                    targetUser.gameData.supportMailbox[existingIdx].read = isAdminFlag ? false : true;
                } else {
                    const mailEntry = {
                        id: Date.now() + Math.random().toString(36).substr(2, 5),
                        bugId: updatedReport.id,
                        bugDescription: updatedReport.description,
                        status: updatedReport.status,
                        replies: updatedReport.replies,
                        repliedAt: new Date().toISOString(),
                        read: isAdminFlag ? false : true
                    };
                    targetUser.gameData.supportMailbox.unshift(mailEntry);
                }

                targetUser.gameData.supportMailbox = cleanExpiredSupportMail(targetUser.gameData.supportMailbox);
                targetUser.markModified('gameData.supportMailbox');
                await targetUser.save();

                const targetSocketId = Object.keys(players).find(sid => players[sid].user.toLowerCase() === report.nick.toLowerCase());
                if (targetSocketId) {
                    players[targetSocketId].supportMailbox = targetUser.gameData.supportMailbox;
                    io.to(targetSocketId).emit('supportMailboxUpdated', targetUser.gameData.supportMailbox);
                    if (isAdminFlag) {
                        io.to(targetSocketId).emit('gameNotification', { msg: '📩 NUEVA RESPUESTA DE SOPORTE PARA TU REPORTE DE BUG.', type: 'success' });
                    }
                }

                socket.emit('gameNotification', { msg: 'RESPUESTA REGISTRADA CON ÉXITO.', type: 'success' });

                io.sockets.sockets.forEach(s => {
                    if (isAdminSocket(s)) s.emit('bugReportReceived', updatedReport);
                });
            } else {
                socket.emit('gameNotification', { msg: 'EL USUARIO DEL REPORTE YA NO EXISTE.', type: 'warn' });
            }
        } catch (e) {
            console.error('[BUG-REPLY] Error al responder reporte:', e);
            socket.emit('gameNotification', { msg: 'ERROR AL PROCESAR LA RESPUESTA.', type: 'warn' });
        }
    });

    // v1.0: ADMIN - Finalizar/Cerrar un reporte de bug
    socket.on('closeBugReport', async (data) => {
        try {
            if (!isAdminSocket(socket)) return;
            const { id } = data || {};
            if (!id) return;

            const report = bugReports.getById(id);
            if (!report) {
                return socket.emit('gameNotification', { msg: 'REPORTE NO ENCONTRADO.', type: 'warn' });
            }

            bugReports.setStatus(id, 'closed');
            report.status = 'closed';

            const targetUser = await User.findOne({ username: report.nick.toLowerCase() });
            if (targetUser && targetUser.gameData.supportMailbox) {
                const mailIdx = targetUser.gameData.supportMailbox.findIndex(m => Number(m.bugId) === Number(id));
                if (mailIdx >= 0) {
                    targetUser.gameData.supportMailbox[mailIdx].status = 'closed';
                    targetUser.gameData.supportMailbox[mailIdx].replies = report.replies || [];
                    targetUser.gameData.supportMailbox[mailIdx].repliedAt = new Date().toISOString();
                } else {
                    const mailEntry = {
                        id: Date.now() + Math.random().toString(36).substr(2, 5),
                        bugId: report.id,
                        bugDescription: report.description,
                        status: 'closed',
                        replies: report.replies || [],
                        repliedAt: new Date().toISOString(),
                        read: false
                    };
                    targetUser.gameData.supportMailbox.unshift(mailEntry);
                }
                targetUser.gameData.supportMailbox = cleanExpiredSupportMail(targetUser.gameData.supportMailbox);
                targetUser.markModified('gameData.supportMailbox');
                await targetUser.save();

                const targetSocketId = Object.keys(players).find(sid => players[sid].user.toLowerCase() === report.nick.toLowerCase());
                if (targetSocketId) {
                    players[targetSocketId].supportMailbox = targetUser.gameData.supportMailbox;
                    io.to(targetSocketId).emit('supportMailboxUpdated', targetUser.gameData.supportMailbox);
                    io.to(targetSocketId).emit('gameNotification', { msg: '🏁 TU REPORTE DE BUG HA SIDO FINALIZADO POR EL SOPORTE.', type: 'info' });
                }
            }

            socket.emit('gameNotification', { msg: `REPORTE #${id} FINALIZADO CON ÉXITO.`, type: 'success' });

            io.sockets.sockets.forEach(s => {
                if (isAdminSocket(s)) s.emit('bugReportReceived', report);
            });
        } catch (e) {
            console.error('[BUG-CLOSE] Error al cerrar reporte:', e);
            socket.emit('gameNotification', { msg: 'ERROR AL FINALIZAR EL REPORTE.', type: 'warn' });
        }
    });

    // v1.0: Jugador - Eliminar mensaje de su buzón de soporte
    socket.on('deleteSupportMail', async (data) => {
        try {
            const p = players[socket.id];
            if (!p) return;
            const { mailId } = data || {};
            if (!mailId) return;

            const user = await User.findById(p.dbId);
            if (user && user.gameData.supportMailbox) {
                user.gameData.supportMailbox = user.gameData.supportMailbox.filter(m => m.id !== mailId);
                user.gameData.supportMailbox = cleanExpiredSupportMail(user.gameData.supportMailbox);
                user.markModified('gameData.supportMailbox');
                await user.save();

                p.supportMailbox = user.gameData.supportMailbox;
                socket.emit('supportMailboxUpdated', user.gameData.supportMailbox);
            }
        } catch (e) {
            console.error('[SUPPORT-MAIL] Error eliminando mensaje:', e);
        }
    });

    // v1.0: ADMIN - Obtener todos los reportes de bugs
    socket.on('getBugReports', () => {
        if (!isAdminSocket(socket)) return;
        socket.emit('bugReportsList', bugReports.getAll());
    });

    // v1.0: ADMIN - Eliminar un reporte de bug
    socket.on('deleteBugReport', (data) => {
        if (!isAdminSocket(socket)) return;
        bugReports.removeReport(data && data.id);
        io.sockets.sockets.forEach(s => {
            if (isAdminSocket(s)) s.emit('bugReportsList', bugReports.getAll());
        });
    });

    // v1.0: ADMIN - Cambiar estado de un reporte de bug (open/resolved)
    socket.on('setBugReportStatus', (data) => {
        if (!isAdminSocket(socket)) return;
        if (!data || !data.id) return;
        bugReports.setStatus(data.id, data.status);
        io.sockets.sockets.forEach(s => {
            if (isAdminSocket(s)) s.emit('bugReportsList', bugReports.getAll());
        });
    });
};

module.exports = {
    cleanExpiredSupportMail,
    registerBugReportHandlers
};
