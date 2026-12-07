// renderCombos.js — Editor modular de Combos Clásicos y Pools de Cargas Dinámicas

const ADMIN_COMBOS_COLLAPSED_KEY = 'admin_combos_collapsed_v1';

const _DEFAULT_CLASSIC_DEFS = {
    ruptura: {
        enabled: true,
        name: '❄️ Ruptura Criogénica',
        desc: 'Slow + Misil/Plasma = daño extra + micro-stun',
        triggerAmmos: ['missile', 'plasma'],
        bonusDmgPct: 30,
        stunMs: 500,
        stunImmuneMs: 6000,
        consumeSlow: true,
        label: '❄️ RUPTURA!',
        color: '#6ecbff'
    },
    cortocircuito: {
        enabled: true,
        name: '⚡ Cortocircuito',
        desc: 'Silencio + Láser/Neutrón = bonus vs escudo + reduce CD esferas',
        triggerAmmos: ['laser', 'neutron'],
        bonusDmgPct: 20,
        bonusShieldDmgPct: 40,
        cdRefundMs: 800,
        label: '⚡ CORTOCIRCUITO!',
        color: '#ffd166'
    },
    hemorragia: {
        enabled: true,
        name: '🩸 Drenaje Hemorrágico',
        desc: 'Bleed + Sifón/Neutrón = daño + curación ampliada',
        triggerAmmos: ['siphon', 'neutron'],
        bonusDmgPct: 25,
        extraHealPct: 45,
        label: '🩸 HEMORRAGIA!',
        color: '#ff5964'
    },
    emboscada: {
        enabled: true,
        name: '🗡️ Golpe de Emboscada',
        desc: 'Sigilo/Dash -> disparo potenciado + aplica Slow',
        triggerSkills: ['stealth', 'dash'],
        triggerAmmos: ['laser', 'missile', 'plasma', 'neutron', 'electron'],
        windowMs: 3500,
        bonusDmgPct: 35,
        slowAmount: 35,
        slowMs: 1500,
        label: '🗡️ EMBOSCADA!',
        color: '#c77dff'
    }
};

const _DEFAULT_CHARGE_POOLS = {
    bastion: {
        id: 'bastion',
        enabled: true,
        name: 'Bastión de Cargas',
        desc: 'Genera cargas defensivas con Láser, EMP, Mina o habilidades de movilidad. Elegí detonar con Escudo Celular/Reflect para restaurar escudo o con Mina para aplicar Vulnerabilidad.',
        icon: '🛡️',
        color: '#4cc9f0',
        maxStacks: 5,
        durationMs: 9000,
        stacksPerHit: 1,
        generators: { ammos: ['laser', 'emp', 'mine'], skills: ['BLINK', 'HYPER-DASH', 'FROST-TRAIL', 'BARRERA DE VIENTO', 'ULT_BASTION'] },
        detonators: [
            { id: 'det_bastion_shield', enabled: true, triggerType: 'skill', triggers: ['ESCUDO CELULAR', 'REFLECT-OMEGA'], minStacks: 1, consumeAll: true, effectType: 'shield_restore', pctPerStack: 5, flatPerStack: 0, label: '🛡️ ESCUDO CARGADO', color: '#4cc9f0' },
            { id: 'det_bastion_vuln', enabled: true, triggerType: 'ammo', triggers: ['mine'], minStacks: 3, consumeAll: true, effectType: 'apply_vulnerable', pctPerStack: 5, effectDurationMs: 4000, label: '💔 BRECHA TÁCTICA', color: '#f72585' }
        ]
    },
    sobrecarga: {
        id: 'sobrecarga',
        enabled: true,
        name: 'Sobrecarga Cinética',
        desc: 'Acumula cargas con Láser, Electrón o Melee. Elegí detonar con Misil/Melee para daño explosivo, o impactá con Gancho Abisal / Esfera de Terror / Provocación para aturdir.',
        icon: '⚡',
        color: '#ffd166',
        maxStacks: 4,
        durationMs: 8000,
        stacksPerHit: 1,
        generators: { ammos: ['laser', 'electron', 'melee'], skills: ['TURBO-IMPULSO', 'ULT_SOBRECARGA', 'ULT_EJECUCION'] },
        detonators: [
            { id: 'det_sobrecarga_dmg', enabled: true, triggerType: 'ammo', triggers: ['missile', 'melee'], minStacks: 2, consumeAll: true, effectType: 'bonus_damage_pct', pctPerStack: 12, label: '⚡ DETONACIÓN', color: '#ffd166' },
            { id: 'det_sobrecarga_stun', enabled: true, triggerType: 'skill', triggers: ['HOOKSHOT', 'ESFERA DE TERROR', 'PROVOCACION'], minStacks: 2, consumeAll: true, effectType: 'apply_stun', baseMs: 450, msPerStack: 250, stunImmuneMs: 6000, aoeRadius: 240, label: '⚡ ATURDIDO', color: '#ffbe0b' }
        ]
    },
    raiz_tactica: {
        id: 'raiz_tactica',
        enabled: true,
        name: 'Vínculo Gravitacional (CC)',
        desc: 'Disparos tácticos y sigilo acumulan cargas de anclaje. Detoná con EMP para enraizar al objetivo, o con Barrera de Viento / Hyper-Dash para empujar enemigos cercanos.',
        icon: '🌱',
        color: '#52b788',
        maxStacks: 4,
        durationMs: 8500,
        stacksPerHit: 1,
        generators: { ammos: ['electron', 'emp'], skills: ['FROST-TRAIL', 'STEALTH', 'SMOKE-BOMB', 'ULT_FANTASMA', 'ULT_VORTICE'] },
        detonators: [
            { id: 'det_raiz_root', enabled: true, triggerType: 'ammo', triggers: ['emp'], minStacks: 3, consumeAll: true, effectType: 'apply_root', baseMs: 900, msPerStack: 350, label: '🌱 ENRAIZADO', color: '#52b788' },
            { id: 'det_raiz_knock', enabled: true, triggerType: 'skill', triggers: ['BARRERA DE VIENTO', 'HYPER-DASH'], minStacks: 2, consumeAll: true, effectType: 'knockback', flatPerStack: 45, aoeRadius: 240, label: '💨 ONDA EXPULSORA', color: '#74c69d' }
        ]
    },
    vitalidad: {
        id: 'vitalidad',
        enabled: true,
        name: 'Síntesis Vital',
        desc: 'Curar o robar vida genera cargas vitales. Detoná con Auto-Reparación/Invulnerabilidad para curación adicional, o con Sifón/Electrón para reducir cooldowns de esferas.',
        icon: '💚',
        color: '#80ed99',
        maxStacks: 5,
        durationMs: 10000,
        stacksPerHit: 1,
        generators: { ammos: ['heal', 'siphon'], skills: ['REGENERACIÓN ALFA', 'VÍNCULO VITAL', 'BALIZA DE CURACION', 'ULT_FLORECER', 'ULT_SANTUARIO'] },
        detonators: [
            { id: 'det_vital_heal', enabled: true, triggerType: 'skill', triggers: ['AUTO-REPARACIÓN', 'NANO-REGENERACIÓN', 'INVULNERABILIDAD'], minStacks: 1, consumeAll: true, effectType: 'hp_heal', pctPerStack: 4, flatPerStack: 0, label: '💚 SÍNTESIS VITAL', color: '#80ed99' },
            { id: 'det_vital_cdr', enabled: true, triggerType: 'ammo', triggers: ['siphon', 'electron'], minStacks: 3, consumeAll: true, effectType: 'cd_refund', baseMs: 0, msPerStack: 450, label: '⏱️ FLUJO TÁCTICO', color: '#4ea8de' }
        ]
    }
};

