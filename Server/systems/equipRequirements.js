// v400.0: Sistema de Requisitos de Equipamiento
// Cada ítem/habilidad puede declarar un array `requirements` en su master config:
//   [
//     { "type": "level", "min": 10 },
//     { "type": "quest_completed", "questId": "quest_1" },
//     { "type": "spheres", "esferas": [ { "color": "verde", "count": 2 }, { "color": "azul", "count": 1 } ] }
//   ]
// TODAS las condiciones deben cumplirse (AND). Ítems sin `requirements` = sin restricción.
// v650.0: Nuevo tipo `spheres` — el piloto debe tener equipadas N esferas de determinados
// colores (mezcla dinámica de 1 a 4 esferas, en cualquier orden/color).
// El color de cada esfera se deriva del tipo de habilidad equipada en ese slot:
//   Ataque → Roja | Defensa → Azul | Curación → Verde | Utilidad/Movimiento → Amarilla

function getAmmoMasterConfig(itemId, serverConfig) {
    const id = (itemId || "").toLowerCase();
    const ammo = (serverConfig && serverConfig.shopItems && serverConfig.shopItems.ammo) || {};
    for (let sub in ammo) {
        const list = ammo[sub];
        if (!Array.isArray(list)) continue;
        const found = list.find(a => a && String(a.id).toLowerCase() === id);
        if (found) return found;
    }
    return null;
}

function getMasterItemConfig(itemId, serverConfig) {
    const id = (itemId || "").toLowerCase();
    if (id.startsWith('am_')) {
        return getAmmoMasterConfig(itemId, serverConfig);
    }
    if (id.startsWith('mat_')) {
        return (serverConfig.shopItems?.resources || []).find(r => r.id === itemId);
    }
    if (id.startsWith('recipe_')) {
        return (serverConfig.craftingRecipes || []).find(r => r.id === itemId);
    }
    const allShopItems = [
        ...(serverConfig.shopItems?.weapons || []),
        ...(serverConfig.shopItems?.shields || []),
        ...(serverConfig.shopItems?.engines || []),
        ...(serverConfig.shopItems?.extra || []),
        ...(serverConfig.shopItems?.slotExpanders || []),
        ...(serverConfig.shopItems?.resources || [])
    ];
    let found = allShopItems.find(item => item.id === itemId);
    if (found) return found;

    return (serverConfig.craftingRecipes || []).find(r => r.id === itemId);
}

function getSkillMasterConfig(skillName, serverConfig) {
    const skills = (serverConfig && serverConfig.skillsData) || {};
    if (!skillName) return null;
    const needle = String(skillName).toUpperCase().trim().replace(/Ó/g, 'O').replace(/É/g, 'E').replace(/Í/g, 'I').replace(/Á/g, 'A').replace(/Ú/g, 'U').replace(/Ü/g, 'U');
    for (let key in skills) {
        const keyNorm = String(key).toUpperCase().trim().replace(/Ó/g, 'O').replace(/É/g, 'E').replace(/Í/g, 'I').replace(/Á/g, 'A').replace(/Ú/g, 'U').replace(/Ü/g, 'U');
        if (keyNorm === needle) return { name: key, config: skills[key] };
    }
    return null;
}

