/**
 * rearrange_talent_map.js
 * Reacomoda espacialmente todo el árbol de talentos para eliminar amontonamientos,
 * acerca las Keystones de build a niveles bajos (~nivel 5) con nodos de refuerzo,
 * y agrega 4 Cúspides Supremas (Apex) al final de cada rama.
 *
 * IMPORTANTE: Preserva el orden exacto de índices de los talentos existentes en config.json
 * para no corromper ningún save de usuario.
 */

const fs = require('fs');
const path = require('path');

const CONFIG_PATH = path.join(__dirname, '..', 'Server', 'config.json');

const RADII = { keystone: 40, notable: 30, small: 22 };

// Nodos adicionales: refuerzos post-keystone + 4 Cúspides Apex al final de cada rama
const EXTRA_NODES = [
    // Refuerzos tempranos post-Keystone (suavizan trade-offs y potencian la build)
    {
        id: 'ks_glass_cannon_ref',
        category: 'attack',
        name: 'ESTABILIZADOR DE CRISTAL',
        desc: 'Refuerzo de Cañón de Cristal: +15% Daño Crítico y +10% Escudo Máximo para mitigar la fragilidad.',
        icon: '💠',
        nodeType: 'notable',
        maxLevel: 2,
        effects: { crit_dmg: 0.15, sh_pct: 0.10 },
        x: 680, y: 0,
        parents: ['ks_glass_cannon']
    },
    {
        id: 'ks_basic_frenzy_ref',
        category: 'attack',
        name: 'INERCIA PRIMORDIAL',
        desc: 'Refuerzo de Frenesí Primordial: +10% Daño de Remate y +8% Reducción de Cooldown por nivel.',
        icon: '⚡',
        nodeType: 'notable',
        maxLevel: 2,
        effects: { basic_finisher_dmg_pct: 0.10, cooldown_reduction: 0.08 },
        x: 0, y: 680,
        parents: ['ks_basic_frenzy']
    },
    {
        id: 'ks_living_battery_ref',
        category: 'fender',
        name: 'CONDENSADOR ETERNO',
        desc: 'Refuerzo de Batería Viva: +10% Efectividad de Escudos y +8% Curación por nivel.',
        icon: '🔋',
        nodeType: 'notable',
        maxLevel: 2,
        effects: { shield_equip_pct: 0.10, heal_pct: 0.08 },
        x: -680, y: 0,
        parents: ['ks_living_battery']
    },
    {
        id: 'ks_arcane_architect_ref',
        category: 'utility',
        name: 'ECO ARCANO',
        desc: 'Refuerzo de Arquitecto Arcano: +15% Duración de Combos y +10% Daño Básico por nivel.',
        icon: '🌀',
        nodeType: 'notable',
        maxLevel: 2,
        effects: { combo_duration_pct: 0.15, basic_dmg_pct: 0.10 },
        x: 0, y: -680,
        parents: ['ks_arcane_architect']
    },

    // 4 Cúspides Supremas (Apex) al final de cada rama — recompensas mayores por llegar al final
    {
        id: 'apex_attack_overlord',
        category: 'attack',
        name: 'APEX: SUPREMACÍA BÉLICA',
        desc: '[Cúspide de Ataque] +18% Daño Total, +15% Daño Crítico, +8% Prob. Crítica y +12% Daño Básico.',
        icon: '👑',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { dmg_pct: 0.18, crit_dmg: 0.15, crit_chance: 0.08, basic_dmg_pct: 0.12 },
        x: 1500, y: 1200,
        parents: ['ks_arsenal_master', 'atk_weapons']
    },
    {
        id: 'apex_fender_immortal',
        category: 'fender',
        name: 'APEX: COLOSO INMORTAL',
        desc: '[Cúspide de Defensa] +20% Vida Máxima, +20% Escudo Máximo, +12% Armadura y +15% Regen de Vida y Escudo.',
        icon: '🛡️',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { hp_pct: 0.20, sh_pct: 0.20, armor_pct: 0.12, hp_regen: 0.15, shield_regen: 0.15 },
        x: -950, y: 1050,
        parents: ['ks_fortress_slot', 'def_stats']
    },
    {
        id: 'apex_utility_chronos',
        category: 'utility',
        name: 'APEX: SEÑOR DEL TIEMPO',
        desc: '[Cúspide de Utilidad] +15% Reducción de Cooldown, +15% Reducción de Casteo, +15% Velocidad y +20% Stats de Esferas.',
        icon: '⌛',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { cooldown_reduction: 0.15, cast_time_reduction: 0.15, speed_pct: 0.15, sphere_stats_pct: 0.20 },
        x: 950, y: -1050,
        parents: ['ks_hyperdrive_slot', 'uti_sphere_resonance']
    },
    {
        id: 'apex_healing_avatar',
        category: 'healing',
        name: 'APEX: AVATAR VITAL',
        desc: '[Cúspide de Curación] +25% Curación, +25% Pasiva de Definitiva, +20% Pasiva Única y +15% Escudo Máximo.',
        icon: '🌟',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { heal_pct: 0.25, ult_passive_pct: 0.25, basic_passive_power_pct: 0.20, sh_pct: 0.15 },
        x: -950, y: -1050,
        parents: ['heal_ult_synergy', 'heal_stats']
    }
];

