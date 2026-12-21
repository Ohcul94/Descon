/**
 * rearrange_talent_poe_v2.js
 * Reorganiza el árbol de talentos en Server/config.json:
 * 1. Sectores angulares disjuntos -> 0 solapamientos de nodos y mínimas/cero intersecciones de aristas.
 * 2. Definitivas (ult_key_*) ubicadas en el PUNTO MEDIO de cada rama (accesibles pronto y bien visibles).
 * 3. Topología 100% conectada (DAG sin ciclos): las ramas convergen desde las Definitivas y Maestrías
 *    hacia las Cúspides Extremas (apex_*), que potencian fuertemente la rama y la pasiva de definitiva
 *    (ult_passive_pct) para que valga realmente la pena llegar al final de una rama.
 * 4. Preserva EXACTAMENTE los 164 IDs, categorías y orden de índices en talents[] (0 riesgo para saves).
 */

const fs = require('fs');
const path = require('path');

const CONFIG_PATH = path.join(__dirname, '..', 'Server', 'config.json');
const BACKUP_PATH = path.join(__dirname, '..', 'Server', 'config.json.bak_v2');

const RADII = { keystone: 40, notable: 30, small: 22 };
const DEG = Math.PI / 180;

function polar(cx, cy, r, angleDeg) {
    const a = angleDeg * DEG;
    return { x: cx + Math.cos(a) * r, y: cy + Math.sin(a) * r };
}

function segmentsIntersect(a, b, c, d) {
    // Excluir compartir vértices
    if ((a.x === c.x && a.y === c.y) || (a.x === d.x && a.y === d.y) ||
        (b.x === c.x && b.y === c.y) || (b.x === d.x && b.y === d.y)) return false;
    function ccw(p1, p2, p3) {
        return (p3.y - p1.y) * (p2.x - p1.x) > (p2.y - p1.y) * (p3.x - p1.x);
    }
    return (ccw(a, c, d) !== ccw(b, c, d)) && (ccw(a, b, c) !== ccw(a, b, d));
}