function checkRequirements(p, requirements, serverConfig) {
    if (!requirements || !Array.isArray(requirements) || requirements.length === 0) return { ok: true, msg: '' };
    if (!p) return { ok: false, msg: 'Datos de jugador no disponibles.' };

    for (const req of requirements) {
        if (!req || typeof req !== 'object') continue;
        const type = String(req.type || '').toLowerCase();

        if (type === 'level') {
            const min = parseInt(req.min);
            if (!isNaN(min) && (p.level || 1) < min) {
                return { ok: false, msg: `REQUIERE NIVEL ${min}` };
            }
        } else if (type === 'ship') {
            const shipId = String(req.shipId || '');
            if (!shipId) continue;
            const currentShip = String(p.currentShipId || '');
            if (currentShip !== shipId) {
                const shipName = (serverConfig.shipModels || []).find(m => String(m.id) === shipId);
                return { ok: false, msg: `REQUIERE NAVE: ${shipName ? shipName.name : 'ID ' + shipId}` };
            }
        } else if (type === 'quest_completed') {
            const questId = String(req.questId || '');
            if (!questId) continue;
            const completed = (p.quests && Array.isArray(p.quests.completed)) ? p.quests.completed : [];
            const has = completed.some(id => String(id) === questId);
            if (!has) {
                const questName = (serverConfig && serverConfig.questsConfig || []).find(q => String(q.id) === questId);
                return { ok: false, msg: `REQUIERE MISIÓN COMPLETADA: ${questName ? questName.name : questId}` };
            }
        } else if (type === 'unlock') {
            // v600.0: Desbloqueo otorgado por misión (ej: key "item:w_laser_1", "skill:Provocación")
            const key = String(req.key || '');
            if (!key) continue;
            const unlocks = (p.unlocks && Array.isArray(p.unlocks)) ? p.unlocks : [];
            const has = unlocks.some(k => String(k) === key);
            if (!has) {
                const label = req.label || key;
                return { ok: false, msg: `REQUIERE DESBLOQUEO: ${label}` };
            }
        } else if (type === 'spheres') {
            // v650.0: Esferas de colores. Formato:
            //   { "type": "spheres", "esferas": [ { "color": "verde", "count": 2 }, { "color": "azul", "count": 1 } ] }
            // El piloto debe tener AL MENOS esas esferas de cada color entre sus 4 slots orbitales.
            const needed = Array.isArray(req.esferas) ? req.esferas : [];
            if (!needed.length) continue; // Sin esferas configuradas → condición ignorada
            const counts = countPlayerSphereColors(p.spheres);
            
            // Agrupar y sumar requisitos por color para evitar bypass cuando se pide el mismo color varias veces
            const summedNeeded = {};
            for (const n of needed) {
                if (!n || typeof n !== 'object') continue;
                const color = normalizeSphereColor(n.color);
                const count = parseInt(n.count);
                if (!color || isNaN(count) || count <= 0) continue;
                summedNeeded[color] = (summedNeeded[color] || 0) + count;
            }

            let anyReal = false;
            for (const color in summedNeeded) {
                anyReal = true;
                const count = summedNeeded[color];
                if ((counts[color] || 0) < count) {
                    return { ok: false, msg: `REQUIERE ${buildSphereRequirementMsg(needed)}` };
                }
            }
            if (!anyReal) continue; // Requisito mal formado → se ignora (retrocompatibilidad)
        } else if (type === 'talent') {
            const talentId = String(req.talentId || '');
            if (!talentId) continue;
            const minLevel = Math.max(1, parseInt(req.minLevel) || 1);
            const tc = serverConfig && serverConfig.talentsConfig;
            const allTalents = (tc && Array.isArray(tc.talents)) ? tc.talents : [];
            const targetTalent = allTalents.find(t => t && String(t.id) === talentId);
            if (!targetTalent) continue;
            const cat = String(targetTalent.category || '');
            const talentsInCat = allTalents.filter(t => t && String(t.category || '') === cat);
            const idx = talentsInCat.indexOf(targetTalent);
            const tree = p.skillTree || {};
            const branch = Array.isArray(tree[cat]) ? tree[cat] : [];
            const lvl = Math.floor(Number(branch[idx]) || 0);
            if (lvl < minLevel) {
                return { ok: false, msg: `REQUIERE TALENTO: ${targetTalent.name || talentId} (Nv. ${minLevel})` };
            }
        }
        // Tipos desconocidos se ignoran (retrocompatibilidad)
    }
    return { ok: true, msg: '' };
}

