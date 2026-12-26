require('dotenv').config(); // v6.01 - Auto-trigger reload
const express = require('express');
const app = express();
const http = require('http').createServer(app);
const cors = require('cors');
app.use(cors());
// Headers básicos de seguridad HTTP (compatibles con COOP/COEP de Godot Web)
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('X-DNS-Prefetch-Control', 'off');
    next();
});
const io = require('socket.io')(http, {
    cors: {
        origin: "*",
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
const { getChatConfig, checkChatAntiSpam } = require('./utils/chatUtils');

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
const { registerTradeHandlers, sendTradeInvite, cancelPlayerTrade } = require('./systems/tradeHandlers');
const { registerZoneHandlers } = require('./handlers/zoneHandler');
const { registerMovementHandlers } = require('./handlers/movementHandler');
const { registerVaultHandlers } = require('./systems/vaultHandlers');
const { registerPartyHandlers, registerPartyInvite } = require('./handlers/partyHandlers');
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

const DEFAULT_TUTORIAL_STEPS = [
    {
        id: 'welcome',
        title: 'Bienvenida al Sector',
        hidden: false,
        trigger: 'on_login',
        dialogue: '¡Hola, piloto! Soy K.O.B.I., tu asistente orbital. Te voy a explicar paso a paso todos los sistemas de tu nave para que domines la galaxia.',
        emotion: 'happy',
        actionLabel: 'Listo para despegar',
        highlightHud: ''
    },
    {
        id: 'life_and_death',
        title: 'Vida, Escudo y Muerte',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Lo primero que tenés que saber: arriba de tu nave y de tus rivales vas a ver dos barras. La barra azul es el Escudo (absorbe daño primero y se regenera fuera de combate) y la barra verde es la Vida. Si tu barra de Vida llega a 0, morís. De la misma forma, si bajás a 0 la Vida de un enemigo, Jefe o rival, lo derrotás y obtenés recompensas.',
        emotion: 'explain',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'camera_modes',
        title: 'Tipos de Cámaras (O)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Antes de despegar, elegí la vista que más te guste presionando la tecla O para alternar entre 3 modos de cámara: Cámara Fija (centrada en tu nave), Cámara Libre (podés desplazarla por el mapa) y Cámara 3D + Seguimiento. Además podés rotar la vista arrastrando con click izquierdo y hacer zoom con la rueda.',
        emotion: 'explain',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'movement',
        title: 'Propulsores y Navegación',
        hidden: false,
        trigger: 'player_move',
        dialogue: 'Hacé click derecho en cualquier punto del mapa (o usá el joystick táctil en móvil) para pilotar tu nave. Si querés frenar en seco, presioná la tecla S. ¡Completá ambos objetivos!',
        emotion: 'explain',
        actionLabel: 'Mové tu nave',
        highlightHud: '',
        objectives: [
            { trigger: 'player_move', label: 'Mové tu nave (Click derecho en el mapa o joystick)' },
            { trigger: 'player_stop', label: 'Frená en seco presionando la tecla S' }
        ]
    },
    {
        id: 'hud_panels_eye',
        title: 'Mini Íconos y Ojito de Paneles',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En la barra de mini íconos podés abrir tus menús rápido, colapsarla con el botón de flecha para ganar espacio y usar el botón del Ojito (👁️) para activar o desactivar paneles del HUD como el Minimapa, Chat, Escuadrón, Métricas de Combate, FPS/MS y Marco de Objetivo.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'ControlBar'
    },
    {
        id: 'chat_system',
        title: 'Chat y Canales (ENTER)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Para comunicarte con otros pilotos, presioná ENTER para abrir o enviar mensajes en la ventana de Chat. Podés elegir el canal (LOCAL, GLOBAL, EQUIPO o CLAN) desde el selector, y enviar susurros privados escribiendo /w NombreJugador mensaje.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'ChatUI'
    },
    {
        id: 'minimap_sector',
        title: 'Minimapa y Mapa del Sector (TAB)',
        hidden: false,
        trigger: 'open_sector_map',
        dialogue: 'Abajo a la derecha tenés el Minimapa: podés hacer click derecho directo ahí para viajar en autopiloto. Con la tecla TAB abrís el mapa completo del sector actual, donde ves portales, recursos y tu posición. ¡Presioná TAB para verlo!',
        emotion: 'explain',
        actionLabel: 'Abrí el Mapa (TAB)',
        highlightHud: 'RadarWindow'
    },
    {
        id: 'vision_fog',
        title: 'Visión y Niebla de Guerra',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Las zonas oscuras del mapa están cubiertas por Niebla de Guerra. Tu nave tiene un radio de Visión (que podés ampliar con equipamiento, esferas y talentos): todo lo que entra en tu alcance o el de tus aliados despeja la niebla, revela enemigos y queda guardado en tu cuenta.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'RadarWindow'
    },
    {
        id: 'galaxy_warp',
        title: 'Navegación Galáctica (M) y Tipos de Zonas',
        hidden: false,
        trigger: 'open_map',
        dialogue: 'Con la tecla M abrís Navegación Galáctica para ver sectores, nivel recomendado y hacer salto espacial (o cruzar portales con ESPACIO). Tipos de zona:\n• Zona Segura: sin combate, con Crafteo, Baúl y Mercado.\n• Zona Tranquila (PvP Opcional): activás/desactivás combate con Z y NO perdés tus ítems al morir.\n• PvP Obligatorio: combate siempre activo.\n• Pérdida Parcial: al morir perdés el botín de tu Inventario (cae en un cofre), pero conservás tu equipo puesto.\n• Pérdida Total: perdés botín + equipo puesto.\n• INFIERNO: perdés todo y tu nave es destruida.\n¡Abrí el mapa con M!',
        emotion: 'alert',
        actionLabel: 'Abrí Navegación (M)',
        highlightHud: ''
    },
    {
        id: 'ambience',
        title: 'Peligros y Mecánicas de Ambiente',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¡Mantenete alerta al explorar sectores avanzados! Algunos mapas tienen mecánicas de ambiente activas como Radiación (daño continuo), Nebulosa (ralentiza tu nave), Gravedad Alta, Vórtices que succionan, Ceguera, Interferencia o Congelación. Revisá siempre las alertas al entrar.',
        emotion: 'alert',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'combat',
        title: 'Combate y Municiones',
        hidden: false,
        trigger: 'player_fire',
        dialogue: 'Hacé click izquierdo sobre un enemigo para fijarlo como objetivo. Usá A para tu ataque básico, Q / W / E para disparar tus municiones (Láser, Misiles, Minas) o tocá los botones de la barra inferior. ¡Realizá un disparo ahora!',
        emotion: 'alert',
        actionLabel: 'Realizá un disparo',
        highlightHud: 'Skills'
    },
    {
        id: 'skills_passives',
        title: 'Habilidades, Esferas y Pasivas',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En los slots E / R / D / F equipás Esferas de ataque, defensa, utilidad o curación, y en la tecla 1 tu habilidad Definitiva. Además, en Logística (F1) podés cambiar el estilo de tu ataque básico y equipar una Pasiva Única que potencia tu combate.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'Skills'
    },
    {
        id: 'skill_tooltips',
        title: 'Info Rápida de Ataques y Skills',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿No recordás qué hace una habilidad o munición? Dejá el cursor (la manito) durante 2 segundos arriba de cualquier cuadrito de la barra inferior —Ataque Básico (A), Municiones (Q / W), Definitiva (1) o Esferas (E / R / D / F)— y vas a ver un resumen breve con su daño, alcance, enfriamiento y si tu ataque básico tiene una Pasiva equipada.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: 'Skills'
    },
    {
        id: 'combos',
        title: 'Combos y Sinergias (K)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Al usar tus habilidades en combate acumulás cargas especiales que activan Combos y Sinergias con daño o efectos extra. Presioná la tecla K cuando quieras ver qué combos tenés disponibles y cómo cargarlos.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'status_effects',
        title: 'Estados Alterados (Debuffs y Buffs)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En combate podés recibir o aplicar estados alterados (visibles en Estados Activos):\n• Slow: reduce tu velocidad.\n• Congelación (Freeze): frena drásticamente tu movilidad.\n• Enraizado (Root): no podés moverte, pero sí disparar y usar skills.\n• Aturdimiento (Stun): te incapacita por completo.\n• Silencio: bloquea disparos y habilidades.\n• Sangrado y Veneno: daño continuo por segundo.\n• Miedo (Fear): huís sin control.\n• Provocación: te obliga a atacar al provocador.\n• Polimorfia: transforma tu nave.\n• Vulnerable: recibís más daño.\nTambién existen Buffs positivos como Curación, Turbo, Reflejo, Sigilo e Invulnerabilidad.',
        emotion: 'alert',
        actionLabel: 'Entendido',
        highlightHud: ''
    },
    {
        id: 'equipment_logistics',
        title: 'Equipamiento (V) y Logística (F1)',
        hidden: false,
        trigger: 'open_inventory',
        dialogue: 'Presioná V para abrir Equipamiento: ahí equipás Armas, Escudos, Motores, Extras, Expansores de Slots y cambiás de Nave. Con F1 abrís Logística para usar la Tienda, Crafteo y Esferas. ¡Abrí ambas ventanas para continuar!',
        emotion: 'explain',
        actionLabel: 'Abrí Equipamiento (V)',
        highlightHud: 'ControlBar',
        objectives: [
            { trigger: 'open_inventory', label: 'Abrí tu Equipamiento (tecla V)' },
            { trigger: 'open_logistics', label: 'Abrí Logística / Tienda / Crafteo (tecla F1)' }
        ]
    },
    {
        id: 'loot_chests',
        title: 'Cofres de Botín y Probabilidades',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Al derrotar enemigos o Jefes pueden soltar un Cofre de Botín según su probabilidad de drop y el multiplicador del sector. ¿Querés ver esa probabilidad? Fijá un enemigo con click izquierdo y presioná la tecla Y para ver su % de Drop de Cofre y recompensas. Para recogerlo, acercate al cofre, presioná ESPACIO (o clic) y reclamá los ítems antes de que expire el cofre y siempre que tengas espacio en el inventario.',
        emotion: 'happy',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'resource_gathering',
        title: 'Sistema de Recolección',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En los mapas vas a encontrar nodos de recursos especiales. Acercate al nodo y presioná ESPACIO (o el botón de acción) para iniciar la canalización de recolección: quedate cerca sin interrumpir el proceso hasta completarlo. Los materiales obtenidos van directo a tu Inventario y sirven para Crafteo y Misiones.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'crafting',
        title: 'Sistema de Crafteo (F1)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Dentro de Logística (tecla F1), en la pestaña Crafteo (habilitada en Zona Segura), podés fabricar armas, escudos, motores, expansores de slots y nuevas naves. Recolectá materiales en los mapas o derrotando enemigos y Jefes para completar tus recetas.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'vault_and_slots',
        title: 'Baúl Seguro y Slots (Inventario/Baúl)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En Zona Segura (Lobby), acercate al Baúl y presioná ESPACIO para abrir tu almacenamiento personal: todo lo guardado en el Baúl queda 100% protegido aunque mueras en zonas con pérdida de botín. Tu Inventario inicia con 30 slots y el Baúl en pestañas de 30 slots; desde el Baúl podés ampliar tu espacio con [+] AÑADIR SLOT (Inventario) o [+] DESBLOQUEAR PESTAÑA (Baúl).',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'marketplace',
        title: 'Mercado Galáctico (Subastas)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En Zona Segura (Lobby), acercate al Mercado y presioná ESPACIO para abrir la Casa de Subastas Galáctica. Podés buscar por categoría y comprar equipo, recursos o munición a otros jugadores usando HUBS u OHCU, o publicar tus propios ítems eligiendo cantidad, moneda y precio (con tasa de publicación e impuesto de venta). Retirá compras y ganancias desde el Buzón del Mercado.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'direct_trade',
        title: 'Comercio Directo entre Pilotos',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿Querés intercambiar ítems cara a cara con otro jugador? Acercate a su nave en el mismo sector (a menos de 500 px) y usá cualquiera de estas dos formas:\n1) Presioná ESC → INVITAR A COMERCIAR (CLIC) y hacé click izquierdo sobre el piloto iluminado (o click derecho para cancelar).\n2) O escribí /trade NombrePiloto en el chat.\nCuando acepte, ambos ponen ítems en la mesa y el intercambio solo se completa cuando los dos presionan Confirmar.',
        emotion: 'happy',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'stats_character',
        title: 'Estadísticas del Piloto (C)',
        hidden: false,
        trigger: 'open_stats',
        dialogue: 'Presionando la tecla C abrís Estadísticas del Piloto: ahí podés revisar en vivo tu Vida, Escudo, Regeneración, Daño, Probabilidad y Daño Crítico, Velocidad, Visión y todas las mejoras sumadas de tu equipo y talentos. ¡Abrilo con C!',
        emotion: 'explain',
        actionLabel: 'Abrí Estadísticas (C)',
        highlightHud: ''
    },
    {
        id: 'progression',
        title: 'Formas de Progresión',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿Cómo te hacés más fuerte en Descon? Tenés varias vías de progresión:\n1. Experiencia y Niveles: matá enemigos/Jefes y completá misiones para subir de nivel.\n2. Equipamiento (V) y Crafteo (F1): mejorá Armas, Escudos, Motores, Expansores de Slots y conseguí mejores Naves.\n3. Esferas, Definitiva y Pasiva Única (F1).\n4. Árbol de Talentos (T): mejoras permanentes.\n5. Misiones (L) y Pase de Batalla (F4): ganá HUBS, OHCU, ítems y desbloqueos.',
        emotion: 'happy',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'currencies',
        title: 'Monedas del Universo: HUBS y OHCU',
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'En Descon existen dos monedas principales (si pasás el cursor sobre su ícono ves cuál es):\n• 🟡 HUBS: moneda base para munición, compras iniciales en Tienda (F1), crafteo, saltos espaciales (M) y comercio.\n• 💎 OHCU: moneda avanzada para naves, equipamiento superior, esferas, expansores y subastas.\n¿Cómo conseguirlas? Derrotando enemigos y Jefes, completando Misiones (L), avanzando en el Pase de Batalla (F4), participando en Eventos/Modos (Extracción, Altar, Arenas, Rankings) o vendiendo ítems en el Mercado.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'talents_quests',
        title: 'Talentos (T) y Misiones (L)',
        hidden: false,
        trigger: 'open_talents',
        dialogue: 'Cada vez que subís de nivel ganás puntos para el Árbol de Talentos (tecla T), dividido en Ingeniería, Combate y Ciencia (vida, daño, velocidad, visión y más). Y con la tecla L abrís tus Misiones para ganar recompensas y desbloqueos.',
        emotion: 'explain',
        actionLabel: 'Abrí Talentos y Misiones',
        highlightHud: '',
        objectives: [
            { trigger: 'open_talents', label: 'Abrí el Árbol de Talentos (tecla T)' },
            { trigger: 'open_quests', label: 'Abrí tu Diario de Misiones (tecla L)' }
        ]
    },
    {
        id: 'inspect',
        title: 'Inspeccionar Objetivos (Y)',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¿Querés conocer los datos de otro piloto, un enemigo o un Jefe? Fijalo haciendo click izquierdo encima y presioná la tecla Y para abrir Inspeccionar: ahí podés ver su vida, escudo, equipamiento, habilidades, ataque básico y su pasiva activa.',
        emotion: 'explain',
        actionLabel: 'Siguiente',
        highlightHud: ''
    },
    {
        id: 'party',
        title: 'Escuadrón / Party (P)',
        hidden: false,
        trigger: 'open_party',
        dialogue: 'Volar en Escuadrón te permite cazar en grupo. Presioná la tecla P para abrir el menú de Escuadrón (o escribí /party NombrePiloto en el chat): podés crear un grupo, invitar pilotos cercanos, ver su estado en vivo en el HUD y coordinar objetivos. ¡Abrí Escuadrón con P!',
        emotion: 'happy',
        actionLabel: 'Abrí Escuadrón (P)',
        highlightHud: 'PartyHUD'
    },
    {
        id: 'clan',
        title: 'Clan y Flota (G)',
        hidden: false,
        trigger: 'open_clan',
        dialogue: 'Si buscás una comunidad estable, presioná la tecla G para abrir el panel de Clan: podés fundar tu propio Clan o solicitar ingreso a uno existente, gestionar rangos de flota, ver miembros conectados y usar el chat de Clan. ¡Abrí Clan con G!',
        emotion: 'happy',
        actionLabel: 'Abrí Clan (G)',
        highlightHud: ''
    },
    {
        id: 'settings_and_performance',
        title: 'Configuraciones, Bindeo y Rendimiento',
        hidden: false,
        trigger: 'manual_next',
        dialogue: '¡Último paso! Presionando ESC → Configuraciones podés personalizar TODO: bindear/reasignar todas las teclas a tu gusto (y botones del mouse), ajustar la Calidad Gráfica (Baja/Media/Alta, Escala 3D, FPS, estrellas, efectos del cielo, nombres/barras y HUD) y la Calidad Sonora (volumen independiente de Música y SFX).{PLATFORM_SETTINGS_GUIDE}\n\nPodés repasar esta guía cuando quieras desde ESC → Guía / Tutorial. ¡Buen vuelo, piloto!',
        emotion: 'celebrate',
        actionLabel: 'Finalizar Guía',
        highlightHud: ''
    }
];

const getDefaultTutorialConfig = () => ({
    enabled: true,
    companionName: 'K.O.B.I.',
    companionTitle: 'Asistente Táctico Orbital',
    companionGlb: '',
    companionScale: 1.0,
    companionRotY: 0,
    companionOffsetY: 0.0,
    skipDelaySeconds: 2.0,
    showOnFirstLogin: true,
    allowReplayFromMenu: true,
    steps: JSON.parse(JSON.stringify(DEFAULT_TUTORIAL_STEPS))
});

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

let isWatchingConfig = false;
const watchConfigFile = () => {
    if (isWatchingConfig) return;
    isWatchingConfig = true;
    let watchTimeout;
    // Usar fs.watch para detectar cuando se guardan cambios en el archivo config.json
    fs.watch(CONFIG_FILE, (eventType) => {
        if (eventType === 'change') {
            clearTimeout(watchTimeout);
            watchTimeout = setTimeout(async () => {
                try {
                    const newConfig = await fs.readJson(CONFIG_FILE);
                    if (newConfig) normalizeShipConfig(newConfig);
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
            }, 150); // 150ms debounce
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

// Asegurar que archivos existan
if (!fs.existsSync(CONFIG_FILE)) fs.writeJsonSync(CONFIG_FILE, null);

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
// Assets del juego: permitir embeber desde AdminDash/file:// y el juego (COEP)
app.use('/assets', (req, res, next) => {
    res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
    res.setHeader('Access-Control-Allow-Origin', '*');
    next();
}, express.static(path.join(__dirname, '../descon/assets')));
app.use('/sonido', (req, res, next) => {
    res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
    res.setHeader('Access-Control-Allow-Origin', '*');
    next();
}, express.static(path.join(__dirname, '../descon/Sonido')));
app.use('/mapas', (req, res, next) => {
    res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
    res.setHeader('Access-Control-Allow-Origin', '*');
    next();
}, express.static(path.join(__dirname, '../descon/Mapas')));

// Middleware de autenticación y rate-limit para endpoints HTTP administrativos
const requireAdminHttpAuth = (req, res, next) => {
    const ip = getClientIp(req);
    const rl = checkRateLimit('admin_http', ip, 60, 60 * 1000);
    if (!rl.allowed) {
        return res.status(429).json({ error: `Demasiadas solicitudes. Reintentá en ${rl.retryAfterSec}s.` });
    }
    const token = req.headers['x-admin-token'];
    const adminInfo = validateAdminHttpToken(token);
    if (!adminInfo) {
        Logger.warn('SECURITY', `Acceso HTTP admin denegado a ${req.method} ${req.path} desde ${ip}`);
        return res.status(401).json({ error: 'No autorizado. Se requiere sesión administrativa válida.' });
    }
    req.adminUser = adminInfo.username;
    next();
};

app.post('/api/upload-asset', requireAdminHttpAuth, express.json({ limit: '20mb' }), async (req, res) => {
    try {
        const { fileName, fileData, folder } = req.body || {};
        if (typeof fileName !== 'string' || typeof fileData !== 'string' || !fileName.trim() || !fileData) {
            return res.status(400).json({ error: 'Faltan parámetros fileName o fileData válidos' });
        }
        
        // SEGURIDAD: Prevenir Path Traversal extrayendo solo el nombre base del archivo
        const safeFileName = path.basename(fileName).replace(/[^a-zA-Z0-9._ -]/g, '_');
        if (!safeFileName || safeFileName.startsWith('.')) {
            return res.status(400).json({ error: 'Nombre de archivo inválido' });
        }
        
        // SEGURIDAD: Validar extensión contra lista blanca de assets seguros (SIN .svg para evitar Stored XSS)
        const ext = path.extname(safeFileName).toLowerCase();
        const allowedExtensions = ['.glb', '.png', '.jpg', '.jpeg', '.webp', '.import', '.json', '.ogg', '.mp3', '.wav', '.flac'];
        if (!allowedExtensions.includes(ext)) {
            return res.status(400).json({ error: 'Extensión de archivo no permitida por seguridad' });
        }

        // SEGURIDAD: Whitelist de carpetas de destino permitidas
        const allowedFolders = ['Crafteo', 'Tutorial'];
        const targetFolder = allowedFolders.includes(folder) ? folder : 'Crafteo';
        
        const targetDir = path.resolve(__dirname, '../descon/assets', targetFolder);
        await fs.ensureDir(targetDir);
        const filePath = path.resolve(targetDir, safeFileName);
        if (!filePath.startsWith(targetDir + path.sep)) {
            return res.status(400).json({ error: 'Ruta de destino inválida' });
        }
        const buffer = Buffer.from(fileData, 'base64');
        await fs.writeFile(filePath, buffer);
        const godotPath = `res://assets/${targetFolder}/${safeFileName}`;
        console.log(`[ASSET UPLOAD] Admin ${req.adminUser} guardó asset en ${filePath}`);
        return res.json({ success: true, path: godotPath });
    } catch (err) {
        console.error('[ASSET UPLOAD ERROR]', err);
        return res.status(500).json({ error: 'Error interno al guardar el asset' });
    }
});

// v1.0: Endpoint para resolver la ruta res:// de un asset existente sin copiarlo
// Busca recursivamente en la carpeta de assets del proyecto y devuelve la ruta Godot
app.get('/api/find-asset', requireAdminHttpAuth, async (req, res) => {
    const { fileName } = req.query || {};
    if (typeof fileName !== 'string' || !fileName.trim()) {
        return res.status(400).json({ error: 'Parámetro fileName requerido' });
    }

    // SEGURIDAD: Sanitizar nombre base
    const safeFileName = path.basename(fileName);

    const searchDirs = [
        path.join(__dirname, '../descon/assets'),
        path.join(__dirname, '../descon/Sonido'),
        path.join(__dirname, '../descon/Mapas'),
        path.join(__dirname, '../descon/VFX')
    ];
    const projectRoot = path.join(__dirname, '../descon');

    const findFileRecursive = async (dir, name) => {
        let entries;
        try {
            entries = await fs.readdir(dir, { withFileTypes: true });
        } catch (e) {
            return null;
        }
        for (const entry of entries) {
            const fullPath = path.join(dir, entry.name);
            if (entry.isDirectory()) {
                const found = await findFileRecursive(fullPath, name);
                if (found) return found;
            } else if (entry.name === name) {
                return fullPath;
            }
        }
        return null;
    };

    try {
        let found = null;
        for (const sDir of searchDirs) {
            found = await findFileRecursive(sDir, safeFileName);
            if (found) break;
        }
        if (!found) {
            return res.json({ success: false, error: `"${safeFileName}" no encontrado en los assets del proyecto. Asegurate de que el archivo esté dentro de descon/assets, descon/Sonido, descon/Mapas o descon/VFX.` });
        }
        // Convertir la ruta absoluta a ruta res:// de Godot
        const relative = path.relative(projectRoot, found).replace(/\\/g, '/');
        const godotPath = `res://${relative}`;
        console.log(`[FIND ASSET] Resuelto: ${safeFileName} → ${godotPath}`);
        return res.json({ success: true, path: godotPath });
    } catch (err) {
        console.error('[FIND ASSET ERROR]', err);
        return res.status(500).json({ error: 'Error interno al buscar el asset' });
    }
});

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

    let adminConfig = null;
    try { adminConfig = await fs.readJson(CONFIG_FILE); } catch (e) { }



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
        if (enemies[eid] && enemies[eid].zone === zone && enemies[eid].name.toUpperCase().includes("CLONE")) {
            io.to(`zone_${zone}`).emit('enemyDeath', eid);
            delete enemies[eid];
        }
    }
};

global.serverClearProjectiles = (zone, bossId) => {
    io.to(`zone_${zone}`).emit('clearEnemyProjectiles', { bossId });
};

// Cargar configuraci├│n inicial
fs.readJson(CONFIG_FILE).then(config => {
    state.SERVER_CONFIG = config || {};
    normalizeShipConfig(state.SERVER_CONFIG);
    
    // Migración: asegurar que talentsConfig.categories exista
    if (!state.SERVER_CONFIG.talentsConfig) state.SERVER_CONFIG.talentsConfig = {};
    if (!state.SERVER_CONFIG.talentsConfig.categories || !Array.isArray(state.SERVER_CONFIG.talentsConfig.categories) || state.SERVER_CONFIG.talentsConfig.categories.length === 0) {
        state.SERVER_CONFIG.talentsConfig.categories = [
            { id: 'engineering', name: 'Ingeniería', color: '#00d2ff', emoji: '🛠️' },
            { id: 'combat', name: 'Combate', color: '#ff3131', emoji: '⚔️' },
            { id: 'science', name: 'Ciencia', color: '#be31ff', emoji: '🔬' }
        ];
        fs.writeJson(CONFIG_FILE, state.SERVER_CONFIG, { spaces: 4 }).catch(err => {
            console.error("[SERVER] Error al guardar migración categories:", err);
        });
        console.log('[SERVER] Migración: talentsConfig.categories inyectado y guardado');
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
        // Guardar configuración para persistir la inyección inicial de arenas
        fs.writeJson(CONFIG_FILE, state.SERVER_CONFIG, { spaces: 4 }).catch(err => {
            console.error("[SERVER] Error al guardar inyección de arenas en config.json:", err);
        });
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
        // Persistir
        fs.writeJson(CONFIG_FILE, state.SERVER_CONFIG, { spaces: 4 }).catch(err => {
            console.error("[SERVER] Error al guardar inyección de altar_defense en config.json:", err);
        });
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
        fs.writeJson(CONFIG_FILE, state.SERVER_CONFIG, { spaces: 4 }).catch(err => {
            console.error("[SERVER] Error al guardar inyección de battlePassConfig en config.json:", err);
        });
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
        fs.writeJson(CONFIG_FILE, state.SERVER_CONFIG, { spaces: 4 }).catch(err => {
            console.error("[SERVER] Error al guardar inyección de marketConfig en config.json:", err);
        });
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
                socket.dbUser = user;
                Logger.debug('AUTH', `Verificando Admin: ${user.username} (Input: ${username})`);
                if (!isAdmin(user.username)) {
                    Logger.warn('SECURITY', `Denegado: ${user.username.toLowerCase()} no está en la lista de administradores.`);
                    return socket.emit('authError', 'No tienes permisos de Gran Maestro.');
                }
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

    // SISTEMA ADMIN: GUARDAR CONFIGURACIÓN GLOBAL (PROTEGIDO)
    socket.on('saveAdminConfig', async (config) => {
        if (!socket.dbUser || !isAdmin(socket.dbUser.username)) {
            console.warn(`[SECURITY-ALERT] Intento de guardado de config no autorizado de: ${socket.id}`);
            return socket.emit('gameNotification', { msg: 'ACCESO DENEGADO: No tienes permisos de Gran Maestro.', type: 'error' });
        }
        
        console.log(`[ADMIN-SAVE] Recibida nueva configuración de: ${socket.dbUser.username}`);
        try {
            // Preservar scale/rotY de los objetos de mapa: el editor 3D (MapEditor3D) es la única
            // fuente de verdad para rotación/escala. El admin dash solo controla posición.
            // Se lee el archivo config.json EN DISCO porque el editor 3D escribe ahí directamente;
            // state.SERVER_CONFIG puede estar desactualizado (RAM vieja).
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
            await fs.writeJson(CONFIG_FILE, config, { spaces: 4 });
            console.log(`[ADMIN-SAVE] Archivo ${CONFIG_FILE} guardado con éxito.`);
            
            // v245.10: Sincronizar configuración de hordas con el gestor
            if (config.hordeConfig) hordeManager.updateConfig(config.hordeConfig);
            
            // v3.9: Sincronía en Caliente (Update global memory)
            state.SERVER_CONFIG = config;
            
            // v3.9: Broadcast inmediato a todos los clientes conectados
            broadcastConfigUpdate(io, config);
            
            // v266.145: Sincronizar en caliente los ítems de todos los jugadores conectados
            Object.keys(players).forEach(async (socketId) => {
                const p = players[socketId];
                if (p) {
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
                }
            });
            
            console.log(`\x1b[35m[ADMIN]\x1b[0m Configuración guardada en disco y RAM, e ítems/stats de jugadores sincronizados.`);
            
            // v226.30: PURGA DE ENTIDADES PARA EVITAR FANTASMAS (Sincronía Limpia)
            // Notificar la config sin simular un cambio de zona: el cliente trata
            // changeZoneDone como teletransporte real y puede desincronizar usuarios.
            broadcastConfigUpdate(io, config);
            
            // Vaciar enemigos en RAM para que el respawn los recree con nuevos datos
            const oldEnemyCount = Object.keys(enemies).length;
            Object.keys(enemies).forEach(id => {
                const e = enemies[id];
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
            const projectRoot = path.join(__dirname, '../descon');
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
                            const rel = path.relative(projectRoot, fullPath).replace(/\\/g, '/');
                            fileList.push('res://' + rel);
                        }
                    }
                }
            };
            for (const sub of scanRoots) {
                const subDir = path.join(projectRoot, sub);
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
            const page = data && data.page ? parseInt(data.page) : 0;
            const limit = 50;

            // Pipeline para agrupar por usuario y obtener su última sesión
            const agg = [
                { $sort: { loginAt: -1 } },
                { $group: {
                    _id: "$username",
                    lastSession: { $first: "$$ROOT" },
                    totalSessions: { $sum: 1 },
                    avgDuration: { $avg: "$durationMinutes" }
                }},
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
            
            const durationMs   = now - (s.connectTime || now);
            const durationHours = Math.max(durationMs / (1000 * 60 * 60), 1 / 3600); // Mínimo 1s para evitar /0
            
            const sent     = s.bytesSent     || 0;
            const received = s.bytesReceived || 0;
            const total    = sent + received;
            
            return {
                socketId:        id,
                username:        p.user || 'Desconocido',
                ip:              s.handshake.address || '0.0.0.0',
                zone:            p.zone || 0,
                connectTime:     s.connectTime || now,
                durationMs,
                bytesSent:       sent,
                bytesReceived:   received,
                totalBytes:      total,
                sentPerHour:     sent     / durationHours,
                receivedPerHour: received / durationHours,
                totalPerHour:    total    / durationHours,
                pktSent:         s.pktSent     || 0,
                pktReceived:     s.pktReceived || 0,
                latency:         p.latency || 0
            };
        }).filter(Boolean);
        
        // Clonar performance omitiendo acumuladores internos (no útiles en el cliente)
        const perfSnapshot = Object.assign({}, state.performance);
        delete perfSnapshot._pktIn;
        delete perfSnapshot._pktOut;
        delete perfSnapshot._bytesOutAcc;
        delete perfSnapshot._bytesInAcc;
        
        socket.emit('serverPerformanceData', {
            performance:  perfSnapshot,
            playersCount: Object.keys(players).length,
            enemiesCount: Object.keys(enemies).length,
            // v2.4: Áreas activas reales = Zonas que tienen al menos 1 jugador
            activeAreas:  Object.keys(state.playersByZone || {}).filter(z => Object.keys(state.playersByZone[z]).length > 0).length,
            uptimeMs:     process.uptime() * 1000,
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

    // Registro de Manejadores de Zonas (changeZone, warpToZone)
    registerZoneHandlers(socket, io, state);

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

    socket.on('stopHordeEvent', () => {
        if (!players[socket.id] || !players[socket.id].isAdmin) return;
        hordeManager.stopEvent();
        if (state.SERVER_CONFIG && state.SERVER_CONFIG.hordeConfig) state.SERVER_CONFIG.hordeConfig.active = false;
        socket.emit('gameNotification', { msg: 'EVENTO DETENIDO Y ZONA LIMPIADA', type: 'warning' });
    });

    socket.on('ping_custom', () => {
        socket.emit('pong_custom', { serverTime: Date.now() });
    });

    const isLocalServer = () => {
        if (process.platform === 'win32') return true;
        return !__dirname.includes('/home/ubuntu');
    };

    const isChatGlobalActive = () => {
        if (isLocalServer()) return true;
        const adminOnline = Object.values(state.players).some(p => p.user && isAdmin(p.user));
        const enabledInConfig = state.SERVER_CONFIG?.chatConfig?.globalChatEnabled ?? false;
        return enabledInConfig || adminOnline;
    };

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
            if (!isChatGlobalActive()) {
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
            // Region is current zone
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

    // v1.0: REPORTE DE BUGS (Desde el menú ESC del juego)
    socket.on('reportBug', (data) => {
        try {
            if (typeof data === 'string') {
                try {
                    data = JSON.parse(data);
                } catch(e) {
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
            const { id, replyText } = data;
            if (!id || !replyText) return;

            const report = bugReports.getById(id);
            if (!report) {
                return socket.emit('gameNotification', { msg: 'REPORTE NO ENCONTRADO.', type: 'warn' });
            }

            const p = players[socket.id];
            const isAdmin = isAdminSocket(socket);

            // Validar pertenencia e inmutabilidad + rate limit
            if (!isAdmin) {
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

            // Registrar la respuesta en el sistema de reportes
            const senderRole = isAdmin ? 'admin' : 'user';
            const updatedReport = bugReports.addReply(id, senderRole, replyText);
            if (!updatedReport) {
                return socket.emit('gameNotification', { msg: 'ERROR AL GUARDAR LA RESPUESTA.', type: 'warn' });
            }

            // Cambiar estado a resolved si responde el admin
            if (isAdmin) {
                bugReports.setStatus(id, 'resolved');
                updatedReport.status = 'resolved';
            }

            // Buscar al usuario afectado en MongoDB para actualizar su buzón
            const User = require('./models/User');
            const targetUser = await User.findOne({ username: report.nick.toLowerCase() });
            if (targetUser) {
                if (!targetUser.gameData.supportMailbox) {
                    targetUser.gameData.supportMailbox = [];
                }
                
                // Buscar si ya tiene una celda para este bug en su buzón
                const existingIdx = targetUser.gameData.supportMailbox.findIndex(m => Number(m.bugId) === Number(id));
                if (existingIdx >= 0) {
                    // Actualizar el hilo existente
                    targetUser.gameData.supportMailbox[existingIdx].status = updatedReport.status;
                    targetUser.gameData.supportMailbox[existingIdx].replies = updatedReport.replies;
                    targetUser.gameData.supportMailbox[existingIdx].repliedAt = new Date().toISOString();
                    targetUser.gameData.supportMailbox[existingIdx].read = isAdmin ? false : true;
                } else {
                    // Crear nueva celda de buzón
                    const mailEntry = {
                        id: Date.now() + Math.random().toString(36).substr(2, 5),
                        bugId: updatedReport.id,
                        bugDescription: updatedReport.description,
                        status: updatedReport.status,
                        replies: updatedReport.replies,
                        repliedAt: new Date().toISOString(),
                        read: isAdmin ? false : true
                    };
                    targetUser.gameData.supportMailbox.unshift(mailEntry);
                }
                
                targetUser.gameData.supportMailbox = cleanExpiredSupportMail(targetUser.gameData.supportMailbox);
                targetUser.markModified('gameData.supportMailbox');
                await targetUser.save();
                
                // Actualizar en memoria si el usuario afectado está online
                const targetSocketId = Object.keys(players).find(sid => players[sid].user.toLowerCase() === report.nick.toLowerCase());
                if (targetSocketId) {
                    players[targetSocketId].supportMailbox = targetUser.gameData.supportMailbox;
                    io.to(targetSocketId).emit('supportMailboxUpdated', targetUser.gameData.supportMailbox);
                    if (isAdmin) {
                        io.to(targetSocketId).emit('gameNotification', { msg: '📩 NUEVA RESPUESTA DE SOPORTE PARA TU REPORTE DE BUG.', type: 'success' });
                    }
                }
                
                socket.emit('gameNotification', { msg: 'RESPUESTA REGISTRADA CON ÉXITO.', type: 'success' });
                
                // Notificar a todos los administradores en el dashboard web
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
            const { id } = data;
            if (!id) return;

            const report = bugReports.getById(id);
            if (!report) {
                return socket.emit('gameNotification', { msg: 'REPORTE NO ENCONTRADO.', type: 'warn' });
            }

            // Marcar como cerrado
            bugReports.setStatus(id, 'closed');
            report.status = 'closed';

            // Buscar al usuario afectado en MongoDB
            const User = require('./models/User');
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

                // Actualizar en memoria si está online
                const targetSocketId = Object.keys(players).find(sid => players[sid].user.toLowerCase() === report.nick.toLowerCase());
                if (targetSocketId) {
                    players[targetSocketId].supportMailbox = targetUser.gameData.supportMailbox;
                    io.to(targetSocketId).emit('supportMailboxUpdated', targetUser.gameData.supportMailbox);
                    io.to(targetSocketId).emit('gameNotification', { msg: '🏁 TU REPORTE DE BUG HA SIDO FINALIZADO POR EL SOPORTE.', type: 'info' });
                }
            }

            socket.emit('gameNotification', { msg: `REPORTE #${id} FINALIZADO CON ÉXITO.`, type: 'success' });

            // Refrescar lista de reportes para todos los admins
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
            const { mailId } = data;
            if (!mailId) return;

            const User = require('./models/User');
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

    // ENVIAR CONFIG AL CONECTAR
    fs.readJson(CONFIG_FILE).then(config => {
        if (config) {
            normalizeShipConfig(config);
            emitConfigForSocket(socket, 'adminConfigLoaded', config);
        }
    }).catch(e => { /* Config por defecto en cliente */ });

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
    
    socket.on('disconnect', async () => {
        if (socket.adminHttpToken) {
            revokeAdminHttpToken(socket.adminHttpToken);
            socket.adminHttpToken = null;
        }
        // Cancelar trade activo si existía para no dejar trabado al otro jugador
        if (typeof cancelPlayerTrade === 'function') {
            cancelPlayerTrade(socket.id, io, state, 'EL OTRO PILOTO SE DESCONECTÓ');
        }
        // v2.2: Salir de la cola de extracción si estaba en ella
        extractionManager.leaveQueue(socket.id);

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
            
            if (state.playersByZone[p.zone] && state.playersByZone[p.zone][socket.id]) {
                delete state.playersByZone[p.zone][socket.id];
            }
            await savePlayerToDB(socket.id);
            socket.broadcast.emit('playerDisconnected', socket.id);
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
// v904.1: Nodemon Watcher Trigger Line - Fix startDelay=0 and activationMode.

