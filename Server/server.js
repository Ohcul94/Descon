require('dotenv').config(); // v6.01 - Auto-trigger reload
const express = require('express');
const app = express();
if (process.env.TRUST_PROXY === 'true') {
    app.set('trust proxy', 1);
}
const http = require('http').createServer(app);
const cors = require('cors');
const rawCorsOrigins = (process.env.CORS_ORIGIN || '').split(',').map(s => s.trim()).filter(Boolean);
const corsOption = rawCorsOrigins.length > 0 ? rawCorsOrigins : '*';
app.use(cors({ origin: corsOption }));
// Headers básicos de seguridad HTTP (compatibles con COOP/COEP de Godot Web)
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('X-DNS-Prefetch-Control', 'off');
    next();
});
const io = require('socket.io')(http, {
    cors: {
        origin: corsOption,
        methods: ["GET", "POST"]
    },
    maxHttpBufferSize: 12 * 1024 * 1024 // 12 MB: permite reportes de bugs con hasta 2 imágenes de 3 MB (base64)
});
const path = require('path');
const fs = require('fs-extra');
const mongoose = require('mongoose');
const Logger = require('./utils/logger');
const spawnValidator = require('./utils/spawnValidator');
const { getPlayerRAMAdapter } = require('./utils/ramAdapter'); // v6.02
const {
    isAdmin,
    isAdminSocket,
    issueAdminHttpToken,
    validateAdminHttpToken,
    revokeAdminHttpToken,
    getClientIp,
    checkLoginLock,
    registerLoginFailure,
    registerLoginSuccess,
    checkRateLimit,
    sanitizeSafeKey,
    isValidUsername,
    isPlainObjectWithinLimit
} = require('./utils/security'); // v6.03 - Centralización de Admin y Seguridad
const bugReports = require('./systems/bugReportManager'); // v1.0: Reportes de Bugs

const { normalizeZone, isSameZone, isSafeZone } = require('./utils/zoneUtils');
const { normalizeShipConfig, resolveShipModel, getBaseShip } = require('./utils/shipUtils');
const { getDefaultTutorialConfig } = require('./config/defaultTutorial');
const { registerAssetRoutes } = require('./routes/assetRoutes');
const { registerAdminHandlers } = require('./handlers/adminHandlers');
const { registerChatHandler } = require('./handlers/chatHandler');
const { cleanExpiredSupportMail, registerBugReportHandlers } = require('./handlers/bugReportHandlers');
const { registerProcessLifecycle } = require('./utils/lifecycle');



const syncPlayerItems = (userOrPlayer, serverConfig) => {
    if (!userOrPlayer || !serverConfig) return false;
    const allShopItems = [
        ...(serverConfig.shopItems?.weapons || []),
        ...(serverConfig.shopItems?.shields || []),
        ...(serverConfig.shopItems?.engines || []),
        ...(serverConfig.shopItems?.extra || []),
        ...(serverConfig.shopItems?.extras || []),
        ...(serverConfig.shopItems?.spheres || []),
        ...(serverConfig.shopItems?.slotExpanders || []),
        ...(serverConfig.shopItems?.resources || [])
    ];

    const syncItem = (item) => {
        const master = allShopItems.find(w => w.id === item.id);
        if (master) {
            let itemMod = false;
            if (item.name !== master.name) { item.name = master.name; itemMod = true; }
            const newType = (master.type || item.type || "utility").toLowerCase();
            if (item.type !== newType) { item.type = newType; itemMod = true; }
            const newBase = master.base || 0;
            if (item.base !== newBase) { item.base = newBase; itemMod = true; }
            const newColor = master.color || "#ffffff";
            if (item.color !== newColor) { item.color = newColor; itemMod = true; }
            const newRarity = master.rarity || 0;
            if (item.rarity !== newRarity) { item.rarity = newRarity; itemMod = true; }
            if (item.icon !== master.icon) { item.icon = master.icon; itemMod = true; }

            // Nuevos modificadores
            const hpMod = master.hpMod || 0;
            if (item.hpMod !== hpMod) { item.hpMod = hpMod; itemMod = true; }
            const hpModType = master.hpModType || 'percent';
            if (item.hpModType !== hpModType) { item.hpModType = hpModType; itemMod = true; }

            const speedMod = master.speedMod || 0;
            if (item.speedMod !== speedMod) { item.speedMod = speedMod; itemMod = true; }
            const speedModType = master.speedModType || 'percent';
            if (item.speedModType !== speedModType) { item.speedModType = speedModType; itemMod = true; }

            const shieldMod = master.shieldMod || 0;
            if (item.shieldMod !== shieldMod) { item.shieldMod = shieldMod; itemMod = true; }
            const shieldModType = master.shieldModType || 'percent';
            if (item.shieldModType !== shieldModType) { item.shieldModType = shieldModType; itemMod = true; }

            const dmgMod = master.dmgMod || 0;
            if (item.dmgMod !== dmgMod) { item.dmgMod = dmgMod; itemMod = true; }
            const dmgModType = master.dmgModType || 'percent';
            if (item.dmgModType !== dmgModType) { item.dmgModType = dmgModType; itemMod = true; }

            // v500.0: Propagación del flag soulbound (Mercado)
            const newSoulbound = master.soulbound === true;
            if (!!item.soulbound !== newSoulbound) { item.soulbound = newSoulbound; itemMod = true; }

            if (master.grantSlot !== undefined && item.grantSlot !== master.grantSlot) {
                item.grantSlot = master.grantSlot;
                item.type = "consumible";
                itemMod = true;
            }

            return itemMod;
        }
        return false;
    };

    let modified = false;

    // Check inventory
    const inventory = userOrPlayer.gameData ? userOrPlayer.gameData.inventory : userOrPlayer.inventory;
    if (Array.isArray(inventory)) {
        inventory.forEach(item => {
            if (!item.instanceId) {
                item.instanceId = Date.now() + Math.random().toString(36).substr(2, 5);
                modified = true;
            }
            if (syncItem(item)) modified = true;
        });
    }

    // Check equippedByShip
    const ebs = userOrPlayer.gameData ? userOrPlayer.gameData.equippedByShip : userOrPlayer.equippedByShip;
    if (ebs) {
        const keys = (ebs instanceof Map) ? Array.from(ebs.keys()) : Object.keys(ebs);
        keys.forEach(k => {
            const shipEquip = (ebs instanceof Map) ? ebs.get(k) : ebs[k];
            if (shipEquip) {
                ['w', 's', 'e', 'x'].forEach(slot => {
                    if (shipEquip[slot] && Array.isArray(shipEquip[slot])) {
                        shipEquip[slot].forEach(item => {
                            if (syncItem(item)) modified = true;
                        });
                    }
                });
            }
        });
    }

    // Check currently equipped (for RAM player structure)
    const equipped = userOrPlayer.gameData ? userOrPlayer.gameData.equipped : userOrPlayer.equipped;
    if (equipped) {
        ['w', 's', 'e', 'x'].forEach(slot => {
            if (equipped[slot] && Array.isArray(equipped[slot])) {
                equipped[slot].forEach(item => {
                    if (syncItem(item)) modified = true;
                });
            }
        });
    }

    return modified;
};

// Modelos y Módulos de Seguridad
const User = require('./models/User');
const Session = require('./models/Session'); // v302.8: Auditoría de Sesiones
const Clan = require('./models/Clan'); // v242.10: Gestión de Flotas
const bcrypt = require('bcrypt'); // Criptografía Pro v35.0

// v1.1: Handlers y Sistemas Modulares
const { getClanDataPayload, registerClanHandlers } = require('./events/clanHandlers');
const { registerCombatHandlers } = require('./systems/combatHandlers');
const { registerBasicAttackHandlers } = require('./systems/basicAttackHandler');
const { getBasicAttacksConfig, sanitizeBasicAttackSelection } = require('./systems/basicAttackConfig');
const { registerInventoryHandlers, sendInventoryData, checkCombatLock } = require('./systems/inventoryHandlers');
const { applyZoneRules } = require('./systems/deathDropHelper');
const { registerTradeHandlers, cancelPlayerTrade } = require('./systems/tradeHandlers');
const { registerZoneHandlers } = require('./handlers/zoneHandler');
const { registerMovementHandlers } = require('./handlers/movementHandler');
const { registerVaultHandlers } = require('./systems/vaultHandlers');
const { registerPartyHandlers } = require('./handlers/partyHandlers');
const { registerSkillHandlers, sanitizeSkillTree } = require('./handlers/skillHandlers');
const { registerHousingHandlers } = require('./systems/housingHandlers');
const { registerBattlePassHandlers } = require('./systems/battlePassHandlers');
const { registerRankingHandlers } = require('./systems/rankingHandlers');
const visibilityGuard = require('./systems/visibilityGuard'); // v620.0: Ojito de visibilidad de ítems
const { registerMarketHandlers, initMarketSystem } = require('./systems/marketHandlers'); // v500.0: Casa de Subastas
const { registerFogHandlers } = require('./systems/fogHandlers'); // v800.0: Niebla de Guerra persistente
const { getCleanPlayerData, getCleanEnemyData } = require('./utils/entitySanitizer');

const AIManager = require('./systems/AIManager');
const { startGameLoop } = require('./systems/gameLoop');
const combatTracker = require('./systems/combatTracker');
const HordeManager = require('./events/HordeManager');
const { calculateFinalStats } = require('./systems/statCalculator'); // v266.135: Sistema de Stats Dinámicos
const extractionManager = require('./systems/extractionManager');
const lootManager = require('./systems/lootManager');
const ResourceNodeManager = require('./systems/resourceNodeManager');
const altarDefenseManager = require('./systems/altarDefenseManager');
const arenaManager = require('./systems/arenaManager');


// Configuración
const PORT = process.env.PORT || 3333;
const CONFIG_FILE = path.join(__dirname, 'config.json');
const CLIENT_CONFIG_KEYS = [
    'vaultConfig',
    'inventoryConfig',
    'ammoMultipliers',
    'hordeConfig',
    'mapsConfig',
    'shipModels',
    'shopItems',
    'skillsData',
    'pilotConfig',
    'gameModes',
    'craftingRecipes',
    'craftingCategories',
    'housingConfig',
    'questsConfig',
    'enemyModels',
    'mechanicsLib',
    'movementLib',
    'defenseLib',
    'ammoMechLib',
    'ambienceLib',
    'talentsConfig',
    'talentsLockedConfig',
    'battlePassConfig',
    'rankingConfig',
    'marketConfig', // v500.0: Casa de Subastas
    'combatCombosConfig',
    'basicAttacksConfig',
    'tutorialConfig'
];

const buildClientConfig = (config) => {
    if (!config || typeof config !== 'object') return config;
    const clientConfig = {};
    CLIENT_CONFIG_KEYS.forEach(key => {
        if (config[key] !== undefined) clientConfig[key] = config[key];
    });
    if (Array.isArray(clientConfig.shipModels)) {
        clientConfig.shipModels = clientConfig.shipModels.map(s => resolveShipModel(s, config)).filter(Boolean);
    }
    // v620.0: Ojito de visibilidad — quitar ítems hidden del config del cliente (armas/escudos/motores).
    // Las municiones se conservan con su flag hidden para mantener alineados los índices de tiers.
    if (clientConfig.shopItems && typeof clientConfig.shopItems === 'object') {
        // Shallow copy to prevent mutating the original server config in memory (RAM reference fix)
        clientConfig.shopItems = { ...clientConfig.shopItems };
        ['weapons', 'shields', 'engines', 'extra', 'slotExpanders'].forEach(cat => {
            const list = clientConfig.shopItems[cat];
            if (Array.isArray(list)) clientConfig.shopItems[cat] = list.filter(i => !(i && i.hidden));
        });
    }
    // Combos dinámicos: asegurar defaults si aún no se guardaron en config.json
    const { getCombosConfig } = require('./systems/comboSystem');
    clientConfig.combatCombosConfig = getCombosConfig({ SERVER_CONFIG: config });
    clientConfig.basicAttacksConfig = getBasicAttacksConfig(config);
    clientConfig.tutorialConfig = (config.tutorialConfig && typeof config.tutorialConfig === 'object')
        ? config.tutorialConfig
        : getDefaultTutorialConfig();
    return clientConfig;
};

const emitConfigForSocket = (socket, eventName, config) => {
    socket.emit(eventName, isAdminSocket(socket) ? config : buildClientConfig(config));
};

const broadcastConfigUpdate = (io, config) => {
    const { validatePlayerSkillRequirements } = require('./systems/equipRequirements');
    io.sockets.sockets.forEach(socket => {
        const p = players[socket.id];
        if (p) {
            const userRef = socket.dbUser || { username: p.user, gameData: { spheres: p.spheres, equippedUltimate: p.equippedUltimate }, markModified: () => {} };
            const changed = validatePlayerSkillRequirements(p, userRef, config, socket);
            if (changed && socket.dbUser && typeof socket.dbUser.save === 'function') {
                socket.dbUser.gameData.spheres = p.spheres;
                socket.dbUser.gameData.equippedUltimate = p.equippedUltimate;
                socket.dbUser.markModified('gameData.spheres');
                socket.dbUser.markModified('gameData.equippedUltimate');
                socket.dbUser.save().catch(() => {});
            }
            calculateFinalStats(p, config);
        }
        emitConfigForSocket(socket, 'adminConfigUpdated', config);
    });
};

let configWriteQueue = Promise.resolve();
let lastSelfConfigWriteAt = 0;

// Escritura atómica y serializada de config.json (tmp + rename) para evitar corrupción por corte o escrituras simultáneas
const writeConfigAtomic = (cfgObj) => {
    if (!cfgObj || typeof cfgObj !== 'object') return Promise.resolve();
    configWriteQueue = configWriteQueue.catch(() => {}).then(async () => {
        const tmpFile = `${CONFIG_FILE}.tmp.${process.pid}.${Date.now()}`;
        lastSelfConfigWriteAt = Date.now();
        await fs.writeJson(tmpFile, cfgObj, { spaces: 4 });
        await fs.move(tmpFile, CONFIG_FILE, { overwrite: true });
        lastSelfConfigWriteAt = Date.now();
    });
    return configWriteQueue;
};

let isWatchingConfig = false;
const watchConfigFile = () => {
    if (isWatchingConfig) return;
    isWatchingConfig = true;
    let watchTimeout;
    // Usar fs.watch para detectar cuando se guardan cambios en el archivo config.json
    fs.watch(CONFIG_FILE, (eventType) => {
        if (eventType === 'change' || eventType === 'rename') {
            // Ignorar disparos provocados por nuestra propia escritura atómica reciente
            if (Date.now() - lastSelfConfigWriteAt < 600) return;
            clearTimeout(watchTimeout);
            watchTimeout = setTimeout(async () => {
                if (Date.now() - lastSelfConfigWriteAt < 600) return;
                try {
                    const newConfig = await fs.readJson(CONFIG_FILE);
                    if (!newConfig || typeof newConfig !== 'object') return;
                    normalizeShipConfig(newConfig);
                    // Comparar si realmente cambió el JSON para evitar loops
                    if (JSON.stringify(newConfig) !== JSON.stringify(state.SERVER_CONFIG)) {
                        console.log("[SERVER-WATCHER] 🔄 Cambios detectados en config.json. Recargando en caliente...");
                        state.SERVER_CONFIG = newConfig;
                        if (newConfig.hordeConfig) hordeManager.updateConfig(newConfig.hordeConfig);
                        broadcastConfigUpdate(io, newConfig);
                    }
                } catch (e) {
                    console.error("[SERVER-WATCHER] ❌ Error al recargar config.json:", e.message);
                }
            }, 250); // 250ms debounce
        }
    });
};


