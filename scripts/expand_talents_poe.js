/**
 * expand_talents_poe.js
 * Expande el árbol de talentos de Server/config.json estilo Path of Exile:
 * - Preserva intactos los 129 nodos originales en sus mismos índices por categoría (cero pérdida de saves).
 * - Agrega levelProgression (puntos por nivel + bonus opcional).
 * - Agrega sub-ramas de Ataques Básicos (4 arquetipos + Pasiva Única + Remates),
 *   Maestría de Equipamiento (Armas/Escudos/Motores), Esferas, Combos, Definitiva,
 *   Nodos de +1 Slot (W/S/E), 4 Puentes Híbridos entre ramas y 4 Keystones Transformadoras.
 * - Ubica todos los nodos con detección anti-colisión para que no se superpongan.
 */

const fs = require('fs');
const path = require('path');

const CONFIG_PATH = path.join(__dirname, '..', 'Server', 'config.json');

const RADII = { keystone: 40, notable: 30, small: 22 };

function findFreePos(desiredX, desiredY, nodeType, allNodesObj) {
    const myR = RADII[nodeType] || 22;
    const entries = Object.values(allNodesObj);

    const isFree = (cx, cy) => {
        for (const other of entries) {
            const otherR = RADII[other.nodeType] || 22;
            const minDist = myR + otherR + 36;
            if (Math.hypot(cx - other.x, cy - other.y) < minDist) {
                return false;
            }
        }
        return true;
    };

    if (isFree(desiredX, desiredY)) {
        return { x: Math.round(desiredX), y: Math.round(desiredY) };
    }

    // Espiral de búsqueda alrededor de la posición deseada
    for (let radius = 30; radius <= 500; radius += 25) {
        for (let deg = 0; deg < 360; deg += 20) {
            const rad = (deg * Math.PI) / 180;
            const cx = desiredX + radius * Math.cos(rad);
            const cy = desiredY + radius * Math.sin(rad);
            if (isFree(cx, cy)) {
                return { x: Math.round(cx), y: Math.round(cy) };
            }
        }
    }

    return { x: Math.round(desiredX), y: Math.round(desiredY) };
}