// ============================================================
// v650.0: Esferas de colores (requisito de equipamiento de habilidades)
// El color de una esfera se deriva del tipo de habilidad equipada:
//   Ataque → Roja | Defensa → Azul | Curación → Verde | Utilidad/Movimiento → Amarilla
// También se respeta un `type` explícito en la esfera si coincide con un color conocido.
// ============================================================
const SPHERE_COLOR_ALIASES = {
    'roja': 'roja', 'rojo': 'roja', 'red': 'roja',
    'azul': 'azul', 'blue': 'azul',
    'verde': 'verde', 'green': 'verde',
    'amarilla': 'amarilla', 'amarillo': 'amarilla', 'yellow': 'amarilla'
};

function normalizeSphereColor(raw) {
    if (!raw) return '';
    const n = String(raw).toLowerCase().trim()
        .replace(/ó/g, 'o').replace(/é/g, 'e').replace(/í/g, 'i').replace(/á/g, 'a').replace(/ú/g, 'u').replace(/ü/g, 'u');
    return SPHERE_COLOR_ALIASES[n] || '';
}

function sphereColorFromSkillType(skillType) {
    const t = String(skillType || '').toLowerCase()
        .replace(/ó/g, 'o').replace(/é/g, 'e').replace(/í/g, 'i').replace(/á/g, 'a').replace(/ú/g, 'u').replace(/ü/g, 'u');
    if (t === 'ataque') return 'roja';
    if (t === 'defensa') return 'azul';
    if (t === 'curacion') return 'verde';
    return 'amarilla'; // Utilidad / Movimiento / cualquier otro tipo
}

function getSphereColor(sphere) {
    if (!sphere || typeof sphere !== 'object') return '';
    // 1) Esfera física instalada en el slot (AUTORIDAD MÁXIMA: el ítem crafteado/instalado)
    if (sphere.sphere && typeof sphere.sphere === 'object') {
        const installed = normalizeSphereColor(sphere.sphere.type || sphere.sphere.sphereColor || '');
        if (installed) return installed;
    }
    // 2) Tipo explícito de la ranura
    const explicit = normalizeSphereColor(sphere.type);
    if (explicit) return explicit;
    // 3) Fallback retrocompatible por habilidad equipada (solo para ranuras antiguas sin esfera física)
    if (sphere.equipped && typeof sphere.equipped === 'object' && sphere.equipped.type) {
        return sphereColorFromSkillType(sphere.equipped.type);
    }
    return '';
}

function countPlayerSphereColors(spheres) {
    const counts = {};
    if (!Array.isArray(spheres)) return counts;
    for (const s of spheres) {
        const c = getSphereColor(s);
        if (c) counts[c] = (counts[c] || 0) + 1;
    }
    return counts;
}

const SPHERE_COLOR_LABELS = { 'roja': 'ROJA', 'azul': 'AZUL', 'verde': 'VERDE', 'amarilla': 'AMARILLA' };

function sphereColorLabel(color, count) {
    const single = SPHERE_COLOR_LABELS[color] || color.toUpperCase();
    const plural = color === 'azul' ? 'AZULES' : single + 'S';
    return `${count} ESFERA${count > 1 ? 'S' : ''} ${count > 1 ? plural : single}`;
}

// Construye el mensaje respetando el orden en que se configuraron los colores:
//   "2 ESFERAS VERDES Y 1 AZUL" | "3 ESFERAS VERDES" | "1 ESFERA ROJA"
function buildSphereRequirementMsg(needed) {
    const summed = {};
    const order = []; // Mantener el orden de aparición original
    for (const n of needed) {
        if (!n || typeof n !== 'object') continue;
        const color = normalizeSphereColor(n.color);
        const count = parseInt(n.count);
        if (!color || isNaN(count) || count <= 0) continue;
        if (summed[color] === undefined) {
            summed[color] = 0;
            order.push(color);
        }
        summed[color] += count;
    }

    const parts = [];
    for (const color of order) {
        const count = summed[color];
        parts.push(sphereColorLabel(color, count));
    }
    if (!parts.length) return 'ESFERAS DE COLORES';
    if (parts.length === 1) return parts[0];
    return parts.slice(0, -1).join(', ') + ' Y ' + parts[parts.length - 1];
}