const _COMBO_EFFECT_META = {
    bonus_damage_pct: {
        label: '💥 Daño Extra (%) / Golpe Potenciado',
        fields: [
            { key: 'pctPerStack', label: 'Daño % por Carga', type: 'float', def: 10 },
            { key: 'effectDurationMs', label: 'Ventana Buff si Skill (ms)', type: 'int', def: 6000 }
        ]
    },
    bonus_damage_flat: {
        label: '⚔️ Daño Plano por Carga / Golpe Potenciado',
        fields: [
            { key: 'flatPerStack', label: 'Daño Plano por Carga', type: 'int', def: 15 },
            { key: 'effectDurationMs', label: 'Ventana Buff si Skill (ms)', type: 'int', def: 6000 }
        ]
    },
    shield_restore: {
        label: '🛡️ Restaurar Escudo (requiere maxShield > 0)',
        fields: [
            { key: 'pctPerStack', label: '% Escudo Máx / Carga', type: 'float', def: 5 },
            { key: 'flatPerStack', label: 'Escudo Plano / Carga', type: 'int', def: 0 }
        ]
    },
    hp_heal: {
        label: '💚 Curar Vida (escala con talentos de cura)',
        fields: [
            { key: 'pctPerStack', label: '% Vida Máx / Carga', type: 'float', def: 4 },
            { key: 'flatPerStack', label: 'Curación Plana / Carga', type: 'int', def: 0 }
        ]
    },
    aoe_burst: {
        label: '🌋 Explosión en Área (AoE)',
        fields: [
            { key: 'pctPerStack', label: '% Daño Ref / Carga', type: 'float', def: 15 },
            { key: 'flatPerStack', label: 'Daño Plano / Carga', type: 'int', def: 10 },
            { key: 'aoeRadius', label: 'Radio AoE (px)', type: 'int', def: 220 }
        ]
    },
    apply_root: {
        label: '🌱 Enraizar (Inmoviliza, permite disparar)',
        fields: [
            { key: 'baseMs', label: 'Base (ms)', type: 'int', def: 800 },
            { key: 'msPerStack', label: 'Extra / Carga (ms)', type: 'int', def: 350 },
            { key: 'aoeRadius', label: 'Radio AoE si Skill (px)', type: 'int', def: 240 }
        ]
    },
    apply_stun: {
        label: '⚡ Aturdir (Stun con inmunidad anti-spam)',
        fields: [
            { key: 'baseMs', label: 'Base (ms)', type: 'int', def: 400 },
            { key: 'msPerStack', label: 'Extra / Carga (ms)', type: 'int', def: 250 },
            { key: 'stunImmuneMs', label: 'Inmunidad Stun (ms)', type: 'int', def: 6000 },
            { key: 'aoeRadius', label: 'Radio AoE si Skill (px)', type: 'int', def: 240 }
        ]
    },
    apply_slow: {
        label: '❄️ Ralentizar (Slow %)',
        fields: [
            { key: 'pctPerStack', label: 'Slow % / Carga', type: 'float', def: 10 },
            { key: 'baseMs', label: 'Base (ms)', type: 'int', def: 1000 },
            { key: 'msPerStack', label: 'Extra / Carga (ms)', type: 'int', def: 400 },
            { key: 'aoeRadius', label: 'Radio AoE si Skill (px)', type: 'int', def: 240 }
        ]
    },
    apply_silence: {
        label: '🔇 Silenciar (Impide ataques/skills)',
        fields: [
            { key: 'baseMs', label: 'Base (ms)', type: 'int', def: 800 },
            { key: 'msPerStack', label: 'Extra / Carga (ms)', type: 'int', def: 300 },
            { key: 'aoeRadius', label: 'Radio AoE si Skill (px)', type: 'int', def: 240 }
        ]
    },
    apply_vulnerable: {
        label: '💔 Vulnerabilidad (+% daño recibido)',
        fields: [
            { key: 'pctPerStack', label: '+% Daño Recibido / Carga', type: 'float', def: 5 },
            { key: 'effectDurationMs', label: 'Duración (ms)', type: 'int', def: 4000 },
            { key: 'aoeRadius', label: 'Radio AoE si Skill (px)', type: 'int', def: 240 }
        ]
    },
    knockback: {
        label: '💨 Empuje (Knockback px)',
        fields: [
            { key: 'flatPerStack', label: 'Distancia px / Carga', type: 'int', def: 45 },
            { key: 'aoeRadius', label: 'Radio AoE si Skill (px)', type: 'int', def: 240 }
        ]
    },
    cd_refund: {
        label: '⏱️ Reducir Cooldown de Esferas (ms)',
        fields: [
            { key: 'baseMs', label: 'Base (ms)', type: 'int', def: 0 },
            { key: 'msPerStack', label: 'Reducción / Carga (ms)', type: 'int', def: 450 }
        ]
    }
};