const NEW_TALENTS = [
    // ══════════════════════════════════════════════════════════════════
    // 1. RAMA DE ATAQUES BÁSICOS Y PASIVAS ÚNICAS (Categoría: attack)
    // ══════════════════════════════════════════════════════════════════
    {
        id: 'atk_basic_hub',
        category: 'attack',
        name: 'MAESTRÍA DE BÁSICOS',
        desc: 'Potencia todos tus Ataques Básicos y Remates. +5% Daño Básico y +5% Daño de Remate por nivel.',
        icon: '⚔️',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { basic_dmg_pct: 0.05, basic_finisher_dmg_pct: 0.05 },
        x: 340, y: 400,
        parents: ['atk_root']
    },
    {
        id: 'atk_basic_passive_amp',
        category: 'attack',
        name: 'RESONANCIA DE PASIVA ÚNICA',
        desc: 'Amplifica la potencia de la Pasiva Única equipada en tu Ataque Básico (Sangrado, Escudo, Sifón, CDR, etc.). +15% Potencia por nivel.',
        icon: '✨',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { basic_passive_power_pct: 0.15 },
        x: 340, y: 540,
        parents: ['atk_basic_hub']
    },
    {
        id: 'atk_basic_finisher_crit',
        category: 'attack',
        name: 'GOLPE DE GRACIA',
        desc: '+8% Daño en Remates (último golpe del combo) y +2% Probabilidad Crítica por nivel.',
        icon: '💀',
        nodeType: 'small',
        maxLevel: 3,
        effects: { basic_finisher_dmg_pct: 0.08, crit_chance: 0.02 },
        x: 230, y: 490,
        parents: ['atk_basic_hub']
    },
    // Arquetipo 1: Sable Orbital (melee_sable)
    {
        id: 'atk_basic_sable_dmg',
        category: 'attack',
        name: 'FILO ORBITAL',
        desc: 'Sable Orbital (Melee): +8% Daño y +10% Alcance de tajo por nivel.',
        icon: 'res://assets/Municiones/Iconos/melee/Melee.png',
        nodeType: 'small',
        maxLevel: 3,
        effects: { 'basic:melee_sable:damage': 0.08, 'basic:melee_sable:range': 0.10 },
        x: 470, y: 430,
        parents: ['atk_basic_hub']
    },
    // Arquetipo 2: Cañón Cinético (ranged_kinetic)
    {
        id: 'atk_basic_kinetic_spd',
        category: 'attack',
        name: 'CADENCIA CINÉTICA',
        desc: 'Cañón Cinético (Rango): +7% Daño y +6% Cadencia de disparo por nivel.',
        icon: 'res://assets/Municiones/Iconos/laser/Laser.png',
        nodeType: 'small',
        maxLevel: 3,
        effects: { 'basic:ranged_kinetic:damage': 0.07, 'basic:ranged_kinetic:fireRate': 0.06 },
        x: 490, y: 530,
        parents: ['atk_basic_hub']
    },
    // Arquetipo 3: Disco Bumerán (special_boomerang)
    {
        id: 'atk_basic_boomerang_rng',
        category: 'attack',
        name: 'ÓRBITA CORTANTE',
        desc: 'Disco Bumerán: +8% Daño y +10% Alcance de ida/vuelta por nivel.',
        icon: '🪃',
        nodeType: 'small',
        maxLevel: 3,
        effects: { 'basic:special_boomerang:damage': 0.08, 'basic:special_boomerang:range': 0.10 },
        x: 420, y: 630,
        parents: ['atk_basic_passive_amp']
    },
    // Arquetipo 4: Arco Tesla (special_tesla)
    {
        id: 'atk_basic_tesla_chain',
        category: 'attack',
        name: 'BOBINA DE ARCO',
        desc: 'Arco Tesla: +8% Daño y +1 Rebote adicional por nivel.',
        icon: 'res://assets/Municiones/Iconos/electron/Electron.png',
        nodeType: 'small',
        maxLevel: 2,
        effects: { 'basic:special_tesla:damage': 0.08, 'basic:special_tesla:bounces': 1 },
        x: 270, y: 630,
        parents: ['atk_basic_passive_amp']
    },

    // ══════════════════════════════════════════════════════════════════
    // 2. MAESTRÍA DE EQUIPAMIENTO, SLOTS, ESFERAS Y DEFINITIVA
    // ══════════════════════════════════════════════════════════════════
    {
        id: 'atk_weapon_mastery',
        category: 'attack',
        name: 'MAESTRÍA DE ARMAMENTO',
        desc: 'Refuerza el daño base de todas tus Armas equipadas (W). +6% Efectividad de Armas por nivel.',
        icon: '🔫',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { weapon_equip_pct: 0.06 },
        x: 610, y: 360,
        parents: ['atk_stats']
    },
    {
        id: 'ks_arsenal_master',
        category: 'attack',
        name: 'KEYSTONE: ARSENAL SUPREMO',
        desc: '[Keystone] +1 Slot de Arma (W) adicional y +10% Stats de Esferas, pero -12% Velocidad de Movimiento.',
        icon: '🔱',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { bonus_slot_w: 1, sphere_stats_pct: 0.10, speed_pct: -0.12 },
        x: 760, y: 420,
        parents: ['atk_weapon_mastery']
    },
    {
        id: 'def_shield_mastery',
        category: 'fender',
        name: 'MAESTRÍA DE ESCUDOS',
        desc: 'Amplifica los stats base y modificadores de todos tus Escudos equipados (S). +8% Efectividad por nivel.',
        icon: '🛡️',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { shield_equip_pct: 0.08 },
        x: -360, y: 360,
        parents: ['def_stats']
    },
    {
        id: 'ks_fortress_slot',
        category: 'fender',
        name: 'KEYSTONE: BALUARTE EXTRA',
        desc: '[Keystone] +1 Slot de Escudo (S) adicional y +10% Armadura, pero -8% Daño Total.',
        icon: '🏰',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { bonus_slot_s: 1, armor_pct: 0.10, dmg_pct: -0.08 },
        x: -490, y: 440,
        parents: ['def_shield_mastery']
    },
    {
        id: 'uti_engine_mastery',
        category: 'utility',
        name: 'MAESTRÍA DE PROPULSIÓN',
        desc: 'Amplifica la velocidad y bonos de todos tus Motores equipados (E). +8% Efectividad por nivel.',
        icon: '🚀',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { engine_equip_pct: 0.08 },
        x: 380, y: -380,
        parents: ['uti_stats']
    },
    {
        id: 'ks_hyperdrive_slot',
        category: 'utility',
        name: 'KEYSTONE: SOBREMARCHA',
        desc: '[Keystone] +1 Slot de Motor (E) adicional y +5% Evasión, pero -8% Vida Máxima.',
        icon: '⚡',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { bonus_slot_e: 1, evasion_pct: 0.05, hp_pct: -0.08 },
        x: 510, y: -470,
        parents: ['uti_engine_mastery']
    },
    {
        id: 'uti_sphere_resonance',
        category: 'utility',
        name: 'SINERGIA DE ESFERAS',
        desc: 'Potencia todas las estadísticas otorgadas por tus 4 Esferas equipadas. +10% Stats de Esferas por nivel.',
        icon: '🔮',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { sphere_stats_pct: 0.10 },
        x: 330, y: -230,
        parents: ['uti_root']
    },
    {
        id: 'heal_ult_synergy',
        category: 'healing',
        name: 'DESPERTAR DEFINITIVO',
        desc: 'Amplifica la Pasiva de Especialización de tu Habilidad Definitiva equipada. +12% Potencia de Pasiva por nivel.',
        icon: '🌟',
        nodeType: 'notable',
        maxLevel: 3,
        effects: { ult_passive_pct: 0.12 },
        x: -360, y: -360,
        parents: ['heal_stats']
    },

    // ══════════════════════════════════════════════════════════════════
    // 3. PUENTES HÍBRIDOS ENTRE RAMAS (ESTILO PATH OF EXILE)
    // ══════════════════════════════════════════════════════════════════

    // Puente 1: Ataque <-> Utilidad (Derecha)
    {
        id: 'bridge_atk_uti_1',
        category: 'attack',
        name: 'REFLEJOS LETALES',
        desc: 'Puente Ataque-Utilidad: +3% Prob. Crítica y +4% Velocidad de Movimiento por nivel.',
        icon: '🎯',
        nodeType: 'small',
        maxLevel: 3,
        effects: { crit_chance: 0.03, speed_pct: 0.04 },
        x: 420, y: 70,
        parents: ['atk_root']
    },
    {
        id: 'bridge_atk_uti_2',
        category: 'utility',
        name: 'FLUJO DE COMBATE',
        desc: 'Puente Ataque-Utilidad: +10% Daño Crítico y +4% Cadencia de Disparo por nivel.',
        icon: '💫',
        nodeType: 'small',
        maxLevel: 3,
        effects: { crit_dmg: 0.10, fire_rate_pct: 0.04 },
        x: 420, y: -70,
        parents: ['uti_root', 'bridge_atk_uti_1']
    },
    {
        id: 'ks_glass_cannon',
        category: 'attack',
        name: 'KEYSTONE: CAÑÓN DE CRISTAL',
        desc: '[Keystone] +25% Daño Total y +12% Prob. Crítica, pero -20% Vida Máxima y -20% Escudo Máximo.',
        icon: '💎',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { dmg_pct: 0.25, crit_chance: 0.12, hp_pct: -0.20, sh_pct: -0.20 },
        x: 590, y: 0,
        parents: ['bridge_atk_uti_1', 'bridge_atk_uti_2']
    },

    // Puente 2: Ataque <-> Defensa (Abajo)
    {
        id: 'bridge_atk_def_1',
        category: 'attack',
        name: 'IMPACTO PESADO',
        desc: 'Puente Ataque-Defensa: +5% Daño Básico y +4% Vida Máxima por nivel.',
        icon: '🔨',
        nodeType: 'small',
        maxLevel: 3,
        effects: { basic_dmg_pct: 0.05, hp_pct: 0.04 },
        x: 70, y: 340,
        parents: ['atk_root']
    },
    {
        id: 'bridge_atk_def_2',
        category: 'fender',
        name: 'BLINDAJE OFENSIVO',
        desc: 'Puente Ataque-Defensa: +5% Armadura y +5% Efectividad de Armas por nivel.',
        icon: '🦾',
        nodeType: 'small',
        maxLevel: 3,
        effects: { armor_pct: 0.05, weapon_equip_pct: 0.05 },
        x: -70, y: 340,
        parents: ['def_root', 'bridge_atk_def_1']
    },
    {
        id: 'ks_basic_frenzy',
        category: 'attack',
        name: 'KEYSTONE: FRENESÍ PRIMORDIAL',
        desc: '[Keystone] +30% Daño Básico, +15% Cadencia y +20% Potencia de Pasiva Única, pero +20% Cooldown en Skills.',
        icon: '🔥',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { basic_dmg_pct: 0.30, fire_rate_pct: 0.15, basic_passive_power_pct: 0.20, cooldown_reduction: -0.20 },
        x: 0, y: 490,
        parents: ['bridge_atk_def_1', 'bridge_atk_def_2']
    },

    // Puente 3: Defensa <-> Curación (Izquierda)
    {
        id: 'bridge_def_heal_1',
        category: 'fender',
        name: 'BASTIÓN VITAL',
        desc: 'Puente Defensa-Curación: +5% Escudo Máximo y +5% Curación por nivel.',
        icon: '💠',
        nodeType: 'small',
        maxLevel: 3,
        effects: { sh_pct: 0.05, heal_pct: 0.05 },
        x: -360, y: 70,
        parents: ['def_root']
    },
    {
        id: 'bridge_def_heal_2',
        category: 'healing',
        name: 'RECARGA SAGRADA',
        desc: 'Puente Defensa-Curación: +6% Regen de Escudo y +6% Efectividad de Escudos por nivel.',
        icon: '🔋',
        nodeType: 'small',
        maxLevel: 3,
        effects: { shield_regen: 0.06, shield_equip_pct: 0.06 },
        x: -360, y: -70,
        parents: ['heal_root', 'bridge_def_heal_1']
    },
    {
        id: 'ks_living_battery',
        category: 'fender',
        name: 'KEYSTONE: BATERÍA VIVA',
        desc: '[Keystone] Convierte 40% de tu Vida Máxima en 150% de Escudo extra y +25% Regen de Escudo, pero -10% Curación.',
        icon: '⚡',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { keystone_battery_pct: 0.40, shield_regen: 0.25, heal_pct: -0.10 },
        x: -540, y: 0,
        parents: ['bridge_def_heal_1', 'bridge_def_heal_2']
    },

    // Puente 4: Utilidad <-> Curación (Arriba)
    {
        id: 'bridge_uti_heal_1',
        category: 'utility',
        name: 'CADENA DE CARGAS',
        desc: 'Puente Utilidad-Curación: +15% Duración de Pools de Combo y +4% Reducción de Cooldown por nivel.',
        icon: '⏳',
        nodeType: 'small',
        maxLevel: 3,
        effects: { combo_duration_pct: 0.15, cooldown_reduction: 0.04 },
        x: 70, y: -340,
        parents: ['uti_root']
    },
    {
        id: 'bridge_uti_heal_2',
        category: 'healing',
        name: 'CANALIZACIÓN PURA',
        desc: 'Puente Utilidad-Curación: +5% Reducción de Casteo y +8% Stats de Esferas por nivel.',
        icon: '🌀',
        nodeType: 'small',
        maxLevel: 3,
        effects: { cast_time_reduction: 0.05, sphere_stats_pct: 0.08 },
        x: -70, y: -340,
        parents: ['heal_root', 'bridge_uti_heal_1']
    },
    {
        id: 'ks_arcane_architect',
        category: 'utility',
        name: 'KEYSTONE: ARQUITECTO ARCANO',
        desc: '[Keystone] +18% Reducción de Cooldown, +20% Reducción de Casteo y +15% Stats de Esferas, pero -20% Daño Básico.',
        icon: '🌌',
        nodeType: 'keystone',
        maxLevel: 1,
        effects: { cooldown_reduction: 0.18, cast_time_reduction: 0.20, sphere_stats_pct: 0.15, basic_dmg_pct: -0.20 },
        x: 0, y: -500,
        parents: ['bridge_uti_heal_1', 'bridge_uti_heal_2']
    }
];

