// Server/utils/zoneUtils.js
// v1.0: Normalización y saneamiento centralizado de zonas para consistencia en todo el servidor

const normalizeZone = (z) => {
    if (z === undefined || z === null) return 1;
    if (typeof z === 'string') {
        if (z.startsWith('extract_')) {
            const parts = z.split('_');
            return parseInt(parts[1]) || 10;
        }
        if (z.startsWith('dungeon_') || z.startsWith('dungeon')) {
            return 99;
        }
        if (!isNaN(z) && z.trim() !== '') {
            return Number(z);
        }
        return z;
    }
    return z;
};

const isSameZone = (a, b) => {
    if (!a || !b) return false;
    const za = a.zone !== undefined ? a.zone : a;
    const zb = b.zone !== undefined ? b.zone : b;
    return normalizeZone(za) === normalizeZone(zb);
};

/**
 * Determina dinámicamente si una zona es Zona Segura (Lobby / Crafteo / Sin combate).
 * Prioriza `mapsConfig[z].pvpMode === 'safe_zone'`. Si el mapa inicial (`startingMapId`, default 1)
 * aún no tiene `pvpMode` configurado, lo trata como Zona Segura por retrocompatibilidad.
 */
const isSafeZone = (zoneOrPlayer, serverConfig) => {
    const raw = (zoneOrPlayer && typeof zoneOrPlayer === 'object' && zoneOrPlayer.zone !== undefined)
        ? zoneOrPlayer.zone
        : zoneOrPlayer;

    if (typeof raw === 'string' && (raw.startsWith('extract_') || raw.startsWith('dungeon'))) {
        return false;
    }

    const zNorm = normalizeZone(raw);
    const zStr = String(zNorm);
    const mapsConfig = serverConfig?.mapsConfig || {};
    const mapCfg = mapsConfig[zStr];

    if (mapCfg && mapCfg.pvpMode) {
        return mapCfg.pvpMode === 'safe_zone';
    }

    const lobbyZoneId = Number(serverConfig?.pilotConfig?.startingMapId || 1);
    return Number(zNorm) === lobbyZoneId;
};

const getCombatLockDelayMs = (zoneOrPlayer, serverConfig) => {
    const pilot = (serverConfig && serverConfig.pilotConfig && typeof serverConfig.pilotConfig === 'object')
        ? serverConfig.pilotConfig
        : {};
    const safeMs = pilot.combatLockSafeZoneMs !== undefined
        ? Math.max(0, Number(pilot.combatLockSafeZoneMs) || 0)
        : 10000;
    const otherMs = pilot.combatLockOtherZonesMs !== undefined
        ? Math.max(0, Number(pilot.combatLockOtherZonesMs) || 0)
        : 60000;
    return isSafeZone(zoneOrPlayer, serverConfig) ? safeMs : otherMs;
};

const checkCombatLock = (p, serverConfig) => {
    const delayMs = getCombatLockDelayMs(p, serverConfig);
    const lastCombat = Number(p && p.lastCombatTime) || 0;
    if (delayMs > 0 && lastCombat > 0) {
        const diff = Date.now() - lastCombat;
        if (diff < delayMs) {
            return {
                locked: true,
                remaining: Math.ceil((delayMs - diff) / 1000),
                delayMs
            };
        }
    }
    return { locked: false, delayMs };
};

module.exports = {
    normalizeZone,
    isSameZone,
    isSafeZone,
    getCombatLockDelayMs,
    checkCombatLock
};
