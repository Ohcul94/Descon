/**
 * deathRecap.js
 * Sistema liviano en RAM para generar un Recap de Muerte estilo MOBA ("qué te mató y cómo").
 * Acumula por sesión de combate completa (mientras sigas en combate no borra daño previo),
 * ocupando memoria constante O(1) sin tocar MongoDB ni emitir tráfico extra hasta morir.
 */

const OUT_OF_COMBAT_RESET_MS = 15000;

const SOURCE_LABELS = {
    laser: 'Rayo Láser',
    missile: 'Misil Rastreador',
    mine: 'Mina de Proximidad',
    melee: 'Ataque Melee',
    electron: 'Electrón',
    emp: 'Pulso EMP',
    siphon: 'Robo de Vida',
    heal: 'Curativa',
    mega_laser: 'Mega Láser',
    ice_missile: 'Misil de Hielo',
    bomb: 'Lanzador de Bombas',
    meteor: 'Lluvia de Meteoros',
    fireball: 'Bola de Fuego Dinámica',
    cone_cast: 'Ataque en Cono',
    circle_cast: 'Explosión Circular',
    melee_slash: 'Hachazo Melee',
    whip_summon: 'Invocación de Látigo',
    whip: 'Invocación de Látigo',
    tank_judgment: 'El Juicio del Coloso',
    healer_totems: 'Tótems de Curación',
    ice_storm: 'Tormenta de Hielo',
    hook: 'Gancho Abisal',
    ascension: 'Ascensión Telúrica',
    burrow: 'Emboscada Subterránea',
    enraizada: 'Enraizada',
    spin_ring: 'Giro de Lillia',
    worm_boomerang: 'Gusanos Bumerán',
    worm: 'Gusanos Bumerán',
    wind_wall: 'Muro de Viento',
    survival_dome: 'Domo de Supervivencia',
    choque_devastador: 'Choque Devastador',
    orbital_strike: 'Ataque Orbital',
    strange_dimension: 'Dimensión Extraña',
    polymorph: 'Polimorfia',
    sobrecarga: 'Sobrecarga',
    aura_damage: 'Aura de Vacío',
    sleep: 'Inducir Sueño',
    bleed: 'Sangrado',
    poison: 'Veneno',
    burn: 'Quemadura',
    root: 'Raíces',
    debuff: 'Estado Alterado',
    radiation: 'Radiación Ambiental',
    vortex: 'Vórtice Gravitacional',
    reflect: 'Escudo Reflectante',
    kamikaze: 'Explosión Kamikaze',
    execution: 'Ejecución Directa',
    combo_aoe: 'Combo Elemental',
    ram: 'Embestida',
    charge: 'Carga',
    aura: 'Aura de Vacío',
    clone: 'Clonación',
    pvp: 'Ataque PvP',
    pve: 'Ataque Enemigo'
};

