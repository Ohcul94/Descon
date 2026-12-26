#!/usr/bin/env node
/**
 * stress_test_boss.js — Prueba de estrés real con 30–50 bots contra un Jefe
 *
 * Pre-crea N cuentas temporales `stress_bot_XX` en MongoDB posicionadas junto
 * al Jefe de la zona seleccionada, las conecta por WebSocket real (Socket.IO),
 * orbita y combate contra el Jefe + mobs cercanos, mide latencia RTT (P50/P95/P99),
 * paquetes/s, ancho de banda por bot y (si se provee admin) métricas internas
 * del servidor (`p50TickTime`, `p99TickTime`, RAM, CPU). Al terminar limpia
 * automáticamente todas las cuentas y sesiones `stress_bot_*` de MongoDB.
 *
 * Uso:
 *   node Tests/stress_test_boss.js --bots=40 --duration=20 --zone=2 --url=http://127.0.0.1:3333
 *   node Tests/stress_test_boss.js --bots=50 --duration=30 --zone=4 --admin-user=Caelli94 --admin-pass=...
 *   node Tests/stress_test_boss.js --bots=30 --no-cleanup
 */
const path = require('path');
const fs = require('fs');

const SERVER_DIR = path.resolve(__dirname, '../Server');
const serverRequire = (mod) => require(path.join(SERVER_DIR, 'node_modules', mod));

serverRequire('dotenv').config({ path: path.join(SERVER_DIR, '.env') });
const { io } = serverRequire('socket.io-client');
const mongoose = serverRequire('mongoose');
const bcrypt = serverRequire('bcrypt');
const User = require(path.join(SERVER_DIR, 'models', 'User'));
const Session = require(path.join(SERVER_DIR, 'models', 'Session'));

// Parseo de argumentos CLI
const args = process.argv.slice(2);
const getArg = (name, def) => {
    const found = args.find(a => a.startsWith(`--${name}=`));
    return found ? found.split('=').slice(1).join('=') : def;
};
const BOTS_COUNT = Math.max(1, Math.min(100, parseInt(getArg('bots', '40'), 10) || 40));
const DURATION_SEC = Math.max(5, Math.min(300, parseInt(getArg('duration', '20'), 10) || 20));
const ZONE_ID = parseInt(getArg('zone', '2'), 10) || 2;
const SERVER_URL = getArg('url', 'http://127.0.0.1:3333');
const ADMIN_USER = getArg('admin-user', '');
const ADMIN_PASS = getArg('admin-pass', '');
const DO_CLEANUP = !args.includes('--no-cleanup');

const BOT_PREFIX = 'stress_bot_';
const BOT_PASS = 'StressTest2026!';

function percentile(arr, p) {
    if (!arr.length) return 0;
    const sorted = [...arr].sort((a, b) => a - b);
    const idx = Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length));
    return sorted[idx];
}

function resolveBossSpawn(zoneId) {
    const cfgPath = path.join(SERVER_DIR, 'config.json');
    try {
        const cfg = JSON.parse(fs.readFileSync(cfgPath, 'utf8'));
        const mapCfg = cfg.mapsConfig?.[String(zoneId)] || cfg.mapsConfig?.[zoneId];
        const enemyModels = cfg.enemyModels || {};
        const spawns = mapCfg ? (mapCfg.enemySpawns || mapCfg.spawns) : null;
        if (mapCfg && Array.isArray(spawns) && spawns.length > 0) {
            const boss = spawns.find(s => {
                const em = enemyModels[String(s.type || s.enemyType)];
                return em && (em.isBoss || Number(s.type || s.enemyType) >= 100);
            }) || spawns[0];
            if (boss) {
                return {
                    x: Number(boss.x) || 2000,
                    y: Number(boss.y) || 2000,
                    bossType: String(boss.type || boss.enemyType || '101'),
                    mapName: mapCfg.name || `Zona ${zoneId}`
                };
            }
        }
    } catch (e) {
        console.warn('[STRESS] No se pudo leer config.json, usando coords por defecto:', e.message);
    }
    return { x: 2000, y: 2000, bossType: '101', mapName: `Zona ${zoneId}` };
}

