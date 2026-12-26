const path = require('path');
const fs = require('fs-extra');
const User = require('../models/User');
const Session = require('../models/Session');
const { isAdmin } = require('../utils/security');
const { getChatConfig } = require('../utils/chatUtils');

const GODOT_ROOT = path.resolve(__dirname, '../../descon');

const registerAdminHandlers = (socket, io, state, deps) => {
    const { players, enemies } = state;
    const {
        CONFIG_FILE,
        writeConfigAtomic,
        broadcastConfigUpdate,
        syncPlayerItems,
        sendInventoryData,
        calculateFinalStats,
        normalizeShipConfig,
        hordeManager,
        resourceNodeManager
    } = deps;

    // SISTEMA ADMIN: GUARDAR CONFIGURACIÓN GLOBAL (PROTEGIDO)
    socket.on('saveAdminConfig', async (config) => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) {
            console.warn(`[SECURITY-ALERT] Intento de guardado de config no autorizado de: ${socket.id}`);
            return socket.emit('gameNotification', { msg: 'ACCESO DENEGADO: No tienes permisos de Gran Maestro.', type: 'error' });
        }
        if (!config || typeof config !== 'object' || Array.isArray(config) || Object.keys(config).length === 0) {
            return socket.emit('gameNotification', { msg: 'ERROR: Configuración inválida o vacía.', type: 'error' });
        }

        console.log(`[ADMIN-SAVE] Recibida nueva configuración de: ${socket.dbUser.username}`);
        try {
            // Preservar scale/rotY de los objetos de mapa: el editor 3D (MapEditor3D) es la única
            // fuente de verdad para rotación/escala. El admin dash solo controla posición.
            let diskConfig = null;
            try { diskConfig = await fs.readJson(CONFIG_FILE); }
            catch (e) { diskConfig = state.SERVER_CONFIG || null; }
            if (config.mapsConfig && diskConfig && diskConfig.mapsConfig) {
                for (const zoneId in config.mapsConfig) {
                    const incoming = config.mapsConfig[zoneId];
                    const current = diskConfig.mapsConfig[zoneId];
                    if (!incoming || !current || !Array.isArray(incoming.objects) || !Array.isArray(current.objects)) continue;
                    for (let i = 0; i < incoming.objects.length; i++) {
                        const o = incoming.objects[i];
                        const c = current.objects[i];
                        if (!o || !c || typeof o !== 'object' || typeof c !== 'object') continue;
                        if (o.type === c.type) {
                            if (c.scale !== undefined) o.scale = c.scale;
                            if (c.rotY !== undefined) o.rotY = c.rotY;
                        }
                    }
                }
            }
            normalizeShipConfig(config);
            await writeConfigAtomic(config);
            console.log(`[ADMIN-SAVE] Archivo ${CONFIG_FILE} guardado de forma atómica con éxito.`);

            // v245.10: Sincronizar configuración de hordas con el gestor
            if (config.hordeConfig) hordeManager.updateConfig(config.hordeConfig);

            // v3.9: Sincronía en Caliente (Update global memory)
            state.SERVER_CONFIG = config;

            // v266.145: Sincronizar en caliente los ítems de todos los jugadores conectados (sin promesas sueltas)
            await Promise.allSettled(Object.keys(players).map(async (socketId) => {
                const p = players[socketId];
                if (!p) return;
                syncPlayerItems(p, config);
                calculateFinalStats(p, config);
                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                    id: socketId,
                    hp: p.hp, shield: p.shield,
                    maxHp: p.maxHp, maxShield: p.maxShield
                });

                const clientSocket = io.sockets.sockets.get(socketId);
                if (clientSocket && clientSocket.dbUser) {
                    const userMod = syncPlayerItems(clientSocket.dbUser, config);
                    if (userMod) {
                        clientSocket.dbUser.markModified('gameData.inventory');
                        clientSocket.dbUser.markModified('gameData.equippedByShip');
                        clientSocket.dbUser.markModified('gameData.equipped');
                        try {
                            await clientSocket.dbUser.save();
                        } catch (err) {
                            console.error(`[ADMIN-SAVE] Error guardando usuario ${clientSocket.dbUser.username}:`, err);
                        }
                    }
                    sendInventoryData(clientSocket, clientSocket.dbUser);
                }
            }));

            // v3.9: Broadcast único a todos los clientes conectados
            broadcastConfigUpdate(io, config);
            console.log(`\x1b[35m[ADMIN]\x1b[0m Configuración guardada en disco y RAM, e ítems/stats de jugadores sincronizados.`);

            // Vaciar enemigos en RAM con limpieza ordenada de IA/timers para que el respawn los recree con nuevos datos
            const oldEnemyCount = Object.keys(enemies).length;
            Object.keys(enemies).forEach(id => {
                const e = enemies[id];
                if (e && e.ai && typeof e.ai.cleanUp === 'function') e.ai.cleanUp(io);
                if (state.grid) state.grid.remove(e, 'enemy');
                io.to(`zone_${e.zone}`).emit('enemyDead', { id: id });
                delete enemies[id];
            });
            console.log(`[ADMIN] Purgados ${oldEnemyCount} enemigos antiguos para re-sincronización.`);

            // Sincronizar en caliente los nodos de recursos en todas las zonas activas
            if (resourceNodeManager) {
                const zonesToSync = new Set([
                    ...Object.keys(state.resourceNodes || {}),
                    ...Object.keys((config && config.mapsConfig) || {})
                ]);
                zonesToSync.forEach(z => {
                    resourceNodeManager.ensureZoneNodes(z);
                    const zNodes = Object.values((state.resourceNodes && state.resourceNodes[z]) || {}).map(n => resourceNodeManager.serialize(n));
                    io.to(`zone_${z}`).emit('resourceNodes', { zone: Number(z), nodes: zNodes });
                });
            }
        } catch (e) { console.error("Error guardando config:", e); }
    });

    // v266.999: Purga Administrativa de Enemigos (Botón de Pánico)
    socket.on('adminPurgeEnemies', () => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;
        const count = Object.keys(enemies).length;
        Object.keys(enemies).forEach(id => {
            const e = enemies[id];
            if (e && e.ai && typeof e.ai.cleanUp === 'function') e.ai.cleanUp(io);
            if (state.grid) state.grid.remove(e, 'enemy');
            io.to(`zone_${e.zone}`).emit('enemyDead', { id: id });
            delete enemies[id];
        });
        console.log(`[ADMIN] Purga manual ejecutada por ${socket.dbUser.username}. ${count} enemigos eliminados.`);
        io.emit('gameNotification', { msg: `PURGA COMPLETADA: ${count} enemigos eliminados.`, type: 'success' });
    });

    // v370.2: Listado de assets en tiempo real para simplificar configuración
    socket.on('getAssetFiles', async () => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) {
            return socket.emit('assetFilesList', { error: 'Unauthorized' });
        }
        try {
            const scanRoots = ['assets', 'Sonido', 'Mapas', 'VFX'];
            const fileList = [];
            const walk = async (dir) => {
                const files = await fs.readdir(dir);
                for (const file of files) {
                    const fullPath = path.join(dir, file);
                    const stat = await fs.stat(fullPath);
                    if (stat.isDirectory()) {
                        await walk(fullPath);
                    } else {
                        const ext = path.extname(file).toLowerCase();
                        if (['.png', '.jpg', '.jpeg', '.svg', '.tga', '.glb', '.gltf', '.ogg', '.mp3', '.wav', '.flac', '.tscn'].includes(ext)) {
                            const rel = path.relative(GODOT_ROOT, fullPath).replace(/\\/g, '/');
                            fileList.push('res://' + rel);
                        }
                    }
                }
            };
            for (const sub of scanRoots) {
                const subDir = path.join(GODOT_ROOT, sub);
                if (await fs.pathExists(subDir)) {
                    await walk(subDir);
                }
            }
            socket.emit('assetFilesList', fileList);
        } catch (e) {
            console.error("Error scanning asset files:", e);
            socket.emit('assetFilesList', { error: e.message });
        }
    });

    // v304.0: Auditoría Agrupada por Piloto (Bitácora Maestra)
    socket.on('getSessions', async (data) => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;
        try {
            const page = Math.max(0, parseInt(data && data.page, 10) || 0);
            const limit = 50;

            const agg = [
                { $sort: { loginAt: -1 } },
                {
                    $group: {
                        _id: "$username",
                        lastSession: { $first: "$$ROOT" },
                        totalSessions: { $sum: 1 },
                        avgDuration: { $avg: "$durationMinutes" }
                    }
                },
                { $sort: { "lastSession.loginAt": -1 } },
                { $skip: page * limit },
                { $limit: limit }
            ];

            const groupedSessions = await Session.aggregate(agg);
            const totalCountArr = await Session.aggregate([{ $group: { _id: "$username" } }, { $count: "count" }]);
            const total = totalCountArr[0] ? totalCountArr[0].count : 0;

            socket.emit('sessionsHistory', { sessions: groupedSessions, total, page });
        } catch (e) {
            console.error("[ADMIN-SESSIONS] Error en agregación:", e);
        }
    });

    // v304.1: Historial Detallado de un Piloto Específico (para Modal)
    socket.on('getPlayerSessions', async (data) => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;
        if (!data || typeof data.username !== 'string' || !data.username.trim()) return;
        try {
            const safeUsername = data.username.trim();
            const page = Math.max(0, parseInt(data.page, 10) || 0);
            const limit = 30;
            const sessions = await Session.find({ username: safeUsername })
                .sort({ loginAt: -1 })
                .skip(page * limit)
                .limit(limit);

            const total = await Session.countDocuments({ username: safeUsername });
            socket.emit('playerSessionsDetail', { username: safeUsername, sessions, total, page });
        } catch (e) {
            console.error("[ADMIN-PLAYER-SESSIONS] Error:", e);
        }
    });

    // v303.2: Monitor de Jugadores Online en Tiempo Real
    socket.on('getOnlinePlayers', () => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;
        const onlineList = Object.keys(players).map(id => {
            const p = players[id];
            const s = io.sockets.sockets.get(id);
            return {
                socketId: id,
                username: p.user,
                ip: s ? s.handshake.address : "0.0.0.0",
                zone: p.zone,
                level: p.level,
                latency: p.latency || 0,
                loginAt: s ? (s.loginAt || Date.now()) : Date.now()
            };
        });
        socket.emit('onlinePlayersList', onlineList);
    });

    // v306.0: Telemetría de Rendimiento de Instancia y Consumo por Jugador
    socket.on('getServerPerformance', () => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;

        const now = Date.now();
        const playerStats = Object.keys(players).map(id => {
            const p = players[id];
            const s = io.sockets.sockets.get(id);
            if (!s) return null;

            const durationMs = now - (s.connectTime || now);
            const durationHours = Math.max(durationMs / (1000 * 60 * 60), 1 / 3600);

            const sent = s.bytesSent || 0;
            const received = s.bytesReceived || 0;
            const total = sent + received;

            return {
                socketId: id,
                username: p.user || 'Desconocido',
                ip: s.handshake.address || '0.0.0.0',
                zone: p.zone || 0,
                connectTime: s.connectTime || now,
                durationMs,
                bytesSent: sent,
                bytesReceived: received,
                totalBytes: total,
                sentPerHour: sent / durationHours,
                receivedPerHour: received / durationHours,
                totalPerHour: total / durationHours,
                pktSent: s.pktSent || 0,
                pktReceived: s.pktReceived || 0,
                latency: p.latency || 0
            };
        }).filter(Boolean);

        const perfSnapshot = Object.assign({}, state.performance);
        delete perfSnapshot._pktIn;
        delete perfSnapshot._pktOut;
        delete perfSnapshot._bytesOutAcc;
        delete perfSnapshot._bytesInAcc;

        socket.emit('serverPerformanceData', {
            performance: perfSnapshot,
            playersCount: Object.keys(players).length,
            enemiesCount: Object.keys(enemies).length,
            activeAreas: Object.keys(state.playersByZone || {}).filter(z => Object.keys(state.playersByZone[z]).length > 0).length,
            uptimeMs: process.uptime() * 1000,
            playerStats
        });
    });

    // v305.2: Gestión de Pilotos Registrados
    socket.on('getRegisteredUsers', async () => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;
        try {
            const users = await User.find({}, 'username lastLogin gameData.level gameData.ohcu gameData.hubs gameData.isPremium gameData.zone')
                .sort({ lastLogin: -1 });

            const list = users.map(u => ({
                username: u.username,
                lastLogin: u.lastLogin,
                level: u.gameData.level || 1,
                ohcu: u.gameData.ohcu || 0,
                hubs: u.gameData.hubs || 0,
                zone: u.gameData.zone || 1,
                isPremium: !!u.gameData.isPremium
            }));

            socket.emit('registeredUsersList', list);
        } catch (e) {
            console.error("[ADMIN-USERS] Error al obtener lista:", e);
        }
    });

    // v245.20: LISTENERS DE EVENTOS DE HORDAS
    socket.on('startHordeEvent', () => {
        if (!players[socket.id] || !players[socket.id].isAdmin) return;
        if (state.SERVER_CONFIG && state.SERVER_CONFIG.hordeConfig) {
            state.SERVER_CONFIG.hordeConfig.active = true;
            hordeManager.updateConfig(state.SERVER_CONFIG.hordeConfig);
            console.log("[ADMIN] Evento de Hordas iniciado manualmente.");
            socket.emit('gameNotification', { msg: 'EVENTO DE HORDAS INICIADO', type: 'success' });
        }
    });

    socket.on('stopHordeEvent', () => {
        if (!players[socket.id] || !players[socket.id].isAdmin) return;
        hordeManager.stopEvent();
        if (state.SERVER_CONFIG && state.SERVER_CONFIG.hordeConfig) state.SERVER_CONFIG.hordeConfig.active = false;
        socket.emit('gameNotification', { msg: 'EVENTO DETENIDO Y ZONA LIMPIADA', type: 'warning' });
    });

    // TRANSMISIÓN ADMINISTRATIVA DESDE EL PANEL DE CONTROL
    socket.on('adminGlobalMessage', (data) => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) return;
        const maxAdminLen = Math.max(100, getChatConfig(state.SERVER_CONFIG).maxMessageLength);
        const msg = String(data?.msg || '').substring(0, maxAdminLen);

        io.emit('chatMessage', {
            sender: socket.dbUser.username,
            senderId: socket.id,
            msg: msg,
            channel: 'global'
        });

        io.emit('gameNotification', {
            msg: `${socket.dbUser.username}: ${msg}`,
            type: 'admin_notification'
        });
    });
};

module.exports = { registerAdminHandlers };