// Conexión a MongoDB con Pool optimizado para concurrencia v6.02
mongoose.connect(process.env.MONGODB_URI, {
    maxPoolSize: 100,
    minPoolSize: 10,
    serverSelectionTimeoutMS: 5000,
    socketTimeoutMS: 45000
})
    .then(() => {
        Logger.success('DB', 'Conectado a MongoDB Atlas con Pool de Conexiones Optimizado (Max 100)');
        startServer();
    })
    .catch(err => {
        Logger.error('DB', `Error de conexión: ${err.message}`);
        console.log('Asegurate de que MongoDB esté corriendo o que el URI en .env sea correcto.');
    });

// Asegurar que archivos existan (nunca escribir literal null)
if (!fs.existsSync(CONFIG_FILE)) fs.writeJsonSync(CONFIG_FILE, {});

// Middleware para que Godot Web funcione (SharedArrayBuffer support) v1.0
app.use((req, res, next) => {
    res.setHeader("Cross-Origin-Opener-Policy", "same-origin");
    res.setHeader("Cross-Origin-Embedder-Policy", "require-corp");
    next();
});

// Servir archivos estáticos desde la carpeta 'public' con caché persistente inteligente
app.use(express.static(path.join(__dirname, 'public'), {
    maxAge: '7d',
    etag: true,
    setHeaders: (res, filePath) => {
        if (/\.(html|pck|wasm|js)$/i.test(filePath)) {
            // HTML y build web (Descon.pck/.wasm/.js) tienen nombre fijo: siempre revalidar con ETag.
            // Si no cambiaron el navegador recibe un 304 (sin re-descarga); si se re-exportó, baja la versión nueva.
            // (Antes quedaban 'immutable' 7 días y los jugadores seguían con la build vieja tras actualizar).
            res.setHeader('Cache-Control', 'no-cache');
        } else {
            // Imágenes y demás estáticos quedan guardados en disco del cliente
            res.setHeader('Cache-Control', 'public, max-age=604800, immutable');
        }
    }
}));
// Rutas HTTP de assets estáticos (/assets, /sonido, /mapas) y endpoints admin (/api/upload-asset, /api/find-asset)
registerAssetRoutes(app, express);

const state = require('./state');
const { players, activeSessions, enemies, activeAreas, parties, playerParty } = state;
const partyTimeouts = {};

// v370.2: Inicializar Combat Tracker (Métricas de Daño/Curación)
combatTracker.initCombatTracker(state);

// v370.1: Inicializar monitores de rendimiento AAA en RAM (Modularizado en systems/performanceMonitor.js)
const { initPerformanceMonitor } = require('./systems/performanceMonitor');
initPerformanceMonitor(state);

// v370.0: Almacenamiento de invitaciones activas de Defensa del Altar
const altarDefenseInvites = new Map();

// v1.4: Inicialización de Sistemas Maestros
const aiManager = new AIManager(io, state, null);
const hordeManager = new HordeManager(io, (...args) => aiManager.serverSpawnEnemy(...args), enemies);
aiManager.hordeManager = hordeManager;

// v1.5: Inicio del Corazón del Servidor
// Nodos de recursos recolectables (Cartografía → Recursos)
const resourceNodeManager = new ResourceNodeManager(io, state);
state.resourceNodeManager = resourceNodeManager;
extractionManager.init(io, state, aiManager);
altarDefenseManager.init(io, state, aiManager);
arenaManager.init(io, state);
startGameLoop(io, state, aiManager);
lootManager.startCleanupTimer(io, state);

// v500.0: Inicialización del Sistema de Mercado / Casa de Subastas
initMarketSystem(io, state);


// v243.15: Helper para serializar datos de clan con roles y estados
// v243.15: getClanDataPayload ahora reside en events/clanHandlers.js