async function seedBotsInDB(count, zoneId, center) {
    const hashedPassword = await bcrypt.hash(BOT_PASS, 8);
    const botNames = [];
    const ops = [];

    for (let i = 1; i <= count; i++) {
        const username = `${BOT_PREFIX}${String(i).padStart(2, '0')}`;
        botNames.push(username);
        const angle = (i / count) * Math.PI * 2;
        const radius = 260 + (i % 4) * 45;
        const bx = Math.round(center.x + Math.cos(angle) * radius);
        const by = Math.round(center.y + Math.sin(angle) * radius);

        ops.push({
            updateOne: {
                filter: { username },
                update: {
                    $set: {
                        username,
                        password: hashedPassword,
                        'gameData.zone': zoneId,
                        'gameData.lastPos': { x: bx, y: by },
                        'gameData.hp': 50000,
                        'gameData.maxHp': 50000,
                        'gameData.shield': 25000,
                        'gameData.maxShield': 25000,
                        'gameData.level': 20,
                        'gameData.pvpEnabled': false,
                        'gameData.currentShipId': 1,
                        'gameData.ownedShips': [1],
                        'gameData.ammo': { laser: [1], missile: [0], mine: [0], melee: [0], heal: [0], siphon: [0], emp: [0], electron: [0] }
                    }
                },
                upsert: true
            }
        });
    }

    await User.bulkWrite(ops, { ordered: false });
    return botNames;
}

async function cleanupBotsInDB(botNames) {
    if (!botNames.length) return;
    await User.deleteMany({ username: { $in: botNames } });
    await Session.deleteMany({ username: { $in: botNames } });
}

