const { getPlayerRAMAdapter } = require('../utils/ramAdapter'); // v6.02
const { isAdminSocket } = require('../utils/security');
const Logger = require('../utils/logger');

function isVipCurrentlyActive(bp) {
    if (!bp || !bp.isVip) return false;
    if (!bp.vipActiveUntil) return true;
    const expTime = new Date(bp.vipActiveUntil).getTime();
    return Number.isFinite(expTime) && expTime > Date.now();
}

function registerBattlePassHandlers(socket, io, state) {

    socket.on('getBattlePassState', async () => {
        try {
            const p = state.players[socket.id];
            if (!p) return;
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const bpData = user.gameData.battlePass || {
                level: 1, exp: 0, isVip: false,
                vipActiveUntil: null,
                claimedFree: [], claimedVip: [],
                lastDailyClaim: null
            };
            if (bpData.isVip && !isVipCurrentlyActive(bpData)) {
                bpData.isVip = false;
            }

            const config = state.SERVER_CONFIG;
            const battlePassConfig = (config && config.battlePassConfig) ? config.battlePassConfig : null;

            socket.emit('battlePassState', {
                battlePass: bpData,
                config: battlePassConfig
            });
        } catch (err) {
            console.error('[BATTLEPASS] Error al obtener estado:', err);
        }
    });

    socket.on('claimBattlePassReward', async (data) => {
        const p = state.players[socket.id];
        if (!p || !data || typeof data !== 'object') return;
        if (p.isProcessingBattlePass || p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'warning' });
        }
        p.isProcessingBattlePass = true;
        try {
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const level = parseInt(data.level, 10);
            const track = data.track;
            if (!Number.isInteger(level) || (track !== 'free' && track !== 'vip')) return;

            const bpConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.battlePassConfig;
            if (!bpConfig || !bpConfig.levels) return;

            const levelConfig = bpConfig.levels.find(l => l.level === level);
            if (!levelConfig) {
                return socket.emit('gameNotification', { msg: 'Nivel no encontrado en la configuración del Pase de Batalla.', type: 'error' });
            }

            let bp = user.gameData.battlePass || {};
            if (!Array.isArray(bp.claimedFree)) bp.claimedFree = [];
            if (!Array.isArray(bp.claimedVip)) bp.claimedVip = [];

            if (track === 'free') {
                if (bp.claimedFree.includes(level)) {
                    return socket.emit('gameNotification', { msg: 'Ya reclamaste esta recompensa gratuita.', type: 'error' });
                }
                if ((bp.level || 1) < level) {
                    return socket.emit('gameNotification', { msg: 'No has alcanzado este nivel aún.', type: 'error' });
                }
                const reward = levelConfig.freeReward;
                if (reward) {
                    if (reward.itemName && !hasInventorySpace(user, state.SERVER_CONFIG)) {
                        return socket.emit('gameNotification', { msg: 'Inventario lleno. Libera espacio antes de reclamar.', type: 'error' });
                    }
                    // Marcar ANTES del await para prevenir race conditions de doble reclamo
                    bp.claimedFree.push(level);
                    try {
                        await applyReward(user, reward, socket, bpConfig);
                    } catch (e) {
                        bp.claimedFree = bp.claimedFree.filter(lv => lv !== level);
                        throw e;
                    }
                }
            } else if (track === 'vip') {
                if (!isVipCurrentlyActive(bp)) {
                    bp.isVip = false;
                    return socket.emit('gameNotification', { msg: 'No tienes el Pase VIP activo o ya expiró.', type: 'error' });
                }
                if (bp.claimedVip.includes(level)) {
                    return socket.emit('gameNotification', { msg: 'Ya reclamaste esta recompensa VIP.', type: 'error' });
                }
                if ((bp.level || 1) < level) {
                    return socket.emit('gameNotification', { msg: 'No has alcanzado este nivel aún.', type: 'error' });
                }
                const reward = levelConfig.vipReward;
                if (reward) {
                    if (reward.itemName && !hasInventorySpace(user, state.SERVER_CONFIG)) {
                        return socket.emit('gameNotification', { msg: 'Inventario lleno. Libera espacio antes de reclamar.', type: 'error' });
                    }
                    bp.claimedVip.push(level);
                    try {
                        await applyReward(user, reward, socket, bpConfig);
                    } catch (e) {
                        bp.claimedVip = bp.claimedVip.filter(lv => lv !== level);
                        throw e;
                    }
                }
            }

            user.gameData.battlePass = bp;
            await user.save();

            socket.emit('battlePassState', {
                battlePass: bp,
                config: bpConfig
            });
        } catch (err) {
            console.error('[BATTLEPASS] Error al reclamar:', err);
        } finally {
            p.isProcessingBattlePass = false;
        }
    });

    socket.on('buyBattlePassVip', async () => {
        const p = state.players[socket.id];
        if (!p) return;
        if (p.isProcessingBattlePass || p.isProcessingInventory) {
            return socket.emit('gameNotification', { msg: 'Transacción en curso. Espera un momento.', type: 'warning' });
        }
        p.isProcessingBattlePass = true;
        try {
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const bpConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.battlePassConfig;
            if (!bpConfig) return;

            let bp = user.gameData.battlePass || {};
            if (isVipCurrentlyActive(bp)) {
                return socket.emit('gameNotification', { msg: 'Ya tienes el Pase VIP activo.', type: 'info' });
            }

            const costHubs = Math.max(0, Number(bpConfig.vipCostHubs ?? 50000) || 0);
            const costOhcu = Math.max(0, Number(bpConfig.vipCostOhcu ?? 200) || 0);

            if ((user.gameData.hubs || 0) < costHubs) {
                return socket.emit('gameNotification', { msg: `No tienes suficientes Hubs. Necesitas ${costHubs} Hubs.`, type: 'error' });
            }
            if ((user.gameData.ohcu || 0) < costOhcu) {
                return socket.emit('gameNotification', { msg: `No tienes suficientes Ohcu. Necesitas ${costOhcu} Ohcu.`, type: 'error' });
            }

            user.gameData.hubs -= costHubs;
            user.gameData.ohcu -= costOhcu;

            const durationMs = (bpConfig.seasonDurationDays || 30) * 24 * 60 * 60 * 1000;
            bp.isVip = true;
            bp.vipActiveUntil = new Date(Date.now() + durationMs);

            user.gameData.battlePass = bp;
            await user.save();

            socket.emit('gameNotification', { msg: '🎉 ¡Pase de Batalla VIP adquirido! Disfrutá de las recompensas exclusivas.', type: 'success' });
            socket.emit('battlePassState', {
                battlePass: bp,
                config: bpConfig
            });
            socket.emit('walletData', { hubs: user.gameData.hubs, ohcu: user.gameData.ohcu });
        } catch (err) {
            console.error('[BATTLEPASS] Error al comprar VIP:', err);
        } finally {
            p.isProcessingBattlePass = false;
        }
    });

    // SEGURIDAD: addBattlePassExp jamás puede ser invocado por jugadores comunes (solo uso admin para pruebas; la progresión real usa awardBattlePassExpServer)
    socket.on('addBattlePassExp', async (data) => {
        try {
            const p = state.players[socket.id];
            if (!p) return;
            if (!isAdminSocket(socket)) {
                Logger.warn('SECURITY', `Intento bloqueado de addBattlePassExp desde cliente no-admin [${p.user}]`);
                return;
            }
            const user = getPlayerRAMAdapter(p);
            if (!user) return;

            const amount = parseInt(data?.amount, 10) || 0;
            if (amount <= 0) return;

            const bpConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.battlePassConfig;
            if (!bpConfig || !bpConfig.levels) return;

            const res = await awardBattlePassExpServer(user, amount, state);
            await user.save();

            if (res.leveledUp) {
                socket.emit('gameNotification', { msg: `🎖️ ¡Subiste al Nivel ${res.newLevel} del Pase de Batalla!`, type: 'success' });
            }

            socket.emit('battlePassState', {
                battlePass: user.gameData.battlePass,
                config: bpConfig
            });
        } catch (err) {
            console.error('[BATTLEPASS] Error al añadir EXP:', err);
        }
    });
}

