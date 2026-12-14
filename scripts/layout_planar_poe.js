/**
 * layout_planar_poe.js
 * Genera un layout radial planar (estilo Path of Exile) para Server/config.json:
 * - Radio proporcional a la profundidad BFS desde las 4 raíces (acceso rápido más cerca).
 * - Sectores angulares exclusivos proporcionales al tamaño de cada sub-árbol.
 * - Puentes híbridos ubicados exactamente en las bisectrices entre cuadrantes (0°, 90°, 180°, 270°).
 * - Verificación geométrica estricta de 0 cruces de líneas y separación mínima entre nodos.
 *
 * NO modifica el orden ni los índices de talentsConfig.talents.
 */

const fs = require('fs');
const path = require('path');

const CONFIG_PATH = path.join(__dirname, '..', 'Server', 'config.json');

// Radios por profundidad desde el centro (0,0) - Mapa amplio estilo PoE
const ROOT_RADIUS = 260;
const DEPTH_RADII = [
    260,  // 0: raíces
    540,  // 1: primer anillo (acceso inmediato)
    880,  // 2: segundo anillo (puentes y maestrías)
    1300, // 3: tercer anillo (keystones tempranas y skills base)
    1780, // 4: cuarto anillo (refuerzos y especializaciones)
    2280, // 5: quinto anillo (smalls profundos)
    2720  // 6: sexto anillo (Cúspides Apex)
];

// Cuadrantes en sentido horario (en grados)
const ROOT_ANGLES = {
    atk_root: 45,   // 0° .. 90°
    def_root: 135,  // 90° .. 180°
    heal_root: 225, // 180° .. 270°
    uti_root: 315   // 270° .. 360°
};

// Nodos de puente y sus bisectrices exactas (cada puente del lado de su raíz para 0 cruces!)
const BRIDGE_SPECS = {
    // Ataque (45°) <-> Utilidad (315°) => bisectriz 0°
    bridge_atk_uti_1: { angle: 8,   radius: 520 },
    bridge_atk_uti_2: { angle: 352, radius: 520 },
    ks_glass_cannon:  { angle: 0,   radius: 820 },
    ks_glass_cannon_ref: { angle: 0, radius: 1120 },

    // Ataque (45°) <-> Defensa (135°) => bisectriz 90°
    bridge_atk_def_1: { angle: 82,  radius: 520 },
    bridge_atk_def_2: { angle: 98,  radius: 520 },
    ks_basic_frenzy:  { angle: 90,  radius: 820 },
    ks_basic_frenzy_ref: { angle: 90, radius: 1120 },

    // Defensa (135°) <-> Curación (225°) => bisectriz 180°
    bridge_def_heal_1: { angle: 172, radius: 520 },
    bridge_def_heal_2: { angle: 188, radius: 520 },
    ks_living_battery: { angle: 180, radius: 820 },
    ks_living_battery_ref: { angle: 180, radius: 1120 },

    // Curación (225°) <-> Utilidad (315°) => bisectriz 270°
    bridge_uti_heal_2: { angle: 262, radius: 520 },
    bridge_uti_heal_1: { angle: 278, radius: 520 },
    ks_arcane_architect: { angle: 270, radius: 820 },
    ks_arcane_architect_ref: { angle: 270, radius: 1120 }
};

const APEX_IDS = new Set([
    'apex_attack_overlord',
    'apex_fender_immortal',
    'apex_utility_chronos',
    'apex_healing_avatar'
]);

function pol(r, deg) {
    const rad = (deg * Math.PI) / 180;
    return {
        x: Math.round(r * Math.cos(rad)),
        y: Math.round(r * Math.sin(rad))
    };
}

function ccw(A, B, C) {
    return (C.y - A.y) * (B.x - A.x) > (B.y - A.y) * (C.x - A.x);
}

function segmentsIntersect(A, B, C, D) {
    return ccw(A, C, D) !== ccw(B, C, D) && ccw(A, B, C) !== ccw(A, B, D);
}

function countCrosses(nodes, connections) {
    const list = [];
    for (let i = 0; i < connections.length; i++) {
        const c1 = connections[i];
        const a = nodes[c1.from], b = nodes[c1.to];
        if (!a || !b) continue;
        for (let j = i + 1; j < connections.length; j++) {
            const c2 = connections[j];
            if (c1.from === c2.from || c1.from === c2.to || c1.to === c2.from || c1.to === c2.to) continue;
            const p = nodes[c2.from], q = nodes[c2.to];
            if (!p || !q) continue;
            if (segmentsIntersect(a, b, p, q)) {
                list.push([`${c1.from}->${c1.to}`, `${c2.from}->${c2.to}`]);
            }
        }
    }
    return list;
}