async function run() {
    if (!process.env.MONGODB_URI) {
        throw new Error('MONGODB_URI no encontrado en Server/.env');
    }

    const target = resolveBossSpawn(ZONE_ID);
    console.log('====================================================================');
    console.log(`DESCON STRESS TEST — ${BOTS_COUNT} bots x ${DURATION_SEC}s`);
    console.log(`Servidor: ${SERVER_URL}`);
    console.log(`Objetivo: ${target.mapName} (Zona ${ZONE_ID}) | Jefe tipo ${target.bossType} @ (${target.x}, ${target.y})`);
    console.log('====================================================================');

    console.log('[1/4] Conectando a MongoDB y preparando cuentas bot temporales...');
    await mongoose.connect(process.env.MONGODB_URI, { serverSelectionTimeoutMS: 8000 });
    const botNames = await seedBotsInDB(BOTS_COUNT, ZONE_ID, target);
    console.log(`      ${botNames.length} cuentas bot listas.`);

    const stats = {
        connected: 0,
        loggedIn: 0,
        loginErrors: 0,
        disconnects: 0,
        packetsIn: 0,
        bytesIn: 0,
        movesSent: 0,
        firesSent: 0,
        hitsSent: 0,
        rtts: [],
        seenEnemies: new Map(), // id -> { x, y, type, hp }
        eventCounts: {},
        serverPerfSamples: []
    };

    const sockets = [];
    const intervals = [];
    let adminSocket = null;

    // Monitor admin opcional para leer p50TickTime / p99TickTime / RAM / CPU directo del server
    if (ADMIN_USER && ADMIN_PASS) {
        adminSocket = io(SERVER_URL, { transports: ['websocket'], reconnection: false });
        adminSocket.on('connect', () => {
            adminSocket.emit('login', { user: ADMIN_USER, password: ADMIN_PASS, isAdmin: true });
        });
        adminSocket.on('loginSuccess', () => {
            const perfTimer = setInterval(() => {
                if (adminSocket.connected) adminSocket.emit('getServerPerformance');
            }, 2000);
            intervals.push(perfTimer);
        });
        adminSocket.on('serverPerformanceData', (d) => {
            if (d && d.performance) stats.serverPerfSamples.push(d);
        });
    }

    console.log(`[2/4] Conectando ${BOTS_COUNT} bots escalonados (30ms entre bots)...`);
    const trackIn = (ev, payload) => {
        stats.packetsIn++;
        stats.eventCounts[ev] = (stats.eventCounts[ev] || 0) + 1;
        if (payload !== undefined) {
            try { stats.bytesIn += Buffer.byteLength(JSON.stringify(payload), 'utf8'); } catch {}
        }
    };

    for (let i = 0; i < botNames.length; i++) {
        const username = botNames[i];
        const botIdx = i;
        const baseAngle = (i / botNames.length) * Math.PI * 2;
        const orbitRadius = 260 + (i % 4) * 45;
        let angle = baseAngle;
        let lastPingAt = 0;

        const sock = io(SERVER_URL, {
            transports: ['websocket'],
            reconnection: false,
            timeout: 10000
        });

        sock.on('connect', () => {
            stats.connected++;
            sock.emit('login', { user: username, password: BOT_PASS });
        });

        sock.on('authError', (msg) => {
            stats.loginErrors++;
            if (stats.loginErrors <= 3) console.warn(`[BOT ${username}] authError:`, msg);
        });

        sock.on('disconnect', () => {
            stats.disconnects++;
        });

        sock.on('pong_custom', () => {
            if (lastPingAt > 0) {
                stats.rtts.push(Date.now() - lastPingAt);
                lastPingAt = 0;
            }
        });

        // Capturar enemigos del sector para enfocar el fuego real (enemiesMoved / enemyUpdated)
        const ingestEnemies = (evName, data) => {
            trackIn(evName, data);
            let list = [];
            if (Array.isArray(data)) list = data;
            else if (data && data.id) list = [data];
            else if (data && typeof data === 'object') list = Object.values(data);
            for (const e of list) {
                if (e && e.id && (e.hp === undefined || e.hp > 0)) {
                    stats.seenEnemies.set(String(e.id), {
                        id: String(e.id),
                        x: Number(e.x) || target.x,
                        y: Number(e.y) || target.y,
                        type: String(e.type || ''),
                        hp: e.hp
                    });
                }
            }
        };
        sock.on('enemiesMoved', (data) => ingestEnemies('enemiesMoved', data));
        sock.on('enemyUpdated', (data) => ingestEnemies('enemyUpdated', data));
        sock.on('enemyDead', (d) => {
            trackIn('enemyDead', d);
            if (d && d.id) stats.seenEnemies.delete(String(d.id));
        });

        for (const ev of ['playerMoved', 'playerStatSync', 'enemyDamaged', 'serverEnemyFire', 'serverEnemyAction', 'playerFired', 'aoiEntitiesExited']) {
            sock.on(ev, (d) => trackIn(ev, d));
        }

        sock.on('loginSuccess', () => {
            stats.loggedIn++;

            // Movimiento en órbita a ~12 Hz (similar al cliente Godot)
            const moveTimer = setInterval(() => {
                if (!sock.connected) return;
                angle += 0.08;
                const x = Math.round(target.x + Math.cos(angle) * orbitRadius);
                const y = Math.round(target.y + Math.sin(angle) * orbitRadius);
                const rot = Math.atan2(target.y - y, target.x - x);
                sock.emit('playerMovement', { x, y, rotation: rot, isMoving: true, speed: 300 });
                stats.movesSent++;
            }, 85);
            intervals.push(moveTimer);

            // Disparo + impacto cada 350ms sobre el Jefe o enemigo más cercano
            const combatTimer = setInterval(() => {
                if (!sock.connected) return;
                let chosen = null;
                for (const en of stats.seenEnemies.values()) {
                    if (en.type === target.bossType || Number(en.type) >= 100) {
                        chosen = en;
                        break;
                    }
                    if (!chosen) chosen = en;
                }
                const x = Math.round(target.x + Math.cos(angle) * orbitRadius);
                const y = Math.round(target.y + Math.sin(angle) * orbitRadius);
                const tx = chosen ? chosen.x : target.x;
                const ty = chosen ? chosen.y : target.y;
                const fireAngle = Math.atan2(ty - y, tx - x);

                sock.emit('playerFire', {
                    x, y,
                    angle: fireAngle,
                    bulletType: 'laser',
                    targetId: chosen ? chosen.id : ''
                });
                stats.firesSent++;

                if (chosen) {
                    sock.emit('enemyHit', {
                        enemyId: chosen.id,
                        bulletId: `b_${botIdx}_${Date.now()}`,
                        damage: 120,
                        bulletType: 'laser'
                    });
                    stats.hitsSent++;
                }
            }, 350);
            intervals.push(combatTimer);

            // Ping RTT cada 2s
            const pingTimer = setInterval(() => {
                if (!sock.connected) return;
                lastPingAt = Date.now();
                sock.emit('ping_custom');
            }, 2000);
            intervals.push(pingTimer);
        });

        sockets.push(sock);
        await new Promise(r => setTimeout(r, 30));
    }

    console.log(`[3/4] Combate activo durante ${DURATION_SEC}s (podés ver P50/P99 en vivo en AdminDash -> Rendimiento)...`);
    const measureStart = Date.now();
    await new Promise(r => setTimeout(r, DURATION_SEC * 1000));
    const elapsedSec = Math.max(1, (Date.now() - measureStart) / 1000);

    // Detener timers y desconectar bots
    intervals.forEach(clearInterval);
    sockets.forEach(s => { try { s.disconnect(); } catch {} });
    if (adminSocket) { try { adminSocket.disconnect(); } catch {} }

    // Dar 1.5s para que el servidor procese las desconexiones antes de limpiar DB
    await new Promise(r => setTimeout(r, 1500));

    if (DO_CLEANUP) {
        console.log('[4/4] Limpiando cuentas y sesiones stress_bot_* de MongoDB...');
        await cleanupBotsInDB(botNames);
    } else {
        console.log('[4/4] --no-cleanup activo: cuentas stress_bot_* conservadas.');
    }
    await mongoose.connection.close();

    // Reporte final
    const avgRtt = stats.rtts.length ? (stats.rtts.reduce((a, b) => a + b, 0) / stats.rtts.length) : 0;
    const p50Rtt = percentile(stats.rtts, 50);
    const p95Rtt = percentile(stats.rtts, 95);
    const p99Rtt = percentile(stats.rtts, 99);
    const maxRtt = stats.rtts.length ? Math.max(...stats.rtts) : 0;
    const activeBots = Math.max(1, stats.loggedIn);
    const kbpsTotal = (stats.bytesIn / 1024) / elapsedSec;
    const kbpsPerBot = kbpsTotal / activeBots;
    const mbPerHourPerBot = (kbpsPerBot * 3600) / 1024;

    console.log('\n===================== RESULTADOS STRESS TEST =====================');
    console.log(`Bots conectados / logueados : ${stats.connected} / ${stats.loggedIn} (errores login: ${stats.loginErrors})`);
    console.log(`Enemigos vistos en AOI      : ${stats.seenEnemies.size}`);
    console.log(`Tráfico saliente bots       : moves=${stats.movesSent}, fires=${stats.firesSent}, hits=${stats.hitsSent}`);
    console.log(`Tráfico entrante servidor   : ${stats.packetsIn} pkts (${(stats.packetsIn / elapsedSec).toFixed(1)} pkt/s total)`);
    console.log(`Ancho de banda entrante     : ${kbpsTotal.toFixed(1)} KB/s total | ${kbpsPerBot.toFixed(2)} KB/s por bot (~${mbPerHourPerBot.toFixed(1)} MB/h por jugador)`);
    console.log(`Latencia RTT (n=${stats.rtts.length})      : avg=${avgRtt.toFixed(1)}ms | P50=${p50Rtt}ms | P95=${p95Rtt}ms | P99=${p99Rtt}ms | max=${maxRtt}ms`);
    console.log('Top eventos recibidos       :', stats.eventCounts);

    if (stats.serverPerfSamples.length > 0) {
        const last = stats.serverPerfSamples[stats.serverPerfSamples.length - 1];
        const perf = last.performance || {};
        console.log('--- Métricas internas del Servidor (AdminDash) ---');
        console.log(`Tick Loop (budget 33ms)     : avg=${(perf.avgTickTime || 0).toFixed(2)}ms | P50=${(perf.p50TickTime || 0).toFixed(2)}ms | P99=${(perf.p99TickTime || 0).toFixed(2)}ms | max=${(perf.maxTickTime || 0).toFixed(2)}ms`);
        console.log(`Recursos Servidor           : CPU=${(perf.cpuUsage || 0).toFixed(1)}% | RSS=${(perf.ramUsage || 0).toFixed(1)}MB | Heap=${(perf.heapUsed || 0).toFixed(1)}MB`);
        console.log(`Entidades activas           : players=${last.playersCount} | enemies=${last.enemiesCount}`);
    } else {
        console.log('Tip: pasá --admin-user=... --admin-pass=... para imprimir también p50TickTime/p99TickTime del servidor.');
    }
    console.log('==================================================================');

    // Veredicto automático
    if (stats.loggedIn < Math.floor(BOTS_COUNT * 0.9)) {
        console.error('VEREDICTO: ATENCIÓN — Menos del 90% de los bots lograron loguearse.');
        process.exit(1);
    }
    if (p99Rtt > 250) {
        console.warn('VEREDICTO: ADVERTENCIA — Latencia P99 elevada (>250ms).');
    } else {
        console.log('VEREDICTO: OK — El servidor soportó la carga con latencia saludable.');
    }
    process.exit(0);
}

run().catch(async (err) => {
    console.error('[STRESS] Error fatal:', err);
    try { await mongoose.connection.close(); } catch {}
    process.exit(1);
});