// Reubicar las Keystones tempranas más cerca de las raíces (nivel ~4-5)
const EARLY_KEYSTONE_OVERRIDES = {
    ks_glass_cannon: {
        x: 490, y: 0,
        parents: ['bridge_atk_uti_1', 'bridge_atk_uti_2']
    },
    ks_basic_frenzy: {
        x: 0, y: 490,
        parents: ['bridge_atk_def_1', 'bridge_atk_def_2']
    },
    ks_living_battery: {
        x: -490, y: 0,
        parents: ['bridge_def_heal_1', 'bridge_def_heal_2']
    },
    ks_arcane_architect: {
        x: 0, y: -490,
        parents: ['bridge_uti_heal_1', 'bridge_uti_heal_2']
    }
};

function relaxPositions(nodesObj, lockedIds = new Set()) {
    const ids = Object.keys(nodesObj);
    const iterations = 180;
    const minPadding = 54; // Espacio libre mínimo entre bordes de nodos

    for (let iter = 0; iter < iterations; iter++) {
        let moved = false;
        for (let i = 0; i < ids.length; i++) {
            const idA = ids[i];
            const a = nodesObj[idA];
            const rA = RADII[a.nodeType] || 22;

            for (let j = i + 1; j < ids.length; j++) {
                const idB = ids[j];
                const b = nodesObj[idB];
                const rB = RADII[b.nodeType] || 22;

                const minDist = rA + rB + minPadding;
                let dx = b.x - a.x;
                let dy = b.y - a.y;
                let dist = Math.hypot(dx, dy);

                if (dist < 0.001) {
                    dx = 1;
                    dy = 0;
                    dist = 1;
                }

                if (dist < minDist) {
                    const overlap = (minDist - dist) * 0.55;
                    const ux = dx / dist;
                    const uy = dy / dist;

                    const lockA = lockedIds.has(idA);
                    const lockB = lockedIds.has(idB);

                    if (!lockA && !lockB) {
                        a.x -= ux * overlap;
                        a.y -= uy * overlap;
                        b.x += ux * overlap;
                        b.y += uy * overlap;
                    } else if (lockA && !lockB) {
                        b.x += ux * overlap * 1.8;
                        b.y += uy * overlap * 1.8;
                    } else if (!lockA && lockB) {
                        a.x -= ux * overlap * 1.8;
                        a.y -= uy * overlap * 1.8;
                    }
                    moved = true;
                }
            }
        }
        if (!moved) break;
    }

    for (const id of ids) {
        nodesObj[id].x = Math.round(nodesObj[id].x);
        nodesObj[id].y = Math.round(nodesObj[id].y);
    }
}