function main() {
    const config = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
    if (!config.talentsConfig) {
        console.error('No se encontró talentsConfig en Server/config.json');
        process.exit(1);
    }

    const tc = config.talentsConfig;

    // 1. Agregar levelProgression si no existe
    if (!tc.levelProgression) {
        tc.levelProgression = {
            pointsPerLevel: 1,
            bonusEnabled: false,
            bonusEveryLevels: 5,
            bonusAmount: 1
        };
    }

    const existingIds = new Set((tc.talents || []).map(t => t.id));
    let addedCount = 0;

    for (const nt of NEW_TALENTS) {
        const talentEntry = {
            id: nt.id,
            category: nt.category,
            name: nt.name,
            desc: nt.desc,
            icon: nt.icon,
            maxLevel: nt.maxLevel,
            effects: nt.effects
        };

        if (!existingIds.has(nt.id)) {
            tc.talents.push(talentEntry);
            existingIds.add(nt.id);
            addedCount++;
        } else {
            // Actualizar definición in-place manteniendo exactamente su índice original
            const idx = tc.talents.findIndex(t => t.id === nt.id);
            if (idx !== -1) tc.talents[idx] = talentEntry;
        }

        // Ubicar nodo visual sin colisionar
        if (!tc.nodes[nt.id]) {
            const pos = findFreePos(nt.x, nt.y, nt.nodeType, tc.nodes);
            tc.nodes[nt.id] = {
                x: pos.x,
                y: pos.y,
                nodeType: nt.nodeType
            };
        }

        // Agregar conexiones evitando duplicados
        for (const parentId of nt.parents) {
            const exists = tc.connections.some(c => c.from === parentId && c.to === nt.id);
            if (!exists) {
                tc.connections.push({ from: parentId, to: nt.id });
            }
        }
    }

    fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
    console.log(`✓ Expansión PoE completada: +${addedCount} talentos nuevos (Total: ${tc.talents.length}, Conexiones: ${tc.connections.length}).`);
}

main();