function _comboEscHtml(str) {
    return String(str ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function _getCombosCollapseMap() {
    try {
        const raw = localStorage.getItem(ADMIN_COMBOS_COLLAPSED_KEY);
        return raw ? (JSON.parse(raw) || {}) : {};
    } catch (e) {
        return {};
    }
}

function _saveCombosCollapseMap(map) {
    try {
        localStorage.setItem(ADMIN_COMBOS_COLLAPSED_KEY, JSON.stringify(map || {}));
    } catch (e) {}
}

function _isComboCollapsed(key, defaultCollapsed = true) {
    const map = _getCombosCollapseMap();
    return Object.prototype.hasOwnProperty.call(map, key) ? !!map[key] : defaultCollapsed;
}

function _setComboCollapsed(key, collapsed) {
    const map = _getCombosCollapseMap();
    map[key] = !!collapsed;
    _saveCombosCollapseMap(map);
}

window.toggleComboCard = function(key, domId) {
    const next = !_isComboCollapsed(key);
    _setComboCollapsed(key, next);
    const body = document.getElementById(`combo-body-${domId}`);
    const chevron = document.getElementById(`combo-chev-${domId}`);
    const card = document.getElementById(`combo-card-${domId}`);
    if (body) body.classList.toggle('collapsed', next);
    if (chevron) chevron.classList.toggle('collapsed', next);
    if (card) card.style.padding = next ? '0.85rem 1.2rem' : '1.25rem';
};

window.toggleAllComboCards = function(collapse) {
    const map = _getCombosCollapseMap();
    const pools = config.combatCombosConfig?.chargePools || {};
    Object.keys(_DEFAULT_CLASSIC_DEFS).forEach(k => { map[`classic_${k}`] = !!collapse; });
    Object.keys(pools).forEach(pid => { map[`pool_${pid}`] = !!collapse; });
    _saveCombosCollapseMap(map);
    if (typeof renderSkills === 'function') renderSkills();
};

function _ensureCombosConfigInitialized() {
    if (!config.combatCombosConfig || typeof config.combatCombosConfig !== 'object') {
        config.combatCombosConfig = {};
    }
    Object.keys(_DEFAULT_CLASSIC_DEFS).forEach(k => {
        if (!config.combatCombosConfig[k]) {
            config.combatCombosConfig[k] = JSON.parse(JSON.stringify(_DEFAULT_CLASSIC_DEFS[k]));
        }
    });
    if (!config.combatCombosConfig.chargePools || typeof config.combatCombosConfig.chargePools !== 'object') {
        config.combatCombosConfig.chargePools = JSON.parse(JSON.stringify(_DEFAULT_CHARGE_POOLS));
    }
}

function _getKnownAmmoKeys() {
    const shopAmmos = Object.keys(config.shopItems?.ammo || {});
    if (shopAmmos.length > 0) return shopAmmos;
    return ['laser', 'missile', 'plasma', 'neutron', 'electron', 'emp', 'heal', 'siphon'];
}

function _getKnownSkillKeys() {
    return Object.keys(config.skillsData || {});
}

function _buildQuickAddOptions(kind) {
    const ammos = _getKnownAmmoKeys().map(a => `<option value="${_comboEscHtml(a)}">🔫 ${_comboEscHtml(a)}</option>`).join('');
    const skills = _getKnownSkillKeys().map(s => `<option value="${_comboEscHtml(s)}">💠 ${_comboEscHtml(s)}</option>`).join('');
    if (kind === 'ammo') return `<option value="">+ Agregar munición...</option><option value="*">✨ * (Todas)</option>${ammos}`;
    if (kind === 'skill') return `<option value="">+ Agregar skill/ulti...</option><option value="*">✨ * (Todas)</option>${skills}`;
    return `<option value="">+ Agregar disparador...</option><option value="*">✨ * (Todos)</option>${ammos}${skills}`;
}

window.addComboListToken = function(targetType, poolId, detIdx, token) {
    if (!token) return;
    const pool = config.combatCombosConfig?.chargePools?.[poolId];
    if (!pool) return;
    const clean = String(token).trim().toLowerCase();
    if (!clean) return;

    if (targetType === 'gen_ammo') {
        pool.generators = pool.generators || { ammos: [], skills: [] };
        pool.generators.ammos = Array.isArray(pool.generators.ammos) ? pool.generators.ammos : [];
        if (!pool.generators.ammos.includes(clean)) pool.generators.ammos.push(clean);
    } else if (targetType === 'gen_skill') {
        pool.generators = pool.generators || { ammos: [], skills: [] };
        pool.generators.skills = Array.isArray(pool.generators.skills) ? pool.generators.skills : [];
        if (!pool.generators.skills.includes(clean)) pool.generators.skills.push(clean);
    } else if (targetType === 'det_trigger' && Array.isArray(pool.detonators) && pool.detonators[detIdx]) {
        const det = pool.detonators[detIdx];
        det.triggers = Array.isArray(det.triggers) ? det.triggers : [];
        if (!det.triggers.includes(clean)) det.triggers.push(clean);
    }
    if (typeof renderSkills === 'function') renderSkills();
};

window.createChargePoolCombo = function() {
    _ensureCombosConfigInitialized();
    const rawName = prompt('Nombre del nuevo Combo de Cargas:', 'Tormenta Táctica');
    if (!rawName || !rawName.trim()) return;
    let baseSlug = rawName.trim().toLowerCase().replace(/[^a-z0-9_]+/g, '_').replace(/^_+|_+$/g, '') || 'combo';
    const pools = config.combatCombosConfig.chargePools;
    let poolId = baseSlug;
    let n = 2;
    while (pools[poolId]) {
        poolId = `${baseSlug}_${n++}`;
    }

    pools[poolId] = {
        id: poolId,
        enabled: true,
        name: rawName.trim(),
        desc: 'Combo personalizado de cargas acumulables.',
        icon: '🌀',
        color: '#a855f7',
        maxStacks: 5,
        durationMs: 8000,
        stacksPerHit: 1,
        generators: { ammos: ['laser'], skills: [] },
        detonators: [
            {
                id: `det_${Date.now()}`,
                enabled: true,
                triggerType: 'ammo',
                triggers: ['missile'],
                minStacks: 3,
                consumeAll: true,
                effectType: 'bonus_damage_pct',
                pctPerStack: 10,
                label: `🌀 ${rawName.trim().toUpperCase()}!`,
                color: '#a855f7'
            }
        ]
    };

    _setComboCollapsed(`pool_${poolId}`, false);
    if (typeof showToast === 'function') showToast(`Combo "${rawName.trim()}" creado. Guardá configuración para aplicarlo en el servidor.`);
    if (typeof renderSkills === 'function') renderSkills();
};

window.deleteChargePoolCombo = function(poolId) {
    const pools = config.combatCombosConfig?.chargePools;
    if (!pools || !pools[poolId]) return;
    if (!confirm(`¿Eliminar el combo de cargas "${pools[poolId].name || poolId}"?`)) return;
    delete pools[poolId];
    if (typeof renderSkills === 'function') renderSkills();
};

window.addPoolDetonator = function(poolId) {
    const pool = config.combatCombosConfig?.chargePools?.[poolId];
    if (!pool) return;
    if (!Array.isArray(pool.detonators)) pool.detonators = [];
    pool.detonators.push({
        id: `det_${Date.now()}_${pool.detonators.length}`,
        enabled: true,
        triggerType: 'skill',
        triggers: ['ESCUDO CELULAR'],
        minStacks: 2,
        consumeAll: true,
        effectType: 'shield_restore',
        pctPerStack: 5,
        flatPerStack: 0,
        label: `${pool.icon || '⚡'} DETONACIÓN!`,
        color: pool.color || '#4cc9f0'
    });
    _setComboCollapsed(`pool_${poolId}`, false);
    if (typeof renderSkills === 'function') renderSkills();
};

window.deletePoolDetonator = function(poolId, detIdx) {
    const pool = config.combatCombosConfig?.chargePools?.[poolId];
    if (!pool || !Array.isArray(pool.detonators)) return;
    pool.detonators.splice(detIdx, 1);
    if (typeof renderSkills === 'function') renderSkills();
};

function _renderDetonatorBlock(poolId, det, idx) {
    const efType = det.effectType || 'bonus_damage_pct';
    const meta = _COMBO_EFFECT_META[efType] || _COMBO_EFFECT_META.bonus_damage_pct;
    const effectOptionsHtml = Object.entries(_COMBO_EFFECT_META).map(([k, m]) =>
        `<option value="${k}" ${efType === k ? 'selected' : ''}>${_comboEscHtml(m.label)}</option>`
    ).join('');

    const dynamicFieldsHtml = meta.fields.map(f => {
        const val = det[f.key] !== undefined ? det[f.key] : f.def;
        const parser = f.type === 'float' ? 'parseFloat(this.value) || 0' : 'parseInt(this.value) || 0';
        return `
            <div class="field">
                <label>${_comboEscHtml(f.label)}</label>
                <input type="number" step="${f.type === 'float' ? '0.5' : '1'}" value="${val}"
                    onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}]['${f.key}'] = ${parser}">
            </div>
        `;
    }).join('');

    const trigType = det.triggerType || 'any';
    const quickOpts = _buildQuickAddOptions(trigType);

    return `
        <div style="background:rgba(0,0,0,0.28); border:1px solid rgba(255,255,255,0.1); border-left:3px solid ${_comboEscHtml(det.color || '#ffe066')}; border-radius:8px; padding:0.75rem; margin-top:0.55rem;">
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:0.55rem; gap:0.5rem; flex-wrap:wrap;">
                <strong style="font-size:0.8rem; color:${_comboEscHtml(det.color || '#ffe066')};">🎯 Detonación #${idx + 1}</strong>
                <div style="display:flex; align-items:center; gap:0.75rem;">
                    <label style="font-size:0.75rem; cursor:pointer;">
                        <input type="checkbox" ${det.enabled !== false ? 'checked' : ''}
                            onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].enabled = this.checked"> Activa
                    </label>
                    <button type="button" class="btn-outline" style="padding:0.2rem 0.5rem; font-size:0.7rem; color:#ff6b6b; border-color:rgba(255,107,107,0.35);"
                        onclick="window.deletePoolDetonator('${poolId}', ${idx})">🗑️ Quitar</button>
                </div>
            </div>
            <div class="form-grid" style="gap:0.55rem;">
                <div class="field">
                    <label>Disparador</label>
                    <select onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].triggerType = this.value; renderSkills();">
                        <option value="ammo" ${trigType === 'ammo' ? 'selected' : ''}>🔫 Al impactar Munición</option>
                        <option value="skill" ${trigType === 'skill' ? 'selected' : ''}>💠 Al activar Skill/Ulti</option>
                        <option value="any" ${trigType === 'any' ? 'selected' : ''}>🔀 Cualquiera (Munición o Skill)</option>
                    </select>
                </div>
                <div class="field">
                    <label>Cargas Mínimas</label>
                    <input type="number" min="1" max="20" value="${det.minStacks ?? 1}"
                        onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].minStacks = Math.max(1, parseInt(this.value) || 1)">
                </div>
                <div class="field">
                    <label>Consumo de Cargas</label>
                    <select onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].consumeAll = (this.value === 'all')">
                        <option value="all" ${det.consumeAll !== false ? 'selected' : ''}>Consume TODAS (escala con total)</option>
                        <option value="min" ${det.consumeAll === false ? 'selected' : ''}>Consume solo mínimo requerido</option>
                    </select>
                </div>
                <div class="field">
                    <label>Efecto al Detonar</label>
                    <select onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].effectType = this.value; renderSkills();">
                        ${effectOptionsHtml}
                    </select>
                </div>
                <div class="field full">
                    <label>Municiones / Skills Detonadoras (coma o * para todas)</label>
                    <div style="display:flex; gap:0.4rem; flex-wrap:wrap;">
                        <input type="text" style="flex:1; min-width:180px;" value="${_comboEscHtml((det.triggers || []).join(', '))}"
                            onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].triggers = this.value.split(',').map(x=>x.trim().toLowerCase()).filter(Boolean)">
                        <select style="max-width:190px;" onchange="if(this.value){ window.addComboListToken('det_trigger', '${poolId}', ${idx}, this.value); this.value=''; }">
                            ${quickOpts}
                        </select>
                    </div>
                </div>
                ${dynamicFieldsHtml}
                <div class="field">
                    <label>Texto Flotante (Label)</label>
                    <input type="text" value="${_comboEscHtml(det.label || '')}"
                        onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].label = this.value">
                </div>
                <div class="field">
                    <label>Color Flotante</label>
                    <div style="display:flex; gap:0.35rem; align-items:center;">
                        <input type="color" value="${_comboEscHtml(det.color || '#ffe066')}" style="width:42px; height:32px; padding:2px;"
                            onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].color = this.value; renderSkills();">
                        <input type="text" value="${_comboEscHtml(det.color || '#ffe066')}"
                            onchange="config.combatCombosConfig.chargePools['${poolId}'].detonators[${idx}].color = this.value">
                    </div>
                </div>
            </div>
        </div>
    `;
}

function renderCombosSection(grid) {
    _ensureCombosConfigInitialized();

    const pools = config.combatCombosConfig.chargePools || {};
    const section = document.createElement('div');
    section.style.gridColumn = '1 / -1';
    section.style.marginBottom = '1.25rem';

    const headerBar = `
        <div style="display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:0.75rem; border-bottom:1px solid rgba(255,215,0,0.28); padding-bottom:0.65rem; margin-bottom:0.85rem;">
            <div>
                <h2 style="margin:0; font-size:1.15rem; color:#ffe066; letter-spacing:1px;">⚡ COMBOS DE CARGAS Y SINERGIAS (AUTORIDAD SERVIDOR)</h2>
                <p style="margin:0.2rem 0 0; font-size:0.74rem; color:var(--text-dim);">
                    Combos abiertos y exclusivos: cualquier munición o skill carga stacks, pero al elegir y detonar 1 combo se consumen todos los stacks acumulados (limpiando los pools no usados).
                </p>
            </div>
            <div style="display:flex; gap:0.5rem; flex-wrap:wrap;">
                <button type="button" class="btn-outline" style="padding:0.4rem 0.75rem; font-size:0.75rem;" onclick="window.toggleAllComboCards(true)">Contraer Combos</button>
                <button type="button" class="btn-outline" style="padding:0.4rem 0.75rem; font-size:0.75rem;" onclick="window.toggleAllComboCards(false)">Expandir Combos</button>
                <button type="button" class="btn-primary" style="padding:0.45rem 0.9rem; font-size:0.78rem;" onclick="window.createChargePoolCombo()">➕ NUEVO COMBO DE CARGAS</button>
            </div>
        </div>
    `;

    let poolsHtml = `<div style="display:grid; grid-template-columns:repeat(auto-fit, minmax(460px, 1fr)); gap:0.85rem; margin-bottom:1.1rem;">`;
    const poolEntries = Object.entries(pools);

    if (poolEntries.length === 0) {
        poolsHtml += `<div class="card" style="padding:1rem; color:var(--text-dim); font-size:0.82rem;">No hay combos de cargas configurados. Hacé clic en "➕ NUEVO COMBO DE CARGAS" para crear uno.</div>`;
    } else {
        poolEntries.forEach(([poolId, pool]) => {
            const domId = `pool_${poolId.replace(/[^a-zA-Z0-9_-]/g, '_')}`;
            const isCollapsed = _isComboCollapsed(`pool_${poolId}`, false);
            const accent = pool.color || '#4cc9f0';
            const gens = pool.generators || { ammos: [], skills: [] };
            const dets = Array.isArray(pool.detonators) ? pool.detonators : [];
            const durSec = ((Number(pool.durationMs) || 8000) / 1000).toFixed(1);

            const detonatorsHtml = dets.map((det, idx) => _renderDetonatorBlock(poolId, det, idx)).join('');

            poolsHtml += `
                <div id="combo-card-${domId}" class="card" style="border-top:3px solid ${_comboEscHtml(accent)}; padding:${isCollapsed ? '0.85rem 1.2rem' : '1.25rem'};">
                    <div style="display:flex; justify-content:space-between; align-items:center; gap:0.65rem; cursor:pointer;"
                        onclick="window.toggleComboCard('pool_${poolId}', '${domId}')">
                        <div style="display:flex; align-items:center; gap:0.6rem; min-width:0;">
                            <span id="combo-chev-${domId}" class="mech-card-chevron ${isCollapsed ? 'collapsed' : ''}" style="font-size:0.75rem; color:${_comboEscHtml(accent)};">▶</span>
                            <span style="font-size:1.3rem;">${_comboEscHtml(pool.icon || '⚡')}</span>
                            <div style="min-width:0;">
                                <div style="display:flex; align-items:center; gap:0.45rem; flex-wrap:wrap;">
                                    <strong style="color:${_comboEscHtml(accent)}; font-size:0.95rem;">${_comboEscHtml(pool.name || poolId)}</strong>
                                    <span style="font-size:0.65rem; padding:1px 6px; border-radius:4px; background:${pool.enabled !== false ? 'rgba(76,201,240,0.18)' : 'rgba(255,107,107,0.18)'}; color:${pool.enabled !== false ? '#80ed99' : '#ff6b6b'}; font-weight:700;">
                                        ${pool.enabled !== false ? 'ACTIVO' : 'INACTIVO'}
                                    </span>
                                </div>
                                <div style="font-size:0.71rem; color:var(--text-dim); margin-top:2px;">
                                    Máx ${pool.maxStacks || 5} cargas · ${durSec}s · ${dets.length} detonación(es)
                                </div>
                            </div>
                        </div>
                        <div style="display:flex; align-items:center; gap:0.5rem;" onclick="event.stopPropagation()">
                            <label style="font-size:0.75rem; cursor:pointer;">
                                <input type="checkbox" ${pool.enabled !== false ? 'checked' : ''}
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].enabled = this.checked; renderSkills();"> Activo
                            </label>
                            <button type="button" class="btn-outline" style="padding:0.25rem 0.5rem; font-size:0.72rem; color:#ff6b6b; border-color:rgba(255,107,107,0.35);"
                                onclick="window.deleteChargePoolCombo('${poolId}')">🗑️</button>
                        </div>
                    </div>

                    <div id="combo-body-${domId}" class="mech-card-body ${isCollapsed ? 'collapsed' : ''}" style="margin-top:0.85rem;">
                        <p style="font-size:0.74rem; color:var(--text-dim); margin:0 0 0.7rem;">${_comboEscHtml(pool.desc || '')}</p>
                        <div class="form-grid" style="gap:0.65rem;">
                            <div class="field">
                                <label>Nombre del Combo</label>
                                <input type="text" value="${_comboEscHtml(pool.name || '')}"
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].name = this.value">
                            </div>
                            <div class="field">
                                <label>Icono (Emoji HUD)</label>
                                <input type="text" value="${_comboEscHtml(pool.icon || '⚡')}"
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].icon = this.value || '⚡'">
                            </div>
                            <div class="field">
                                <label>Color HUD</label>
                                <div style="display:flex; gap:0.35rem; align-items:center;">
                                    <input type="color" value="${_comboEscHtml(accent)}" style="width:42px; height:32px; padding:2px;"
                                        onchange="config.combatCombosConfig.chargePools['${poolId}'].color = this.value; renderSkills();">
                                    <input type="text" value="${_comboEscHtml(accent)}"
                                        onchange="config.combatCombosConfig.chargePools['${poolId}'].color = this.value">
                                </div>
                            </div>
                            <div class="field">
                                <label>ID Interno</label>
                                <input type="text" value="${_comboEscHtml(poolId)}" disabled style="opacity:0.6;">
                            </div>
                            <div class="field">
                                <label>Máx. Cargas (Stacks)</label>
                                <input type="number" min="1" max="20" value="${pool.maxStacks ?? 5}"
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].maxStacks = Math.max(1, parseInt(this.value) || 5)">
                            </div>
                            <div class="field">
                                <label>Duración Cargas (ms)</label>
                                <input type="number" min="500" step="250" value="${pool.durationMs ?? 8000}"
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].durationMs = Math.max(500, parseInt(this.value) || 8000)">
                            </div>
                            <div class="field">
                                <label>Cargas / Impacto</label>
                                <input type="number" min="1" max="10" value="${pool.stacksPerHit ?? 1}"
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].stacksPerHit = Math.max(1, parseInt(this.value) || 1)">
                            </div>
                            <div class="field full">
                                <label>Descripción</label>
                                <input type="text" value="${_comboEscHtml(pool.desc || '')}"
                                    onchange="config.combatCombosConfig.chargePools['${poolId}'].desc = this.value">
                            </div>

                            <div class="field full" style="background:rgba(255,255,255,0.03); padding:0.65rem; border-radius:6px; border:1px solid rgba(255,255,255,0.08);">
                                <strong style="display:block; font-size:0.78rem; color:#72efdd; margin-bottom:0.45rem;">🔋 GENERADORES DE CARGAS</strong>
                                <div class="form-grid" style="gap:0.5rem;">
                                    <div class="field full">
                                        <label>Municiones que cargan (coma o *)</label>
                                        <div style="display:flex; gap:0.4rem; flex-wrap:wrap;">
                                            <input type="text" style="flex:1; min-width:180px;" value="${_comboEscHtml((gens.ammos || []).join(', '))}"
                                                onchange="config.combatCombosConfig.chargePools['${poolId}'].generators = config.combatCombosConfig.chargePools['${poolId}'].generators || {}; config.combatCombosConfig.chargePools['${poolId}'].generators.ammos = this.value.split(',').map(x=>x.trim().toLowerCase()).filter(Boolean)">
                                            <select style="max-width:190px;" onchange="if(this.value){ window.addComboListToken('gen_ammo', '${poolId}', 0, this.value); this.value=''; }">
                                                ${_buildQuickAddOptions('ammo')}
                                            </select>
                                        </div>
                                    </div>
                                    <div class="field full">
                                        <label>Skills / Ultimates que cargan (coma o *)</label>
                                        <div style="display:flex; gap:0.4rem; flex-wrap:wrap;">
                                            <input type="text" style="flex:1; min-width:180px;" value="${_comboEscHtml((gens.skills || []).join(', '))}"
                                                onchange="config.combatCombosConfig.chargePools['${poolId}'].generators = config.combatCombosConfig.chargePools['${poolId}'].generators || {}; config.combatCombosConfig.chargePools['${poolId}'].generators.skills = this.value.split(',').map(x=>x.trim().toLowerCase()).filter(Boolean)">
                                            <select style="max-width:190px;" onchange="if(this.value){ window.addComboListToken('gen_skill', '${poolId}', 0, this.value); this.value=''; }">
                                                ${_buildQuickAddOptions('skill')}
                                            </select>
                                        </div>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <div style="margin-top:0.75rem;">
                            <div style="display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:0.5rem;">
                                <strong style="font-size:0.8rem; color:#ffe066;">💥 DETONACIONES CONFIGURABLES (${dets.length})</strong>
                                <button type="button" class="btn-outline" style="padding:0.28rem 0.65rem; font-size:0.73rem; border-color:rgba(255,224,102,0.4); color:#ffe066;"
                                    onclick="window.addPoolDetonator('${poolId}')">➕ Agregar Detonación</button>
                            </div>
                            ${detonatorsHtml || '<p style="font-size:0.74rem; color:var(--text-dim); margin:0.4rem 0;">Sin detonaciones aún. Agregá al menos una para consumir cargas.</p>'}
                        </div>
                    </div>
                </div>
            `;
        });
    }
    poolsHtml += `</div>`;

    let classicHtml = `
        <h3 style="margin:0.4rem 0 0.65rem; font-size:0.9rem; color:var(--text-dim); letter-spacing:0.6px;">✨ COMBOS CLÁSICOS POR ESTADO DEL OBJETIVO</h3>
        <div style="display:grid; grid-template-columns:repeat(auto-fit, minmax(300px, 1fr)); gap:0.75rem;">
    `;
    Object.keys(_DEFAULT_CLASSIC_DEFS).forEach(key => {
        const c = config.combatCombosConfig[key];
        const domId = `classic_${key}`;
        const isCollapsed = _isComboCollapsed(domId, true);
        classicHtml += `
            <div id="combo-card-${domId}" class="card" style="border-top:2px solid ${_comboEscHtml(c.color || '#ffe066')}; padding:${isCollapsed ? '0.85rem 1.2rem' : '1.1rem'};">
                <div style="display:flex; justify-content:space-between; align-items:center; cursor:pointer; gap:0.5rem;"
                    onclick="window.toggleComboCard('${domId}', '${domId}')">
                    <div style="display:flex; align-items:center; gap:0.5rem;">
                        <span id="combo-chev-${domId}" class="mech-card-chevron ${isCollapsed ? 'collapsed' : ''}" style="font-size:0.7rem; color:${_comboEscHtml(c.color || '#ffe066')};">▶</span>
                        <strong style="color:${_comboEscHtml(c.color || '#ffe066')}; font-size:0.9rem;">${_comboEscHtml(_DEFAULT_CLASSIC_DEFS[key].name)}</strong>
                    </div>
                    <label style="font-size:0.75rem; cursor:pointer;" onclick="event.stopPropagation()">
                        <input type="checkbox" ${c.enabled !== false ? 'checked' : ''} onchange="config.combatCombosConfig['${key}'].enabled = this.checked"> Activo
                    </label>
                </div>
                <div id="combo-body-${domId}" class="mech-card-body ${isCollapsed ? 'collapsed' : ''}" style="margin-top:0.65rem;">
                    <p style="font-size:0.74rem; color:var(--text-dim); margin:0 0 0.6rem;">${_comboEscHtml(_DEFAULT_CLASSIC_DEFS[key].desc)}</p>
                    <div class="form-grid" style="gap:0.6rem;">
                        <div class="field"><label>Daño Extra (%)</label><input type="number" value="${c.bonusDmgPct ?? 0}" onchange="config.combatCombosConfig['${key}'].bonusDmgPct = parseFloat(this.value) || 0"></div>
                        <div class="field full"><label>Municiones Detonadoras (coma)</label><input type="text" value="${_comboEscHtml((c.triggerAmmos || []).join(', '))}" onchange="config.combatCombosConfig['${key}'].triggerAmmos = this.value.split(',').map(x=>x.trim().toLowerCase()).filter(Boolean)"></div>
                        ${key === 'ruptura' ? `
                            <div class="field"><label>Micro-Stun (ms)</label><input type="number" value="${c.stunMs ?? 500}" onchange="config.combatCombosConfig['${key}'].stunMs = parseInt(this.value) || 0"></div>
                            <div class="field"><label>Inmunidad Stun (ms)</label><input type="number" value="${c.stunImmuneMs ?? 6000}" onchange="config.combatCombosConfig['${key}'].stunImmuneMs = parseInt(this.value) || 1000"></div>
                            <div class="field"><label>Consumir Slow</label><input type="checkbox" ${c.consumeSlow !== false ? 'checked' : ''} onchange="config.combatCombosConfig['${key}'].consumeSlow = this.checked"></div>
                        ` : ''}
                        ${key === 'cortocircuito' ? `
                            <div class="field"><label>Daño Extra vs Escudo (%)</label><input type="number" value="${c.bonusShieldDmgPct ?? 40}" onchange="config.combatCombosConfig['${key}'].bonusShieldDmgPct = parseFloat(this.value) || 0"></div>
                            <div class="field"><label>Reducción CD Esferas (ms)</label><input type="number" value="${c.cdRefundMs ?? 800}" onchange="config.combatCombosConfig['${key}'].cdRefundMs = parseInt(this.value) || 0"></div>
                        ` : ''}
                        ${key === 'hemorragia' ? `
                            <div class="field"><label>Curación Extra (% del daño)</label><input type="number" value="${c.extraHealPct ?? 45}" onchange="config.combatCombosConfig['${key}'].extraHealPct = parseFloat(this.value) || 0"></div>
                        ` : ''}
                        ${key === 'emboscada' ? `
                            <div class="field"><label>Ventana tras Skill (ms)</label><input type="number" value="${c.windowMs ?? 3500}" onchange="config.combatCombosConfig['${key}'].windowMs = parseInt(this.value) || 1000"></div>
                            <div class="field"><label>Slow Aplicado (%)</label><input type="number" value="${c.slowAmount ?? 35}" onchange="config.combatCombosConfig['${key}'].slowAmount = parseFloat(this.value) || 0"></div>
                            <div class="field"><label>Duración Slow (ms)</label><input type="number" value="${c.slowMs ?? 1500}" onchange="config.combatCombosConfig['${key}'].slowMs = parseInt(this.value) || 0"></div>
                            <div class="field full"><label>Skills Activadoras (coma)</label><input type="text" value="${_comboEscHtml((c.triggerSkills || []).join(', '))}" onchange="config.combatCombosConfig['${key}'].triggerSkills = this.value.split(',').map(x=>x.trim()).filter(Boolean)"></div>
                        ` : ''}
                    </div>
                </div>
            </div>
        `;
    });
    classicHtml += `</div>`;

    section.innerHTML = headerBar + poolsHtml + classicHtml;
    grid.appendChild(section);
}
