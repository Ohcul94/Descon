/**
 * deathRecap.js
 * Sistema liviano en RAM para generar un Recap de Muerte estilo MOBA ("qué te mató y cómo").
 * Mantiene solo los últimos segundos de combate por jugador, sin tocar MongoDB ni emitir tráfico extra hasta morir.
 */

const RECAP_WINDOW_MS = 18000;
const MAX_RECAP_HITS = 40;

const SOURCE_LABELS = {
    laser: 'Láser',
    missile: 'Misil',
    mine: 'Mina',
    melee: 'Ataque Melee',
    electron: 'Electrón',
    emp: 'Pulso EMP',
    siphon: 'Robo de Vida',
    heal: 'Curativa',
    mega_laser: 'Mega Láser',
    ice_missile: 'Misil Criogénico',
    bomb: 'Bomba de Plasma',
    meteor: 'Meteorito',
    fireball: 'Bola de Fuego',
    cone_cast: 'Cono de Energía',
    circle_cast: 'Explosión Radial',
    melee_slash: 'Tajo Cercano',
    whip_summon: 'Látigo Dominante',
    tank_judgment: 'Juicio del Coloso',
    healer_totems: 'Tótem Corrupto',
    ice_storm: 'Tormenta Helada',
    hook: 'Gancho Magnético',
    ascension: 'Ascensión',
    sleep: 'Pesadilla',
    bleed: 'Sangrado',
    poison: 'Veneno',
    burn: 'Quemadura',
    root: 'Raíces',
    debuff: 'Estado Alterado',
    radiation: 'Radiación Ambiental',
    vortex: 'Vórtice Gravitacional',
    reflect: 'Reflejo de Daño',
    kamikaze: 'Explosión Kamikaze',
    execution: 'Ejecución Mortal',
    combo_aoe: 'Combo Elemental',
    ram: 'Embestida',
    charge: 'Carga Brutal',
    aura: 'Aura Hostil',
    clone: 'Clon Hostil',
    pvp: 'Ataque PvP',
    pve: 'Ataque Enemigo'
};

function formatSourceName(rawId, fallback = 'Ataque') {
    if (!rawId) return fallback;
    const key = String(rawId).trim();
    if (SOURCE_LABELS[key]) return SOURCE_LABELS[key];
    const lower = key.toLowerCase();
    if (SOURCE_LABELS[lower]) return SOURCE_LABELS[lower];
    return key;
}

function resolveAttackerName(attackerId, state, fallbackName = null) {
    if (fallbackName) return String(fallbackName);
    if (!attackerId) return 'Peligro Desconocido';
    const idStr = String(attackerId);
    if (idStr === 'environment' || idStr === 'radiation') return 'Ambiente del Sector';
    if (idStr === 'vortex') return 'Vórtice Gravitacional';
    if (idStr === 'sleep') return 'Pesadilla';
    if (idStr === 'debuff') return 'Daño Prolongado';
    if (state) {
        if (state.players && state.players[idStr]) {
            return state.players[idStr].user || state.players[idStr].username || 'Piloto Hostil';
        }
        if (state.enemies && state.enemies[idStr]) {
            const e = state.enemies[idStr];
            const cfg = state.SERVER_CONFIG?.enemyModels?.[e.type];
            return cfg?.name || e.name || `Enemigo ${e.type || ''}`.trim();
        }
    }
    return idStr;
}

function resolveAttackerKind(attackerId, state, explicitKind = null) {
    if (explicitKind) return explicitKind;
    const idStr = String(attackerId || '');
    if (['environment', 'radiation', 'vortex', 'sleep', 'debuff'].includes(idStr)) return 'env';
    if (state?.players?.[idStr]) return 'player';
    if (state?.enemies?.[idStr]) return 'enemy';
    return 'enemy';
}

/**
 * Registra una instancia de daño recibido por el jugador.
 * Acepta shieldDmg/hpDmg explícitos o un damage total aproximado.
 */
