/**
 * rearrange_talent_poe_organic.js
 * Reorganiza espacialmente los nodos del árbol de talentos (Server/config.json)
 * en constelaciones orgánicas tipo Path of Exile:
 * - Anillo central en rombo con las 4 raíces
 * - 4 puentes cardinales en diamante hacia Keystones de build y refuerzos
 * - Arcos curvos, pétalos/hojas de skills y coronas orbitales para munición
 * - Relajación anti-colisión para garantizar 0 solapamientos
 *
 * IMPORTANTE: Solo modifica coordenadas (x, y) de talentsConfig.nodes.
 * Preserva 100% los IDs, orden de talents, índices por categoría, efectos y connections.
 */

const fs = require('fs');
const path = require('path');

const CONFIG_PATH = path.join(__dirname, '..', 'Server', 'config.json');
const BACKUP_PATH = path.join(__dirname, '..', 'Server', 'config.json.bak_poe');

const RADII = { keystone: 40, notable: 30, small: 22 };
const DEG = Math.PI / 180;

function polar(cx, cy, r, angleDeg) {
    const a = angleDeg * DEG;
    return { x: Math.round(cx + Math.cos(a) * r), y: Math.round(cy + Math.sin(a) * r) };
}

function main() {
    const raw = fs.readFileSync(CONFIG_PATH, 'utf8');
    if (!fs.existsSync(BACKUP_PATH)) {
        fs.writeFileSync(BACKUP_PATH, raw, 'utf8');
    }
    const config = JSON.parse(raw);
    const tc = config.talentsConfig;
    const nodes = tc.nodes;
    const origCount = Object.keys(nodes).length;

    const placed = {};
    function setPos(id, x, y) {
        if (!nodes[id]) {
            console.warn(`[WARN] Nodo no encontrado: ${id}`);
            return;
        }
        placed[id] = { x: Math.round(x), y: Math.round(y) };
    }
    function setPolar(id, cx, cy, r, angleDeg) {
        const p = polar(cx, cy, r, angleDeg);
        setPos(id, p.x, p.y);
    }

    // ═══════════════════════════════════════════════════════
    // 1. ANILLO CENTRAL (4 raíces en rombo equilibrado)
    // ═══════════════════════════════════════════════════════
    const R_ROOT = 250;
    setPolar('atk_root', 0, 0, R_ROOT, 45);    // SE
    setPolar('def_root', 0, 0, R_ROOT, 135);   // SW
    setPolar('heal_root', 0, 0, R_ROOT, -135); // NW
    setPolar('uti_root', 0, 0, R_ROOT, -45);   // NE

    // ═══════════════════════════════════════════════════════
    // 2. PUENTES CARDINALES EN ROMBO (tipo rueda de PoE)
    // ═══════════════════════════════════════════════════════
    function placeBridgeDiamond(angleDeg, b1, b2, ks, ref) {
        // Dos nodos puente en arco romboidal a ±16° del eje cardinal
        setPolar(b1, 0, 0, 415, angleDeg - 14);
        setPolar(b2, 0, 0, 415, angleDeg + 14);
        // Keystone de build en el vértice exterior del rombo
        setPolar(ks, 0, 0, 585, angleDeg);
        // Refuerzo post-keystone ligeramente proyectado
        setPolar(ref, 0, 0, 745, angleDeg);
    }

    placeBridgeDiamond(0, 'bridge_atk_uti_1', 'bridge_atk_uti_2', 'ks_glass_cannon', 'ks_glass_cannon_ref');
    placeBridgeDiamond(90, 'bridge_atk_def_1', 'bridge_atk_def_2', 'ks_basic_frenzy', 'ks_basic_frenzy_ref');
    placeBridgeDiamond(180, 'bridge_def_heal_1', 'bridge_def_heal_2', 'ks_living_battery', 'ks_living_battery_ref');
    placeBridgeDiamond(-90, 'bridge_uti_heal_1', 'bridge_uti_heal_2', 'ks_arcane_architect', 'ks_arcane_architect_ref');

    // Helper para pétalos de skills (notable + 2 hijos en diamante/hoja radial)
    function placeSkillPetal(hubId, centerAngle, petalDist, skId, s1Id, s2Id, spreadDeg = 10) {
        const hub = placed[hubId];
        setPolar(skId, hub.x, hub.y, petalDist, centerAngle);
        const sk = placed[skId];
        setPolar(s1Id, sk.x, sk.y, 128, centerAngle - spreadDeg * 2.1);
        setPolar(s2Id, sk.x, sk.y, 128, centerAngle + spreadDeg * 2.1);
    }

    // Helper para corona de rama (stats hub + 2 pequeños en rombo + cadena hacia apex)
    function placeStatsDiamond(rootAngle, hubId, s1Id, s2Id, masteryId, slotId, apexId) {
        const baseR = 590;
        setPolar(hubId, 0, 0, baseR, rootAngle);
        const h = placed[hubId];
        setPolar(s1Id, h.x, h.y, 165, rootAngle - 36);
        setPolar(s2Id, h.x, h.y, 165, rootAngle + 36);
        setPolar(masteryId, 0, 0, 815, rootAngle);
        if (slotId) {
            setPolar(slotId, 0, 0, 1005, rootAngle);
            setPolar(apexId, 0, 0, 1195, rootAngle);
        } else {
            setPolar(apexId, 0, 0, 1030, rootAngle);
        }
    }

    // ═══════════════════════════════════════════════════════
    // 3. RAMA DEFENSA (SW, ~135°)
    // ═══════════════════════════════════════════════════════
    placeStatsDiamond(135, 'def_stats', 'def_stats_s1', 'def_stats_s2', 'def_shield_mastery', 'ks_fortress_slot', 'apex_fender_immortal');

    // Arco de skills de Defensa (desplazado hacia el eje Oeste/Sur)
    setPolar('fender_skills', 0, 0, 565, 160);
    placeSkillPetal('fender_skills', 120, 225, 'fender_sk1', 'fender_sk1_s1', 'fender_sk1_s2', 11);
    placeSkillPetal('fender_skills', 148, 255, 'fender_sk2', 'fender_sk2_s1', 'fender_sk2_s2', 11);
    placeSkillPetal('fender_skills', 176, 255, 'fender_sk3', 'fender_sk3_s1', 'fender_sk3_s2', 11);
    placeSkillPetal('fender_skills', 204, 225, 'fender_sk4', 'fender_sk4_s1', 'fender_sk4_s2', 11);
    // Keystones de Defensa en los extremos curvos del abanico
    const fsHub = placed['fender_skills'];
    setPolar('ult_key_bastion', fsHub.x, fsHub.y, 430, 134);
    setPolar('ult_key_vortice', fsHub.x, fsHub.y, 430, 190);

    // ═══════════════════════════════════════════════════════
    // 4. RAMA CURACIÓN (NW, ~-135° / 225°)
    // ═══════════════════════════════════════════════════════
    placeStatsDiamond(-135, 'heal_stats', 'heal_stats_s1', 'heal_stats_s2', 'heal_ult_synergy', null, 'apex_healing_avatar');

    // Arco floral de skills de Curación
    setPolar('healing_skills', 0, 0, 575, -162);
    const healAngles = [-206, -184, -162, -140, -118];
    const healDists = [235, 260, 285, 260, 235];
    for (let i = 0; i < 5; i++) {
        const idx = i + 1;
        placeSkillPetal('healing_skills', healAngles[i], healDists[i], `healing_sk${idx}`, `healing_sk${idx}_s1`, `healing_sk${idx}_s2`, 10);
    }
    const hsHub = placed['healing_skills'];
    setPolar('ult_key_florecer', hsHub.x, hsHub.y, 470, -173);
    setPolar('ult_key_santuario', hsHub.x, hsHub.y, 470, -149);

    // ═══════════════════════════════════════════════════════
    // 5. RAMA UTILIDAD (NE, ~-45°)
    // ═══════════════════════════════════════════════════════
    placeStatsDiamond(-45, 'uti_stats', 'uti_stats_s1', 'uti_stats_s2', 'uti_engine_mastery', 'ks_hyperdrive_slot', 'apex_utility_chronos');
    // Resonancia de esferas como nodo satélite elegante
    setPolar('uti_sphere_resonance', 0, 0, 520, -68);

    // Arco orbital de skills de Utilidad (6 pétalos en medialuna)
    setPolar('utility_skills', 0, 0, 575, -18);
    const utiAngles = [-68, -48, -28, -8, 12, 32];
    const utiDists = [245, 275, 295, 295, 275, 245];
    for (let i = 0; i < 6; i++) {
        const idx = i + 1;
        placeSkillPetal('utility_skills', utiAngles[i], utiDists[i], `utility_sk${idx}`, `utility_sk${idx}_s1`, `utility_sk${idx}_s2`, 9.5);
    }
    const usHub = placed['utility_skills'];
    setPolar('ult_key_fantasma', usHub.x, usHub.y, 485, -36);
    setPolar('ult_key_overclock', usHub.x, usHub.y, 485, 2);

    // ═══════════════════════════════════════════════════════
    // 6. RAMA ATAQUE (SE, ~45°) — Gran constelación imperial
    // ═══════════════════════════════════════════════════════
    // Sub-rueda de ataque básico (hacia el Sur-Este interno, ~72°)
    setPolar('atk_basic_hub', 0, 0, 535, 70);
    const abHub = placed['atk_basic_hub'];
    setPolar('atk_basic_passive_amp', abHub.x, abHub.y, 185, 70);
    const abAmp = placed['atk_basic_passive_amp'];
    setPolar('atk_basic_boomerang_rng', abAmp.x, abAmp.y, 130, 48);
    setPolar('atk_basic_tesla_chain', abAmp.x, abAmp.y, 130, 92);
    setPolar('atk_basic_finisher_crit', abHub.x, abHub.y, 145, 32);
    setPolar('atk_basic_sable_dmg', abHub.x, abHub.y, 145, 108);
    setPolar('atk_basic_kinetic_spd', abHub.x, abHub.y, 265, 118);

    // Sub-rueda de skills de Ataque (hacia el Este-Sureste interno, ~18°)
    setPolar('attack_skills', 0, 0, 560, 18);
    placeSkillPetal('attack_skills', -10, 235, 'attack_sk1', 'attack_sk1_s1', 'attack_sk1_s2', 11);
    placeSkillPetal('attack_skills', 18, 265, 'attack_sk2', 'attack_sk2_s1', 'attack_sk2_s2', 11);
    placeSkillPetal('attack_skills', 46, 235, 'attack_sk3', 'attack_sk3_s1', 'attack_sk3_s2', 11);
    const asHub = placed['attack_skills'];
    setPolar('ult_key_sobrecarga', asHub.x, asHub.y, 445, 2);
    setPolar('ult_key_ejecucion', asHub.x, asHub.y, 445, 34);

    // Gran corona central de Ataque / Armas / Munición
    setPolar('atk_stats', 0, 0, 625, 45);
    const atkStats = placed['atk_stats'];

    // Eje principal de armas -> Apex de Ataque
    setPolar('atk_weapons', atkStats.x, atkStats.y, 210, 12);
    setPolar('atk_weapon_mastery', 0, 0, 860, 45);
    setPolar('ks_arsenal_master', 0, 0, 1065, 45);
    setPolar('apex_attack_overlord', 0, 0, 1285, 45);

    // 8 pétalos de munición en una GRAN CORONA CURVA alrededor del cuadrante SE
    // Divididos en dos alas simétricas (4 hacia el Sur-Sureste y 4 hacia el Este-Sureste)
    // formando una constelación abierta en abanico elegante tipo PoE
    const ammoNames = [
        'laser', 'missile', 'emp', 'electron',   // Ala superior (hacia E-SE)
        'melee', 'mine', 'siphon', 'heal'         // Ala inferior (hacia S-SE)
    ];
    const ammoAngles = [
        -12, 4, 20, 34,     // Ala 1
        56, 70, 86, 102     // Ala 2
    ];
    const ammoBaseDist = [
        690, 790, 760, 690,
        690, 760, 790, 690
    ];

    for (let i = 0; i < ammoNames.length; i++) {
        const am = ammoNames[i];
        const ang = ammoAngles[i];
        const baseD = ammoBaseDist[i];
        // Nodo notable del tipo de munición en la corona
        setPolar(`atk_am_${am}`, atkStats.x, atkStats.y, baseD, ang);
        const root = placed[`atk_am_${am}`];

        // Pétalo en forma de hoja/rombo: lado A (cd -> cast), lado B (dmg -> rng -> spd)
        const dirA = ang - 7.5;
        const dirB = ang + 7.5;
        setPolar(`atk_am_${am}_cd`, root.x, root.y, 122, dirA - 4);
        setPolar(`atk_am_${am}_cast`, root.x, root.y, 240, ang - 4);
        setPolar(`atk_am_${am}_dmg`, root.x, root.y, 122, dirB + 4);
        setPolar(`atk_am_${am}_rng`, root.x, root.y, 240, ang + 4);
        setPolar(`atk_am_${am}_spd`, root.x, root.y, 355, ang);
    }

    // Fallback para cualquier nodo que no haya sido ubicado explícitamente
    for (const id of Object.keys(nodes)) {
        if (!placed[id]) {
            console.warn(`[WARN] Nodo sin posicionar explícitamente: ${id}`);
            placed[id] = { x: nodes[id].x, y: nodes[id].y };
        }
    }

    // ═══════════════════════════════════════════════════════
    // 7. RELAJACIÓN ANTI-COLISIÓN (garantiza 0 solapamientos)
    // ═══════════════════════════════════════════════════════
    const ids = Object.keys(nodes);
    const fixedRoots = new Set(['atk_root', 'def_root', 'heal_root', 'uti_root']);
    const PADDING = 54; // espacio extra para barra de nivel y legibilidad

    for (let iter = 0; iter < 140; iter++) {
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
                    dx = Math.cos((i + j) * 1.1);
                    dy = Math.sin((i + j) * 1.1);
                    dist = 1;
                }
                if (dist < minDist) {
                    const overlap = (minDist - dist) * 0.5;
                    const nx = dx / dist;
                    const ny = dy / dist;
                    if (!fixedRoots.has(aId)) {
                        a.x -= nx * overlap;
                        a.y -= ny * overlap;
                    }
                    if (!fixedRoots.has(bId)) {
                        b.x += nx * overlap;
                        b.y += ny * overlap;
                    }
                    moved++;
                }
            }
        }
        if (moved === 0) break;
    }

    // Aplicar coordenadas redondeadas
    let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
    for (const id of ids) {
        nodes[id].x = Math.round(placed[id].x);
        nodes[id].y = Math.round(placed[id].y);
        minX = Math.min(minX, nodes[id].x);
        maxX = Math.max(maxX, nodes[id].x);
        minY = Math.min(minY, nodes[id].y);
        maxY = Math.max(maxY, nodes[id].y);
    }

    // Verificar colisiones restantes
    let overlaps = 0;
    let closest = Infinity;
    for (let i = 0; i < ids.length; i++) {
        for (let j = i + 1; j < ids.length; j++) {
            const a = nodes[ids[i]];
            const b = nodes[ids[j]];
            const ra = RADII[a.nodeType || 'small'] || 22;
            const rb = RADII[b.nodeType || 'small'] || 22;
            const d = Math.hypot(b.x - a.x, b.y - a.y) - (ra + rb);
            if (d < closest) closest = d;
            if (d < 10) overlaps++;
        }
    }

    fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
    console.log(`[OK] Layout PoE orgánico aplicado a ${Object.keys(nodes).length}/${origCount} nodos.`);
    console.log(`[OK] Rango X: ${minX}..${maxX}, Rango Y: ${minY}..${maxY}`);
    console.log(`[OK] Distancia mínima entre bordes de nodos: ${Math.round(closest)}px | Solapamientos (<10px): ${overlaps}`);
}

main();