function main() {
    const config = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
    const tc = config.talentsConfig;

    // 1. Escalar mapa actual por 1.55x para dar aire general a todas las ramas
    const SCALE = 1.55;
    for (const [id, node] of Object.entries(tc.nodes)) {
        node.x = Math.round(node.x * SCALE);
        node.y = Math.round(node.y * SCALE);
    }

    // 2. Ajustar posiciones de puentes y keystones tempranas al anillo interior-medio
    const bridgeCoords = {
        bridge_atk_uti_1: { x: 460, y: 115 },
        bridge_atk_uti_2: { x: 460, y: -115 },
        ks_glass_cannon: { x: 650, y: 0 },

        bridge_atk_def_1: { x: 115, y: 460 },
        bridge_atk_def_2: { x: -115, y: 460 },
        ks_basic_frenzy: { x: 0, y: 650 },

        bridge_def_heal_1: { x: -460, y: 115 },
        bridge_def_heal_2: { x: -460, y: -115 },
        ks_living_battery: { x: -650, y: 0 },

        bridge_uti_heal_1: { x: 115, y: -460 },
        bridge_uti_heal_2: { x: -115, y: -460 },
        ks_arcane_architect: { x: 0, y: -650 },

        // Sub-rama de básicos más aireada
        atk_basic_hub: { x: 380, y: 580 },
        atk_basic_finisher_crit: { x: 240, y: 740 },
        atk_basic_passive_amp: { x: 420, y: 760 },
        atk_basic_sable_dmg: { x: 560, y: 640 },
        atk_basic_kinetic_spd: { x: 600, y: 780 },
        atk_basic_boomerang_rng: { x: 480, y: 920 },
        atk_basic_tesla_chain: { x: 300, y: 920 },

        // Maestrías de equipo y slots más separadas
        atk_weapon_mastery: { x: 920, y: 520 },
        ks_arsenal_master: { x: 1120, y: 620 },
        def_shield_mastery: { x: -560, y: 660 },
        ks_fortress_slot: { x: -740, y: 820 },
        uti_engine_mastery: { x: 560, y: -660 },
        ks_hyperdrive_slot: { x: 740, y: -820 },
        uti_sphere_resonance: { x: 480, y: -360 },
        heal_ult_synergy: { x: -560, y: -660 }
    };

    for (const [id, pos] of Object.entries(bridgeCoords)) {
        if (tc.nodes[id]) {
            tc.nodes[id].x = pos.x;
            tc.nodes[id].y = pos.y;
        }
    }

    // 3. Agregar nodos nuevos (refuerzos + 4 Apex) al final sin alterar índices existentes
    const existingIds = new Set(tc.talents.map(t => t.id));
    let added = 0;

    for (const nt of EXTRA_NODES) {
        const entry = {
            id: nt.id,
            category: nt.category,
            name: nt.name,
            desc: nt.desc,
            icon: nt.icon,
            maxLevel: nt.maxLevel,
            effects: nt.effects
        };

        if (!existingIds.has(nt.id)) {
            tc.talents.push(entry);
            existingIds.add(nt.id);
            added++;
        } else {
            const idx = tc.talents.findIndex(t => t.id === nt.id);
            if (idx !== -1) tc.talents[idx] = entry;
        }

        tc.nodes[nt.id] = {
            x: nt.x,
            y: nt.y,
            nodeType: nt.nodeType
        };

        for (const pId of nt.parents) {
            if (!tc.connections.some(c => c.from === pId && c.to === nt.id)) {
                tc.connections.push({ from: pId, to: nt.id });
            }
        }
    }

    // Posicionar refuerzos justo después de sus keystones
    if (tc.nodes.ks_glass_cannon_ref) { tc.nodes.ks_glass_cannon_ref.x = 840; tc.nodes.ks_glass_cannon_ref.y = 0; }
    if (tc.nodes.ks_basic_frenzy_ref) { tc.nodes.ks_basic_frenzy_ref.x = 0; tc.nodes.ks_basic_frenzy_ref.y = 840; }
    if (tc.nodes.ks_living_battery_ref) { tc.nodes.ks_living_battery_ref.x = -840; tc.nodes.ks_living_battery_ref.y = 0; }
    if (tc.nodes.ks_arcane_architect_ref) { tc.nodes.ks_arcane_architect_ref.x = 0; tc.nodes.ks_arcane_architect_ref.y = -840; }

    // 4. Conectar las 4 raíces centrales con sus posiciones limpias y relajar colisiones
    const lockedRoots = new Set(['atk_root', 'def_root', 'uti_root', 'heal_root']);
    relaxPositions(tc.nodes, lockedRoots);

    // Calcular distancia mínima final
    const ids = Object.keys(tc.nodes);
    let minDist = 99999;
    let minPair = '';
    for (let i = 0; i < ids.length; i++) {
        for (let j = i + 1; j < ids.length; j++) {
            const d = Math.hypot(tc.nodes[ids[i]].x - tc.nodes[ids[j]].x, tc.nodes[ids[i]].y - tc.nodes[ids[j]].y);
            if (d < minDist) {
                minDist = d;
                minPair = `${ids[i]} <-> ${ids[j]}`;
            }
        }
    }

    fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
    console.log(`✓ Reacomodo completado: +${added} nodos nuevos (Total: ${tc.talents.length}, Conexiones: ${tc.connections.length}).`);
    console.log(`✓ Distancia mínima entre cualquier par de nodos: ${Math.round(minDist)}px (${minPair}).`);
}

main();