function recordPlayerDamageHit(p, hitInfo = {}, state = null) {
    if (!p || !hitInfo) return;
    const now = hitInfo.ts || Date.now();

    let shieldDmg = Math.max(0, Math.round(Number(hitInfo.shieldDmg) || 0));
    let hpDmg = Math.max(0, Math.round(Number(hitInfo.hpDmg) || 0));
    const rawTotal = Math.max(0, Math.round(Number(hitInfo.damage) || 0));

    if (shieldDmg === 0 && hpDmg === 0 && rawTotal > 0) {
        hpDmg = rawTotal;
    }

    const totalDmg = shieldDmg + hpDmg;
    if (totalDmg <= 0) return;

    if (!Array.isArray(p._deathRecapHits)) {
        p._deathRecapHits = [];
    } else if (p._deathRecapHits.length > 0) {
        const lastTs = p._deathRecapHits[p._deathRecapHits.length - 1].ts || 0;
        if (now - lastTs > RECAP_WINDOW_MS) {
            p._deathRecapHits = [];
            p._deathRecapHeal = 0;
        }
    }

    // Purgar hits fuera de ventana
    while (p._deathRecapHits.length > 0 && (now - p._deathRecapHits[0].ts > RECAP_WINDOW_MS)) {
        p._deathRecapHits.shift();
    }

    const attackerId = hitInfo.attackerId ? String(hitInfo.attackerId) : 'unknown';
    const attackerKind = resolveAttackerKind(attackerId, state, hitInfo.attackerKind);
    const attackerName = resolveAttackerName(attackerId, state, hitInfo.attackerName);
    const sourceId = hitInfo.sourceId ? String(hitInfo.sourceId) : (hitInfo.sourceCategory || 'attack');
    const sourceName = hitInfo.sourceName ? String(hitInfo.sourceName) : formatSourceName(sourceId, 'Ataque');
    const sourceCategory = hitInfo.sourceCategory ? String(hitInfo.sourceCategory) : 'attack';

    p._deathRecapHits.push({
        ts: now,
        attackerId,
        attackerName,
        attackerKind,
        sourceId,
        sourceName,
        sourceCategory,
        shieldDmg,
        hpDmg,
        totalDmg,
        isCrit: !!hitInfo.isCrit
    });

    if (p._deathRecapHits.length > MAX_RECAP_HITS) {
        p._deathRecapHits.shift();
    }
}

/**
 * Helper para calcular shieldDmg y hpDmg exactos cuando se aplica daño al jugador.
 */
function computeSplitDamage(p, dmg) {
    const amount = Math.max(0, Math.round(Number(dmg) || 0));
    if (!p || amount <= 0) return { shieldDmg: 0, hpDmg: 0 };
    const curShield = Math.max(0, Number(p.shield) || 0);
    const shieldDmg = Math.min(curShield, amount);
    const hpDmg = Math.max(0, amount - shieldDmg);
    return { shieldDmg, hpDmg };
}

function recordPlayerHealHit(p, amount) {
    if (!p) return;
    const heal = Math.max(0, Math.round(Number(amount) || 0));
    if (heal <= 0) return;
    p._deathRecapHeal = (p._deathRecapHeal || 0) + heal;
}

function resetDeathRecap(p) {
    if (!p) return;
    p._deathRecapHits = [];
    p._deathRecapHeal = 0;
    p._deathRecapSent = false;
    p._lastDeathDropSummary = null;
}

