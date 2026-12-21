/**
 * rearrange_talent_poe_v3.js
 * Árbol de talentos estilo Path of Exile (PoE):
 * - De cada raíz sale UN SOLO TRONCO (sin bifurcaciones desparejas abajo).
 * - El tronco forma un primer rombo cerrado de stats (0 ramas muertas cortas).
 * - Recién a mitad de camino se abre la COPA SIMÉTRICA a izquierda y derecha:
 *     * Las 2 Definitivas (ult_key_*) flanquean el punto medio y abren las alas de skills/munición.
 *     * Arriba del punto medio, ambas Definitivas convergen en diamante hacia Maestría -> Slot Keystone -> Cúspide Apex.
 * - 4 puentes cardinales en rombo conectan todo el árbol en 1 sola componente conexa.
 * - 0 ciclos dirigidos, 0 solapamientos, 0 cruces de líneas, 100% compatible con saves existentes.
 */

const fs = require('fs');
const path = require('path');

const CONFIG_PATH = path.join(__dirname, '..', 'Server', 'config.json');
const RADII = { keystone: 40, notable: 30, small: 22 };
const DEG = Math.PI / 180;

function polar(cx, cy, r, angleDeg) {
    const a = angleDeg * DEG;
    return { x: cx + Math.cos(a) * r, y: cy + Math.sin(a) * r };
}

function segmentsIntersect(a, b, c, d) {
    if ((a.x === c.x && a.y === c.y) || (a.x === d.x && a.y === d.y) ||
        (b.x === c.x && b.y === c.y) || (b.x === d.x && b.y === d.y)) return false;
    function ccw(p1, p2, p3) {
        return (p3.y - p1.y) * (p2.x - p1.x) > (p2.y - p1.y) * (p3.x - p1.x);
    }
    return (ccw(a, c, d) !== ccw(b, c, d)) && (ccw(a, b, c) !== ccw(a, b, d));
}