function hasInventorySpace(user, serverConfig) {
    const inv = user?.gameData?.inventory || [];
    const maxSlots = user?.gameData?.inventoryMaxSlots || serverConfig?.inventoryConfig?.defaultMaxSlots || 30;
    return inv.length < maxSlots;
}

async function applyReward(user, reward, socket, bpConfig) {
    if (!reward || !user) return;

    if (reward.hubs) {
        user.gameData.hubs = (user.gameData.hubs || 0) + reward.hubs;
    }
    if (reward.ohcu) {
        user.gameData.ohcu = (user.gameData.ohcu || 0) + reward.ohcu;
    }
    if (reward.exp) {
        let bp = user.gameData.battlePass || {};
        bp.exp = (bp.exp || 0) + reward.exp;
    }
    if (reward.itemName) {
        if (!user.gameData.inventory) user.gameData.inventory = [];
        user.gameData.inventory.push({
            id: reward.itemName,
            instanceId: `bp_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
            name: reward.itemName,
            type: 'battlepass',
            base: 1,
            amount: reward.itemAmount || 1,
            rarity: 'unique'
        });
    }
    if (reward.shipId && reward.shipId > 0) {
        if (!user.gameData.ownedShips) user.gameData.ownedShips = [1];
        if (!user.gameData.ownedShips.includes(reward.shipId)) {
            user.gameData.ownedShips.push(reward.shipId);
        }
    }
    if (reward.isPremium) {
        let bp = user.gameData.battlePass || {};
        const durationMs = (bpConfig && bpConfig.seasonDurationDays || 30) * 24 * 60 * 60 * 1000;
        bp.isVip = true;
        bp.vipActiveUntil = new Date(Date.now() + durationMs);
        user.gameData.battlePass = bp;
    }

    socket.emit('walletData', { hubs: user.gameData.hubs, ohcu: user.gameData.ohcu });
}

async function awardBattlePassExpServer(user, amount, state) {
    if (!user || !amount || amount <= 0) return { leveledUp: false };

    const bpConfig = state.SERVER_CONFIG && state.SERVER_CONFIG.battlePassConfig;
    if (!bpConfig || !bpConfig.levels) return { leveledUp: false };

    let bp = user.gameData.battlePass || {};
    if (!bp.level) bp.level = 1;
    if (!bp.exp) bp.exp = 0;
    if (!bp.claimedFree) bp.claimedFree = [];
    if (!bp.claimedVip) bp.claimedVip = [];

    bp.exp += amount;

    const maxLevel = bpConfig.maxLevel || 50;
    let leveledUp = false;
    while (bp.level < maxLevel) {
        const levelConfig = bpConfig.levels.find(l => l.level === bp.level);
        if (!levelConfig) break;
        const required = levelConfig.expRequired || 2000;
        if (bp.exp >= required) {
            bp.exp -= required;
            bp.level++;
            leveledUp = true;
        } else {
            break;
        }
    }

    if (bp.level >= maxLevel) bp.exp = 0;

    user.gameData.battlePass = bp;
    return { leveledUp, newLevel: bp.level };
}

module.exports = { registerBattlePassHandlers, awardBattlePassExpServer };