function formatSourceName(rawId, fallback = 'Ataque', state = null) {
    if (!rawId) return fallback;
    const key = String(rawId).trim();
    const lower = key.toLowerCase();
    // Priorizar nombre configurado en config.json si existe
    const cfgMech = state?.SERVER_CONFIG?.mechanicsLib?.[key] || state?.SERVER_CONFIG?.mechanicsLib?.[lower];
    if (cfgMech && cfgMech.name) return String(cfgMech.name);
    const cfgSkill = state?.SERVER_CONFIG?.skillsData?.[key];
    if (cfgSkill && cfgSkill.name) return String(cfgSkill.name);
    if (SOURCE_LABELS[key]) return SOURCE_LABELS[key];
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

function _createEmptyRecapState(now) {
    return {
        firstTs: now,
        lastTs: now,
        totalDamage: 0,
        totalShieldDmg: 0,
        totalHpDmg: 0,
        healingReceived: 0,
        killingBlow: null,
        attackers: {}
    };
}

/**
 * Registra una instancia de daño recibido por el jugador acumulándola en la sesión de combate actual.
 * Solo reinicia si el jugador estuvo fuera de combate más de OUT_OF_COMBAT_RESET_MS sin recibir daño.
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

    if (!p._deathRecapState || (now - p._deathRecapState.lastTs > OUT_OF_COMBAT_RESET_MS)) {
        p._deathRecapState = _createEmptyRecapState(now);
    }

    const rec = p._deathRecapState;
    rec.lastTs = now;
    rec.totalDamage += totalDmg;
    rec.totalShieldDmg += shieldDmg;
    rec.totalHpDmg += hpDmg;

    const attackerId = hitInfo.attackerId ? String(hitInfo.attackerId) : 'unknown';
    const attackerKind = resolveAttackerKind(attackerId, state, hitInfo.attackerKind);
    const attackerName = resolveAttackerName(attackerId, state, hitInfo.attackerName);
    const sourceId = hitInfo.sourceId ? String(hitInfo.sourceId) : (hitInfo.sourceCategory || 'attack');
    const sourceName = hitInfo.sourceName ? String(hitInfo.sourceName) : formatSourceName(sourceId, 'Ataque', state);
    const sourceCategory = hitInfo.sourceCategory ? String(hitInfo.sourceCategory) : 'attack';
    const isCrit = !!hitInfo.isCrit;

    const aKey = `${attackerKind}:${attackerName}`;
    if (!rec.attackers[aKey]) {
        rec.attackers[aKey] = {
            attackerId,
            attackerName,
            attackerKind,
            totalDamage: 0,
            shieldDmg: 0,
            hpDmg: 0,
            hits: 0,
            sources: {}
        };
    }
    const aEntry = rec.attackers[aKey];
    aEntry.totalDamage += totalDmg;
    aEntry.shieldDmg += shieldDmg;
    aEntry.hpDmg += hpDmg;
    aEntry.hits += 1;

    const sKey = `${sourceCategory}:${sourceName}`;
    if (!aEntry.sources[sKey]) {
        aEntry.sources[sKey] = {
            sourceId,
            sourceName,
            sourceCategory,
            damage: 0,
            shieldDmg: 0,
            hpDmg: 0,
            hits: 0,
            crits: 0
        };
    }
    const sEntry = aEntry.sources[sKey];
    sEntry.damage += totalDmg;
    sEntry.shieldDmg += shieldDmg;
    sEntry.hpDmg += hpDmg;
    sEntry.hits += 1;
    if (isCrit) sEntry.crits += 1;

    rec.killingBlow = {
        attackerName,
        attackerKind,
        sourceName,
        sourceCategory,
        damage: totalDmg,
        isCrit
    };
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
    const now = Date.now();
    if (!p._deathRecapState || (now - p._deathRecapState.lastTs > OUT_OF_COMBAT_RESET_MS)) {
        return; // Solo acumula curación mientras el combate está activo
    }
    p._deathRecapState.healingReceived += heal;
}

function resetDeathRecap(p) {
    if (!p) return;
    p._deathRecapState = null;
    p._deathRecapSent = false;
    p._lastDeathDropSummary = null;
}

function buildDeathRecapPayload(p, state, fallbackKiller = null) {
    const rec = p?._deathRecapState;
    const totalDamage = rec ? rec.totalDamage : 0;

    const attackers = rec
        ? Object.values(rec.attackers)
            .sort((a, b) => b.totalDamage - a.totalDamage)
            .slice(0, 6)
            .map(a => {
                const sources = Object.values(a.sources)
                    .sort((x, y) => y.damage - x.damage)
                    .slice(0, 8)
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
            })
        : [];

    const killingBlow = (rec && rec.killingBlow)
        ? rec.killingBlow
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
        combatDurationMs: rec ? Math.max(0, rec.lastTs - rec.firstTs) : 0,
        totalDamage,
        totalShieldDmg: rec ? rec.totalShieldDmg : 0,
        totalHpDmg: rec ? rec.totalHpDmg : 0,
        healingReceived: rec ? Math.round(rec.healingReceived) : 0,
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