// v244.20: Función Maestra de Inicialización de Sesión (Login/Register)
const handleUserLogin = async (socket, user, username) => {
    // Cancelar cualquier timeout de remoción de party si el jugador se reconectó a tiempo
    const dbId = user._id.toString();
    if (partyTimeouts[dbId]) {
        clearTimeout(partyTimeouts[dbId]);
        delete partyTimeouts[dbId];
        Logger.info('PARTY', `Cancelado timeout de party para ${username}. Reconectado con éxito.`);
    }

    // SEGURIDAD ANTI-MULTILOGIN v33.0: Desconectar sesión anterior (Case Insensitive)
    const lowName = username.toLowerCase();
    if (activeSessions.has(lowName)) {
        const oldSocketId = activeSessions.get(lowName);
        const oldSocket = io.sockets.sockets.get(oldSocketId);
        if (oldSocket) {
            oldSocket.emit('authError', 'SESIÓN CERRADA: Se ha detectado un nuevo ingreso con esta cuenta.');
            oldSocket.disconnect();
        } else {
        }
        // v301.7: Purga física inmediata de la sesión y jugador anterior para evitar clones fantasmas en reconexiones rápidas
        if (players[oldSocketId]) {
            const oldP = players[oldSocketId];
            if (state.playersByZone[oldP.zone] && state.playersByZone[oldP.zone][oldSocketId]) {
                delete state.playersByZone[oldP.zone][oldSocketId];
            }
            await savePlayerToDB(oldSocketId);
            io.to(`zone_${oldP.zone}`).emit('playerDisconnected', oldSocketId);
            delete players[oldSocketId];
        } else {
        }
    } else {
    }
    activeSessions.set(lowName, socket.id);

    user.lastLogin = new Date();
    // v305.1: Actualizar última conexión (Eliminado guardado redundante aquí para consolidar abajo)
    
    socket.dbUser = user;

    // v190.85: Sincronía de Stats Base desde Admin Config (server-side start)
    let baseHp = 2000; let baseSh = 1000;
    const shipId = user.gameData.currentShipId || 1;
    try {
        const config = state.SERVER_CONFIG;
        if (config && config.shipModels) {
            const model = resolveShipModel(shipId, config);
            if (model) {
                baseHp = model.hp; baseSh = model.shield;
            }
        }
    } catch (e) { }

    if (!user.gameData.extraSlots || typeof user.gameData.extraSlots !== 'object') {
        user.gameData.extraSlots = { w: 0, s: 0, e: 0 };
        user.markModified('gameData.extraSlots');
    }

    // Equipamiento compartido entre todas las skins de nave:
    // Priorizar `equipped`, o fallback desde `equippedByShip[currentShipId]`.
    // Si existían ítems guardados en otras naves de equippedByShip (legado), moverlos al inventario para no perder nada.
    const resolvedEquip = await (async function () {
        const ebs = user.gameData.equippedByShip;
        const sid = (user.gameData.currentShipId || 1).toString();
        const hasAny = (eq) => eq && (
            (Array.isArray(eq.w) && eq.w.length > 0) ||
            (Array.isArray(eq.s) && eq.s.length > 0) ||
            (Array.isArray(eq.e) && eq.e.length > 0) ||
            (Array.isArray(eq.x) && eq.x.length > 0)
        );
        let raw = { w: [], s: [], e: [], x: [] };
        if (hasAny(user.gameData.equipped)) {
            raw = user.gameData.equipped;
        } else if (ebs) {
            const fromMap = (typeof ebs.get === 'function') ? ebs.get(sid) : ebs[sid];
            if (hasAny(fromMap)) raw = fromMap;
        }
        const normalized = {
            w: Array.isArray(raw.w) ? [...raw.w] : [],
            s: Array.isArray(raw.s) ? [...raw.s] : [],
            e: Array.isArray(raw.e) ? [...raw.e] : [],
            x: Array.isArray(raw.x) ? [...raw.x] : []
        };

        // Rescatar ítems de otras naves inactivas en equippedByShip al inventario (migración única)
        let migratedLegacyShips = false;
        if (ebs) {
            const keys = (typeof ebs.keys === 'function') ? Array.from(ebs.keys()) : Object.keys(ebs);
            if (!Array.isArray(user.gameData.inventory)) user.gameData.inventory = [];
            const activeIds = new Set();
            ['w', 's', 'e', 'x'].forEach(c => normalized[c].forEach(it => { if (it && it.instanceId) activeIds.add(it.instanceId); }));

            keys.forEach(k => {
                if (k === sid) return;
                const oldEq = (typeof ebs.get === 'function') ? ebs.get(k) : ebs[k];
                if (!oldEq || typeof oldEq !== 'object') return;
                ['w', 's', 'e', 'x'].forEach(c => {
                    if (Array.isArray(oldEq[c]) && oldEq[c].length > 0) {
                        oldEq[c].forEach(it => {
                            if (it && (!it.instanceId || !activeIds.has(it.instanceId))) {
                                user.gameData.inventory.push(it);
                                if (it.instanceId) activeIds.add(it.instanceId);
                            }
                        });
                        oldEq[c] = [];
                        migratedLegacyShips = true;
                    }
                });
                if (typeof ebs.delete === 'function') ebs.delete(k);
                else delete ebs[k];
            });
        }
        user.gameData.equipped = JSON.parse(JSON.stringify(normalized));
        if (migratedLegacyShips) {
            user.markModified('gameData.inventory');
            user.markModified('gameData.equippedByShip');
            user.markModified('gameData.equipped');
            await user.save();
        }
        return JSON.parse(JSON.stringify(normalized));
    })();

    // v235.50: Migración Híbrida de Slots (Garantizar 4 slots para todos)
    if (!user.gameData.spheres || user.gameData.spheres.length < 4) {
        if (!user.gameData.spheres) user.gameData.spheres = [];
        while (user.gameData.spheres.length < 4) {
            const idx = user.gameData.spheres.length + 1;
            user.gameData.spheres.push({ "name": `Slot ${idx}`, "type": "any", "color": "#ffffff", "sphere": null, "equipped": null });
        }
        user.markModified('gameData.spheres');
        await user.save();
    }

    // v760.0: MIGRACIÓN ESFERAS CRAFTEABLES — garantizar campo sphere (esfera instalada) en todos los slots.
    // Jugadores nuevos = 0 esferas. Cuentas existentes con skills equipadas:
    // se auto-instala la esfera del color que corresponde al tipo de cada skill (no pierden progreso).
    const { sphereColorFromSkillType, normalizeSphereColor } = require('./systems/equipRequirements');
    const SPHERE_ITEM_DEFS = {
        'roja':     { id: 'esfera_roja',     name: 'Esfera Roja',     color: '#7d3531', icon: 'res://assets/Esferas/EsferaRoja1.png' },
        'azul':     { id: 'esfera_azul',     name: 'Esfera Azul',     color: '#389c99', icon: 'res://assets/Esferas/EsferaAzul1.png' },
        'verde':    { id: 'esfera_verde',    name: 'Esfera Verde',    color: '#4f902c', icon: 'res://assets/Esferas/EsferaVerde1.png' },
        'amarilla': { id: 'esfera_amarilla', name: 'Esfera Amarilla', color: '#e5fb3c', icon: 'res://assets/Esferas/EsferaAmarilla1.png' }
    };
    let spheresMigrated = false;
    for (let i = 0; i < (user.gameData.spheres || []).length; i++) {
        const slot = user.gameData.spheres[i];
        if (!slot || typeof slot !== 'object') {
            user.gameData.spheres[i] = { name: `Slot ${i + 1}`, type: 'any', color: '#ffffff', sphere: null, equipped: null };
            spheresMigrated = true;
            continue;
        }
        // Asegurar el campo sphere (esfera instalada) en cada slot
        if (slot.sphere === undefined) {
            // Cuentas viejas: si hay skill equipada, auto-instalar la esfera del color derivado del tipo de skill
            if (slot.equipped && typeof slot.equipped === 'object' && slot.equipped.type) {
                const color = sphereColorFromSkillType(slot.equipped.type);
                const def = SPHERE_ITEM_DEFS[color];
                if (def) {
                    slot.sphere = { id: def.id, name: def.name, type: color, color: def.color, icon: def.icon, migrated: true };
                    slot.type = color;
                    slot.color = def.color;
                } else {
                    slot.sphere = null;
                }
            } else {
                slot.sphere = null; // Jugadores nuevos: 0 esferas
            }
            spheresMigrated = true;
        }
        // Sincronizar type/color del slot con la esfera instalada si está desincronizado
        else if (slot.sphere && typeof slot.sphere === 'object') {
            // v760.3: Si hay una habilidad equipada, la esfera SE ADAPTA al color de la habilidad
            if (slot.equipped && typeof slot.equipped === 'object' && slot.equipped.type) {
                const skillColor = sphereColorFromSkillType(slot.equipped.type);
                const def = SPHERE_ITEM_DEFS[skillColor];
                if (def && (slot.type !== skillColor || slot.sphere.type !== skillColor)) {
                    const prevInstId = slot.sphere.instanceId;
                    slot.sphere = { id: def.id, name: def.name, type: skillColor, color: def.color, icon: def.icon, instanceId: prevInstId };
                    slot.type = skillColor;
                    slot.color = def.color;
                    spheresMigrated = true;
                }
            } else {
                const color = normalizeSphereColor(slot.sphere.type || slot.sphere.sphereColor || '');
                if (color) {
                    const def = SPHERE_ITEM_DEFS[color];
                    if (slot.type !== color || (def && slot.color !== def.color)) {
                        slot.type = color;
                        if (def) slot.color = def.color;
                        spheresMigrated = true;
                    }
                }
            }
        }
    }
    if (spheresMigrated) {
        user.markModified('gameData.spheres');
        await user.save();
    }

    // Sistema Unificado de 4 Slots: recortar cualquier excedente previo (>1 por categoría) al inventario y proyectar roles
    try {
        const { syncEquippedToRoleSlots } = require('./utils/shipUtils');
        const eq = user.gameData.equipped || { w: [], s: [], e: [], x: [] };
        let trimmed = false;
        for (const k of ['w', 's', 'e', 'x']) {
            if (!Array.isArray(eq[k])) eq[k] = [];
            while (eq[k].length > 1) {
                const extra = eq[k].pop();
                if (extra) {
                    if (!Array.isArray(user.gameData.inventory)) user.gameData.inventory = [];
                    user.gameData.inventory.push(extra);
                    trimmed = true;
                }
            }
        }
        user.gameData.equipped = eq;
        syncEquippedToRoleSlots(user, SERVER_CONFIG);
        user.markModified('gameData.spheres');
        if (trimmed) {
            user.markModified('gameData.equipped');
            user.markModified('gameData.inventory');
        }
        await user.save();
    } catch (eSync) {
        console.warn('[4-SLOTS] Error sincronizando loadout inicial:', eSync.message);
    }

    // v266.130: Inicialización de Slots de Layout del HUD (Máx 4)
    if (!user.gameData.hudLayouts || user.gameData.hudLayouts.length < 4) {
        if (!user.gameData.hudLayouts) user.gameData.hudLayouts = [];
        while (user.gameData.hudLayouts.length < 4) {
            const idx = user.gameData.hudLayouts.length + 1;
            user.gameData.hudLayouts.push({ "id": idx, "name": `Layout ${idx}`, "positions": {} });
        }
        user.markModified('gameData.hudLayouts');
        await user.save();
    }

    // v244.110: Obtener Siglas del Clan para visualización in-game
    let clanTag = "";
    if (user.gameData.clanId) {
        try {
            const clan = await Clan.findById(user.gameData.clanId);
            if (clan) clanTag = clan.tag;
        } catch (e) { console.error("Error obteniendo tag para login:", e); }
    }

    const pc = state.SERVER_CONFIG?.pilotConfig || {};
    const startShip = pc.startingShipId || 1;
    const startZone = pc.startingMapId || 1;

    // Normalización de munición y selectedAmmo (Garantizar compatibilidad con cuentas existentes)
    const rawUser = user.toObject({ defaults: false });
    const rawAmmo = rawUser.gameData ? rawUser.gameData.ammo : null;
    const rawSelected = rawUser.gameData ? rawUser.gameData.selectedAmmo : null;

    let ammoModified = false;
    var ammoReset = false;
    if (!rawAmmo || typeof rawAmmo === 'string' || rawAmmo instanceof String) {
        ammoReset = true;
    } else if (!rawAmmo.laser) {
        ammoReset = true;
    }

    if (ammoReset) {
        user.gameData.ammo = undefined;
        user.gameData.ammo = {
            laser: [1000],
            missile: [50],
            mine: [10],
            melee: [0],
            heal: [0],
            siphon: [0],
            emp: [0],
            electron: [0]
        };
        ammoModified = true;
    }

    const defaultAmmo = {
        laser: [1000],
        missile: [50],
        mine: [10],
        melee: [0],
        heal: [0],
        siphon: [0],
        emp: [0],
        electron: [0]
    };
    
    // Normalización: Consolidar todos los tiers en un único total sin perder munición previa
    if (!ammoReset) {
        for (const key in defaultAmmo) {
            const current = user.gameData.ammo[key];
            if (Array.isArray(current)) {
                const total = current.reduce((acc, v) => acc + (Number(v) || 0), 0);
                if (current.length !== 1 || current[0] !== total) {
                    user.gameData.ammo[key] = [total];
                    ammoModified = true;
                }
            } else if (typeof current === 'number') {
                user.gameData.ammo[key] = [current];
                ammoModified = true;
            } else {
                user.gameData.ammo[key] = [...defaultAmmo[key]];
                ammoModified = true;
            }
        }
    }

    var selectedReset = false;
    if (!rawSelected || typeof rawSelected === 'string' || rawSelected instanceof String) {
        selectedReset = true;
    } else if (rawSelected.laser === undefined) {
        selectedReset = true;
    }

    if (selectedReset) {
        user.gameData.selectedAmmo = undefined;
        user.gameData.selectedAmmo = { laser: 0, missile: 0, mine: 0, melee: 0, heal: 0, siphon: 0, emp: 0, electron: 0 };
        ammoModified = true;
    } else {
        const defaultSelected = { laser: 0, missile: 0, mine: 0, melee: 0, heal: 0, siphon: 0, emp: 0, electron: 0 };
        for (const key in defaultSelected) {
            if (user.gameData.selectedAmmo[key] === undefined) {
                user.gameData.selectedAmmo[key] = defaultSelected[key];
                ammoModified = true;
            }
        }
    }

    if (ammoModified) {
        user.markModified('gameData.ammo');
        user.markModified('gameData.selectedAmmo');
        await user.save();
    }

    // v1.0: Limpiar respuestas de soporte expiradas (> 72hs) al loguear
    const cleanedSupport = cleanExpiredSupportMail(user.gameData.supportMailbox || []);
    if (cleanedSupport.length !== (user.gameData.supportMailbox || []).length) {
        user.gameData.supportMailbox = cleanedSupport;
        user.markModified('gameData.supportMailbox');
        await user.save();
    }

    const eByShipObj = {};
    if (user.gameData.equippedByShip) {
        if (user.gameData.equippedByShip instanceof Map) {
            user.gameData.equippedByShip.forEach((v, k) => { eByShipObj[k] = v; });
        } else {
            Object.assign(eByShipObj, user.gameData.equippedByShip);
        }
    }

    // v300.95: Sanitizar autoritativamente árbol y puntos de talento del usuario al conectar
    sanitizeSkillTree(user, state.SERVER_CONFIG?.talentsConfig);

    players[socket.id] = {
        id: dbId,
        dbId: dbId,
        socketId: socket.id,
        num: state.nextPlayerNum++,
        user: username,
        clanTag: clanTag, // v244.110: Siglas para el NameTag
        x: user.gameData.lastPos?.x || (user.gameData.zone === startZone ? 1000 : 2000),
        y: user.gameData.lastPos?.y || (user.gameData.zone === startZone ? 1000 : 2000),
        rotation: 0,
        hp: (user.gameData.hp !== undefined && Number(user.gameData.hp) > 0) ? Number(user.gameData.hp) : baseHp,
        maxHp: baseHp,
        shield: (user.gameData.shield !== undefined && Number(user.gameData.shield) >= 0) ? Number(user.gameData.shield) : baseSh,
        maxShield: baseSh,
        level: user.gameData.level || 1,
        skillPoints: user.gameData.skillPoints || 0,
        skillTree: JSON.parse(JSON.stringify(user.gameData.skillTree || {})),
        equippedUltimate: user.gameData.equippedUltimate || '',
        ultimatePassiveActive: false,
        basicAttack: sanitizeBasicAttackSelection(user.gameData.basicAttack, state.SERVER_CONFIG),
        baseHp: baseHp,
        baseShield: baseSh,
        ammo: JSON.parse(JSON.stringify(user.gameData.ammo)),
        equipped: resolvedEquip,
        spheres: JSON.parse(JSON.stringify(user.gameData.spheres || [])),
        hudConfig: JSON.parse(JSON.stringify(user.gameData.hudConfig || {})),
        hudPositions: JSON.parse(JSON.stringify((user.gameData.hudPositions && Object.keys(user.gameData.hudPositions).length > 0) ? user.gameData.hudPositions : (pc.defaultLayout || {}))),
        hudLayouts: JSON.parse(JSON.stringify(user.gameData.hudLayouts || [])), // v266.130: Slots múltiples
        hubs: (user.gameData.hubs !== undefined) ? user.gameData.hubs : (pc.startingHubs || 0),
        ohcu: (user.gameData.ohcu !== undefined) ? user.gameData.ohcu : (pc.startingOhcu || 0),
        exp: user.gameData.exp || 0,
        clanId: user.gameData.clanId, // v244.110: Mantener referencia para filtros de combate
        currentShipId: user.gameData.currentShipId || startShip,
        extraSlots: JSON.parse(JSON.stringify(user.gameData.extraSlots || { w: 0, s: 0, e: 0 })),
        zone: user.gameData.zone || startZone,
        pvpEnabled: !!user.gameData.pvpEnabled,
        lastPos: { x: user.gameData.lastPos?.x || 2000, y: user.gameData.lastPos?.y || 2000 },
        lastPvpCombatTime: 0,
        lastCombatTime: 0,
        isInvulnerable: false,
        isDead: false, // v_fix_dead: La muerte es estado en tiempo real, nunca se carga de la DB
        isAdmin: isAdmin(user.username), // v266.700: Bypass Maestro
        
        // v6.02: Persistencia Completa en RAM (Única Fuente de Verdad Activa)
        inventory: JSON.parse(JSON.stringify(user.gameData.inventory || [])),
        vaultItems: JSON.parse(JSON.stringify(user.gameData.vaultItems || [])),
        vaultUnlockedTabs: user.gameData.vaultUnlockedTabs !== undefined ? user.gameData.vaultUnlockedTabs : (state.SERVER_CONFIG.vaultConfig?.defaultTabs || 1),
        inventoryMaxSlots: user.gameData.inventoryMaxSlots !== undefined ? user.gameData.inventoryMaxSlots : (state.SERVER_CONFIG.inventoryConfig?.defaultMaxSlots || 30),
        ownedShips: JSON.parse(JSON.stringify(user.gameData.ownedShips || [1])),
        equippedByShip: JSON.parse(JSON.stringify(eByShipObj || {})),
        quests: JSON.parse(JSON.stringify(user.gameData.quests || { active: [], completed: [], lastDailyReset: null, lastWeeklyReset: null })),
        unlocks: JSON.parse(JSON.stringify(user.gameData.unlocks || [])),
        battlePass: JSON.parse(JSON.stringify(user.gameData.battlePass || { level: 1, exp: 0, isVip: false, claimedFree: [], claimedVip: [] })),
        rankingData: JSON.parse(JSON.stringify(user.gameData.rankingData || { monsters_killed: 0, events_completed: 0 })),
        housing: JSON.parse(JSON.stringify(user.gameData.housing || { unlocked: false, placedObjects: [] })),
        // v500.0: MERCADO - Buzón de entregas y notificaciones
        marketMailbox: JSON.parse(JSON.stringify(user.gameData.marketMailbox || [])),
        // v1.0: SOPORTE - Buzón de soporte
        supportMailbox: JSON.parse(JSON.stringify(user.gameData.supportMailbox || [])),
        // v800.0: NIEBLA DE GUERRA - Mapas explorados
        exploredMaps: (() => {
            const em = user.gameData.exploredMaps;
            if (!em) return {};
            if (em instanceof Map) { const obj={}; em.forEach((v,k)=>{ obj[k]=[...v]; }); return obj; }
            const out={}; for (const k in em) out[k] = Array.isArray(em[k]) ? [...em[k]] : [];
            return out;
        })(),
        exploredAt: (() => {
            const ea = user.gameData.exploredAt;
            if (!ea) return {};
            if (ea instanceof Map) { const obj={}; ea.forEach((v,k)=>{ obj[k]=v; }); return obj; }
            return { ...ea };
        })(),
        tutorial: {
            completed: !!(user.gameData.tutorial && user.gameData.tutorial.completed),
            skipped: !!(user.gameData.tutorial && user.gameData.tutorial.skipped),
            lastStepIndex: Number(user.gameData.tutorial?.lastStepIndex || 0),
            completedAt: user.gameData.tutorial?.completedAt || null
        }
    };

    const p_ref = players[socket.id];
    
    // Validar requisitos de skills y Definitiva al iniciar sesión (si cambió el Admin Dash)
    const { validatePlayerSkillRequirements } = require('./systems/equipRequirements');
    if (validatePlayerSkillRequirements(p_ref, user, state.SERVER_CONFIG, socket)) {
        await user.save();
    }

    // v266.135: Cálculo Maestro de Stats (Base + Ítems + Skills)
    calculateFinalStats(p_ref, state.SERVER_CONFIG);

    // Aplicar reglas de zona (PvP obligatorio, etc) al loguear
    applyZoneRules(p_ref, socket, io, state);

    // Indexar jugador en playersByZone
    const loginZone = p_ref.zone || 1;
    if (!state.playersByZone[loginZone]) {
        state.playersByZone[loginZone] = {};
    }
    state.playersByZone[loginZone][socket.id] = p_ref;
    if (state.playersByDbId) state.playersByDbId[dbId] = p_ref;

    // Usar SERVER_CONFIG ya cargado en RAM (evita parsear 727 KB desde disco en cada login)
    let adminConfig = state.SERVER_CONFIG;
    if (!adminConfig) {
        try { adminConfig = await fs.readJson(CONFIG_FILE); } catch (e) { }
    }



    // v262.210: MIGRACIÓN (Fix de ítems viejos)
    if (!user.gameData.inventory) user.gameData.inventory = [];
    
    // v266.140: Sincronización PROFUNDA (Inventory + Equipped)
    const modified = syncPlayerItems(user, state.SERVER_CONFIG);
    if (modified) {
        user.markModified('gameData.inventory');
        user.markModified('gameData.equippedByShip');
        user.markModified('gameData.equipped');
        await user.save();
    }

    const loginPayload = {
        id: dbId,
        socketId: socket.id,
        user: username,
        clanTag: clanTag,
        hp: p_ref.hp,
        maxHp: p_ref.maxHp,
        shield: p_ref.shield,
        maxShield: p_ref.maxShield,
        speed: p_ref.speed,
        pvpEnabled: !!p_ref.pvpEnabled,
        isInvulnerable: !!p_ref.isInvulnerable,
        ultimatePassiveActive: !!p_ref.ultimatePassiveActive,
        gameData: isAdminSocket(socket) ? {
            ...JSON.parse(JSON.stringify(user.gameData)),
            hudPositions: p_ref.hudPositions,
            hudLayouts: p_ref.hudLayouts,
            hudConfig: p_ref.hudConfig,
            pvpEnabled: !!p_ref.pvpEnabled, // SYNC FIX: Usar el valor real en memoria (forzado por reglas de zona en login)
            isInvulnerable: !!p_ref.isInvulnerable,
            equippedByShip: JSON.parse(JSON.stringify(eByShipObj)),
            equipped: JSON.parse(JSON.stringify(user.gameData.equipped || { w: [], s: [], e: [], x: [] })),
            basicAttack: p_ref.basicAttack,
            supportMailbox: JSON.parse(JSON.stringify(user.gameData.supportMailbox || [])),
            tutorial: JSON.parse(JSON.stringify(p_ref.tutorial))
        } : visibilityGuard.sanitizeGameDataForClient({
            ...JSON.parse(JSON.stringify(user.gameData)),
            hudPositions: p_ref.hudPositions,
            hudLayouts: p_ref.hudLayouts,
            hudConfig: p_ref.hudConfig,
            pvpEnabled: !!p_ref.pvpEnabled, // SYNC FIX: Usar el valor real en memoria (forzado por reglas de zona en login)
            isInvulnerable: !!p_ref.isInvulnerable,
            equippedByShip: JSON.parse(JSON.stringify(eByShipObj)),
            equipped: JSON.parse(JSON.stringify(user.gameData.equipped || { w: [], s: [], e: [], x: [] })),
            basicAttack: p_ref.basicAttack,
            supportMailbox: JSON.parse(JSON.stringify(user.gameData.supportMailbox || [])),
            tutorial: JSON.parse(JSON.stringify(p_ref.tutorial))
        }, state.SERVER_CONFIG),
        adminConfig: isAdminSocket(socket) ? (adminConfig ? normalizeShipConfig(adminConfig) : adminConfig) : buildClientConfig(adminConfig)
    };
    socket.emit('loginSuccess', loginPayload);

    if (user.gameData.clanId) {
        socket.join(`clan_${user.gameData.clanId}`);
        getClanDataPayload(user.gameData.clanId, state).then(clanData => {
            if (clanData) socket.emit('clanData', clanData);
        }).catch(err => {
            Logger.error('CLAN', `Error cargando clan en login para ${username}: ${err.message}`);
        });
        io.to(`clan_${user.gameData.clanId}`).emit('clanMemberStatus', { user: username, online: true });
    }

    const userZone = p_ref.zone || 1;
    socket.join(`zone_${userZone}`);

    const currentPlayersInZone = {};
    Object.keys(players).forEach(pId => {
        const p = players[pId];
        if (p.zone === userZone && pId !== socket.id) {
            const cleanP = getCleanPlayerData(p, pId);
            if (cleanP) currentPlayersInZone[pId] = cleanP;
        }
    });

    const cleanEnemiesInZone = {};
    Object.values(enemies).forEach(e => {
        if (normalizeZone(e.zone) === normalizeZone(userZone) && !e.isDead && e.hp > 0) {
            const cleanE = getCleanEnemyData(e, e.id);
            if (cleanE) cleanEnemiesInZone[e.id] = cleanE;
        }
    });

    const playerSpawnData = getCleanPlayerData(players[socket.id], socket.id);
    if (playerSpawnData) {
        socket.broadcast.to(`zone_${userZone}`).emit('newPlayer', playerSpawnData);
    }

    setTimeout(() => {
        if (!socket.connected || !players[socket.id]) return;
        const freshZone = players[socket.id].zone || userZone;
        const freshPlayersInZone = {};
        Object.keys(players).forEach(pId => {
            const p = players[pId];
            if (p && String(p.zone) === String(freshZone) && pId !== socket.id) {
                const cleanP = getCleanPlayerData(p, pId);
                if (cleanP) freshPlayersInZone[pId] = cleanP;
            }
        });
        socket.emit('currentPlayers', freshPlayersInZone);
        socket.emit('currentEnemies', cleanEnemiesInZone);
        
        // Sincronizar botines activos de la zona al loguear
        if (state.lootDrops) {
            Object.keys(state.lootDrops).forEach(lootId => {
                const drop = state.lootDrops[lootId];
                if (String(drop.zone) === String(userZone)) {
                    socket.emit('lootSpawned', {
                        id: drop.id,
                        x: drop.x,
                        y: drop.y,
                        zone: drop.zone,
                        expiresAt: drop.expiresAt
                    });
                }
            });
        }
        
        io.emit('onlineCount', Object.keys(players).length);

        // Sincronizar nodos de recursos recolectables de la zona
        try { state.resourceNodeManager.sendZoneNodes(socket, userZone); } catch (e) { console.error('[RESOURCE-NODES]', e); }
    }, 100);

    if (playerParty[dbId]) {
        const pid = playerParty[dbId];
        if (parties[pid]) {
            setTimeout(() => {
                // Avisar solo a los miembros online de la party (no a todo el servidor)
                const memberSet = new Set(parties[pid].members.map(String));
                Object.keys(players).forEach(sid => {
                    const pl = players[sid];
                    if (pl && pl.dbId && memberSet.has(String(pl.dbId))) {
                        io.to(sid).emit('partyUpdate', parties[pid]);
                        io.to(sid).emit('chatMessage', { sender: 'SYSTEM', msg: `${username.toUpperCase()} ha vuelto a la flota.`, channel: 'team', senderId: 'server' });
                    }
                });
            }, 500);
        }
    }
    Logger.success('AUTH', `Piloto [${username}] inicializado con éxito.`);

    // v302.9: Registro de Sesión Profesional
    try {
        const newSession = new Session({
            userId: user._id,
            username: username,
            ip: socket.handshake.address || "0.0.0.0",
            loginAt: new Date()
        });
        const savedSession = await newSession.save();
        socket.currentSessionId = savedSession._id;
    } catch (e) {
        console.error("[SESSION-ERR] No se pudo registrar el inicio de sesión:", e);
    }
};