function buildDeathRecapPayload(p, state, fallbackKiller = null) {
    const now = Date.now();
    const rawHits = Array.isArray(p?._deathRecapHits)
        ? p._deathRecapHits.filter(h => (now - h.ts) <= RECAP_WINDOW_MS)
        : [];

    const attackersMap = new Map();
    let totalDamage = 0;
    let totalShieldDmg = 0;
    let totalHpDmg = 0;
    let firstTs = rawHits.length > 0 ? rawHits[0].ts : now;
    let lastTs = rawHits.length > 0 ? rawHits[rawHits.length - 1].ts : now;

    for (const h of rawHits) {
        totalDamage += h.totalDmg;
        totalShieldDmg += h.shieldDmg;
        totalHpDmg += h.hpDmg;

        const aKey = `${h.attackerKind}:${h.attackerName}`;
        if (!attackersMap.has(aKey)) {
            attackersMap.set(aKey, {
                attackerId: h.attackerId,
                attackerName: h.attackerName,
                attackerKind: h.attackerKind,
                totalDamage: 0,
                shieldDmg: 0,
                hpDmg: 0,
                hits: 0,
                sourcesMap: new Map()
            });
        }
        const aEntry = attackersMap.get(aKey);
        aEntry.totalDamage += h.totalDmg;
        aEntry.shieldDmg += h.shieldDmg;
        aEntry.hpDmg += h.hpDmg;
        aEntry.hits += 1;

        const sKey = `${h.sourceCategory}:${h.sourceName}`;
        if (!aEntry.sourcesMap.has(sKey)) {
            aEntry.sourcesMap.set(sKey, {
                sourceId: h.sourceId,
                sourceName: h.sourceName,
                sourceCategory: h.sourceCategory,
                damage: 0,
                shieldDmg: 0,
                hpDmg: 0,
                hits: 0,
                crits: 0
            });
        }
        const sEntry = aEntry.sourcesMap.get(sKey);
        sEntry.damage += h.totalDmg;
        sEntry.shieldDmg += h.shieldDmg;
        sEntry.hpDmg += h.hpDmg;
        sEntry.hits += 1;
        if (h.isCrit) sEntry.crits += 1;
    }

    const attackers = Array.from(attackersMap.values())
        .sort((a, b) => b.totalDamage - a.totalDamage)
        .slice(0, 5)
        .map(a => {
            const sources = Array.from(a.sourcesMap.values())
                .sort((x, y) => y.damage - x.damage)
                .slice(0, 6)
                .map(s => ({
                    ...s,
                    percent: totalDamage > 0 ? Math.round((s.damage / totalDamage) * 100) : 0
                }));
            return {
                attackerId: a.attackerId,
                attackerName: a.attackerName,
                attackerKind: a.attackerKind,
                totalDamage: a.totalDamage,
                shieldDmg: a.shieldDmg,
                hpDmg: a.hpDmg,
                hits: a.hits,
                percent: totalDamage > 0 ? Math.round((a.totalDamage / totalDamage) * 100) : 0,
                sources
            };
        });

    const lastHit = rawHits.length > 0 ? rawHits[rawHits.length - 1] : null;
    const killingBlow = lastHit
        ? {
            attackerName: lastHit.attackerName,
            attackerKind: lastHit.attackerKind,
            sourceName: lastHit.sourceName,
            sourceCategory: lastHit.sourceCategory,
            damage: lastHit.totalDmg,
            isCrit: lastHit.isCrit
        }
        : (fallbackKiller || {
            attackerName: 'Sector Hostil',
            attackerKind: 'env',
            sourceName: 'Daño Fatal',
            sourceCategory: 'attack',
            damage: 0,
            isCrit: false
        });

    const zoneCfg = state?.SERVER_CONFIG?.mapsConfig?.[String(p?.zone || 1)];
    const zoneName = zoneCfg?.name || `Zona ${p?.zone || 1}`;

    return {
        zone: p?.zone || 1,
        zoneName,
        combatDurationMs: Math.max(0, lastTs - firstTs),
        totalDamage,
        totalShieldDmg,
        totalHpDmg,
        healingReceived: Math.round(p?._deathRecapHeal || 0),
        killingBlow,
        attackers,
        droppedLoot: p?._lastDeathDropSummary || null
    };
}

function emitDeathRecap(p, io, state, fallbackKiller = null) {
    if (!p || !io || !p.socketId || p._deathRecapSent) return;
    p._deathRecapSent = true;
    const payload = buildDeathRecapPayload(p, state, fallbackKiller);
    io.to(p.socketId).emit('deathRecap', payload);
}

module.exports = {
    formatSourceName,
    computeSplitDamage,
    recordPlayerDamageHit,
    recordPlayerHealHit,
    resetDeathRecap,
    buildDeathRecapPayload,
    emitDeathRecap
};