// v760.5: Valida que todas las habilidades equipadas cumplan los requisitos actuales
// Si una habilidad deja de cumplir requisitos (por retiro o cambio de esferas, etc.), se desequipa automáticamente.
function validatePlayerSkillRequirements(p, user, serverConfig, socket) {
    if (!user || !user.gameData || !Array.isArray(user.gameData.spheres)) return false;
    let modified = false;

    for (let i = 0; i < user.gameData.spheres.length; i++) {
        const slot = user.gameData.spheres[i];
        if (!slot || !slot.equipped) continue;

        const skillName = slot.equipped.skill_name || slot.equipped.name || '';
        if (!skillName) continue;

        const skillMaster = getSkillMasterConfig(skillName, serverConfig);
        if (skillMaster && skillMaster.config && Array.isArray(skillMaster.config.requirements) && skillMaster.config.requirements.length > 0) {
            const reqCheck = checkRequirements(p, skillMaster.config.requirements, serverConfig);
            if (!reqCheck.ok) {
                console.log(`[SKILL-AUTO-UNEQUIP] Desequipando ${skillName} del Slot ${i + 1} para ${user.username || (p && p.user)}: ${reqCheck.msg}`);
                slot.equipped = null;
                modified = true;

                if (socket) {
                    socket.emit('gameNotification', {
                        msg: `⚠️ HABILIDAD DESEQUIPADA (${skillName}): ${reqCheck.msg}`,
                        type: 'warning'
                    });
                }
            }
        }
    }

    if (modified) {
        user.markModified('gameData.spheres');
        if (p) {
            p.spheres = JSON.parse(JSON.stringify(user.gameData.spheres));
        }
    }
    const ultMod = validatePlayerUltimateRequirements(p, user, serverConfig, socket);
    const basicMod = validatePlayerBasicAttackRequirements(p, user, serverConfig, socket);
    return modified || ultMod || basicMod;
}

/**
 * Valida que el estilo y la pasiva única de Ataque Básico sigan habilitados y cumpliendo requisitos.
 */
function validatePlayerBasicAttackRequirements(p, user, serverConfig, socket) {
    const { getBasicAttacksConfig, sanitizeBasicAttackSelection } = require('./basicAttackConfig');
    const cfg = getBasicAttacksConfig(serverConfig);
    const current = (p && p.basicAttack) || (user && user.gameData && user.gameData.basicAttack) || null;
    if (!current) return false;

    const clean = sanitizeBasicAttackSelection(current, serverConfig);
    let modified = (clean.styleId !== (current.styleId || '') || clean.passiveId !== (current.passiveId || ''));
    const targetPlayer = p || (user && user.gameData);

    const styleCfg = cfg.styles[clean.styleId];
    if (styleCfg && Array.isArray(styleCfg.requirements) && styleCfg.requirements.length > 0) {
        const reqCheck = checkRequirements(targetPlayer, styleCfg.requirements, serverConfig);
        if (!reqCheck.ok) {
            clean.styleId = cfg.defaultStyleId;
            modified = true;
            if (socket) {
                socket.emit('gameNotification', {
                    msg: `⚠️ ESTILO BÁSICO RESTABLECIDO (${styleCfg.name || clean.styleId}): ${reqCheck.msg}`,
                    type: 'warning'
                });
            }
        }
    }

    if (clean.passiveId) {
        const pasCfg = cfg.passives[clean.passiveId];
        let passiveBadReason = '';
        if (!pasCfg || pasCfg.enabled === false) {
            passiveBadReason = 'Ya no está habilitada';
        } else {
            const activeStyle = cfg.styles[clean.styleId];
            if (Array.isArray(pasCfg.allowedCategories) && pasCfg.allowedCategories.length > 0 && activeStyle && !pasCfg.allowedCategories.includes(activeStyle.category)) {
                passiveBadReason = `Incompatible con estilo ${activeStyle.name || clean.styleId}`;
            } else if (Array.isArray(pasCfg.requirements) && pasCfg.requirements.length > 0) {
                const reqCheck = checkRequirements(targetPlayer, pasCfg.requirements, serverConfig);
                if (!reqCheck.ok) passiveBadReason = reqCheck.msg || 'Requisitos no cumplidos';
            }
        }
        if (passiveBadReason) {
            const oldPassiveName = (pasCfg && pasCfg.name) || clean.passiveId;
            clean.passiveId = '';
            modified = true;
            if (socket) {
                socket.emit('gameNotification', {
                    msg: `⚠️ PASIVA BÁSICA DESEQUIPADA (${oldPassiveName}): ${passiveBadReason}`,
                    type: 'warning'
                });
            }
        }
    }

    if (!modified) return false;

    if (user && user.gameData) {
        user.gameData.basicAttack = clean;
        if (typeof user.markModified === 'function') user.markModified('gameData.basicAttack');
    }
    if (p) p.basicAttack = clean;
    if (socket) socket.emit('basicAttackUpdated', { basicAttack: clean });
    return true;
}