// v239.01: Exportar globales para IAs complejas (v239.03 Fix Init Order)
global.enemies = enemies;
global.serverDespawnClones = (zone) => {
    for (const eid in enemies) {
        const e = enemies[eid];
        if (e && e.zone === zone && e.name && e.name.toUpperCase().includes("CLONE")) {
            if (e.ai && typeof e.ai.cleanUp === 'function') e.ai.cleanUp(io);
            if (state.grid) state.grid.remove(e, 'enemy');
            io.to(`zone_${zone}`).emit('enemyDead', { id: eid });
            io.to(`zone_${zone}`).emit('enemyDeath', eid);
            delete enemies[eid];
        }
    }
};

global.serverClearProjectiles = (zone, bossId) => {
    io.to(`zone_${zone}`).emit('clearEnemyProjectiles', { bossId });
};

// Cargar configuración inicial (consolida migraciones en una única escritura atómica)
fs.readJson(CONFIG_FILE).then(async (config) => {
    state.SERVER_CONFIG = (config && typeof config === 'object') ? config : {};
    normalizeShipConfig(state.SERVER_CONFIG);
    let configDirty = false;
    
    // Migración: asegurar que talentsConfig.categories exista
    if (!state.SERVER_CONFIG.talentsConfig) state.SERVER_CONFIG.talentsConfig = {};
    if (!state.SERVER_CONFIG.talentsConfig.categories || !Array.isArray(state.SERVER_CONFIG.talentsConfig.categories) || state.SERVER_CONFIG.talentsConfig.categories.length === 0) {
        state.SERVER_CONFIG.talentsConfig.categories = [
            { id: 'engineering', name: 'Ingeniería', color: '#00d2ff', emoji: '🛠️' },
            { id: 'combat', name: 'Combate', color: '#ff3131', emoji: '⚔️' },
            { id: 'science', name: 'Ciencia', color: '#be31ff', emoji: '🔬' }
        ];
        configDirty = true;
        console.log('[SERVER] Migración: talentsConfig.categories inyectado');
    }
    
    // Inyectar Configuración del Modo Arenas (PvP) por defecto si falta
    if (!state.SERVER_CONFIG.gameModes) state.SERVER_CONFIG.gameModes = {};
    if (!state.SERVER_CONFIG.gameModes.arenas) {
        state.SERVER_CONFIG.gameModes.arenas = {
            enabled: true,
            minPlayers: 2,
            maxPlayers: 6,
            matchDuration: 600000,
            spawnLockTime: 10000,
            maps: ["11"],
            mapConfigs: {
                "11": {
                    width: 10000,
                    height: 10000,
                    nexusRed: { x: 2000, y: 5000, hp: 10000, shield: 5000 },
                    nexusBlue: { x: 8000, y: 5000, hp: 10000, shield: 5000 },
                    spawns: [
                        { name: "Spawn Rojo 1", team: "red", x: 2000, y: 5000, radius: 200 },
                        { name: "Spawn Azul 1", team: "blue", x: 8000, y: 5000, radius: 200 }
                    ],
                    nexusAsset: "E:\\\\Descon\\\\descon\\\\assets\\\\Arenas PVP\\\\3D\\\\Nexos\\\\Nexo1\\\\Nexo1.glb",
                    pillarAsset: "E:\\\\Descon\\\\descon\\\\assets\\\\Arenas PVP\\\\3D\\\\Torres\\\\Torre1\\\\Torre1.glb",
                    pillars: []
                }
            }
        };
        configDirty = true;
    }

    // Inyectar Configuración del Modo Defensa del Altar por defecto si falta
    // v770.10: Sin esta sección, altarDefenseManager.startMatch() retorna inmediatamente (adConfig=null)
    // y todo el evento es fantasma: no se crean oleadas, no se spawnean bichos, victoria instantánea.
    // Las coordenadas se leen dinámicamente de mapsConfig["11"].objects (fuente de verdad del Editor 3D).
    if (!state.SERVER_CONFIG.gameModes.altar_defense) {
        // Leer altarPos y exitPortals dinámicamente desde mapsConfig si existe
        const mc11 = (state.SERVER_CONFIG.mapsConfig && state.SERVER_CONFIG.mapsConfig["11"]) ? state.SERVER_CONFIG.mapsConfig["11"] : null;
        let defaultAltarPos = { x: 4793, y: 3943 };
        let defaultExitPortals = [];
        if (mc11 && Array.isArray(mc11.objects)) {
            const altarObj = mc11.objects.find(o => o.type === 'altar');
            if (altarObj) defaultAltarPos = { x: Number(altarObj.x) || 4793, y: Number(altarObj.y) || 3943 };
            const doors = mc11.objects.filter(o => o.type === 'door' || o.type === 'portal');
            defaultExitPortals = doors.map((d, i) => ({
                label: d.label || `Escape${i+1}`,
                radius: d.radius || 150,
                x: Number(d.x),
                y: Number(d.y)
            }));
        }
        // SpawnPoints: posicionar fuera de las paredes, a distancia segura del altar
        // (los spawnPoints del .tscn metadata caían dentro de las paredes del mapsConfig)
        const safeSpawnDist = 1200;
        const defaultSpawnPoints = [
            { label: "Spawn Norte", radius: 400, x: defaultAltarPos.x, y: defaultAltarPos.y - safeSpawnDist },
            { label: "Spawn Sur",   radius: 400, x: defaultAltarPos.x, y: defaultAltarPos.y + safeSpawnDist },
            { label: "Spawn Este",  radius: 400, x: defaultAltarPos.x + safeSpawnDist, y: defaultAltarPos.y },
            { label: "Spawn Oeste", radius: 400, x: defaultAltarPos.x - safeSpawnDist, y: defaultAltarPos.y }
        ];

        state.SERVER_CONFIG.gameModes.altar_defense = {
            enabled: true,
            minPlayers: 1,
            maps: [11],
            width: 10000,
            height: 10000,
            altarHp: 10000,
            altarShield: 5000,
            altarPos: defaultAltarPos,
            spawnLockTime: 0,
            waveInterval: 15000,
            partyAcceptTimeout: 10000,
            exitPortals: defaultExitPortals,
            spawnPoints: defaultSpawnPoints,
            spawners: [
                { label: "Zona de Invasión Norte", enemyId: "1", count: 10, radius: 500, x: defaultAltarPos.x, y: 1094 },
                { label: "Zona de Invasión Este",  enemyId: "1", count: 10, radius: 500, x: 8633, y: defaultAltarPos.y },
                { label: "Zona de Invasión Sur",   enemyId: "1", count: 10, radius: 500, x: defaultAltarPos.x, y: 6861 },
                { label: "Zona de Invasión Oeste", enemyId: "1", count: 10, radius: 500, x: 700,  y: defaultAltarPos.y }
            ],
            waves: [
                {
                    name: "Oleada 1",
                    count: 10,
                    enemyId: "1",
                    delayMs: 5000,
                    spawnType: "staggered",
                    spawnerIndex: "random",
                    staggerDelayMs: 1000,
                    phases: [
                        {
                            name: "Fase 1",
                            enemyId: "5-B",
                            count: 12,
                            focusTarget: "altar",
                            spawnType: "together",
                            spawnerIndex: "random",
                            staggerDelayMs: 500,
                            startDelayMs: 0,
                            spawnerDistribution: { "0": 3, "1": 2, "2": 1, "3": 1, "random": 5 }
                        },
                        {
                            name: "Fase 2",
                            enemyId: "6-C",
                            count: 5,
                            focusTarget: "altar_aggro",
                            spawnType: "staggered",
                            spawnerIndex: "random",
                            staggerDelayMs: 1000,
                            startDelayMs: 0,
                            spawnerDistribution: { "random": 5 }
                        }
                    ]
                }
            ]
        };
        console.log("[SERVER] gameModes.altar_defense inicializado por defecto (altar en " + defaultAltarPos.x + "," + defaultAltarPos.y + ")");
        configDirty = true;
    }

    // Battle Pass default config
    if (!state.SERVER_CONFIG.battlePassConfig) {
        state.SERVER_CONFIG.battlePassConfig = {
            seasonName: "Temporada 1",
            maxLevel: 50,
            vipCostHubs: 50000,
            vipCostOhcu: 200,
            seasonDurationDays: 30,
            xpSources: {
                killExp: 50,
                questExp: 200,
                extractionExp: 500
            },
            levels: []
        };
        for (let lv = 1; lv <= 50; lv++) {
            state.SERVER_CONFIG.battlePassConfig.levels.push({
                level: lv,
                expRequired: 2000 + lv * 200,
                freeReward: { hubs: 1000 + lv * 100, ohcu: 0, exp: 0 },
                vipReward: lv % 5 === 0 ? { itemName: "Cofre VIP", itemAmount: 1 } : { ohcu: 10 + lv * 2 }
            });
        }
        configDirty = true;
    }

    // v500.0: Configuración del Mercado / Casa de Subastas
    if (!state.SERVER_CONFIG.marketConfig) {
        state.SERVER_CONFIG.marketConfig = {
            enabled: true,
            accessZoneId: 1,
            listingDurationHours: 48,
            expiryCheckIntervalMs: 60000,
            cacheRefreshIntervalMs: 300000,
            maxActiveListingsPerPlayer: 10,
            sellTaxPercent: 5,
            listingFeeHubs: 0,
            listingFeeOhcu: 0,
            minPriceHubs: 10,
            maxPriceHubs: 0,
            minPriceOhcu: 1,
            maxPriceOhcu: 0,
            blockedItemIds: [],
            allowSelfBuy: false
        };
        configDirty = true;
    }

    // v8.0: Inyección de Habilidades Nativas (Asegurar persistencia tras reinicio)
    if (!state.SERVER_CONFIG.skillsData) state.SERVER_CONFIG.skillsData = {};
    if (!state.SERVER_CONFIG.skillsData["FROST-TRAIL"]) {
        state.SERVER_CONFIG.skillsData["FROST-TRAIL"] = {
            "name": "FROST-TRAIL",
            "type": "Defensa",
            "cd": 15,
            "duration": 5,
            "slow_amount": 0.5, // 50 Puntos de slow
            "radius": 40,
            "canTargetOthers": false
        };
    }
    if (!state.SERVER_CONFIG.skillsData["BARRERA DE VIENTO"]) {
        state.SERVER_CONFIG.skillsData["BARRERA DE VIENTO"] = {
            "name": "BARRERA DE VIENTO",
            "type": "Defensa",
            "cd": 20000,
            "duration": 6,
            "width": 150,
            "range": 400,
            "canTargetOthers": false,
            "targetFilters": {
                "allies": false,
                "enemies": true,
                "bosses": false,
                "players": false,
                "blockProjectiles": false
            }
        };
    }
    if (!state.SERVER_CONFIG.skillsData["BALIZA DE CURACION"]) {
        state.SERVER_CONFIG.skillsData["BALIZA DE CURACION"] = {
            "name": "BALIZA DE CURACION",
            "type": "Curación",
            "cd": 18000,
            "duration": 8000,
            "pulse_interval": 1500,
            "heal_amount": 250,
            "range": 500,
            "radius": 200,
            "canTargetOthers": false,
            "targetFilters": {
                "allies": true,
                "enemies": false,
                "bosses": false,
                "players": true
            }
        };
    }
	if (!state.SERVER_CONFIG.skillsData["PROVOCACION"]) {
        state.SERVER_CONFIG.skillsData["PROVOCACION"] = {
            "name": "PROVOCACION",
            "type": "Defensa",
            "cd": 15000,
            "range": 450,
            "radius": 220,
            "taunt_duration": 4000,
            "canTargetOthers": false,
            "targetFilters": {
                "allies": false,
                "enemies": true,
                "bosses": true,
                "players": false
            }
        };
    }
    if (!state.SERVER_CONFIG.skillsData["RESURRECCIÓN"]) {
        state.SERVER_CONFIG.skillsData["RESURRECCIÓN"] = {
            "name": "RESURRECCIÓN",
            "type": "Utilidad",
            "cd": 45000,
            "revive_hp_pct": 50,
            "revive_shield_pct": 20,
            "range": 500,
            "radius": 200,
            "canTargetOthers": true,
            "targetFilters": {
                "allies": true,
                "enemies": false,
                "bosses": false,
                "players": true,
                "clan": true
            }
        };
    }
    if (!state.SERVER_CONFIG.skillsData["ESFERA DE TERROR"]) {
        state.SERVER_CONFIG.skillsData["ESFERA DE TERROR"] = {
            "name": "ESFERA DE TERROR",
            "type": "Ataque",
            "cd": 15000,
            "amount": 500,
            "range": 600,
            "radius": 150,
            "duration": 3000,
            "speed": 800,
            "canTargetOthers": false,
            "targetFilters": {
                "allies": false,
                "enemies": true,
                "bosses": true,
                "players": true,
                "clan": false
            },
            "desc": "Lanza una esfera de energía oscura que daña y aterroriza al objetivo, invirtiendo su movimiento.",
            "icon": ""
        };
    }
    if (!state.SERVER_CONFIG.skillsData["HOOKSHOT"]) {
        state.SERVER_CONFIG.skillsData["HOOKSHOT"] = {
            "name": "HOOKSHOT",
            "type": "Ataque",
            "cd": 12000,
            "amount": 300,
            "range": 600,
            "speed": 2000,
            "pull_speed": 1500,
            "duration": 2000,
            "aimType": 0,
            "canTargetOthers": true,
            "targetFilters": {
                "allies": false,
                "enemies": true,
                "bosses": true,
                "players": false,
                "clan": false,
                "blockProjectiles": false
            },
            "desc": "Dispara un gancho que viaja hacia el enemigo, dañándolo y arrastrándote hasta él.",
            "icon": ""
        };
    }

    if (configDirty) {
        await writeConfigAtomic(state.SERVER_CONFIG).catch(err => {
            console.error('[SERVER] Error al persistir migraciones iniciales en config.json:', err);
        });
    }

    console.log('\x1b[35m[SERVER]\x1b[0m Configuración maestro cargada y habilidades inyectadas.');
    if (state.SERVER_CONFIG && state.SERVER_CONFIG.hordeConfig) hordeManager.updateConfig(state.SERVER_CONFIG.hordeConfig);
    watchConfigFile();
}).catch(() => {
    Logger.warn('SERVER', 'Usando configuración por defecto (config.json no encontrado).');
    watchConfigFile();
});