function main() {
    const config = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
    const tc = config.talentsConfig;
    const { nodes, connections, talents } = tc;

    // 1. Posicionar raíces y puentes fijos en bisectrices
    for (const [rootId, ang] of Object.entries(ROOT_ANGLES)) {
        const p = pol(ROOT_RADIUS, ang);
        nodes[rootId].x = p.x;
        nodes[rootId].y = p.y;
    }

    for (const [bId, spec] of Object.entries(BRIDGE_SPECS)) {
        if (nodes[bId]) {
            const p = pol(spec.radius, spec.angle);
            nodes[bId].x = p.x;
            nodes[bId].y = p.y;
        }
    }

    const fixedIds = new Set([...Object.keys(ROOT_ANGLES), ...Object.keys(BRIDGE_SPECS)]);

    // 2. Construir árbol de adyacencia para los nodos internos de cada cuadrante (excluyendo puentes y Apex)
    const childrenMap = new Map();
    for (const t of talents) childrenMap.set(t.id, []);
    for (const c of connections) {
        if (fixedIds.has(c.to) || APEX_IDS.has(c.to)) continue;
        if (childrenMap.has(c.from)) {
            childrenMap.get(c.from).push(c.to);
        }
    }

    // Calcular peso (cantidad de hojas) de cada sub-árbol para asignar ancho angular proporcional
    const weightCache = new Map();
    function getWeight(id) {
        if (weightCache.has(id)) return weightCache.get(id);
        const ch = (childrenMap.get(id) || []).filter(x => !fixedIds.has(x) && !APEX_IDS.has(x));
        if (ch.length === 0) {
            weightCache.set(id, 1);
            return 1;
        }
        let sum = 0;
        for (const c of ch) sum += getWeight(c);
        weightCache.set(id, sum);
        return sum;
    }

    // Sectores interiores seguros (dejando +-14° libres en los bordes para los puentes)
    const QUADRANT_SECTORS = {
        atk_root:  [15, 75],
        def_root:  [105, 165],
        heal_root: [195, 255],
        uti_root:  [285, 345]
    };

    // Ordenar hijos de las raíces de forma consistente
    const nodeAngles = {};
    const nodeDepths = {};

    function layoutSubtree(id, depth, angStart, angEnd) {
        const midAng = (angStart + angEnd) / 2;
        nodeAngles[id] = midAng;
        nodeDepths[id] = depth;

        if (!fixedIds.has(id) && !APEX_IDS.has(id) && nodes[id]) {
            const r = DEPTH_RADII[Math.min(depth, DEPTH_RADII.length - 1)] || (220 + depth * 230);
            const p = pol(r, midAng);
            nodes[id].x = p.x;
            nodes[id].y = p.y;
        }

        const ch = (childrenMap.get(id) || []).filter(x => !fixedIds.has(x) && !APEX_IDS.has(x));
        if (ch.length === 0) return;

        const totalW = ch.reduce((acc, c) => acc + getWeight(c), 0);
        let curAng = angStart;
        for (const c of ch) {
            const w = getWeight(c);
            const span = (angEnd - angStart) * (w / totalW);
            layoutSubtree(c, depth + 1, curAng, curAng + span);
            curAng += span;
        }
    }

    for (const [rootId, [sAng, eAng]] of Object.entries(QUADRANT_SECTORS)) {
        layoutSubtree(rootId, 0, sAng, eAng);
    }

    // 3. Separación radial automática para nodos en anillos densos (mantiene el rayo angular exacto = 0 cruces!)
    // Ordenamos los nodos no fijos por ángulo y si algún par está a < 98px, escalonamos su radio hacia afuera.
    const radialIds = talents
        .map(t => t.id)
        .filter(id => !fixedIds.has(id) && !APEX_IDS.has(id) && nodeAngles[id] !== undefined)
        .sort((a, b) => nodeAngles[a] - nodeAngles[b]);

    // Guardar radio base de cada nodo
    const nodeRadii = {};
    for (const id of radialIds) {
        nodeRadii[id] = Math.hypot(nodes[id].x, nodes[id].y);
    }

    // Repetir pasadas para separar cualquier par cercano manteniendo intacto su ángulo y respetando orden padre->hijo
    for (let pass = 0; pass < 8; pass++) {
        let changed = false;
        for (let i = 0; i < radialIds.length; i++) {
            const idA = radialIds[i];
            for (let j = i + 1; j < radialIds.length; j++) {
                const idB = radialIds[j];
                // Si la diferencia angular es grande (> 25°), difícilmente choquen salvo cerca del centro
                const d = Math.hypot(nodes[idA].x - nodes[idB].x, nodes[idA].y - nodes[idB].y);
                if (d < 98) {
                    // Empujar el de mayor profundidad (o el segundo si tienen igual profundidad) hacia afuera
                    const targetId = (nodeDepths[idB] >= nodeDepths[idA]) ? idB : idA;
                    nodeRadii[targetId] += 105;
                    const p = pol(nodeRadii[targetId], nodeAngles[targetId]);
                    nodes[targetId].x = p.x;
                    nodes[targetId].y = p.y;
                    changed = true;
                }
            }
        }
        if (!changed) break;
    }

    // Asegurar que ningún hijo quede con radio menor que su padre (para evitar retrocesos visuales)
    for (let pass = 0; pass < 5; pass++) {
        for (const c of connections) {
            if (fixedIds.has(c.from) || fixedIds.has(c.to) || APEX_IDS.has(c.to)) continue;
            if (nodeRadii[c.from] !== undefined && nodeRadii[c.to] !== undefined) {
                if (nodeRadii[c.to] < nodeRadii[c.from] + 150) {
                    nodeRadii[c.to] = nodeRadii[c.from] + 180;
                    const p = pol(nodeRadii[c.to], nodeAngles[c.to]);
                    nodes[c.to].x = p.x;
                    nodes[c.to].y = p.y;
                }
            }
        }
    }

    // 4. Ubicar las 4 Cúspides Apex en el anillo exterior (R=1720) conectadas a su nodo más cercano del borde exterior
    const APEX_CONFIG = {
        apex_attack_overlord: { angle: 45,  radius: 1750, parents: ['ks_arsenal_master'] },
        apex_fender_immortal: { angle: 135, radius: 1450, parents: ['ks_fortress_slot'] },
        apex_utility_chronos: { angle: 315, radius: 1450, parents: ['ks_hyperdrive_slot'] },
        apex_healing_avatar:  { angle: 225, radius: 1450, parents: ['heal_ult_synergy'] }
    };

    for (const [apexId, cfg] of Object.entries(APEX_CONFIG)) {
        if (!nodes[apexId]) continue;
        // Limpiar conexiones previas hacia este Apex para evitar líneas cruzando todo el cuadrante
        tc.connections = tc.connections.filter(c => c.to !== apexId);

        // Conectar al padre principal (y ubicar el Apex en el mismo rayo angular o levemente más afuera)
        const parentId = cfg.parents[0];
        const parentAng = nodeAngles[parentId] !== undefined ? nodeAngles[parentId] : cfg.angle;
        const parentR = Math.hypot(nodes[parentId].x, nodes[parentId].y);
        const p = pol(Math.max(cfg.radius, parentR + 240), parentAng);
        nodes[apexId].x = p.x;
        nodes[apexId].y = p.y;
        tc.connections.push({ from: parentId, to: apexId });
    }

    // 5. Verificar separación mínima y cruces de líneas
    const crosses = countCrosses(nodes, tc.connections);
    const ids = Object.keys(nodes);
    let minDist = 99999;
    let minPair = '';
    for (let i = 0; i < ids.length; i++) {
        for (let j = i + 1; j < ids.length; j++) {
            const d = Math.hypot(nodes[ids[i]].x - nodes[ids[j]].x, nodes[ids[i]].y - nodes[ids[j]].y);
            if (d < minDist) {
                minDist = d;
                minPair = `${ids[i]} <-> ${ids[j]}`;
            }
        }
    }

    fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
    console.log(`✓ Layout planar completado (${talents.length} nodos, ${tc.connections.length} conexiones).`);
    console.log(`✓ Cruces de líneas: ${crosses.length}`);
    if (crosses.length > 0) {
        console.log('  Detalles:', crosses.slice(0, 10));
    }
    console.log(`✓ Distancia mínima entre nodos: ${Math.round(minDist)}px (${minPair})`);
}

main();