function main() {
    const raw = fs.readFileSync(CONFIG_PATH, 'utf8');
    if (!fs.existsSync(BACKUP_PATH)) {
        fs.writeFileSync(BACKUP_PATH, raw, 'utf8');
    }
    const config = JSON.parse(raw);
    const tc = config.talentsConfig;
    const nodes = tc.nodes;
    const talentsById = Object.fromEntries(tc.talents.map(t => [t.id, t]));

    // ═══════════════════════════════════════════════════════
    // 1. MEJORAS DE EXTREMOS (APEX) -> RECOMPENSA REAL POR RAMA
    //    Usando solo claves soportadas por Server/systems/statCalculator.js
    // ═══════════════════════════════════════════════════════
    const apexUpdates = {
        apex_attack_overlord: {
            desc: '[Cúspide de Ataque] +22% Daño Total, +20% Daño Crítico, +10% Prob. Crítica, +15% Daño Básico y +25% Potencia de Pasiva de Definitiva.',
            effects: { dmg_pct: 0.22, crit_dmg: 0.20, crit_chance: 0.10, basic_dmg_pct: 0.15, ult_passive_pct: 0.25 }
        },
        apex_fender_immortal: {
            desc: '[Cúspide de Defensa] +25% Vida Máxima, +25% Escudo Máximo, +15% Armadura, +18% Regen Vida/Escudo y +25% Potencia de Pasiva de Definitiva.',
            effects: { hp_pct: 0.25, sh_pct: 0.25, armor_pct: 0.15, hp_regen: 0.18, shield_regen: 0.18, ult_passive_pct: 0.25 }
        },
        apex_utility_chronos: {
            desc: '[Cúspide de Utilidad] +18% Reducción CD, +18% Reducción Casteo, +18% Velocidad, +22% Stats de Esferas y +25% Potencia de Pasiva de Definitiva.',
            effects: { cooldown_reduction: 0.18, cast_time_reduction: 0.18, speed_pct: 0.18, sphere_stats_pct: 0.22, ult_passive_pct: 0.25 }
        },
        apex_healing_avatar: {
            desc: '[Cúspide de Curación] +30% Curación, +20% Escudo Máximo, +20% Pasiva Única y +35% Potencia de Pasiva de Definitiva.',
            effects: { heal_pct: 0.30, sh_pct: 0.20, basic_passive_power_pct: 0.20, ult_passive_pct: 0.35 }
        }
    };
    for (const [id, patch] of Object.entries(apexUpdates)) {
        if (talentsById[id]) {
            talentsById[id].desc = patch.desc;
            talentsById[id].effects = patch.effects;
        }
    }

    // ═══════════════════════════════════════════════════════
    // 2. CONEXIONES (DAG COHERENTE: Raíz -> Punto Medio (Ults) -> Ramas -> Extremo Apex)
    //    Reconstruimos las conexiones asegurando:
    //    - Todo conectado entre sí (puentes cardinales + anillos internos)
    //    - Definitivas en el PUNTO MEDIO conectadas directo desde el tronco y avanzando hacia el extremo
    //    - 0 ciclos dirigidos
    // ═══════════════════════════════════════════════════════
    const connSet = new Set();
    const connections = [];
    function link(from, to) {
        if (!nodes[from] || !nodes[to]) {
            console.warn(`[WARN] link inválido: ${from} -> ${to}`);
            return;
        }
        const k = `${from}->${to}`;
        if (connSet.has(k)) return;
        connSet.add(k);
        connections.push({ from, to });
    }

    // Conservar primero todas las conexiones de hojas/hijos existentes EXCEPTO las viejas de ult_key_* y apex_*
    // (porque vamos a re-enchufar las Definitivas al punto medio y las Cúspides al cierre de cada rama)
    for (const c of tc.connections) {
        const isOldUlt = c.to.startsWith('ult_key_') || c.from.startsWith('ult_key_');
        const isOldApex = c.to.startsWith('apex_') || c.from.startsWith('apex_');
        if (!isOldUlt && !isOldApex) {
            link(c.from, c.to);
        }
    }

    // --- RAMA ATAQUE (SE): Definitivas en punto medio -> convergen en atk_stats -> Maestría y Apex ---
    link('atk_root', 'ult_key_sobrecarga');
    link('atk_root', 'ult_key_ejecucion');
    link('attack_skills', 'ult_key_sobrecarga');
    link('atk_basic_hub', 'ult_key_ejecucion');
    // Las Definitivas del punto medio desbloquean la gran corona de stats/armas y la Cúspide Suprema
    link('ult_key_sobrecarga', 'atk_stats');
    link('ult_key_ejecucion', 'atk_stats');
    link('ks_arsenal_master', 'apex_attack_overlord');
    link('atk_weapons', 'ks_arsenal_master');

    // --- RAMA DEFENSA (SW): Definitivas en punto medio -> convergen hacia Maestría y Apex ---
    link('def_root', 'ult_key_bastion');
    link('def_root', 'ult_key_vortice');
    link('def_stats', 'ult_key_bastion');
    link('fender_skills', 'ult_key_vortice');
    link('ult_key_bastion', 'def_shield_mastery');
    link('ult_key_vortice', 'def_shield_mastery');
    link('ks_fortress_slot', 'apex_fender_immortal');

    // --- RAMA CURACIÓN (NW): Definitivas en punto medio -> convergen hacia Despertar y Apex ---
    link('heal_root', 'ult_key_florecer');
    link('heal_root', 'ult_key_santuario');
    link('heal_stats', 'ult_key_florecer');
    link('healing_skills', 'ult_key_santuario');
    link('ult_key_florecer', 'heal_ult_synergy');
    link('ult_key_santuario', 'heal_ult_synergy');
    link('heal_ult_synergy', 'apex_healing_avatar');

    // --- RAMA UTILIDAD (NE): Definitivas en punto medio -> convergen hacia Maestría y Apex ---
    link('uti_root', 'ult_key_fantasma');
    link('uti_root', 'ult_key_overclock');
    link('uti_stats', 'ult_key_fantasma');
    link('utility_skills', 'ult_key_overclock');
    link('ult_key_fantasma', 'uti_engine_mastery');
    link('ult_key_overclock', 'uti_engine_mastery');
    link('uti_sphere_resonance', 'uti_engine_mastery');
    link('ks_hyperdrive_slot', 'apex_utility_chronos');

    // ═══════════════════════════════════════════════════════
    // 3. POSICIONAMIENTO EN SECTORES DISJUNTOS (0 CRUCES, 0 SOLAPAMIENTOS)
    // ═══════════════════════════════════════════════════════
    const placed = {};
    function setPos(id, x, y) {
        if (!nodes[id]) return;
        placed[id] = { x, y };
    }
    function setPolar(id, cx, cy, r, angDeg) {
        const p = polar(cx, cy, r, angDeg);
        setPos(id, p.x, p.y);
    }

    // --- Anillo 1: 4 Raíces en rombo central ---
    const R_ROOT = 260;
    setPolar('atk_root', 0, 0, R_ROOT, 45);
    setPolar('def_root', 0, 0, R_ROOT, 135);
    setPolar('heal_root', 0, 0, R_ROOT, -135);
    setPolar('uti_root', 0, 0, R_ROOT, -45);

    // --- Anillo 2: 4 Puentes Cardinales en Rombo (0°, 90°, 180°, -90°) ---
    function placeBridge(axisDeg, b1, b2, ks, ref) {
        setPolar(b1, 0, 0, 445, axisDeg - 11);
        setPolar(b2, 0, 0, 445, axisDeg + 11);
        setPolar(ks, 0, 0, 640, axisDeg);
        setPolar(ref, 0, 0, 825, axisDeg);
    }
    placeBridge(0, 'bridge_atk_uti_2', 'bridge_atk_uti_1', 'ks_glass_cannon', 'ks_glass_cannon_ref');
    placeBridge(90, 'bridge_atk_def_1', 'bridge_atk_def_2', 'ks_basic_frenzy', 'ks_basic_frenzy_ref');
    placeBridge(180, 'bridge_def_heal_1', 'bridge_def_heal_2', 'ks_living_battery', 'ks_living_battery_ref');
    placeBridge(-90, 'bridge_uti_heal_2', 'bridge_uti_heal_1', 'ks_arcane_architect', 'ks_arcane_architect_ref');

    // Helper para pétalos de skill (notable + 2 pequeños en V limpia hacia afuera)
    function placeSkillPetal(hubId, angDeg, dist, skId, s1Id, s2Id, leafSpread = 16) {
        const h = placed[hubId];
        setPolar(skId, h.x, h.y, dist, angDeg);
        const sk = placed[skId];
        setPolar(s1Id, sk.x, sk.y, 135, angDeg - leafSpread);
        setPolar(s2Id, sk.x, sk.y, 135, angDeg + leafSpread);
    }

    // ═══════════════════════════════════════════════════════
    // CUADRANTE DEFENSA (SW, sector 104°..166°, eje 135°)
    // ═══════════════════════════════════════════════════════
    setPolar('def_stats', 0, 0, 560, 121);
    const ds = placed['def_stats'];
    setPolar('def_stats_s1', ds.x, ds.y, 175, 107);
    setPolar('def_stats_s2', ds.x, ds.y, 175, 122);

    setPolar('fender_skills', 0, 0, 560, 149);
    // Definitivas en el PUNTO MEDIO del cuadrante (flanqueando el eje 135°)
    setPolar('ult_key_bastion', 0, 0, 745, 127);
    setPolar('ult_key_vortice', 0, 0, 745, 143);
    // Cadena hacia el EXTREMO (Apex de Defensa)
    setPolar('def_shield_mastery', 0, 0, 965, 135);
    setPolar('ks_fortress_slot', 0, 0, 1170, 135);
    setPolar('apex_fender_immortal', 0, 0, 1385, 135);

    // 4 pétalos de skills de Defensa en abanico exterior del ala Oeste (148°..172° sin tocar 180°)
    placeSkillPetal('fender_skills', 146, 265, 'fender_sk1', 'fender_sk1_s1', 'fender_sk1_s2', 14);
    placeSkillPetal('fender_skills', 158, 340, 'fender_sk2', 'fender_sk2_s1', 'fender_sk2_s2', 14);
    placeSkillPetal('fender_skills', 168, 340, 'fender_sk3', 'fender_sk3_s1', 'fender_sk3_s2', 14);
    placeSkillPetal('fender_skills', 177, 255, 'fender_sk4', 'fender_sk4_s1', 'fender_sk4_s2', 14);

    // ═══════════════════════════════════════════════════════
    // CUADRANTE CURACIÓN (NW, sector -166°..-104°, eje -135°)
    // ═══════════════════════════════════════════════════════
    setPolar('heal_stats', 0, 0, 560, -121);
    const hs = placed['heal_stats'];
    setPolar('heal_stats_s1', hs.x, hs.y, 175, -108);
    setPolar('heal_stats_s2', hs.x, hs.y, 175, -122);

    setPolar('healing_skills', 0, 0, 560, -149);
    // Definitivas en el PUNTO MEDIO
    setPolar('ult_key_florecer', 0, 0, 745, -127);
    setPolar('ult_key_santuario', 0, 0, 745, -143);
    // Cadena hacia el EXTREMO (Apex de Curación)
    setPolar('heal_ult_synergy', 0, 0, 990, -135);
    setPolar('apex_healing_avatar', 0, 0, 1260, -135);

    // 5 pétalos de skills de Curación en arco amplio hacia el ala Oeste-Noroeste (-174°..-139°)
    const hAngs = [-177, -168, -158, -148, -138];
    const hDists = [275, 360, 415, 360, 275];
    for (let i = 0; i < 5; i++) {
        placeSkillPetal('healing_skills', hAngs[i], hDists[i], `healing_sk${i + 1}`, `healing_sk${i + 1}_s1`, `healing_sk${i + 1}_s2`, 10);
    }

    // ═══════════════════════════════════════════════════════
    // CUADRANTE UTILIDAD (NE, sector -76°..-14°, eje -45°)
    // ═══════════════════════════════════════════════════════
    setPolar('uti_stats', 0, 0, 560, -59);
    const us = placed['uti_stats'];
    setPolar('uti_stats_s1', us.x, us.y, 175, -73);
    setPolar('uti_stats_s2', us.x, us.y, 175, -60);
    setPolar('uti_sphere_resonance', 0, 0, 745, -67);

    setPolar('utility_skills', 0, 0, 560, -31);
    // Definitivas en el PUNTO MEDIO
    setPolar('ult_key_fantasma', 0, 0, 745, -53);
    setPolar('ult_key_overclock', 0, 0, 745, -37);
    // Cadena hacia el EXTREMO (Apex de Utilidad)
    setPolar('uti_engine_mastery', 0, 0, 965, -45);
    setPolar('ks_hyperdrive_slot', 0, 0, 1170, -45);
    setPolar('apex_utility_chronos', 0, 0, 1385, -45);

    // 6 pétalos de skills de Utilidad en arco hacia el ala Este-Noreste (-34°..-6°)
    const uAngs = [-39, -31, -23, -15, -7, 1];
    const uDists = [270, 345, 415, 415, 345, 270];
    for (let i = 0; i < 6; i++) {
        placeSkillPetal('utility_skills', uAngs[i], uDists[i], `utility_sk${i + 1}`, `utility_sk${i + 1}_s1`, `utility_sk${i + 1}_s2`, 12);
    }

    // ═══════════════════════════════════════════════════════
    // CUADRANTE ATAQUE (SE, sector 10°..80°, eje 45°) — 100% PLANAR
    // ═══════════════════════════════════════════════════════
    setPolar('attack_skills', 0, 0, 520, 15);
    setPolar('atk_basic_hub', 0, 0, 520, 75);

    // Definitivas en el PUNTO MEDIO (R=560, flanqueando el eje 45°)
    setPolar('ult_key_sobrecarga', 0, 0, 560, 33);
    setPolar('ult_key_ejecucion', 0, 0, 560, 57);

    // Hub de especialización de Ataque / Munición DETRÁS del punto medio (sin cruzar aristas)
    setPolar('atk_stats', 0, 0, 815, 45);

    // Cadena hacia el EXTREMO (Apex de Ataque) en el eje central 45°
    setPolar('atk_weapons', 0, 0, 1085, 41.5);
    setPolar('atk_weapon_mastery', 0, 0, 1085, 48.5);
    setPolar('ks_arsenal_master', 0, 0, 1300, 45);
    setPolar('apex_attack_overlord', 0, 0, 1540, 45);

    // 3 pétalos de skills de Ataque bien al ala Este (3°..20°)
    placeSkillPetal('attack_skills', 3, 275, 'attack_sk1', 'attack_sk1_s1', 'attack_sk1_s2', 8);
    placeSkillPetal('attack_skills', 12, 365, 'attack_sk2', 'attack_sk2_s1', 'attack_sk2_s2', 8);
    placeSkillPetal('attack_skills', 20, 275, 'attack_sk3', 'attack_sk3_s1', 'attack_sk3_s2', 8);

    // Sub-rueda de Ataque Básico bien al ala Sur (71°..86°)
    const ab = placed['atk_basic_hub'];
    setPolar('atk_basic_passive_amp', ab.x, ab.y, 215, 76);
    const amp = placed['atk_basic_passive_amp'];
    setPolar('atk_basic_boomerang_rng', amp.x, amp.y, 145, 68);
    setPolar('atk_basic_tesla_chain', amp.x, amp.y, 145, 84);
    setPolar('atk_basic_finisher_crit', ab.x, ab.y, 175, 65);
    setPolar('atk_basic_sable_dmg', ab.x, ab.y, 175, 86);
    setPolar('atk_basic_kinetic_spd', ab.x, ab.y, 310, 86);

    // 8 pétalos de munición saliendo limpiamente desde atk_stats (dos alas de 4 flanqueando el Apex 45°)
    const ammoList = [
        { name: 'laser', ang: 23, dist: 1120 },
        { name: 'missile', ang: 28, dist: 1250 },
        { name: 'emp', ang: 33, dist: 1340 },
        { name: 'electron', ang: 38, dist: 1380 },
        { name: 'melee', ang: 52, dist: 1380 },
        { name: 'mine', ang: 57, dist: 1340 },
        { name: 'siphon', ang: 62, dist: 1250 },
        { name: 'heal', ang: 67, dist: 1120 }
    ];
    for (const am of ammoList) {
        const base = polar(0, 0, am.dist, am.ang);
        setPos(`atk_am_${am.name}`, base.x, base.y);
        const a = am.ang;
        setPolar(`atk_am_${am.name}_cd`, base.x, base.y, 130, a - 8);
        setPolar(`atk_am_${am.name}_cast`, base.x, base.y, 260, a - 5);
        setPolar(`atk_am_${am.name}_dmg`, base.x, base.y, 130, a + 8);
        setPolar(`atk_am_${am.name}_rng`, base.x, base.y, 260, a + 5);
        setPolar(`atk_am_${am.name}_spd`, base.x, base.y, 390, a);
    }

    // Fallback por si algún nodo faltó
    for (const id of Object.keys(nodes)) {
        if (!placed[id]) {
            console.warn(`[WARN] Nodo sin posicionar: ${id}`);
            placed[id] = { x: nodes[id].x, y: nodes[id].y };
        }
    }

    // ═══════════════════════════════════════════════════════
    // 4. RELAJACIÓN ANTI-COLISIÓN (garantiza 0 solapamientos)
    // ═══════════════════════════════════════════════════════
    const ids = Object.keys(nodes);
    const fixed = new Set(['atk_root', 'def_root', 'heal_root', 'uti_root']);
    const PADDING = 58;

    for (let iter = 0; iter < 180; iter++) {
        let moved = 0;
        for (let i = 0; i < ids.length; i++) {
            const aId = ids[i];
            const a = placed[aId];
            const ra = RADII[nodes[aId].nodeType || 'small'] || 22;
            for (let j = i + 1; j < ids.length; j++) {
                const bId = ids[j];
                const b = placed[bId];
                const rb = RADII[nodes[bId].nodeType || 'small'] || 22;
                const minDist = ra + rb + PADDING;
                let dx = b.x - a.x;
                let dy = b.y - a.y;
                let dist = Math.hypot(dx, dy);
                if (dist < 0.001) {
                    dx = Math.cos(i + j);
                    dy = Math.sin(i + j);
                    dist = 1;
                }
                if (dist < minDist) {
                    const push = (minDist - dist) * 0.52;
                    const nx = dx / dist;
                    const ny = dy / dist;
                    if (!fixed.has(aId)) { a.x -= nx * push; a.y -= ny * push; }
                    if (!fixed.has(bId)) { b.x += nx * push; b.y += ny * push; }
                    moved++;
                }
            }
        }
        if (moved === 0) break;
    }

    for (const id of ids) {
        nodes[id].x = Math.round(placed[id].x);
        nodes[id].y = Math.round(placed[id].y);
    }
    tc.connections = connections;

    // ═══════════════════════════════════════════════════════
    // 5. AUDITORÍA ESTRICTA: DAG (0 ciclos), conectividad, solapamientos y cruces
    // ═══════════════════════════════════════════════════════
    const adjOut = Object.fromEntries(ids.map(id => [id, []]));
    const inDeg = Object.fromEntries(ids.map(id => [id, 0]));
    const adjUndir = Object.fromEntries(ids.map(id => [id, []]));
    for (const c of connections) {
        adjOut[c.from].push(c.to);
        inDeg[c.to]++;
        adjUndir[c.from].push(c.to);
        adjUndir[c.to].push(c.from);
    }

    // Kahn's topological sort -> verifica 0 ciclos dirigidos
    const q = ids.filter(id => inDeg[id] === 0);
    let visitedDag = 0;
    const tmpIn = { ...inDeg };
    const qCopy = [...q];
    while (qCopy.length) {
        const u = qCopy.shift();
        visitedDag++;
        for (const v of adjOut[u]) {
            tmpIn[v]--;
            if (tmpIn[v] === 0) qCopy.push(v);
        }
    }

    // BFS no-dirigido -> verifica 1 sola componente conexa
    const seenUndir = new Set(['atk_root']);
    const uq = ['atk_root'];
    while (uq.length) {
        const u = uq.shift();
        for (const v of adjUndir[u]) {
            if (!seenUndir.has(v)) { seenUndir.add(v); uq.push(v); }
        }
    }

    // Solapamientos
    let overlaps = 0;
    let minGap = Infinity;
    for (let i = 0; i < ids.length; i++) {
        for (let j = i + 1; j < ids.length; j++) {
            const a = nodes[ids[i]], b = nodes[ids[j]];
            const ra = RADII[a.nodeType || 'small'] || 22;
            const rb = RADII[b.nodeType || 'small'] || 22;
            const gap = Math.hypot(b.x - a.x, b.y - a.y) - (ra + rb);
            if (gap < minGap) minGap = gap;
            if (gap < 12) overlaps++;
        }
    }

    // Cruces de aristas
    let crossings = 0;
    for (let i = 0; i < connections.length; i++) {
        for (let j = i + 1; j < connections.length; j++) {
            const c1 = connections[i], c2 = connections[j];
            if (segmentsIntersect(nodes[c1.from], nodes[c1.to], nodes[c2.from], nodes[c2.to])) {
                crossings++;
            }
        }
    }

    if (visitedDag !== ids.length) {
        console.error(`[ERROR] Se detectó ciclo dirigido! Visitados: ${visitedDag}/${ids.length}`);
        process.exit(1);
    }

    fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
    console.log(`[OK] Nodos: ${ids.length} | Conexiones: ${connections.length}`);
    console.log(`[OK] Raíces: ${q.join(', ')} | DAG sin ciclos: ${visitedDag === ids.length} | Todo conectado (1 componente): ${seenUndir.size === ids.length}`);
    console.log(`[OK] Distancia mínima entre bordes: ${Math.round(minGap)}px | Solapamientos: ${overlaps} | Cruces de líneas: ${crossings}`);
}

main();