// v262.100: FUNCIÓN MAESTRA DE PERSISTENCIA (Autoridad del Servidor)
const savePlayerToDB = async (socketId) => {
    const p = players[socketId];
    if (!p || !p.id) return;

    // v2.0: REGLA DE CONGELACIÓN - Si está en extracción, la DB no se toca hasta el éxito/muerte
    if (p.isExtracting) return;

    try {
        // v_fix_dead_exploit: Si el jugador muere y se desconecta, guardar en lobby (zona 1) con posición segura.
        // Previene el exploit de morir → desconectar → reconectar vivo en el mismo lugar.
        const isDyingOnDisconnect = p.isDead || (p.hp !== undefined && p.hp <= 0);
        const startZone = state.SERVER_CONFIG?.pilotConfig?.startingMapId || 1;
        const safeX = 2000;
        const safeY = 2000;

        await User.updateOne(
            { _id: p.id },
            {
                $set: {
                    "gameData.lastPos.x": isDyingOnDisconnect ? safeX : Math.floor(p.x),
                    "gameData.lastPos.y": isDyingOnDisconnect ? safeY : Math.floor(p.y),
                    "gameData.hp": Math.max(1, Math.ceil(p.hp !== undefined ? p.hp : 1)), // v_fix_dead: hp mínimo 1 en DB
                    "gameData.shield": Math.ceil(p.shield !== undefined ? p.shield : 0),
                    "gameData.zone": isDyingOnDisconnect ? startZone : (typeof p.zone === 'string' ? (p.zone.startsWith('arena_') || p.zone.startsWith('extract_') ? 1 : (isNaN(parseInt(p.zone)) ? 1 : parseInt(p.zone))) : (p.zone !== undefined ? p.zone : 1)),
                    "gameData.ammo": p.ammo,
                    "gameData.selectedAmmo": p.selectedAmmo,
                    "gameData.inventory": p.inventory,
                    "gameData.equipped": p.equipped,
                    "gameData.spheres": p.spheres,
                    "gameData.hubs": p.hubs,
                    "gameData.ohcu": p.ohcu,
                    "gameData.level": p.level,
                    "gameData.exp": p.exp,
                    "gameData.skillPoints": p.skillPoints,
                    "gameData.skillTree": p.skillTree,
                    "gameData.equippedUltimate": p.equippedUltimate || "",
                    "gameData.basicAttack": p.basicAttack || { styleId: "melee_sable", passiveId: "", modifierId: "" },
                    "gameData.hudConfig": p.hudConfig || {},
                    "gameData.hudPositions": p.hudPositions || {},
                    "gameData.hudLayouts": p.hudLayouts || [],
                    "gameData.currentShipId": p.currentShipId || 1,
                    "gameData.extraSlots": p.extraSlots || { w: 0, s: 0, e: 0 },
                    // v6.02: Campos de persistencia del estado en RAM
                    "gameData.vaultItems": p.vaultItems || [],
                    "gameData.vaultUnlockedTabs": p.vaultUnlockedTabs || 1,
                    "gameData.inventoryMaxSlots": p.inventoryMaxSlots || 30,
                    "gameData.ownedShips": p.ownedShips || [1],
                    "gameData.equippedByShip": p.equippedByShip || {},
                    "gameData.quests": p.quests || { active: [], completed: [], lastDailyReset: null, lastWeeklyReset: null },
                    "gameData.unlocks": p.unlocks || [],
                    "gameData.battlePass": p.battlePass || { level: 1, exp: 0, isVip: false, claimedFree: [], claimedVip: [] },
                    "gameData.rankingData": p.rankingData || { monsters_killed: 0, events_completed: 0 },
                    "gameData.housing": p.housing || { unlocked: false, placedObjects: [] },
                    // v500.0: Buzón del Mercado
                    "gameData.marketMailbox": p.marketMailbox || [],
                    // v800.0: Niebla de Guerra persistente
                    "gameData.exploredMaps": p.exploredMaps || {},
                    "gameData.exploredAt": p.exploredAt || {},
                    // Guía de juego / Tutorial
                    "gameData.tutorial": p.tutorial || { completed: false, skipped: false, lastStepIndex: 0, completedAt: null }
                }
            }
        );
        // console.log(`[DB-SAFE] Perfil de ${p.user} actualizado.`);
    } catch (e) {
        console.error(`Error crítico guardando a ${p.user}:`, e);
    }
};

// v262.120: AUTO-SAVE GLOBAL (Cada 5 minutos)
setInterval(async () => {
    const socketIds = Object.keys(players);
    // console.log(`[AUTO-SAVE] Iniciando guardado masivo de ${socketIds.length} pilotos...`);
    
    for (let i = 0; i < socketIds.length; i++) {
        // Distribuimos el guardado (uno cada 50ms) para no saturar el event loop
        await new Promise(resolve => setTimeout(resolve, 50));
        await savePlayerToDB(socketIds[i]);
    }
    // console.log(`[AUTO-SAVE] Guardado masivo completado.`);
}, 5 * 60 * 1000); // 5 Minutos