/**
 * Valida que la Definitiva equipada en el Slot 3 siga siendo válida y cumpla sus requisitos.
 * Si dejó de cumplirlos (cambio en Admin Dash, reseteo de talentos, retiro de esferas), la desequipa automáticamente.
 */
function validatePlayerUltimateRequirements(p, user, serverConfig, socket) {
    const ultKey = String((user && user.gameData && user.gameData.equippedUltimate) || (p && p.equippedUltimate) || '').trim();
    if (!ultKey) return false;

    const skillsData = (serverConfig && serverConfig.skillsData) || {};
    const ultCfg = skillsData[ultKey];
    let reason = '';

    if (!ultCfg || !ultCfg.isUltimate) {
        reason = 'Ya no está habilitada como Definitiva';
    } else if (Array.isArray(ultCfg.requirements) && ultCfg.requirements.length > 0) {
        const targetPlayer = p || (user && user.gameData);
        const reqCheck = checkRequirements(targetPlayer, ultCfg.requirements, serverConfig);
        if (!reqCheck.ok) {
            reason = reqCheck.msg || 'Requisitos no cumplidos';
        }
    }

    if (!reason) return false;

    console.log(`[ULT-AUTO-UNEQUIP] Desequipando ${ultKey} para ${(user && user.username) || (p && p.user)}: ${reason}`);
    if (user && user.gameData) {
        user.gameData.equippedUltimate = '';
        if (typeof user.markModified === 'function') {
            user.markModified('gameData.equippedUltimate');
        }
    }
    if (p) {
        p.equippedUltimate = '';
        p.ultimatePassiveActive = false;
    }
    if (socket) {
        socket.emit('ultimateUpdated', {
            equippedUltimate: '',
            ultimatePassiveActive: false
        });
        socket.emit('gameNotification', {
            msg: `⚠️ DEFINITIVA DESEQUIPADA (${(ultCfg && ultCfg.name) || ultKey}): ${reason}`,
            type: 'warning'
        });
    }
    return true;
}

module.exports = { 
    getMasterItemConfig, 
    getAmmoMasterConfig, 
    getSkillMasterConfig, 
    checkRequirements, 
    getSphereColor, 
    countPlayerSphereColors, 
    normalizeSphereColor, 
    sphereColorFromSkillType,
    validatePlayerSkillRequirements,
    validatePlayerUltimateRequirements,
    validatePlayerBasicAttackRequirements
};