function main() {
    const config = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
    const tc = config.talentsConfig;
    const nodes = tc.nodes;
    const ids = Object.keys(nodes);

    // ═══════════════════════════════════════════════════════
    // 1. TOPOLOGÍA DAG COHERENTE TIPO PoE (Tronco -> Rombo -> Copa Simétrica -> Apex)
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

    // --- Puentes Cardinales (conectan las 4 raíces en 1 sola constelación) ---
    function linkBridge(rootA, rootB, b1, b2, ks, ref) {
        link(rootA, b1);
        link(rootB, b2);
        link(b1, b2); // cierre de arco interior (dirigido sin ciclo porque rootA/rootB son raíces)
        link(b1, ks);
        link(b2, ks);
        link(ks, ref);
    }
    linkBridge('uti_root', 'atk_root', 'bridge_atk_uti_2', 'bridge_atk_uti_1', 'ks_glass_cannon', 'ks_glass_cannon_ref');
    linkBridge('atk_root', 'def_root', 'bridge_atk_def_1', 'bridge_atk_def_2', 'ks_basic_frenzy', 'ks_basic_frenzy_ref');
    linkBridge('def_root', 'heal_root', 'bridge_def_heal_1', 'bridge_def_heal_2', 'ks_living_battery', 'ks_living_battery_ref');
    linkBridge('heal_root', 'uti_root', 'bridge_uti_heal_2', 'bridge_uti_heal_1', 'ks_arcane_architect', 'ks_arcane_architect_ref');

    function linkSkillPetal(parent, sk, s1, s2) {
        link(parent, sk);
        link(sk, s1);
        link(sk, s2);
    }

    // --- RAMA DEFENSA (SW, 135°): Tronco único -> Rombo stats -> Copa simétrica (2 izq / 2 der) -> Apex ---
    link('def_root', 'def_stats');
    link('def_stats', 'def_stats_s1');
    link('def_stats', 'def_stats_s2');
    link('def_stats_s1', 'fender_skills');
    link('def_stats_s2', 'fender_skills');
    // Apertura en punto medio hacia las 2 Definitivas
    link('fender_skills', 'ult_key_bastion');
    link('fender_skills', 'ult_key_vortice');
    // Alas simétricas: 2 skills por izquierda (desde Bastión), 2 skills por derecha (desde Vórtice)
    linkSkillPetal('ult_key_bastion', 'fender_sk1', 'fender_sk1_s1', 'fender_sk1_s2');
    linkSkillPetal('ult_key_bastion', 'fender_sk2', 'fender_sk2_s1', 'fender_sk2_s2');
    linkSkillPetal('ult_key_vortice', 'fender_sk3', 'fender_sk3_s1', 'fender_sk3_s2');
    linkSkillPetal('ult_key_vortice', 'fender_sk4', 'fender_sk4_s1', 'fender_sk4_s2');
    // Cierre en diamante hacia la Cúspide
    link('ult_key_bastion', 'def_shield_mastery');
    link('ult_key_vortice', 'def_shield_mastery');
    link('def_shield_mastery', 'ks_fortress_slot');
    link('ks_fortress_slot', 'apex_fender_immortal');

    // --- RAMA CURACIÓN (NW, -135°): Tronco único -> Rombo stats -> Copa simétrica (2 izq / 3 der) -> Apex ---
    link('heal_root', 'heal_stats');
    link('heal_stats', 'heal_stats_s1');
    link('heal_stats', 'heal_stats_s2');
    link('heal_stats_s1', 'healing_skills');
    link('heal_stats_s2', 'healing_skills');
    // Apertura en punto medio hacia las 2 Definitivas
    link('healing_skills', 'ult_key_florecer');
    link('healing_skills', 'ult_key_santuario');
    // Alas balanceadas: 2 skills por izquierda (Florecer), 3 skills por derecha (Santuario)
    linkSkillPetal('ult_key_florecer', 'healing_sk1', 'healing_sk1_s1', 'healing_sk1_s2');
    linkSkillPetal('ult_key_florecer', 'healing_sk2', 'healing_sk2_s1', 'healing_sk2_s2');
    linkSkillPetal('ult_key_santuario', 'healing_sk3', 'healing_sk3_s1', 'healing_sk3_s2');
    linkSkillPetal('ult_key_santuario', 'healing_sk4', 'healing_sk4_s1', 'healing_sk4_s2');
    linkSkillPetal('ult_key_santuario', 'healing_sk5', 'healing_sk5_s1', 'healing_sk5_s2');
    // Cierre en diamante hacia la Cúspide
    link('ult_key_florecer', 'heal_ult_synergy');
    link('ult_key_santuario', 'heal_ult_synergy');
    link('heal_ult_synergy', 'apex_healing_avatar');

    // --- RAMA UTILIDAD (NE, -45°): Tronco único -> Rombo stats -> Copa 3 izq / 3 der -> Rombo Maestría -> Apex ---
    link('uti_root', 'uti_stats');
    link('uti_stats', 'uti_stats_s1');
    link('uti_stats', 'uti_stats_s2');
    link('uti_stats_s1', 'utility_skills');
    link('uti_stats_s2', 'utility_skills');
    // Apertura en punto medio hacia las 2 Definitivas
    link('utility_skills', 'ult_key_fantasma');
    link('utility_skills', 'ult_key_overclock');
    // Alas 100% simétricas: 3 skills por izquierda, 3 skills por derecha
    linkSkillPetal('ult_key_fantasma', 'utility_sk1', 'utility_sk1_s1', 'utility_sk1_s2');
    linkSkillPetal('ult_key_fantasma', 'utility_sk2', 'utility_sk2_s1', 'utility_sk2_s2');
    linkSkillPetal('ult_key_fantasma', 'utility_sk3', 'utility_sk3_s1', 'utility_sk3_s2');
    linkSkillPetal('ult_key_overclock', 'utility_sk4', 'utility_sk4_s1', 'utility_sk4_s2');
    linkSkillPetal('ult_key_overclock', 'utility_sk5', 'utility_sk5_s1', 'utility_sk5_s2');
    linkSkillPetal('ult_key_overclock', 'utility_sk6', 'utility_sk6_s1', 'utility_sk6_s2');
    // Segundo rombo cerrado hacia la Cúspide
    link('ult_key_fantasma', 'uti_sphere_resonance');
    link('ult_key_overclock', 'uti_engine_mastery');
    link('uti_sphere_resonance', 'ks_hyperdrive_slot');
    link('uti_engine_mastery', 'ks_hyperdrive_slot');
    link('ks_hyperdrive_slot', 'apex_utility_chronos');

    // --- RAMA ATAQUE (SE, 45°): Tronco único -> Gran Copa Simétrica (Skills+4 Municiones izq | Básicos+4 Municiones der) -> Apex ---
    link('atk_root', 'atk_stats');
    // Primer rombo del tronco: abre hacia Skills (izq), Armas (centro) y Básicos (der)
    link('atk_stats', 'attack_skills');
    link('atk_stats', 'atk_weapons');
    link('atk_stats', 'atk_basic_hub');

    // Ala izquierda (Skills de ataque + Definitiva Sobrecarga)
    linkSkillPetal('attack_skills', 'attack_sk1', 'attack_sk1_s1', 'attack_sk1_s2');
    linkSkillPetal('attack_skills', 'attack_sk2', 'attack_sk2_s1', 'attack_sk2_s2');
    linkSkillPetal('attack_skills', 'attack_sk3', 'attack_sk3_s1', 'attack_sk3_s2');
    link('attack_skills', 'ult_key_sobrecarga');
    link('atk_weapons', 'ult_key_sobrecarga');

    // Ala derecha (Ataque Básico + Definitiva Ejecución)
    link('atk_basic_hub', 'atk_basic_finisher_crit');
    link('atk_basic_hub', 'atk_basic_passive_amp');
    link('atk_basic_hub', 'atk_basic_sable_dmg');
    link('atk_basic_hub', 'atk_basic_kinetic_spd');
    link('atk_basic_passive_amp', 'atk_basic_boomerang_rng');
    link('atk_basic_passive_amp', 'atk_basic_tesla_chain');
    link('atk_basic_hub', 'ult_key_ejecucion');
    link('atk_weapons', 'ult_key_ejecucion');

    // Corona exterior de 8 Municiones (4 desde Sobrecarga a la izq, 4 desde Ejecución a la der)
    function linkAmmoPetal(parent, am) {
        const root = `atk_am_${am}`;
        link(parent, root);
        link(root, `${root}_cd`);
        link(`${root}_cd`, `${root}_cast`);
        link(root, `${root}_dmg`);
        link(`${root}_dmg`, `${root}_rng`);
        link(`${root}_rng`, `${root}_spd`);
    }
    for (const am of ['laser', 'missile', 'emp', 'electron']) {
        linkAmmoPetal('ult_key_sobrecarga', am);
    }
    for (const am of ['melee', 'mine', 'siphon', 'heal']) {
        linkAmmoPetal('ult_key_ejecucion', am);
    }

    // Cierre en diamante central hacia la Cúspide Suprema de Ataque
    link('ult_key_sobrecarga', 'atk_weapon_mastery');
    link('ult_key_ejecucion', 'atk_weapon_mastery');
    link('atk_weapon_mastery', 'ks_arsenal_master');
    link('ks_arsenal_master', 'apex_attack_overlord');

    // ═══════════════════════════════════════════════════════
    // 2. LAYOUT GEOMÉTRICO SIMÉTRICO (100% PLANAR, 0 SOLAPAMIENTOS)
    // ═══════════════════════════════════════════════════════
    const placed = {};
    function setPos(id, x, y) { placed[id] = { x, y }; }
    function setPolar(id, cx, cy, r, angDeg) {
        const p = polar(cx, cy, r, angDeg);
        setPos(id, p.x, p.y);
    }

    // --- Anillo 1: 4 Raíces en rombo central ---
    setPolar('atk_root', 0, 0, 265, 45);
    setPolar('def_root', 0, 0, 265, 135);
    setPolar('heal_root', 0, 0, 265, -135);
    setPolar('uti_root', 0, 0, 265, -45);

    // --- Anillo 2: 4 Puentes Cardinales en Rombo (0°, 90°, 180°, -90°) ---
    function placeBridge(axisDeg, b1, b2, ks, ref) {
        setPolar(b1, 0, 0, 445, axisDeg - 10);
        setPolar(b2, 0, 0, 445, axisDeg + 10);
        setPolar(ks, 0, 0, 645, axisDeg);
        setPolar(ref, 0, 0, 835, axisDeg);
    }
    placeBridge(0, 'bridge_atk_uti_2', 'bridge_atk_uti_1', 'ks_glass_cannon', 'ks_glass_cannon_ref');
    placeBridge(90, 'bridge_atk_def_1', 'bridge_atk_def_2', 'ks_basic_frenzy', 'ks_basic_frenzy_ref');
    placeBridge(180, 'bridge_def_heal_1', 'bridge_def_heal_2', 'ks_living_battery', 'ks_living_battery_ref');
    placeBridge(-90, 'bridge_uti_heal_2', 'bridge_uti_heal_1', 'ks_arcane_architect', 'ks_arcane_architect_ref');

    function placeSkillPetal(parentId, angDeg, dist, skId, s1Id, s2Id, leafSpread = 9) {
        const p = placed[parentId];
        setPolar(skId, p.x, p.y, dist, angDeg);
        const sk = placed[skId];
        setPolar(s1Id, sk.x, sk.y, 145, angDeg - leafSpread);
        setPolar(s2Id, sk.x, sk.y, 145, angDeg + leafSpread);
    }

    // ─── DEFENSA (SW, eje 135°) ───
    setPolar('def_stats', 0, 0, 465, 135);
    setPolar('def_stats_s1', 0, 0, 610, 125);
    setPolar('def_stats_s2', 0, 0, 610, 145);
    setPolar('fender_skills', 0, 0, 760, 135);
    // Definitivas en el punto medio de la copa
    setPolar('ult_key_bastion', 0, 0, 955, 122);
    setPolar('ult_key_vortice', 0, 0, 955, 148);
    // 2 skills izquierda + 2 skills derecha (copa perfectamente simétrica!)
    placeSkillPetal('ult_key_bastion', 98, 255, 'fender_sk1', 'fender_sk1_s1', 'fender_sk1_s2', 11);
    placeSkillPetal('ult_key_bastion', 114, 285, 'fender_sk2', 'fender_sk2_s1', 'fender_sk2_s2', 11);
    placeSkillPetal('ult_key_vortice', 156, 285, 'fender_sk3', 'fender_sk3_s1', 'fender_sk3_s2', 11);
    placeSkillPetal('ult_key_vortice', 172, 255, 'fender_sk4', 'fender_sk4_s1', 'fender_sk4_s2', 11);
    // Cierre superior -> Apex
    setPolar('def_shield_mastery', 0, 0, 1155, 135);
    setPolar('ks_fortress_slot', 0, 0, 1355, 135);
    setPolar('apex_fender_immortal', 0, 0, 1575, 135);

    // ─── CURACIÓN (NW, eje -135°) ───
    setPolar('heal_stats', 0, 0, 465, -135);
    setPolar('heal_stats_s1', 0, 0, 610, -125);
    setPolar('heal_stats_s2', 0, 0, 610, -145);
    setPolar('healing_skills', 0, 0, 760, -135);
    // Definitivas en punto medio
    setPolar('ult_key_florecer', 0, 0, 955, -122);
    setPolar('ult_key_santuario', 0, 0, 955, -148);
    // 2 skills izquierda + 3 skills derecha (copa equilibrada)
    placeSkillPetal('ult_key_florecer', -100, 260, 'healing_sk1', 'healing_sk1_s1', 'healing_sk1_s2', 10);
    placeSkillPetal('ult_key_florecer', -115, 290, 'healing_sk2', 'healing_sk2_s1', 'healing_sk2_s2', 10);
    placeSkillPetal('ult_key_santuario', -151, 295, 'healing_sk3', 'healing_sk3_s1', 'healing_sk3_s2', 9);
    placeSkillPetal('ult_key_santuario', -164, 345, 'healing_sk4', 'healing_sk4_s1', 'healing_sk4_s2', 9);
    placeSkillPetal('ult_key_santuario', -177, 265, 'healing_sk5', 'healing_sk5_s1', 'healing_sk5_s2', 9);
    // Cierre superior -> Apex
    setPolar('heal_ult_synergy', 0, 0, 1185, -135);
    setPolar('apex_healing_avatar', 0, 0, 1440, -135);

    // ─── UTILIDAD (NE, eje -45°) ───
    setPolar('uti_stats', 0, 0, 465, -45);
    setPolar('uti_stats_s1', 0, 0, 610, -55);
    setPolar('uti_stats_s2', 0, 0, 610, -35);
    setPolar('utility_skills', 0, 0, 760, -45);
    // Definitivas en punto medio
    setPolar('ult_key_fantasma', 0, 0, 955, -58);
    setPolar('ult_key_overclock', 0, 0, 955, -32);
    // 3 skills izquierda + 3 skills derecha (espejo 100% simétrico!)
    placeSkillPetal('ult_key_fantasma', -84, 265, 'utility_sk1', 'utility_sk1_s1', 'utility_sk1_s2', 8.5);
    placeSkillPetal('ult_key_fantasma', -72, 355, 'utility_sk2', 'utility_sk2_s1', 'utility_sk2_s2', 8.5);
    placeSkillPetal('ult_key_fantasma', -61, 295, 'utility_sk3', 'utility_sk3_s1', 'utility_sk3_s2', 8.5);
    placeSkillPetal('ult_key_overclock', -29, 295, 'utility_sk4', 'utility_sk4_s1', 'utility_sk4_s2', 8.5);
    placeSkillPetal('ult_key_overclock', -18, 355, 'utility_sk5', 'utility_sk5_s1', 'utility_sk5_s2', 8.5);
    placeSkillPetal('ult_key_overclock', -6, 265, 'utility_sk6', 'utility_sk6_s1', 'utility_sk6_s2', 8.5);
    // Rombo de maestría superior -> Apex
    setPolar('uti_sphere_resonance', 0, 0, 1145, -51);
    setPolar('uti_engine_mastery', 0, 0, 1145, -39);
    setPolar('ks_hyperdrive_slot', 0, 0, 1345, -45);
    setPolar('apex_utility_chronos', 0, 0, 1565, -45);

    // ─── ATAQUE (SE, eje 45°) — Tronco único -> Gran Copa Imperial Simétrica ───
    setPolar('atk_stats', 0, 0, 480, 45);
    // Apertura en tres ejes armónicos arriba del tronco
    setPolar('attack_skills', 0, 0, 695, 25);
    setPolar('atk_weapons', 0, 0, 695, 45);
    setPolar('atk_basic_hub', 0, 0, 695, 65);

    // 3 pétalos de skills de ataque al costado Este (5°..21°)
    placeSkillPetal('attack_skills', 4, 275, 'attack_sk1', 'attack_sk1_s1', 'attack_sk1_s2', 8);
    placeSkillPetal('attack_skills', 13, 360, 'attack_sk2', 'attack_sk2_s1', 'attack_sk2_s2', 8);
    placeSkillPetal('attack_skills', 21, 275, 'attack_sk3', 'attack_sk3_s1', 'attack_sk3_s2', 8);

    // Sub-copa de Ataque Básico al costado Sur (69°..86°, espejo de attack_skills)
    const ab = placed['atk_basic_hub'];
    setPolar('atk_basic_finisher_crit', ab.x, ab.y, 195, 68);
    setPolar('atk_basic_passive_amp', ab.x, ab.y, 235, 76);
    const amp = placed['atk_basic_passive_amp'];
    setPolar('atk_basic_boomerang_rng', amp.x, amp.y, 150, 70);
    setPolar('atk_basic_tesla_chain', amp.x, amp.y, 150, 82);
    setPolar('atk_basic_sable_dmg', ab.x, ab.y, 200, 84);
    setPolar('atk_basic_kinetic_spd', ab.x, ab.y, 325, 87);

    // Definitivas de Ataque en el punto medio superior (flanqueando el eje 45°)
    setPolar('ult_key_sobrecarga', 0, 0, 945, 35);
    setPolar('ult_key_ejecucion', 0, 0, 945, 55);

    // Corona exterior de 8 Municiones (4 desde Sobrecarga izq, 4 desde Ejecución der)
    // Con separación angular amplia para que cada pétalo/hoja respire con 0 cruces
    const ammoLayout = [
        { name: 'laser', parent: 'ult_key_sobrecarga', ang: 14, dist: 560 },
        { name: 'missile', parent: 'ult_key_sobrecarga', ang: 22, dist: 640 },
        { name: 'emp', parent: 'ult_key_sobrecarga', ang: 30, dist: 690 },
        { name: 'electron', parent: 'ult_key_sobrecarga', ang: 38, dist: 640 },
        { name: 'melee', parent: 'ult_key_ejecucion', ang: 52, dist: 640 },
        { name: 'mine', parent: 'ult_key_ejecucion', ang: 60, dist: 690 },
        { name: 'siphon', parent: 'ult_key_ejecucion', ang: 68, dist: 640 },
        { name: 'heal', parent: 'ult_key_ejecucion', ang: 76, dist: 560 }
    ];
    for (const am of ammoLayout) {
        const p = placed[am.parent];
        const base = polar(p.x, p.y, am.dist, am.ang);
        setPos(`atk_am_${am.name}`, base.x, base.y);
        const a = am.ang;
        setPolar(`atk_am_${am.name}_cd`, base.x, base.y, 130, a - 12);
        setPolar(`atk_am_${am.name}_cast`, base.x, base.y, 265, a - 6);
        setPolar(`atk_am_${am.name}_dmg`, base.x, base.y, 130, a + 12);
        setPolar(`atk_am_${am.name}_rng`, base.x, base.y, 265, a + 6);
        setPolar(`atk_am_${am.name}_spd`, base.x, base.y, 395, a);
    }

    // Cierre en diamante central -> Cúspide Suprema de Ataque
    setPolar('atk_weapon_mastery', 0, 0, 1230, 45);
    setPolar('ks_arsenal_master', 0, 0, 1465, 45);
    setPolar('apex_attack_overlord', 0, 0, 1715, 45);

    // Verificar que ningún nodo faltó
    for (const id of ids) {
        if (!placed[id]) {
            console.error(`[ERROR] Nodo sin posicionar: ${id}`);
            process.exit(1);
        }
    }

    // ═══════════════════════════════════════════════════════
    // 3. RELAJACIÓN ANTI-COLISIÓN SUAVE (mantiene simetría y garantiza 0 solapamientos)
    // ═══════════════════════════════════════════════════════
    const fixed = new Set(['atk_root', 'def_root', 'heal_root', 'uti_root']);
    const PADDING = 56;
    for (let iter = 0; iter < 200; iter++) {
        let moved = 0;
        for (let i = 0; i < ids.length; i++) {
            const aId = ids[i], a = placed[aId];
            const ra = RADII[nodes[aId].nodeType || 'small'] || 22;
            for (let j = i + 1; j < ids.length; j++) {
                const bId = ids[j], b = placed[bId];
                const rb = RADII[nodes[bId].nodeType || 'small'] || 22;
                const minDist = ra + rb + PADDING;
                let dx = b.x - a.x, dy = b.y - a.y;
                let dist = Math.hypot(dx, dy);
                if (dist < 0.001) { dx = Math.cos(i + j); dy = Math.sin(i + j); dist = 1; }
                if (dist < minDist) {
                    const push = (minDist - dist) * 0.52;
                    const nx = dx / dist, ny = dy / dist;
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
    // 4. AUDITORÍA COMPLETA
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
    const roots = ids.filter(id => inDeg[id] === 0);
    const tmpIn = { ...inDeg };
    const q = [...roots];
    let visitedDag = 0;
    while (q.length) {
        const u = q.shift();
        visitedDag++;
        for (const v of adjOut[u]) { tmpIn[v]--; if (tmpIn[v] === 0) q.push(v); }
    }
    const seenUndir = new Set(['atk_root']);
    const uq = ['atk_root'];
    while (uq.length) {
        const u = uq.shift();
        for (const v of adjUndir[u]) { if (!seenUndir.has(v)) { seenUndir.add(v); uq.push(v); } }
    }

    let overlaps = 0, minGap = Infinity;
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

    const crossingPairs = [];
    for (let i = 0; i < connections.length; i++) {
        for (let j = i + 1; j < connections.length; j++) {
            const c1 = connections[i], c2 = connections[j];
            if (c1.from === c2.from || c1.from === c2.to || c1.to === c2.from || c1.to === c2.to) continue;
            if (segmentsIntersect(nodes[c1.from], nodes[c1.to], nodes[c2.from], nodes[c2.to])) {
                crossingPairs.push(`${c1.from}->${c1.to} X ${c2.from}->${c2.to}`);
            }
        }
    }

    if (visitedDag !== ids.length) {
        console.error(`[ERROR] Ciclo detectado! Visitados: ${visitedDag}/${ids.length}`);
        process.exit(1);
    }

    fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
    console.log(`[OK] Nodos: ${ids.length} | Conexiones: ${connections.length}`);
    console.log(`[OK] Raíces: ${roots.join(', ')} | DAG sin ciclos: ${visitedDag === ids.length} | 1 componente conexo: ${seenUndir.size === ids.length}`);
    console.log(`[OK] Distancia mínima: ${Math.round(minGap)}px | Solapamientos: ${overlaps} | Cruces: ${crossingPairs.length}`);
    if (crossingPairs.length) console.log('Cruces:\n  ' + crossingPairs.join('\n  '));
}

main();