io.on('connection', (socket) => {
    const clientIP = socket.handshake.address;
    Logger.info('CONN', `Nueva conexión [${socket.id}] desde IP [${clientIP}]`);
    socket.dbUser = null;

    // v370.1: Auditoría de Ancho de Banda y Telemetría AAA
    socket.bytesSent     = 0;
    socket.bytesReceived = 0;
    socket.pktSent       = 0;
    socket.pktReceived   = 0;
    socket.connectTime   = Date.now();

    // Interceptar tráfico ENTRANTE a nivel de Engine.io
    // 'packet' se emite por cada paquete decodificado (PPS real)
    socket.conn.on('packet', (packet) => {
        if (packet && packet.data) {
            // v314.0: Rate Limiting de Paquetes (Anti-Flood)
            const now = Date.now();
            if (!socket.pktRateWindowStart) {
                socket.pktRateWindowStart = now;
                socket.pktRateCount = 0;
            }
            if (now - socket.pktRateWindowStart > 1000) {
                socket.pktRateWindowStart = now;
                socket.pktRateCount = 0;
            }
            socket.pktRateCount++;
            if (socket.pktRateCount > 60) {
                Logger.warn('SECURITY', `Desconectando socket [${socket.id}] por exceso de PPS (${socket.pktRateCount} > 60/s)`);
                socket.disconnect(true);
                return;
            }

            const size = typeof packet.data === 'string'
                ? Buffer.byteLength(packet.data)
                : (packet.data.byteLength || packet.data.length || 0);
            socket.bytesReceived += size;
            socket.pktReceived++;
            if (state.performance) {
                state.performance._pktIn++;
                state.performance._bytesInAcc += size;
            }
        }
    });

    // Interceptar tráfico SALIENTE a nivel de Engine.io
    // v370.1 FIX: Engine.io v4+ llama write(data, options) donde data es Buffer/string directo,
    // no un objeto { data }. Interceptamos 'packetCreate' para el conteo real de egreso.
    socket.conn.on('packetCreate', (packet) => {
        if (!packet) return;
        let size = 0;
        if (packet.data) {
            size = typeof packet.data === 'string'
                ? Buffer.byteLength(packet.data)
                : (packet.data.byteLength || packet.data.length || 0);
        } else if (typeof packet === 'string') {
            size = Buffer.byteLength(packet);
        } else if (Buffer.isBuffer(packet)) {
            size = packet.length;
        }
        socket.bytesSent += size;
        socket.pktSent++;
        if (state.performance) {
            state.performance._pktOut++;
            state.performance._bytesOutAcc += size;
        }
    });

    // REGISTRO DE USUARIO (MongoDB)
    socket.on('register', async (data) => {
        try {
            const ip = getClientIp(socket);
            const rl = checkRateLimit('register', ip, 5, 10 * 60 * 1000);
            if (!rl.allowed) {
                return socket.emit('authError', `Demasiados intentos de registro. Esperá ${rl.retryAfterSec}s.`);
            }

            const username = typeof data?.user === 'string' ? data.user.trim() : '';
            const password = typeof data?.password === 'string' ? data.password : '';
            
            if (!username || !password) {
                return socket.emit('authError', 'Usuario y contraseña requeridos.');
            }
            if (!isValidUsername(username)) {
                return socket.emit('authError', 'El usuario debe tener entre 3 y 20 caracteres (solo letras, números, guion y guion bajo).');
            }
            if (password.length < 4 || password.length > 128) {
                return socket.emit('authError', 'La contraseña debe tener entre 4 y 128 caracteres.');
            }
            const existingUser = await User.findOne({ username: username.toLowerCase() });

            if (existingUser) {
                return socket.emit('authError', 'Ese usuario ya existe.');
            }

            // ENCRIPTACIÓN DE CONTRASEÑA (v35.0)
            const hashedPassword = await bcrypt.hash(password, 10);

            const pc = state.SERVER_CONFIG?.pilotConfig || {};
            const startShip = pc.startingShipId ?? 1;

            const newUser = new User({
                username,
                password: hashedPassword
            });

            // v1.9: Aplicar configuración inicial desde Admin Panel
            newUser.gameData.hubs = pc.startingHubs ?? 0;
            newUser.gameData.ohcu = pc.startingOhcu ?? 0;
            newUser.gameData.currentShipId = startShip;
            newUser.gameData.zone = pc.startingMapId ?? 1;
            newUser.gameData.ownedShips = [startShip];
            
            // v1.9.1: Aplicar munición inicial
            if (pc.startingAmmo) {
                newUser.gameData.ammo = JSON.parse(JSON.stringify(pc.startingAmmo));
            }
            
            // Inicializar equipamiento por nave para la nave inicial
            if (!newUser.gameData.equippedByShip) newUser.gameData.equippedByShip = new Map();
            newUser.gameData.equippedByShip.set(String(startShip), { w: [], s: [], e: [], x: [] });

            await newUser.save();
            socket.emit('authSuccess', { user: username, msg: '¡Identidad blindada y grabada en la Galaxia!' });
            await handleUserLogin(socket, newUser, username);
            console.log(`Usuario registrado y logueado: ${username}`);
        } catch (e) {
            console.error("Error en registro:", e);
            socket.emit('authError', 'Error interno del servidor.');
        }
    });

    // LOGIN DE USUARIO (MongoDB)
    socket.on('login', async (data) => {
        try {
            const ip = getClientIp(socket);
            const lock = checkLoginLock(ip);
            if (lock.locked) {
                return socket.emit('authError', `Demasiados intentos fallidos. Tu IP está bloqueada por ${lock.remaining} segundos.`);
            }

            const username = typeof data?.user === 'string' ? data.user.trim() : '';
            const password = typeof data?.password === 'string' ? data.password : '';
            const incomingAdminToken = typeof data?.adminToken === 'string' ? data.adminToken.trim() : '';

            // Login administrativo con token de sesión vigente (evita reingresar contraseña al hacer F5)
            if (data?.isAdmin && incomingAdminToken && !password) {
                const tokenInfo = validateAdminHttpToken(incomingAdminToken);
                if (!tokenInfo) {
                    return socket.emit('authError', 'Sesión expirada. Ingresa tu contraseña nuevamente.');
                }
                const tokenUser = await User.findOne({ username: tokenInfo.username });
                if (!tokenUser || !isAdmin(tokenUser.username)) {
                    revokeAdminHttpToken(incomingAdminToken);
                    return socket.emit('authError', 'Sesión inválida o sin permisos de Gran Maestro.');
                }
                socket.dbUser = tokenUser;
                socket.adminHttpToken = incomingAdminToken;
                const adminConfig = await fs.readJson(CONFIG_FILE);
                Logger.success('ADMIN', `Gran Maestro ${tokenUser.username} reconectado con sesión activa.`);
                return socket.emit('loginSuccess', {
                    user: username || tokenUser.username,
                    adminHttpToken: incomingAdminToken,
                    adminConfig: adminConfig ? normalizeShipConfig(adminConfig) : adminConfig
                });
            }

            if (!username || !password) {
                registerLoginFailure(ip);
                return socket.emit('authError', 'Usuario y contraseña requeridos.');
            }

            const user = await User.findOne({ username: username.toLowerCase() });

            if (!user) {
                registerLoginFailure(ip);
                return socket.emit('authError', 'Usuario o contraseña incorrectos.');
            }

            // COMPARACIÓN CRIPTOGRÁFICA (v35.0)
            const isMatch = await bcrypt.compare(password, user.password);
            if (!isMatch) {
                registerLoginFailure(ip);
                return socket.emit('authError', 'Credenciales inválidas en la Galaxia.');
            }

            registerLoginSuccess(ip);

            // v266.210: Gestión de Login Administrativo (Sin spawn de nave)
            if (data.isAdmin) {
                Logger.debug('AUTH', `Verificando Admin: ${user.username} (Input: ${username})`);
                if (!isAdmin(user.username)) {
                    Logger.warn('SECURITY', `Denegado: ${user.username.toLowerCase()} no está en la lista de administradores.`);
                    return socket.emit('authError', 'No tienes permisos de Gran Maestro.');
                }
                socket.dbUser = user;
                const adminConfig = await fs.readJson(CONFIG_FILE);
                if (socket.adminHttpToken) revokeAdminHttpToken(socket.adminHttpToken);
                const adminHttpToken = issueAdminHttpToken(user.username);
                socket.adminHttpToken = adminHttpToken;
                Logger.success('ADMIN', `Gran Maestro ${username} conectado desde el Command Center.`);
                return socket.emit('loginSuccess', {
                    user: username,
                    adminHttpToken,
                    adminConfig: adminConfig ? normalizeShipConfig(adminConfig) : adminConfig
                });
            }

            await handleUserLogin(socket, user, username);
        } catch (e) {
            console.error("Error en login:", e);
            socket.emit('authError', 'Error interno del servidor.');
        }
    });

    // v164.10: CONSULTA DE INVENTARIO (Sincronía Godot F1 / Hangar)
    socket.on('getInventory', async () => {
        try {
            // v300.185: Búsqueda robusta. Si dbUser falla, buscamos en el estado global de jugadores
            var userId = socket.dbUser ? socket.dbUser._id : null;
            if (!userId && state.players[socket.id]) {
                userId = state.players[socket.id].dbId;
            }
            
            // console.log(`[SERVER-LOG] getInventory procesando para Socket: ${socket.id} | UserID: ${userId}`);
            
            if (!userId) {
                // console.log("[SERVER-LOG] ERROR: No se pudo identificar al usuario para este socket.");
                return;
            }

            const p = state.players[socket.id];
            const user = p ? getPlayerRAMAdapter(p) : (await User.findById(userId));
            if (user) {
                // v266.150: Sincronizar modificadores e ítems con el config actual en cada petición
                const modified = syncPlayerItems(user, state.SERVER_CONFIG);
                if (modified) {
                    user.markModified('gameData.inventory');
                    user.markModified('gameData.equippedByShip');
                    user.markModified('gameData.equipped');
                    await user.save();
                }
                socket.dbUser = user; // Re-sincronizar socket para futuras peticiones
                const { getCategorizedInventory } = require('./systems/inventoryHandlers');

                const invCount = user.gameData.inventory ? user.gameData.inventory.length : 0;
                // console.log(`[SERVER-LOG] Enviando ${invCount} items a Socket: ${socket.id}`);

                // Equipamiento compartido entre skins: sincronizar equipped -> equippedByShip[currentKey]
                const currentKey = String(user.gameData.currentShipId || 1);
                const currentEquipped = user.gameData.equipped || { w: [], s: [], e: [], x: [] };
                
                let needsSave = false;
                if (!user.gameData.extraSlots || typeof user.gameData.extraSlots !== 'object') {
                    user.gameData.extraSlots = { w: 0, s: 0, e: 0 };
                    needsSave = true;
                }
                if (!user.gameData.equippedByShip) {
                    user.gameData.equippedByShip = {};
                    needsSave = true;
                }
                
                const eByShipObj = {};
                if (user.gameData.equippedByShip instanceof Map) {
                    user.gameData.equippedByShip.forEach((v, k) => { eByShipObj[k] = v; });
                } else {
                    Object.assign(eByShipObj, user.gameData.equippedByShip);
                }

                const activeInMap = eByShipObj[currentKey];
                const activeHasItems = currentEquipped && (
                    (currentEquipped.w && currentEquipped.w.length > 0) ||
                    (currentEquipped.s && currentEquipped.s.length > 0) ||
                    (currentEquipped.e && currentEquipped.e.length > 0) ||
                    (currentEquipped.x && currentEquipped.x.length > 0)
                );
                const mapEmpty = !activeInMap || (
                    (!activeInMap.w || activeInMap.w.length === 0) &&
                    (!activeInMap.s || activeInMap.s.length === 0) &&
                    (!activeInMap.e || activeInMap.e.length === 0) &&
                    (!activeInMap.x || activeInMap.x.length === 0)
                );

                if (activeHasItems && mapEmpty) {
                    eByShipObj[currentKey] = JSON.parse(JSON.stringify(currentEquipped));
                    if (user.gameData.equippedByShip instanceof Map) user.gameData.equippedByShip.set(currentKey, eByShipObj[currentKey]);
                    else user.gameData.equippedByShip[currentKey] = eByShipObj[currentKey];
                    user.markModified('gameData.equippedByShip');
                    needsSave = true;
                } else if (!activeHasItems && !mapEmpty) {
                    user.gameData.equipped = JSON.parse(JSON.stringify(activeInMap));
                    user.markModified('gameData.equipped');
                    needsSave = true;
                }

                if (needsSave) await user.save();

                // Exponer el equipamiento compartido para todas las skins poseídas por compatibilidad
                const sharedEquipCopy = JSON.parse(JSON.stringify(user.gameData.equipped || currentEquipped));
                (user.gameData.ownedShips || [1]).forEach(sid => {
                    eByShipObj[String(sid)] = sharedEquipCopy;
                });

                socket.emit('inventoryData', {
                    player: {
                        ...JSON.parse(JSON.stringify(user.gameData)),
                        equippedByShip: eByShipObj,
                        inventoryByCategory: getCategorizedInventory(user.gameData.inventory)
                    }
                });
            }
        } catch (e) { console.error("Error en getInventory:", e); }
    });

    // GUARDAR PROGRESO (Sincronía Autoritativa con Cooldown de 30s)
    socket.on('saveProgress', async () => {
        if (!players[socket.id]) return;
        const now = Date.now();
        if (socket.lastSaveTime && (now - socket.lastSaveTime < 30000)) {
            return; // Evita spam de escrituras en la base de datos
        }
        socket.lastSaveTime = now;
        await savePlayerToDB(socket.id);
    });

    // v243.15: Helper para serializar datos de clan con roles y estados

    // v242.20: GESTIÓN DE CLANES (FLOTAS) - Modularizado en events/clanHandlers.js
    registerClanHandlers(socket, io, state);

    // Registrar manejadores del sistema de botín autoritativo
    lootManager.registerLootHandlers(socket, io, state);

    // Registrar manejadores de nodos de recursos recolectables
    resourceNodeManager.registerHandlers(socket, io);

    // v350.0: Registrar manejadores del baúl de almacenamiento personal
    registerVaultHandlers(socket, io, state);

    // v500.0: Registrar manejadores del Mercado / Casa de Subastas
    registerMarketHandlers(socket, io, state);

    // Registrar manejadores del sistema de Housing 3D
    registerHousingHandlers(socket, io, state);

    // Registrar manejadores del sistema de Misiones (v380)
    const { registerQuestHandlers } = require('./systems/questHandlers');
    registerQuestHandlers(socket, io, state);

    // Registrar manejadores del Pase de Batalla
    registerBattlePassHandlers(socket, io, state);

    // Registrar manejadores del Sistema de Clasificación (Ranking)
    registerRankingHandlers(socket, io, state);

    // v800.0: Niebla de Guerra persistente (God of War - niebla gris)
    registerFogHandlers(socket, io, state);

    // Handlers de Administración (config, purga, assets, sesiones, performance, usuarios, hordas, broadcast)
    registerAdminHandlers(socket, io, state, {
        CONFIG_FILE,
        writeConfigAtomic,
        broadcastConfigUpdate,
        syncPlayerItems,
        sendInventoryData,
        calculateFinalStats,
        normalizeShipConfig,
        hordeManager,
        resourceNodeManager
    });

    // Registro de Manejadores de Zonas (changeZone, warpToZone)
    registerZoneHandlers(socket, io, state);

    // ==========================================
    // SISTEMA DE EXTRACCIÓN (NUEVO)
    // ==========================================
    socket.on('joinExtractionMatch', async (data) => {
        const p = state.players[socket.id];
        if (!p) return;
        if (p.isDead) {
            return socket.emit('gameNotification', { msg: 'No puedes entrar a Extracción estando destruido.', type: 'error' });
        }
        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'Ya te encuentras en una partida de Extracción.', type: 'error' });
        }
        const combatLock = checkCombatLock(p);
        if (combatLock.locked) {
            return socket.emit('gameNotification', { msg: `No puedes entrar a Extracción en combate (${combatLock.remaining}s).`, type: 'error' });
        }

        const extConfig = state.SERVER_CONFIG?.gameModes?.extraction;
        if (extConfig && extConfig.enabled === false) {
            return socket.emit('gameNotification', { msg: 'El modo Extracción está desactivado actualmente.', type: 'error' });
        }

        const requestedMapId = parseInt(data?.mapId, 10);
        const allowedMaps = Array.isArray(extConfig?.maps) && extConfig.maps.length > 0
            ? extConfig.maps.map(m => parseInt(m, 10)).filter(Number.isFinite)
            : null;
        const mapId = Number.isFinite(requestedMapId) ? requestedMapId : (allowedMaps ? allowedMaps[0] : 2);

        if (allowedMaps && !allowedMaps.includes(mapId)) {
            return socket.emit('gameNotification', { msg: 'Mapa de extracción no permitido.', type: 'error' });
        }
        if (!state.SERVER_CONFIG?.mapsConfig?.[String(mapId)] && !state.SERVER_CONFIG?.mapsConfig?.[mapId]) {
            return socket.emit('gameNotification', { msg: 'Mapa de extracción inexistente.', type: 'error' });
        }

        let matchId = null;

        // Buscar una partida existente con espacio
        for (const [id, m] of extractionManager.matches) {
            if (m.baseMap === mapId && m.players.length < m.maxPlayers) {
                matchId = id;
                break;
            }
        }

        if (!matchId) {
            matchId = extractionManager.createExtractionMatch(mapId);
        }

        const result = await extractionManager.joinMatch(socket.id, matchId);
        if (!result.success) {
            socket.emit('gameNotification', { msg: result.error, type: 'error' });
        }
    });

    socket.on('ping_custom', () => {
        socket.emit('pong_custom', { serverTime: Date.now() });
    });

    // Handlers de Chat y Reportes de Bugs / Buzón de Soporte
    registerChatHandler(socket, io, state);
    registerBugReportHandlers(socket, io, state);

    // v1.2: SISTEMA DE COMBATE Y HABILIDADES - Modularizado en systems/combatHandlers.js
    registerCombatHandlers(socket, io, state);
    registerBasicAttackHandlers(socket, io, state);

    // v370.3: COMBAT METER - Reset/Request de métricas de combate
    socket.on('resetCombatMeter', () => {
        const p = players[socket.id];
        if (!p) return;
        const pUid = p.dbId || (p.id ? p.id.toString() : null);
        if (!pUid) return;
        const groupId = state.playerParty && state.playerParty[pUid] ? state.playerParty[pUid] : pUid;
        combatTracker.resetCombatGroup(groupId, state);
    });

    socket.on('requestCombatMeter', () => {
        const p = players[socket.id];
        if (!p) return;
        const pUid = p.dbId || (p.id ? p.id.toString() : null);
        if (!pUid) return;
        const groupId = state.playerParty && state.playerParty[pUid] ? state.playerParty[pUid] : pUid;
        const data = combatTracker.getGroupData(groupId, state);
        if (data) {
            const now = Date.now();
            const elapsed = (now - data.startTime) / 1000;
            const payload = { members: {}, elapsed: Math.round(elapsed * 10) / 10 };
            for (const uid in data.members) {
                const m = data.members[uid];
                payload.members[uid] = {
                    n: m.name,
                    dd: m.damageDone,
                    dt: m.damageTaken,
                    hd: m.healingDone,
                    hr: m.healingReceived
                };
            }
            socket.emit('combatMeterUpdate', payload);
        }
    });

    // ENVIAR CONFIG AL CONECTAR (desde RAM para evitar leer 727 KB del disco en cada conexión)
    if (state.SERVER_CONFIG && Object.keys(state.SERVER_CONFIG).length > 0) {
        emitConfigForSocket(socket, 'adminConfigLoaded', state.SERVER_CONFIG);
    } else {
        fs.readJson(CONFIG_FILE).then(config => {
            if (config) {
                normalizeShipConfig(config);
                emitConfigForSocket(socket, 'adminConfigLoaded', config);
            }
        }).catch(() => { /* Config por defecto en cliente */ });
    }

    // v1.3: SISTEMA DE INVENTARIO Y ECONOMÍA - Modularizado en systems/inventoryHandlers.js
    registerInventoryHandlers(socket, io, state);
    registerTradeHandlers(socket, io, state);


    // v220.81: TOGGLE PVP CONSENSUADO
    socket.on('togglePvP', async (enabled) => {
        const p = players[socket.id];
        if (!p) return;
        
        // Bloquear desactivación o cambio manual en zonas seguras o con PvP obligatorio
        const cleanZone = normalizeZone(p.zone);
        const mapCfg = state.SERVER_CONFIG?.mapsConfig?.[cleanZone];
        if (isSafeZone(cleanZone, state.SERVER_CONFIG)) {
            p.pvpEnabled = false;
            return socket.emit('gameNotification', {
                msg: 'ZONA SEGURA: El PvP está deshabilitado en este sector.',
                type: 'info'
            });
        }
        const isPvPMandatory = mapCfg?.pvpMode === 'mandatory' || mapCfg?.pvpMode === 'full_drop' || mapCfg?.pvpMode === 'partial_drop' || mapCfg?.pvpMode === 'inferno';
        if (isPvPMandatory) {
            return socket.emit('gameNotification', { 
                msg: `¡MODO COMBATE OBLIGATORIO! No puedes cambiar el modo de combate en este sector.`, 
                type: "error" 
            });
        }
        
        // v3.1: Bloquear cambios manuales de PvP dentro de la Raid de Extracción
        if (p.isExtracting) {
            return socket.emit('gameNotification', { 
                msg: `¡MODO EXTRACCIÓN! No puedes cambiar el modo de combate dentro de la Raid.`, 
                type: "error" 
            });
        }
        
        // v222.45: ANTI-COMBAT-LOG / COOLDOWN DE COMBATE (Cualquier cambio de modo de combate)
        const now = Date.now();
        const timeSincePvp = now - (p.lastPvpCombatTime || 0);
        
        // v400.30: Cooldown dinámico configurado por mapa desde el Admin Dash (por defecto 30000ms)
        const cooldownMs = mapCfg && mapCfg.pvpToggleCooldown !== undefined ? mapCfg.pvpToggleCooldown : 30000;
        
        if (timeSincePvp < cooldownMs) {
            const remaining = Math.ceil((cooldownMs - timeSincePvp) / 1000);
            return socket.emit('gameNotification', { 
                msg: `¡COMBATE RECIENTE! Espera ${remaining}s para cambiar tu modo de combate.`, 
                type: "error" 
            });
        }

        p.pvpEnabled = !!enabled;
        
        // v220.97: PERSISTENCIA EN DB
        if (socket.dbUser) {
            try {
                const user = getPlayerRAMAdapter(p);
                if (user) {
                    user.gameData.pvpEnabled = !!enabled;
                    await user.save();
                }
            } catch (e) { console.error("[PVP-SAVE] Error:", e); }
        }
        
        // v2.4: Notificar a la zona con TODOS los datos de presentación del jugador.
        // Si playerUpdated solo lleva { id, pvpEnabled }, el cliente Godot re-instancia la nave
        // con valores por defecto (ship Tier 1, "Unknown") porque no tiene currentShipId ni username.
        const pvpUpdatePayload = {
            id:             socket.id,
            pvpEnabled:     p.pvpEnabled,
            // Campos de presentación — sin estos el cliente muestra nave Tier 1 y "Unknown"
            user:           p.user || 'Unknown',
            username:       p.user || 'Unknown',
            x:              Math.round(p.x),
            y:              Math.round(p.y),
            rotation:       Math.round((p.rotation || 0) * 100) / 100,
            hp:             Math.ceil(p.hp || 0),
            shield:         Math.ceil(p.shield || 0),
            sh:             Math.ceil(p.shield || 0),
            maxHp:          p.maxHp || 0,
            maxShield:      p.maxShield || 0,
            zone:           p.zone,
            clanTag:        p.clanTag || '',
            currentShipId:  p.currentShipId || 1,
            speed:          p.speed || 300,
            isInvisible:    !!p.isInvisible,
            isInvulnerable: !!p.isInvulnerable,
            isDead:         !!p.isDead,
            spheres:        p.spheres || []
        };
        io.to(`zone_${p.zone}`).emit('playerUpdated', pvpUpdatePayload);
        console.log(`[PVP] Piloto ${p.user} modo: ${enabled ? 'ACTIVO' : 'SEGURO'}`);
    });

    socket.on('latencyUpdate', (ms) => {
        if (players[socket.id]) {
            const num = Number(ms);
            if (Number.isFinite(num)) {
                players[socket.id].latency = Math.max(0, Math.min(60000, Math.round(num)));
            }
        }
    });

    // v2.2: EVENTOS DE MATCHMAKING DE EXTRACCIÓN
    socket.on('joinExtractionQueue', () => {
        extractionManager.addToQueue(socket.id);
    });

    socket.on('leaveExtractionQueue', () => {
        extractionManager.leaveQueue(socket.id);
    });

    // Eventos de Arenas PvP
    socket.on('joinArenaQueue', () => {
        arenaManager.joinQueue(socket.id);
    });

    socket.on('leaveArenaQueue', () => {
        arenaManager.leaveQueue(socket.id);
    });

    socket.on('arenaHit', (data) => {
        arenaManager.handleArenaHit(socket.id, data);
    });

    // El cambio de nave (switchShip) está modularizado arriba.

    // Registro de Manejadores de Movimiento y Respawn (playerMovement, playerRespawn)
    registerMovementHandlers(socket, io, state);

    // SISTEMA DE TALENTOS Y HABILIDADES (Modularizado)
    registerSkillHandlers(socket, io, state);

    // SISTEMA DE DUNGEONS BLINDADAS (Instancias Privadas)
    socket.on('enterDungeon', () => {
        if (!socket.dbUser || !players[socket.id]) return;
        const myUid = socket.dbUser._id.toString();
        const p = players[socket.id];

        if (p.isDead) {
            return socket.emit('gameNotification', { msg: 'No puedes entrar a una Dungeon estando destruido.', type: 'error' });
        }
        if (p.isExtracting) {
            return socket.emit('gameNotification', { msg: 'No puedes entrar a una Dungeon durante Extracción.', type: 'error' });
        }
        const combatLock = checkCombatLock(p);
        if (combatLock.locked) {
            return socket.emit('gameNotification', { msg: `No puedes entrar a una Dungeon en combate (${combatLock.remaining}s).`, type: 'error' });
        }
        const now = Date.now();
        if (!p.isAdmin && p._lastDungeonEnterAt && (now - p._lastDungeonEnterAt) < 15000) {
            const rem = Math.ceil((15000 - (now - p._lastDungeonEnterAt)) / 1000);
            return socket.emit('gameNotification', { msg: `Espera ${rem}s antes de abrir otra Dungeon.`, type: 'warn' });
        }
        p._lastDungeonEnterAt = now;

        // Crear un ID de zona única para la Dungeon
        const dungeonZoneId = `dungeon_${Date.now()}_${Math.floor(Math.random() * 1000)}`;

        // Chequear si el jugador está en Party
        const partyId = playerParty[myUid];
        let playersToMove = [socket]; // Solo él por defecto

        if (partyId && parties[partyId]) {
            // Mover a todos los miembros de la party que estén online, vivos, fuera de combate/extracción y en la misma zona actual
            playersToMove = parties[partyId].members
                .map(uid => [...io.sockets.sockets.values()].find(s => s.dbUser && s.dbUser._id.toString() === uid))
                .filter(s => s && players[s.id] && players[s.id].zone === p.zone && !players[s.id].isDead && !players[s.id].isExtracting && !checkCombatLock(players[s.id]).locked);
        }

        // Spawnear al Boss en la instancia Privada (Center at 1000,1000 for 2000x2000 room)
        aiManager.serverSpawnEnemy(dungeonZoneId, 6, 1000, 1000);

        // Teletransportar a los elegidos a la Dungeon
        playersToMove.forEach(s => {
            const memP = players[s.id];
            const oldZone = memP.zone;

            if (state.playersByZone[oldZone] && state.playersByZone[oldZone][s.id]) {
                delete state.playersByZone[oldZone][s.id];
            }
            if (!state.playersByZone[dungeonZoneId]) {
                state.playersByZone[dungeonZoneId] = {};
            }
            state.playersByZone[dungeonZoneId][s.id] = memP;

            s.leave(`zone_${oldZone}`);
            s.join(`zone_${dungeonZoneId}`);
            memP.zone = dungeonZoneId;
            memP.x = 500; // Aparecen un poco alejados del centro (Boss)
            memP.y = 1000;

            s.to(`zone_${oldZone}`).emit('playerDisconnected', s.id);
            const cleanDungeonP = getCleanPlayerData(memP, s.id);
            if (cleanDungeonP) s.to(`zone_${dungeonZoneId}`).emit('newPlayer', cleanDungeonP);

            // Forzar actualización total al cliente
            s.emit('changeZoneDone', dungeonZoneId); // Opcional, por si el cliente lo necesita

            // Mandarle el estado de los enemigos (El Boss que acabamos de spawnear)
            const zoneEnemies = {};
            Object.keys(enemies).forEach(id => {
                if (enemies[id].zone === dungeonZoneId) {
                    const cleanData = getCleanEnemyData(enemies[id], id);
                    if (cleanData) zoneEnemies[id] = cleanData;
                }
            });
            s.emit('currentEnemies', zoneEnemies);

            // Mandar confirmación de entrada mediante chat o notificación
            s.emit('gameNotification', { msg: 'Ingresando a Dungeon Privada...', type: 'alert' });
        });

        Logger.info('DUNGEON', `Party teleportada a instancia: ${dungeonZoneId} con ${playersToMove.length} miembros.`);
    });
    
    socket.on('adminLogout', () => {
        if (socket.adminHttpToken) {
            revokeAdminHttpToken(socket.adminHttpToken);
            socket.adminHttpToken = null;
        }
    });

    socket.on('disconnect', async () => {
        // No revocamos socket.adminHttpToken al desconectar para permitir recarga (F5)
        // sin reingresar la contraseña. El token expira por TTL (12h) o con adminLogout.
        // Cancelar trade activo si existía para no dejar trabado al otro jugador
        if (typeof cancelPlayerTrade === 'function') {
            cancelPlayerTrade(socket.id, io, state, 'EL OTRO PILOTO SE DESCONECTÓ');
        }
        // Limpiar colas y partidas activas en Arena y Extracción
        if (typeof arenaManager.handlePlayerDisconnect === 'function') {
            arenaManager.handlePlayerDisconnect(socket.id);
        } else {
            arenaManager.leaveQueue(socket.id);
        }
        if (typeof extractionManager.handlePlayerDisconnect === 'function') {
            extractionManager.handlePlayerDisconnect(socket.id);
        } else {
            extractionManager.leaveQueue(socket.id);
        }

        const p = players[socket.id];
        if (p) {
            Logger.info('CONN', `Conexión perdida con [${p.user}] - ID: ${socket.id}`);
            
            // v303.0: Finalizar Auditoría de Sesión
            if (socket.currentSessionId) {
                try {
                    const logoutTime = new Date();
                    const session = await Session.findById(socket.currentSessionId);
                    if (session) {
                        const diffMs = logoutTime - session.loginAt;
                        session.logoutAt = logoutTime;
                        session.durationMinutes = Math.floor(diffMs / 60000);
                        let zoneNum = 1;
                        if (p.zone !== undefined) {
                            if (typeof p.zone === 'string' && p.zone.startsWith('extract_')) {
                                const parts = p.zone.split('_');
                                zoneNum = parseInt(parts[1]) || 1;
                            } else {
                                zoneNum = parseInt(p.zone) || 1;
                            }
                        }
                        session.zoneAtLogout = zoneNum;
                        session.levelAtLogout = p.level || 1;
                        await session.save();
                    }
                } catch (e) { Logger.error('SESSION', `Error al cerrar sesión: ${e.message}`); }
            }

            // Avisar a su clan que se fue
            if (p.clanId) {
                io.to(`clan_${p.clanId}`).emit('clanMemberStatus', { user: p.user, online: false });
            }
            
            // Cancelar invitaciones pendientes de Defensa del Altar que involucren a este piloto
            if (p.id && altarDefenseInvites.size > 0) {
                for (const [partyId, invite] of altarDefenseInvites.entries()) {
                    if (invite && Array.isArray(invite.membersList) && invite.membersList.includes(p.id)) {
                        cancelAltarDefenseInvite(partyId, `Inscripción cancelada: ${(p.user || 'Un piloto').toUpperCase()} se desconectó.`);
                    }
                }
            }

            // Limpiar timers colgados del jugador para evitar memory leaks / callbacks huérfanos
            if (p.pendingCastTimeout) { try { clearTimeout(p.pendingCastTimeout); } catch {} p.pendingCastTimeout = null; }
            if (p._hookPullTimer) { try { clearTimeout(p._hookPullTimer); } catch {} p._hookPullTimer = null; }
            if (p._reflectTimeout) { try { clearTimeout(p._reflectTimeout); } catch {} p._reflectTimeout = null; }
            if (p._stealthTimeout) { try { clearTimeout(p._stealthTimeout); } catch {} p._stealthTimeout = null; }

            if (state.playersByZone[p.zone] && state.playersByZone[p.zone][socket.id]) {
                delete state.playersByZone[p.zone][socket.id];
                // Eliminar clave vacía de zonas dinámicas para evitar crecimiento infinito
                if (Object.keys(state.playersByZone[p.zone]).length === 0) {
                    delete state.playersByZone[p.zone];
                }
            }
            if (state.grid) state.grid.remove(p, 'player');
            await savePlayerToDB(socket.id);
            socket.broadcast.emit('playerDisconnected', socket.id);
            if (p.dbId && state.playersByDbId && state.playersByDbId[p.dbId] === p) {
                delete state.playersByDbId[p.dbId];
            }
            delete players[socket.id];
            
            // Anti-multilogin race fix: solo borrar activeSessions si este socket sigue siendo el dueño actual
            if (p.user && activeSessions.get(p.user.toLowerCase()) === socket.id) {
                activeSessions.delete(p.user.toLowerCase());
            }
            io.emit('onlineCount', Object.keys(players).length);
            // v138.10: No borrar de la party al desconectar (F5 Persistence)
            const uid = socket.dbUser ? socket.dbUser._id.toString() : null;
            if (uid && playerParty[uid]) {
                const pid = playerParty[uid];
                if (parties[pid]) {
                    // Solo avisar a los miembros online de esta party (no broadcast global)
                    const memberSet = new Set(parties[pid].members.map(String));
                    Object.keys(players).forEach(sid => {
                        const pl = players[sid];
                        if (pl && pl.dbId && memberSet.has(String(pl.dbId))) {
                            io.to(sid).emit('chatMessage', { sender: 'SYSTEM', msg: `${p.user.toUpperCase()} OFFLINE.`, channel: 'team', senderId: 'server' });
                        }
                    });

                    // Programar remoción definitiva después de 5 minutos (300000 ms)
                    if (partyTimeouts[uid]) clearTimeout(partyTimeouts[uid]);
                    partyTimeouts[uid] = setTimeout(() => {
                        try {
                            if (parties[pid] && playerParty[uid]) {
                                // Remover del grupo si sigue desconectado
                                const name = p.user.toUpperCase();
                                parties[pid].members = parties[pid].members.filter(m => m !== uid);
                                parties[pid].names = parties[pid].names.filter(n => n !== name);
                                
                                if (parties[pid].members.length <= 1) {
                                    const remaining = parties[pid].members.slice();
                                    remaining.forEach(m => {
                                        delete playerParty[m];
                                        const sid = Object.keys(players).find(s => players[s].dbId === m);
                                        if (sid) io.to(sid).emit('partyUpdate', null);
                                    });
                                    delete parties[pid];
                                } else {
                                    // Solo avisar a los miembros online de esta party
                                    const memberSet = new Set(parties[pid].members.map(String));
                                    Object.keys(players).forEach(sid => {
                                        const pl = players[sid];
                                        if (pl && pl.dbId && memberSet.has(String(pl.dbId))) {
                                            io.to(sid).emit('partyUpdate', parties[pid]);
                                        }
                                    });
                                }
                                delete playerParty[uid];
                                Logger.info('PARTY', `Piloto ${p.user} removido del grupo por inactividad de reconexión.`);
                            }
                            delete partyTimeouts[uid];
                        } catch (err) {
                            Logger.error('PARTY', `Error en timeout de party para ${uid}: ${err.message}`);
                        }
                    }, 5 * 60 * 1000); // 5 Minutos
                }
            }
        }
    });

    socket.on('saveHudLayout', async (data) => {
        if (!players[socket.id] || !data || typeof data !== 'object') return;
        const p = players[socket.id];
        const rl = checkRateLimit('hud_save', p.id || socket.id, 20, 60 * 1000);
        if (!rl.allowed) return;
        const targetId = p.id || (socket.dbUser ? socket.dbUser._id : null);

        // v266.130: Guardado en slot específico
        if (data.slotIndex !== undefined) {
            const slotIdx = Number(data.slotIndex);
            if (!Number.isInteger(slotIdx) || slotIdx < 0 || slotIdx >= 4) return;
            if (data.positions !== undefined && !isPlainObjectWithinLimit(data.positions, 32768)) return;
            if (!p.hudLayouts) p.hudLayouts = [];
            
            // Asegurar que los slots previos existan
            while (p.hudLayouts.length <= slotIdx) {
                p.hudLayouts.push({
                    name: `Layout ${p.hudLayouts.length + 1}`,
                    positions: {}
                });
            }
            
            const slot = p.hudLayouts[slotIdx];
            if (typeof data.name === 'string' && data.name.trim()) {
                slot.name = data.name.trim().substring(0, 32);
            }
            if (data.positions) slot.positions = data.positions;
            
            // Sincronizar el layout activo para persistencia global
            p.hudPositions = data.positions || p.hudPositions;
            
            Logger.debug('HUD', `Guardado Slot ${slotIdx} para ${p.user}`);

            if (targetId) {
                try {
                    const updateObj = {
                        "gameData.hudLayouts": p.hudLayouts,
                        "gameData.hudPositions": p.hudPositions
                    };
                    await User.updateOne({ _id: targetId }, { $set: updateObj });
                    Logger.debug('HUD-SLOT', `Persistencia exitosa en DB para slot ${slotIdx}`);
                } catch (e) { Logger.error('HUD-SAVE', e.message); }
            }
            return;
        }

        if (data.config !== undefined && !isPlainObjectWithinLimit(data.config, 32768)) return;
        if (data.positions !== undefined && !isPlainObjectWithinLimit(data.positions, 32768)) return;
        if (data.config !== undefined) p.hudConfig = data.config;
        if (data.positions !== undefined) p.hudPositions = data.positions;
        Logger.debug('HUD', `Config global recibida de ${p.user}`);
        
        if (targetId) {
            try {
                const updateObj = {};
                if (data.config !== undefined) updateObj["gameData.hudConfig"] = data.config;
                if (data.positions !== undefined) updateObj["gameData.hudPositions"] = data.positions;
                
                if (Object.keys(updateObj).length > 0) {
                    await User.updateOne({ _id: targetId }, { $set: updateObj });
                    Logger.debug('HUD', `Config global persistida en DB para ${p.user}`);
                }
            } catch (e) {
                Logger.error('HUD-SAVE', e.message);
            }
        }
    });

    socket.on('tutorialUpdate', async (data) => {
        const p = players[socket.id];
        if (!p) return;
        const action = String(data?.action || 'advance');
        const stepIdx = Math.max(0, parseInt(data?.stepIndex || 0) || 0);
        if (!p.tutorial) {
            p.tutorial = { completed: false, skipped: false, lastStepIndex: 0, completedAt: null };
        }
        p.tutorial.lastStepIndex = stepIdx;
        if (action === 'complete') {
            p.tutorial.completed = true;
            p.tutorial.skipped = false;
            p.tutorial.completedAt = new Date();
        } else if (action === 'skip') {
            p.tutorial.completed = true;
            p.tutorial.skipped = true;
            p.tutorial.completedAt = new Date();
        } else if (action === 'reset') {
            p.tutorial.completed = false;
            p.tutorial.skipped = false;
            p.tutorial.lastStepIndex = 0;
            p.tutorial.completedAt = null;
        }
        const targetId = p.id || (socket.dbUser ? socket.dbUser._id : null);
        if (targetId) {
            try {
                await User.updateOne({ _id: targetId }, { $set: { 'gameData.tutorial': p.tutorial } });
            } catch (e) {
                Logger.error('TUTORIAL-SAVE', e.message);
            }
        }
        socket.emit('tutorialStateUpdated', p.tutorial);
    });

    socket.on('saveHUD', async (data) => {
        if (!players[socket.id] || !data || typeof data !== 'object') return;
        const p = players[socket.id];
        const safeHudId = sanitizeSafeKey(data.id, 64);
        if (!safeHudId) return;
        if (!isPlainObjectWithinLimit(data.pos, 4096)) return;
        const rl = checkRateLimit('hud_save_pos', p.id || socket.id, 30, 60 * 1000);
        if (!rl.allowed) return;

        const targetId = p.id || (socket.dbUser ? socket.dbUser._id : null);
        if (targetId) {
            try {
                if (!p.hudPositions || typeof p.hudPositions !== 'object') p.hudPositions = {};
                p.hudPositions[safeHudId] = data.pos;

                // v189.96: PERSISTENCIA INSTANTÁNEA (DB Atlas Write) con clave sanitizada
                const updatePath = `gameData.hudPositions.${safeHudId}`;
                await User.updateOne(
                    { _id: targetId },
                    { $set: { [updatePath]: data.pos } }
                );

                Logger.debug('HUD-DB', `Registro guardado: ${safeHudId} para ${p.user}`);
            } catch (e) { Logger.error('HUD-PERSIST', e.message); }
        }
    });

    // SISTEMA DE PARTIES (GRUPOS) (Modularizado)
    registerPartyHandlers(socket, io, state);

    // ==========================================
    // SISTEMA DE DEFENSA DEL ALTAR
    // ==========================================
    
    function cancelAltarDefenseInvite(partyId, reason) {
        const invite = altarDefenseInvites.get(partyId);
        if (invite) {
            if (invite.timeoutTimer) clearTimeout(invite.timeoutTimer);
            invite.membersList.forEach(mUid => {
                const targetSocketId = Object.keys(players).find(sid => players[sid].id === mUid);
                if (targetSocketId) {
                    io.to(targetSocketId).emit('altarDefenseCancelled', { reason: reason });
                }
            });
            altarDefenseInvites.delete(partyId);
        }
    }

    async function warpPartyToAltarDefense(membersList) {
        try {
            const altarDefenseConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.gameModes && state.SERVER_CONFIG.gameModes.altar_defense;
            const targetZoneId = (altarDefenseConfig && altarDefenseConfig.maps && altarDefenseConfig.maps[0]) ? parseInt(altarDefenseConfig.maps[0]) : 11;

            // Iniciar la partida en el AltarDefenseManager de forma autoritativa
            altarDefenseManager.startMatch(targetZoneId, membersList);

            // v770.10: Obtener spawnPoints con fallback seguro basado en altarPos real (NO hardcodear 5000,5000)
            const altarPos = (altarDefenseConfig && altarDefenseConfig.altarPos) 
                ? altarDefenseConfig.altarPos 
                : { x: 4793, y: 3943 };
            let spawnPoints;
            if (altarDefenseConfig && altarDefenseConfig.spawnPoints && altarDefenseConfig.spawnPoints.length > 0) {
                spawnPoints = altarDefenseConfig.spawnPoints;
            } else {
                // Fallback: spawns a 1200px del altar en las 4 direcciones cardinales
                const safeDist = 1200;
                spawnPoints = [
                    { x: altarPos.x, y: altarPos.y - safeDist },
                    { x: altarPos.x, y: altarPos.y + safeDist },
                    { x: altarPos.x + safeDist, y: altarPos.y },
                    { x: altarPos.x - safeDist, y: altarPos.y }
                ];
            }

            let spawnIdx = 0;
            for (const mUid of membersList) {
                const targetSocket = [...io.sockets.sockets.values()].find(s => {
                    const p = players[s.id];
                    return p && p.id === mUid;
                });
                if (targetSocket) {
                    targetSocket.emit('altarDefenseSuccess', {});

                    const p = players[targetSocket.id];
                    if (p) {
                        const oldZone = p.zone;
                        const spawn = spawnPoints[spawnIdx % spawnPoints.length];
                        const rawX = spawn ? parseInt(spawn.x) : altarPos.x;
                        const rawY = spawn ? parseInt(spawn.y) : altarPos.y - 1200;
                        // v770.10: Radio de búsqueda más grande (600px vs 350px) para evitar quedar atrapado en paredes
                        const validSpawn = spawnValidator.findValidSpawnPosition(rawX, rawY, 600, targetZoneId, state, { maxAttempts: 50 });
                        const targetX = validSpawn ? Math.round(validSpawn.x) : rawX;
                        const targetY = validSpawn ? Math.round(validSpawn.y) : rawY;
                        console.log(`[ALTAR WARP] Jugador ${p.user} spawn en [${targetX}, ${targetY}] (raw: [${rawX}, ${rawY}], valid: ${!!validSpawn})`);
                        spawnIdx++;

                        if (Number(oldZone) !== Number(targetZoneId)) {
                            await User.updateOne({ _id: p.id }, { $set: { "gameData.zone": targetZoneId } });

                            targetSocket.leave(`zone_${oldZone}`);
                            targetSocket.join(`zone_${targetZoneId}`);

                            // Update playersByZone index
                            if (state.playersByZone[oldZone] && state.playersByZone[oldZone][targetSocket.id]) {
                                delete state.playersByZone[oldZone][targetSocket.id];
                            }
                            if (!state.playersByZone[targetZoneId]) {
                                state.playersByZone[targetZoneId] = {};
                            }
                            state.playersByZone[targetZoneId][targetSocket.id] = p;

                            p.zone = targetZoneId;
                            p.x = targetX;
                            p.y = targetY;
                            p.authorizedTeleport = { x: targetX, y: targetY, zone: targetZoneId, timestamp: Date.now() };
                            p.justBlinked = true; // v770.8: bypass anti-speedhack en el primer movimiento tras warp
                            p.lastMoveTime = Date.now();

                            targetSocket.emit('changeZoneDone', { zoneId: targetZoneId, x: targetX, y: targetY });
                            targetSocket.to(`zone_${oldZone}`).emit('playerDisconnected', targetSocket.id);

                            const currentPlayersInZone = {};
                            Object.keys(players).forEach(pId => {
                                const otherP = players[pId];
                                if (normalizeZone(otherP.zone) === normalizeZone(targetZoneId) && pId !== targetSocket.id) {
                                    currentPlayersInZone[pId] = {
                                        id: pId,
                                        user: otherP.user,
                                        x: otherP.x,
                                        y: otherP.y,
                                        hp: otherP.hp,
                                        maxHp: otherP.maxHp,
                                        sh: otherP.sh || otherP.shield,
                                        maxSh: otherP.maxSh || otherP.maxShield,
                                        zone: otherP.zone,
                                        spheres: otherP.spheres || [],
                                        clanTag: otherP.clanTag || ""
                                    };
                                }
                            });

                            const zoneEnemies = {};
                            Object.keys(enemies).forEach(id => {
                                const e = enemies[id];
                                if (normalizeZone(e.zone) === normalizeZone(targetZoneId)) {
                                    zoneEnemies[id] = {
                                        id: id,
                                        type: e.type,
                                        x: e.x,
                                        y: e.y,
                                        hp: e.hp,
                                        maxHp: e.maxHp,
                                        sh: e.sh || e.shield
                                    };
                                }
                            });

                            setTimeout(() => {
                                if (targetSocket.connected) {
                                    targetSocket.emit('currentPlayers', currentPlayersInZone);
                                    targetSocket.emit('currentEnemies', zoneEnemies);
                                }
                            }, 400);

                            targetSocket.to(`zone_${targetZoneId}`).emit('newPlayer', {
                                id: targetSocket.id,
                                user: p.user,
                                x: p.x,
                                y: p.y,
                                hp: p.hp,
                                maxHp: p.maxHp,
                                sh: p.sh || p.shield,
                                maxSh: p.maxSh || p.maxShield,
                                zone: p.zone,
                                spheres: p.spheres || [],
                                clanTag: p.clanTag || ""
                            });
                        }
                    }
                }
            }
        } catch (err) {
            console.error("Error warpeando party a Defensa del Altar:", err);
        }
    }

    socket.on('registerAltarDefenseParty', () => {
        try {
            if (!socket.dbUser || !players[socket.id]) return;
            const myUid = socket.dbUser._id.toString();

            // v770.0 FIX: Chequear si el evento está habilitado
            const adCfgCheck = state.SERVER_CONFIG && state.SERVER_CONFIG.gameModes && state.SERVER_CONFIG.gameModes.altar_defense;
            if (!adCfgCheck || adCfgCheck.enabled === false) {
                return socket.emit('gameNotification', { msg: 'EL EVENTO DEFENSA DEL ALTAR ESTÁ DESACTIVADO', type: 'error' });
            }

            const timeoutMs = (adCfgCheck && adCfgCheck.partyAcceptTimeout) ? parseInt(adCfgCheck.partyAcceptTimeout) : 10000;
            const minPlayers = (adCfgCheck && adCfgCheck.minPlayers !== undefined) 
                ? parseInt(adCfgCheck.minPlayers) 
                : 2;

            const partyId = playerParty[myUid];
            const isInParty = !!(partyId && parties[partyId]);

            // v770.0 FIX: Permitir entrada solo si minPlayers <=1 (sin party), si minPlayers >=2 exigir party
            if (!isInParty) {
                if (minPlayers <= 1) {
                    // Entrada en solitario permitida por configuración
                    return warpPartyToAltarDefense([myUid]);
                }
                return socket.emit('gameNotification', { msg: 'DEBES ESTAR EN UN GRUPO PARA REGISTRARTE', type: 'error' });
            }

            // Validar que sea el líder
            if (partyId !== myUid) {
                return socket.emit('gameNotification', { msg: 'SOLO EL LÍDER DEL GRUPO PUEDE INSCRIBIR AL GRUPO', type: 'error' });
            }

            const party = parties[partyId];
            
            // Limpiar cualquier invitación previa pendiente para esta party
            if (altarDefenseInvites.has(partyId)) {
                const prev = altarDefenseInvites.get(partyId);
                if (prev.timeoutTimer) clearTimeout(prev.timeoutTimer);
                altarDefenseInvites.delete(partyId);
            }

            if (party.members.length < minPlayers) {
                return socket.emit('gameNotification', { msg: `SE REQUIEREN AL MENOS ${minPlayers} MIEMBROS EN EL GRUPO PARA ESTE EVENTO`, type: 'error' });
            }

            if (party.members.length <= 1) {
                // Éxito directo si solo está el líder (warpearlo directo) - cubre minPlayers=1 con party de 1
                return warpPartyToAltarDefense([myUid]);
            }

            // Crear invitación en memoria
            const inviteState = {
                partyId: partyId,
                leaderId: myUid,
                leaderName: socket.dbUser.username.toUpperCase(),
                acceptedMembers: new Set([myUid]),
                totalMembers: party.members.length,
                membersList: [...party.members],
                timeoutTimer: setTimeout(() => {
                    cancelAltarDefenseInvite(partyId, "Tiempo de espera agotado.");
                }, timeoutMs)
            };

            altarDefenseInvites.set(partyId, inviteState);

            // Notificar a todos los miembros de la party (excepto el líder)
            party.members.forEach(mUid => {
                if (mUid !== myUid) {
                    const targetSocketId = Object.keys(players).find(sid => players[sid].id === mUid);
                    if (targetSocketId) {
                        io.to(targetSocketId).emit('altarDefenseInvitation', {
                            timeoutMs: timeoutMs,
                            leaderName: socket.dbUser.username.toUpperCase()
                        });
                    }
                }
            });

            socket.emit('gameNotification', { msg: 'INVITACIONES ENVIADAS AL GRUPO', type: 'info' });

        } catch (e) {
            console.error("Error en registerAltarDefenseParty:", e);
        }
    });

    socket.on('leaveAltarDefenseQueue', () => {
        try {
            if (!socket.dbUser) return;
            const myUid = socket.dbUser._id.toString();
            const partyId = playerParty[myUid];
            // Solo el líder puede cancelar la inscripción del grupo
            if (partyId && altarDefenseInvites.has(partyId)) {
                if (partyId === myUid) {
                    cancelAltarDefenseInvite(partyId, "Inscripción cancelada por el líder.");
                }
            }
            socket.emit('gameNotification', { msg: 'INSCRIPCIÓN CANCELADA', type: 'info' });
        } catch (e) {
            console.error("Error en leaveAltarDefenseQueue:", e);
        }
    });

    socket.on('acceptAltarDefenseInvite', () => {
        try {
            if (!socket.dbUser) return;
            const myUid = socket.dbUser._id.toString();
            const partyId = playerParty[myUid];

            if (!partyId) return;
            const invite = altarDefenseInvites.get(partyId);
            if (!invite || !invite.membersList.includes(myUid)) return;

            invite.acceptedMembers.add(myUid);

            if (invite.acceptedMembers.size === invite.totalMembers) {
                if (invite.timeoutTimer) clearTimeout(invite.timeoutTimer);
                
                // Teletransportar a todo el grupo al evento
                warpPartyToAltarDefense(invite.membersList);

                altarDefenseInvites.delete(partyId);
            }
        } catch (e) {
            console.error("Error en acceptAltarDefenseInvite:", e);
        }
    });

    socket.on('rejectAltarDefenseInvite', () => {
        try {
            if (!socket.dbUser) return;
            const myUid = socket.dbUser._id.toString();
            const partyId = playerParty[myUid];

            if (!partyId) return;
            const invite = altarDefenseInvites.get(partyId);
            if (!invite) return;

            cancelAltarDefenseInvite(partyId, `Inscripción rechazada por ${socket.dbUser.username.toUpperCase()}`);
        } catch (e) {
            console.error("Error en rejectAltarDefenseInvite:", e);
        }
    });
});

// v1.6: Helpers de Sistema
const os = require('os');
function getLocalIP() {
    const interfaces = os.networkInterfaces();
    for (const name of Object.keys(interfaces)) {
        for (const iface of interfaces[name]) {
            if (iface.family === 'IPv4' && !iface.internal) return iface.address;
        }
    }
    return 'localhost';
}

function startServer() {
    bugReports.init(); // v1.0: Cargar reportes de bugs persistidos
    http.listen(PORT, '0.0.0.0', () => {
        const ip = getLocalIP();
        Logger.system(`+----------------------------------------------+`);
        Logger.system(`|  DESCON v6 - SERVIDOR MULTIPLAYER ACTIVO     |`);
        Logger.system(`|  IP: http://${ip}:${PORT}                    |`);
        Logger.system(`+----------------------------------------------+`);
    });
}

// ==========================================
// MANEJO GLOBAL DE ERRORES Y APAGADO LIMPIO
// ==========================================
registerProcessLifecycle({
    io,
    mongoose,
    players,
    savePlayerToDB,
    getConfigWriteQueue: () => configWriteQueue
});
// v904.1: Nodemon Watcher Trigger Line - Fix startDelay=0 and activationMode.

