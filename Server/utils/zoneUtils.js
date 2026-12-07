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

module.exports = {
    normalizeZone,
    isSameZone,
    isSafeZone
};
