// AdminDash/js/renderers/renderBasicAttacks.js
// Editor completo y data-driven de Ataques Básicos (4 arquetipos) y Constructor Dinámico de Pasivas Únicas.

const ADMIN_BASIC_COLLAPSED_KEY = 'admin_basic_attacks_collapsed_v1';

const BASIC_TRIGGERS_CATALOG = {
    on_hit: 'Al impactar (cualquier golpe)',
    every_n_hits: 'Cada N impactos básicos',
    on_finisher: 'En el Remate (último golpe del combo)',
    on_kill: 'Al eliminar un objetivo con básico',
    while_moving: 'Al impactar en movimiento',
    on_crit: 'En golpe crítico',
    target_shielded: 'Objetivo con escudo activo',
    target_low_hp: 'Objetivo con poca vida (%)'
};

const BASIC_EFFECTS_CATALOG = {
    refresh_charge_pools: { label: '⏳ Mantener / Refrescar Cargas de Combos', defaults: { poolId: '*', resetDuration: true, bonusMs: 2500 } },
    generate_charge_pool: { label: '⚡ Generar Cargas en Pool', defaults: { poolId: 'sobrecarga', stacks: 1 } },
    cdr_spheres: { label: '🌀 Reducir Cooldown de Habilidades', defaults: { refundMs: 350, includeUltimate: false } },
    cdr_ammo: { label: '🔫 Reducir Cooldown de Municiones', defaults: { refundMs: 250 } },
    shield_restore: { label: '🛡️ Restaurar Escudo', defaults: { pct: 4, flat: 20 } },
    hp_heal: { label: '💚 Curar Vida / Sifón', defaults: { dmgPct: 25, maxHpPct: 0, flat: 0 } },
    speed_buff: { label: '💨 Impulso de Velocidad Acumulable', defaults: { speedPct: 6, durationMs: 3000, maxStacks: 4 } },
    attack_speed_ramp: { label: '🔥 Frenesí de Cadencia Básica', defaults: { fireRatePct: 8, durationMs: 3500, maxStacks: 5 } },
    apply_vulnerable: { label: '💔 Aplicar Vulnerabilidad', defaults: { vulnPct: 15, durationMs: 3500 } },
    apply_slow: { label: '❄️ Ralentizar Objetivo', defaults: { slowPct: 25, durationMs: 1500 } },
    apply_bleed: { label: '🩸 Sangrado Periódico (DoT)', defaults: { dpsDmgPct: 35, dpsFlat: 15, durationMs: 3000, tickIntervalMs: 1000 } },
    bonus_vs_shield: { label: '💠 Daño Extra contra Escudos', defaults: { bonusPct: 35 } },
    execute_bonus: { label: '💀 Ejecución (Daño por Vida Faltante)', defaults: { bonusPct: 40 } },
    echo_strike: { label: '✨ Golpe Eco Adicional', defaults: { echoPct: 45 } },
    aoe_splash: { label: '💥 Onda Explosiva en Área', defaults: { aoeRadius: 170, aoePct: 55 } }
};

function _getBasicCollapseMap() {
    try {
        const raw = localStorage.getItem(ADMIN_BASIC_COLLAPSED_KEY);
        if (!raw) return {};
        const parsed = JSON.parse(raw);
        return (parsed && typeof parsed === 'object') ? parsed : {};
    } catch (e) {
        return {};
    }
}

function _isBasicCollapsed(key) {
    const map = _getBasicCollapseMap();
    if (Object.prototype.hasOwnProperty.call(map, key)) return !!map[key];
    return true;
}

window.toggleBasicAttackCard = function(key, domId) {
    const map = _getBasicCollapseMap();
    const next = !_isBasicCollapsed(key);
    map[key] = next;
    try { localStorage.setItem(ADMIN_BASIC_COLLAPSED_KEY, JSON.stringify(map)); } catch (e) {}
    const chev = document.getElementById(`ba-chev-${domId}`);
    const body = document.getElementById(`ba-body-${domId}`);
    if (chev) chev.classList.toggle('collapsed', next);
    if (body) body.classList.toggle('collapsed', next);
};

window.toggleAllBasicAttackCards = function(collapse) {
    ensureBasicAttacksConfig();
    const map = _getBasicCollapseMap();
    const ba = config.basicAttacksConfig;
    for (const k of Object.keys(ba.styles || {})) map[`style:${k}`] = !!collapse;
    for (const k of Object.keys(ba.passives || {})) map[`passive:${k}`] = !!collapse;
    try { localStorage.setItem(ADMIN_BASIC_COLLAPSED_KEY, JSON.stringify(map)); } catch (e) {}
    renderSkills();
};

function ensureBasicAttacksConfig() {
    if (!config.basicAttacksConfig || typeof config.basicAttacksConfig !== 'object') {
        config.basicAttacksConfig = { defaultStyleId: 'melee_sable', defaultPassiveId: '', styles: {}, passives: {} };
    }
    const ba = config.basicAttacksConfig;
    if (!ba.styles || typeof ba.styles !== 'object') ba.styles = {};
    if (!ba.passives || typeof ba.passives !== 'object') ba.passives = {};
    if (!ba.defaultStyleId) ba.defaultStyleId = Object.keys(ba.styles)[0] || 'melee_sable';
    if (ba.defaultPassiveId === undefined) ba.defaultPassiveId = '';
    if (!config.pilotConfig) config.pilotConfig = {};
    if (config.pilotConfig.combatLockSafeZoneMs === undefined) config.pilotConfig.combatLockSafeZoneMs = 10000;
    if (config.pilotConfig.combatLockOtherZonesMs === undefined) config.pilotConfig.combatLockOtherZonesMs = 60000;
}

function _getAvailableChargePools() {
    const pools = (config && config.combatCombosConfig && config.combatCombosConfig.chargePools) || {};
    const fallback = {
        bastion: { name: 'Bastión de Cargas', icon: '🛡️' },
        sobrecarga: { name: 'Sobrecarga Cinética', icon: '⚡' },
        raiz_tactica: { name: 'Vínculo Gravitacional (CC)', icon: '🌱' },
        vitalidad: { name: 'Síntesis Vital', icon: '💚' }
    };
    const merged = { ...fallback, ...pools };
    return Object.entries(merged).map(([id, p]) => ({
        id,
        label: `${(p && p.icon) || '⚡'} ${(p && p.name) || id}`
    }));
}

window.createNewBasicStylePrompt = function() {
    ensureBasicAttacksConfig();
    const raw = prompt('ID interno del nuevo Estilo de Ataque Básico (ej: ranged_plasma):');
    if (!raw) return;
    const id = raw.trim().toLowerCase().replace(/[^a-z0-9_]/g, '_');
    if (!id) return;
    if (config.basicAttacksConfig.styles[id]) { alert('Ya existe un estilo con ese ID.'); return; }
    config.basicAttacksConfig.styles[id] = {
        id,
        enabled: true,
        category: 'ranged',
        name: id.replace(/_/g, ' ').toUpperCase(),
        desc: 'Nuevo estilo de ataque básico configurable.',
        icon: '🔫',
        iconPath: 'res://assets/Municiones/Iconos/laser/Laser.png',
        color: '#00e5ff',
        damagePct: 95,
        cooldownMs: 450,
        finisherCooldownMs: 750,
        castTimeMs: 100,
        range: 600,
        bulletSpeed: 1300,
        hitRadius: 34,
        comboLength: 3,
        comboChargeOnMiss: false,
        comboRequiredHits: 2,
        finisherDamagePct: 145,
        finisherSpeedMult: 1.2,
        finisherPierce: true,
        pierceCount: 2,
        finisherColor: '#ffd166',
        finisherIconPath: '',
        finisherVfxScene: 'res://VFX/scenes/projectiles/VFX_Hadouken.tscn',
        comboResetMs: 2500,
        allowMoveWhileAttacking: true,
        critBonusPct: 0,
        sound: '',
        soundVolumePercent: 75,
        soundMaxDist: 1000,
        requirements: []
    };
    const map = _getBasicCollapseMap();
    map[`style:${id}`] = false;
    try { localStorage.setItem(ADMIN_BASIC_COLLAPSED_KEY, JSON.stringify(map)); } catch (e) {}
    renderSkills();
};

window.createNewBasicPassivePrompt = function() {
    ensureBasicAttacksConfig();
    const raw = prompt('ID interno de la nueva Pasiva Única (ej: pulso_critico):');
    if (!raw) return;
    const id = raw.trim().toLowerCase().replace(/[^a-z0-9_]/g, '_');
    if (!id) return;
    if (config.basicAttacksConfig.passives[id]) { alert('Ya existe una pasiva con ese ID.'); return; }
    config.basicAttacksConfig.passives[id] = {
        id,
        enabled: true,
        name: id.replace(/_/g, ' ').replace(/\b\w/g, l => l.toUpperCase()),
        desc: 'Nueva pasiva única configurable para ataques básicos.',
        icon: '✦',
        color: '#ffd166',
        trigger: 'on_hit',
        triggerEveryN: 3,
        triggerChancePct: 100,
        lowHpThresholdPct: 35,
        icdMs: 0,
        allowedCategories: [],
        effectType: 'refresh_charge_pools',
        effectParams: { poolId: '*', resetDuration: true, bonusMs: 2500 },
        requirements: []
    };
    const map = _getBasicCollapseMap();
    map[`passive:${id}`] = false;
    try { localStorage.setItem(ADMIN_BASIC_COLLAPSED_KEY, JSON.stringify(map)); } catch (e) {}
    renderSkills();
};

window.cloneBasicPassive = function(srcId) {
    ensureBasicAttacksConfig();
    const src = config.basicAttacksConfig.passives[srcId];
    if (!src) return;
    const raw = prompt('ID para el clon de la pasiva:', `${srcId}_v2`);
    if (!raw) return;
    const id = raw.trim().toLowerCase().replace(/[^a-z0-9_]/g, '_');
    if (!id || config.basicAttacksConfig.passives[id]) { alert('ID inválido o ya existente.'); return; }
    const copy = JSON.parse(JSON.stringify(src));
    copy.id = id;
    copy.name = `${src.name || srcId} (Copia)`;
    config.basicAttacksConfig.passives[id] = copy;
    const map = _getBasicCollapseMap();
    map[`passive:${id}`] = false;
    try { localStorage.setItem(ADMIN_BASIC_COLLAPSED_KEY, JSON.stringify(map)); } catch (e) {}
    renderSkills();
};

window.deleteBasicPassive = function(pId) {
    ensureBasicAttacksConfig();
    if (!confirm(`¿Eliminar la pasiva "${pId}"?`)) return;
    delete config.basicAttacksConfig.passives[pId];
    if (config.basicAttacksConfig.defaultPassiveId === pId) config.basicAttacksConfig.defaultPassiveId = '';
    renderSkills();
};

window.updateBasicPassiveEffectType = function(pId, newType) {
    ensureBasicAttacksConfig();
    const pas = config.basicAttacksConfig.passives[pId];
    if (!pas) return;
    pas.effectType = newType;
    const def = BASIC_EFFECTS_CATALOG[newType]?.defaults || {};
    pas.effectParams = JSON.parse(JSON.stringify(def));
    renderSkills();
};

window.toggleBasicPassiveAllowedCat = function(pId, cat, checked) {
    ensureBasicAttacksConfig();
    const pas = config.basicAttacksConfig.passives[pId];
    if (!pas) return;
    if (!Array.isArray(pas.allowedCategories)) pas.allowedCategories = [];
    if (checked && !pas.allowedCategories.includes(cat)) pas.allowedCategories.push(cat);
    if (!checked) pas.allowedCategories = pas.allowedCategories.filter(x => x !== cat);
};

function _renderStyleCategoryFields(sId, st) {
    const cat = st.category || 'melee';
    if (cat === 'melee') {
        return `
            <div class="field"><label>Ángulo del Arco (grados)</label><input type="number" value="${st.arcDeg ?? 120}" onchange="config.basicAttacksConfig.styles['${sId}'].arcDeg = parseFloat(this.value) || 120"></div>
            <div class="field"><label>Arco en Remate (grados)</label><input type="number" value="${st.finisherArcDeg ?? 200}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherArcDeg = parseFloat(this.value) || 180"></div>
            <div class="field"><label>Mult. Rango en Remate (x)</label><input type="number" step="0.05" value="${st.finisherRangeMult ?? 1.15}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherRangeMult = parseFloat(this.value) || 1"></div>
            <div class="field"><label>Empuje en Remate (px)</label><input type="number" value="${st.finisherPushPx ?? 45}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherPushPx = parseInt(this.value) || 0"></div>
            <div class="field"><label>Máx. Objetivos por Tajo (uds)</label><input type="number" min="1" value="${st.maxTargets ?? 6}" onchange="config.basicAttacksConfig.styles['${sId}'].maxTargets = parseInt(this.value) || 6"></div>
        `;
    }
    if (cat === 'ranged') {
        return `
            <div class="field"><label>Velocidad Proyectil (px/s)</label><input type="number" value="${st.bulletSpeed ?? 1400}" onchange="config.basicAttacksConfig.styles['${sId}'].bulletSpeed = parseFloat(this.value) || 1000"></div>
            <div class="field"><label>Radio de Impacto (px)</label><input type="number" value="${st.hitRadius ?? 34}" onchange="config.basicAttacksConfig.styles['${sId}'].hitRadius = parseInt(this.value) || 34"></div>
            <div class="field"><label>Mult. Velocidad Remate (x)</label><input type="number" step="0.05" value="${st.finisherSpeedMult ?? 1.25}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherSpeedMult = parseFloat(this.value) || 1"></div>
            <div class="field"><label>Remate Perforante (Sí/No)</label><input type="checkbox" ${st.finisherPierce !== false ? 'checked' : ''} onchange="config.basicAttacksConfig.styles['${sId}'].finisherPierce = this.checked"></div>
            <div class="field"><label>Objetivos Perforados (uds)</label><input type="number" min="1" value="${st.pierceCount ?? 3}" onchange="config.basicAttacksConfig.styles['${sId}'].pierceCount = parseInt(this.value) || 1"></div>
        `;
    }
    if (cat === 'boomerang') {
        return `
            <div class="field"><label>Velocidad de Ida (px/s)</label><input type="number" value="${st.bulletSpeed ?? 980}" onchange="config.basicAttacksConfig.styles['${sId}'].bulletSpeed = parseFloat(this.value) || 980"></div>
            <div class="field"><label>Velocidad de Vuelta (px/s)</label><input type="number" value="${st.returnSpeed ?? 1180}" onchange="config.basicAttacksConfig.styles['${sId}'].returnSpeed = parseFloat(this.value) || 1180"></div>
            <div class="field"><label>Mult. Daño al Volver (x)</label><input type="number" step="0.05" value="${st.returnDamageMult ?? 1.15}" onchange="config.basicAttacksConfig.styles['${sId}'].returnDamageMult = parseFloat(this.value) || 1"></div>
            <div class="field"><label>Radio de Impacto (px)</label><input type="number" value="${st.hitRadius ?? 56}" onchange="config.basicAttacksConfig.styles['${sId}'].hitRadius = parseInt(this.value) || 50"></div>
            <div class="field"><label>Reducción CD al Atrapar (%)</label><input type="number" min="0" max="80" value="${st.catchCdRefundPct ?? 35}" onchange="config.basicAttacksConfig.styles['${sId}'].catchCdRefundPct = parseFloat(this.value) || 0"></div>
            <div class="field"><label>Máx. Objetivos por Tramo (uds)</label><input type="number" min="1" value="${st.maxTargetsPerLeg ?? 8}" onchange="config.basicAttacksConfig.styles['${sId}'].maxTargetsPerLeg = parseInt(this.value) || 8"></div>
        `;
    }
    // tesla
    return `
        <div class="field"><label>Ancho de Línea / Apuntado (px)</label><input type="number" min="4" max="300" value="${st.lineWidth ?? 32}" onchange="config.basicAttacksConfig.styles['${sId}'].lineWidth = Math.max(4, parseInt(this.value) || 32)"></div>
        <div class="field"><label>Enemigos Extra Dañados / Rebotes (uds)</label><input type="number" min="0" value="${st.bounceCount ?? 2}" onchange="config.basicAttacksConfig.styles['${sId}'].bounceCount = parseInt(this.value) || 0"></div>
        <div class="field"><label>Radio de Verificación tras Impacto (px)</label><input type="number" value="${st.bounceRadius ?? 260}" onchange="config.basicAttacksConfig.styles['${sId}'].bounceRadius = parseInt(this.value) || 260"></div>
        <div class="field"><label>Reducción Daño por Salto (%)</label><input type="number" min="0" max="80" value="${st.bounceDmgDecayPct ?? 15}" onchange="config.basicAttacksConfig.styles['${sId}'].bounceDmgDecayPct = parseFloat(this.value) || 0"></div>
        <div class="field"><label>Rebotes Extra en Remate (uds)</label><input type="number" min="0" value="${st.finisherExtraBounce ?? 1}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherExtraBounce = parseInt(this.value) || 0"></div>
    `;
}

function _renderPassiveEffectFields(pId, pas) {
    const eff = pas.effectType || 'refresh_charge_pools';
    const ep = pas.effectParams || {};
    const pools = _getAvailableChargePools();
    const poolOpts = (includeAll) => {
        let html = includeAll ? `<option value="*" ${ep.poolId === '*' ? 'selected' : ''}>🌐 Todos los Pools Activos</option>` : '';
        for (const p of pools) {
            html += `<option value="${p.id}" ${ep.poolId === p.id ? 'selected' : ''}>${p.label}</option>`;
        }
        return html;
    };

    switch (eff) {
        case 'refresh_charge_pools':
            return `
                <div class="field full"><label>Pool de Cargas Objetivo</label><select onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.poolId = this.value">${poolOpts(true)}</select></div>
                <div class="field"><label>Reiniciar Duración Completa (Sí/No)</label><input type="checkbox" ${ep.resetDuration !== false ? 'checked' : ''} onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.resetDuration = this.checked"></div>
                <div class="field"><label>Tiempo Extra si no Reinicia (ms)</label><input type="number" value="${ep.bonusMs ?? 2500}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.bonusMs = parseInt(this.value) || 0"></div>
            `;
        case 'generate_charge_pool':
            return `
                <div class="field"><label>Pool de Cargas Destino</label><select onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.poolId = this.value">${poolOpts(false)}</select></div>
                <div class="field"><label>Cargas Generadas (uds)</label><input type="number" min="1" max="10" value="${ep.stacks ?? 1}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.stacks = parseInt(this.value) || 1"></div>
                <div class="field"><label>Duración de Stacks (ms, 0 = del Pool)</label><input type="number" min="0" step="250" value="${ep.durationMs ?? 0}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.durationMs = Math.max(0, parseInt(this.value) || 0)"></div>
                <div class="field" style="display:flex; align-items:flex-end;">
                    <button type="button" class="btn btn-secondary" style="width:100%; padding:7px 10px; font-size:0.7rem;" onclick="setSkillTab('Combos', null); showTab('skills');">⚡ Ver Pools en Combos</button>
                </div>
            `;
        case 'cdr_spheres':
            return `
                <div class="field"><label>Reducción CD Habilidades (ms)</label><input type="number" min="0" value="${ep.refundMs ?? 350}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.refundMs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Incluir Definitiva (Sí/No)</label><input type="checkbox" ${ep.includeUltimate ? 'checked' : ''} onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.includeUltimate = this.checked"></div>
            `;
        case 'cdr_ammo':
            return `
                <div class="field full"><label>Reducción CD Municiones (ms)</label><input type="number" min="0" value="${ep.refundMs ?? 250}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.refundMs = parseInt(this.value) || 0"></div>
            `;
        case 'shield_restore':
            return `
                <div class="field"><label>Escudo Restaurado (% Máx)</label><input type="number" step="0.5" value="${ep.pct ?? 4}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.pct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Escudo Plano Extra (pts)</label><input type="number" value="${ep.flat ?? 20}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.flat = parseInt(this.value) || 0"></div>
            `;
        case 'hp_heal':
            return `
                <div class="field"><label>Curación por Daño (%)</label><input type="number" step="1" value="${ep.dmgPct ?? 25}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.dmgPct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Curación (% Vida Máx)</label><input type="number" step="0.5" value="${ep.maxHpPct ?? 0}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.maxHpPct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Curación Plana (pts)</label><input type="number" value="${ep.flat ?? 0}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.flat = parseInt(this.value) || 0"></div>
            `;
        case 'speed_buff':
            return `
                <div class="field"><label>Velocidad por Carga (%)</label><input type="number" value="${ep.speedPct ?? 6}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.speedPct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Duración de Stacks (ms)</label><input type="number" min="250" step="250" value="${ep.durationMs ?? 3000}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.durationMs = Math.max(250, parseInt(this.value) || 1000)"></div>
                <div class="field"><label>Cargas Máximas (uds)</label><input type="number" min="1" value="${ep.maxStacks ?? 4}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.maxStacks = parseInt(this.value) || 1"></div>
            `;
        case 'attack_speed_ramp':
            return `
                <div class="field"><label>Cadencia por Carga (%)</label><input type="number" value="${ep.fireRatePct ?? 8}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.fireRatePct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Duración de Stacks (ms)</label><input type="number" min="250" step="250" value="${ep.durationMs ?? 3500}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.durationMs = Math.max(250, parseInt(this.value) || 1000)"></div>
                <div class="field"><label>Cargas Máximas (uds)</label><input type="number" min="1" value="${ep.maxStacks ?? 5}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.maxStacks = parseInt(this.value) || 1"></div>
            `;
        case 'apply_vulnerable':
            return `
                <div class="field"><label>Vulnerabilidad Aplicada (%)</label><input type="number" value="${ep.vulnPct ?? 15}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.vulnPct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Duración (ms)</label><input type="number" value="${ep.durationMs ?? 3500}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.durationMs = parseInt(this.value) || 500"></div>
            `;
        case 'apply_slow':
            return `
                <div class="field"><label>Ralentización (%)</label><input type="number" min="5" max="85" value="${ep.slowPct ?? 25}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.slowPct = parseFloat(this.value) || 20"></div>
                <div class="field"><label>Duración (ms)</label><input type="number" value="${ep.durationMs ?? 1500}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.durationMs = parseInt(this.value) || 500"></div>
            `;
        case 'apply_bleed':
            return `
                <div class="field"><label>DPS (% del Daño)</label><input type="number" value="${ep.dpsDmgPct ?? 35}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.dpsDmgPct = parseFloat(this.value) || 0"></div>
                <div class="field"><label>DPS Plano (pts/s)</label><input type="number" value="${ep.dpsFlat ?? 15}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.dpsFlat = parseInt(this.value) || 0"></div>
                <div class="field"><label>Duración (ms)</label><input type="number" value="${ep.durationMs ?? 3000}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.durationMs = parseInt(this.value) || 1000"></div>
                <div class="field"><label>Intervalo Tick (ms)</label><input type="number" value="${ep.tickIntervalMs ?? 1000}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.tickIntervalMs = parseInt(this.value) || 500"></div>
            `;
        case 'bonus_vs_shield':
        case 'execute_bonus':
            return `<div class="field full"><label>Daño Extra (%)</label><input type="number" value="${ep.bonusPct ?? 35}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.bonusPct = parseFloat(this.value) || 0"></div>`;
        case 'echo_strike':
            return `<div class="field full"><label>Daño del Golpe Eco (%)</label><input type="number" value="${ep.echoPct ?? 45}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.echoPct = parseFloat(this.value) || 0"></div>`;
        case 'aoe_splash':
            return `
                <div class="field"><label>Radio de Onda (px)</label><input type="number" value="${ep.aoeRadius ?? 170}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.aoeRadius = parseInt(this.value) || 100"></div>
                <div class="field"><label>Daño de Onda (%)</label><input type="number" value="${ep.aoePct ?? 55}" onchange="config.basicAttacksConfig.passives['${pId}'].effectParams.aoePct = parseFloat(this.value) || 0"></div>
            `;
        default:
            return '';
    }
}

window.renderBasicAttacksSection = function(grid) {
    ensureBasicAttacksConfig();
    const ba = config.basicAttacksConfig;
    const f = typeof getFilter === 'function' ? (getFilter() || '').toLowerCase() : '';
    grid.style.alignItems = 'start';

    // Barra superior de control y defaults globales
    const topCard = document.createElement('div');
    topCard.className = 'card';
    topCard.style.cssText = 'grid-column:1/-1; padding:1.25rem 1.5rem;';
    const styleOptions = Object.entries(ba.styles).map(([id, st]) => `<option value="${id}" ${ba.defaultStyleId === id ? 'selected' : ''}>${st.icon || '⚔️'} ${st.name || id}</option>`).join('');
    const passiveOptions = `<option value="" ${!ba.defaultPassiveId ? 'selected' : ''}>— Ninguna —</option>` + Object.entries(ba.passives).map(([id, p]) => `<option value="${id}" ${ba.defaultPassiveId === id ? 'selected' : ''}>${p.icon || '✦'} ${p.name || id}</option>`).join('');

    topCard.innerHTML = `
        <div style="display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:12px; margin-bottom:1rem;">
            <div>
                <h3 style="margin:0; color:#ffd166; font-size:1.05rem;">⚔️ SISTEMA DE ATAQUES BÁSICOS & PASIVAS ÚNICAS</h3>
                <div style="font-size:0.75rem; color:var(--text-dim); margin-top:4px;">Configurá cada arquetipo básico y construí dinámicamente todas las pasivas que quieras.</div>
            </div>
            <div style="display:flex; gap:8px; flex-wrap:wrap;">
                <button class="btn" style="padding:6px 10px; font-size:0.7rem; background:rgba(6,182,212,0.1); border:1px solid rgba(6,182,212,0.3); color:var(--accent);" onclick="toggleAllBasicAttackCards(false)">▼ Expandir todo</button>
                <button class="btn" style="padding:6px 10px; font-size:0.7rem; background:rgba(255,255,255,0.06); border:1px solid rgba(255,255,255,0.15); color:#ddd;" onclick="toggleAllBasicAttackCards(true)">▶ Colapsar todo</button>
                <button class="btn" style="padding:6px 12px; font-size:0.74rem; background:rgba(0,229,255,0.12); border:1px solid rgba(0,229,255,0.4); color:#00e5ff;" onclick="createNewBasicStylePrompt()">+ NUEVO ESTILO</button>
                <button class="btn" style="padding:6px 12px; font-size:0.74rem; background:rgba(255,209,102,0.14); border:1px solid rgba(255,209,102,0.45); color:#ffd166;" onclick="createNewBasicPassivePrompt()">+ NUEVA PASIVA</button>
            </div>
        </div>
        <div class="form-grid">
            <div class="field"><label>Estilo Inicial por Defecto</label><select onchange="config.basicAttacksConfig.defaultStyleId = this.value">${styleOptions}</select></div>
            <div class="field"><label>Pasiva Inicial por Defecto</label><select onchange="config.basicAttacksConfig.defaultPassiveId = this.value">${passiveOptions}</select></div>
            <div class="field"><label>Salida de Combate · Zona Segura (ms)</label><input type="number" min="0" step="1000" value="${config.pilotConfig?.combatLockSafeZoneMs ?? 10000}" onchange="if(!config.pilotConfig) config.pilotConfig={}; config.pilotConfig.combatLockSafeZoneMs = Math.max(0, parseInt(this.value) || 0)"></div>
            <div class="field"><label>Salida de Combate · Otras Zonas (ms)</label><input type="number" min="0" step="1000" value="${config.pilotConfig?.combatLockOtherZonesMs ?? 60000}" onchange="if(!config.pilotConfig) config.pilotConfig={}; config.pilotConfig.combatLockOtherZonesMs = Math.max(0, parseInt(this.value) || 0)"></div>
        </div>
    `;
    grid.appendChild(topCard);

    // Cabecera Estilos
    const stylesHeader = document.createElement('div');
    stylesHeader.style.cssText = 'grid-column:1/-1; font-size:0.85rem; font-weight:700; color:#00e5ff; letter-spacing:0.06em; margin-top:0.5rem;';
    stylesHeader.textContent = `ESTILOS DE ATAQUE BÁSICO (${Object.keys(ba.styles).length})`;
    grid.appendChild(stylesHeader);

    for (const [sId, st] of Object.entries(ba.styles)) {
        if (!st) continue;
        if (f && !`${sId} ${st.name || ''} ${st.desc || ''} ${st.category || ''}`.toLowerCase().includes(f)) continue;
        if (!Array.isArray(st.requirements)) st.requirements = [];
        const domId = `style_${sId.replace(/[^a-zA-Z0-9_-]/g, '_')}`;
        const isCol = _isBasicCollapsed(`style:${sId}`);
        const acc = st.color || '#00e5ff';

        const card = document.createElement('div');
        card.className = 'card';
        card.style.padding = isCol ? '0.95rem 1.35rem' : '1.4rem';
        card.innerHTML = `
            <div class="mech-card-header" onclick="toggleBasicAttackCard('style:${sId}', '${domId}')" style="gap:12px;">
                <span id="ba-chev-${domId}" class="mech-card-chevron ${isCol ? 'collapsed' : ''}" style="font-size:0.75rem; color:${acc};">▶</span>
                <span style="font-size:1.35rem;">${st.icon || '⚔️'}</span>
                <div style="flex:1; min-width:0;">
                    <div style="font-weight:700; color:#fff;">${st.name || sId} ${st.enabled === false ? '<span style="color:#ef4444; font-size:0.7rem;">[INACTIVO]</span>' : ''}</div>
                    <div style="font-size:0.68rem; color:${acc}; opacity:0.85;">${(st.category || 'ranged').toUpperCase()} · ${st.damagePct ?? 100}/${st.finisherDamagePct ?? Math.round((st.damagePct ?? 100) * (st.finisherMult ?? 1.4))}% DMG · ${st.range ?? 220} px · CD ${st.cooldownMs ?? 450}/${st.finisherCooldownMs ?? st.cooldownMs ?? 450} ms · Casteo ${st.castTimeMs ?? 100} ms · Stacks ${st.comboResetMs ?? 2500} ms</div>
                </div>
            </div>
            <div id="ba-body-${domId}" class="mech-card-body ${isCol ? 'collapsed' : ''}">
                <div style="margin-top:1rem; padding-top:1rem; border-top:1px solid rgba(255,255,255,0.06);">
                    <div class="form-grid">
                        <div class="field"><label>Nombre Público</label><input type="text" value="${st.name || sId}" onchange="config.basicAttacksConfig.styles['${sId}'].name = this.value"></div>
                        <div class="field"><label>Arquetipo</label>
                            <select onchange="config.basicAttacksConfig.styles['${sId}'].category = this.value; renderSkills();">
                                <option value="melee" ${st.category === 'melee' ? 'selected' : ''}>Melee (Cono Frontal)</option>
                                <option value="ranged" ${st.category === 'ranged' ? 'selected' : ''}>Distancia (Proyectil)</option>
                                <option value="boomerang" ${st.category === 'boomerang' ? 'selected' : ''}>Disco Bumerán</option>
                                <option value="tesla" ${st.category === 'tesla' ? 'selected' : ''}>Arco Voltaico (Rebotes)</option>
                            </select>
                        </div>
                        <div class="field full"><label>Descripción</label><input type="text" value="${st.desc || ''}" onchange="config.basicAttacksConfig.styles['${sId}'].desc = this.value"></div>
                        <div class="field"><label>Emoji</label><input type="text" value="${st.icon || '⚔️'}" onchange="config.basicAttacksConfig.styles['${sId}'].icon = this.value"></div>
                        <div class="field"><label>Color Acento</label><input type="color" value="${acc}" onchange="config.basicAttacksConfig.styles['${sId}'].color = this.value"></div>
                        <div class="field full"><label>Ruta Ícono (res://)</label>
                            <div style="display:flex; gap:6px;">
                                <input type="text" value="${st.iconPath || ''}" onchange="config.basicAttacksConfig.styles['${sId}'].iconPath = this.value" style="flex:1;">
                                <button class="btn btn-secondary" style="padding:6px 10px; font-size:0.7rem;" onclick="triggerAssetUpload('${sId}', 'basic_style_icon')">🖼️ ÍCONO</button>
                            </div>
                        </div>
                        <div class="field"><label>Daño Base (%)</label><input type="number" min="10" value="${st.damagePct ?? 100}" onchange="config.basicAttacksConfig.styles['${sId}'].damagePct = parseFloat(this.value) || 100"></div>
                        <div class="field"><label>Daño de Remate (%)</label><input type="number" min="10" value="${st.finisherDamagePct ?? Math.round((st.damagePct ?? 100) * (st.finisherMult ?? 1.4))}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherDamagePct = parseFloat(this.value) || 100; delete config.basicAttacksConfig.styles['${sId}'].finisherMult;"></div>
                        <div class="field"><label>CD entre Ataques (ms)</label><input type="number" min="100" value="${st.cooldownMs ?? 480}" onchange="config.basicAttacksConfig.styles['${sId}'].cooldownMs = parseInt(this.value) || 400"></div>
                        <div class="field"><label>CD Post-Combo (ms)</label><input type="number" min="100" value="${st.finisherCooldownMs ?? st.cooldownMs ?? 480}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherCooldownMs = Math.max(100, parseInt(this.value) || 400)"></div>
                        <div class="field"><label>Casteo (ms)</label><input type="number" min="0" max="5000" step="25" value="${st.castTimeMs ?? 100}" onchange="config.basicAttacksConfig.styles['${sId}'].castTimeMs = Math.max(0, parseInt(this.value) || 0)"></div>
                        <div class="field"><label>Rango Máximo (px)</label><input type="number" min="60" value="${st.range ?? 220}" onchange="config.basicAttacksConfig.styles['${sId}'].range = parseInt(this.value) || 200"></div>
                        <div class="field"><label>Golpes del Combo (uds)</label><input type="number" min="1" max="8" value="${st.comboLength ?? 3}" onchange="const cl = Math.max(1, parseInt(this.value) || 3); config.basicAttacksConfig.styles['${sId}'].comboLength = cl; const maxH = Math.max(1, cl - 1); if ((config.basicAttacksConfig.styles['${sId}'].comboRequiredHits || maxH) > maxH) config.basicAttacksConfig.styles['${sId}'].comboRequiredHits = maxH; renderSkills();"></div>
                        <div class="field"><label>Duración de Stacks (ms)</label><input type="number" min="250" step="250" value="${st.comboResetMs ?? 2500}" onchange="config.basicAttacksConfig.styles['${sId}'].comboResetMs = Math.max(250, parseInt(this.value) || 2500)"></div>
                        <div class="field"><label>Errar Ataque Carga Combo</label><input type="checkbox" ${st.comboChargeOnMiss === true ? 'checked' : ''} onchange="config.basicAttacksConfig.styles['${sId}'].comboChargeOnMiss = this.checked; renderSkills();"></div>
                        ${(() => {
                            const maxPrev = Math.max(1, (st.comboLength || 3) - 1);
                            const chargeOnMiss = st.comboChargeOnMiss === true;
                            const reqH = Math.max(1, Math.min(maxPrev, parseInt(st.comboRequiredHits !== undefined ? st.comboRequiredHits : maxPrev) || maxPrev));
                            return `<div class="field" style="${chargeOnMiss ? 'opacity:0.45;' : ''}"><label>Aciertos p/ Potenciado (de ${maxPrev})</label><input type="number" min="1" max="${maxPrev}" value="${reqH}" ${chargeOnMiss ? 'disabled' : ''} onchange="const mx = Math.max(1, (config.basicAttacksConfig.styles['${sId}'].comboLength || 3) - 1); const v = Math.max(1, Math.min(mx, parseInt(this.value) || 1)); config.basicAttacksConfig.styles['${sId}'].comboRequiredHits = v; this.value = v;"></div>`;
                        })()}
                        <div class="field"><label>Crítico Extra (%)</label><input type="number" step="1" value="${st.critBonusPct ?? 0}" onchange="config.basicAttacksConfig.styles['${sId}'].critBonusPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Moverse al Atacar (Sí/No)</label><input type="checkbox" ${st.allowMoveWhileAttacking !== false ? 'checked' : ''} onchange="config.basicAttacksConfig.styles['${sId}'].allowMoveWhileAttacking = this.checked"></div>
                        ${_renderStyleCategoryFields(sId, st)}
                        <div class="field full" style="margin-top:0.35rem; padding:0.65rem; border-radius:8px; background:rgba(255,209,102,0.06); border:1px solid rgba(255,209,102,0.22);">
                            <strong style="display:block; font-size:0.75rem; color:#ffd166; margin-bottom:0.5rem;">🌟 VISUALES Y ASSET DEL ATAQUE MEJORADO (REMATE)</strong>
                            <div class="form-grid" style="gap:0.6rem;">
                                <div class="field"><label>Color del Ataque Mejorado</label><input type="color" value="${st.finisherColor || '#ffd166'}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherColor = this.value"></div>
                                <div class="field"><label>Asset VFX 3D (Remate)</label>
                                    <select onchange="config.basicAttacksConfig.styles['${sId}'].finisherVfxScene = this.value; renderSkills();">
                                        ${[
                                            ['', '— Procedural Mejorado (Sin escena extra) —'],
                                            ['res://VFX/scenes/projectiles/VFX_Hadouken.tscn', '💥 VFX_Hadouken (Haz/Esfera de Energía)'],
                                            ['res://VFX/scenes/projectiles/VFX_Laser_projectile.tscn', '🔷 VFX_Laser_projectile (Proyectil Láser)'],
                                            ['res://VFX/scenes/projectiles/VFX_Fire_strike.tscn', '🔥 VFX_Fire_strike (Impacto Ígneo)'],
                                            ['res://VFX/scenes/projectiles/VFX_Electric_strike.tscn', '⚡ VFX_Electric_strike (Descarga Eléctrica)'],
                                            ['res://VFX/scenes/hits/VFX_Hit_blue_wild.tscn', '💠 VFX_Hit_blue_wild (Estallido Azul)'],
                                            ['res://VFX/scenes/projectiles/VFX_Fire_ball_standar.tscn', '☄️ VFX_Fire_ball_standar (Orbe Ígneo)'],
                                            ['res://VFX/scenes/projectiles/VFX_Fire_ball_type_B.tscn', '🌟 VFX_Fire_ball_type_B (Orbe Solar B)'],
                                            ['res://VFX/scenes/projectiles/VFX_Darkness_projectile.tscn', '🌑 VFX_Darkness_projectile (Orbe Oscuro)'],
                                            ['res://VFX/scenes/projectiles/VFX_Siphon_projectile.tscn', '🧪 VFX_Siphon_projectile (Vórtice Sifón)'],
                                            ['res://VFX/scenes/projectiles/VFX_Cube_projectile.tscn', '🟩 VFX_Cube_projectile (Cubo Cuántico)']
                                        ].map(([val, lbl]) => `<option value="${val}" ${(st.finisherVfxScene || '') === val ? 'selected' : ''}>${lbl}</option>`).join('')}
                                    </select>
                                </div>
                                <div class="field full"><label>Ruta Escena VFX 3D Custom (res://)</label><input type="text" placeholder="res://VFX/scenes/..." value="${st.finisherVfxScene || ''}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherVfxScene = this.value.trim()"></div>
                                <div class="field full"><label>Ícono HUD cuando Remate está Listo (opcional, res://)</label>
                                    <div style="display:flex; gap:6px;">
                                        <input type="text" placeholder="Dejar vacío para usar ícono base + aura dorada" value="${st.finisherIconPath || ''}" onchange="config.basicAttacksConfig.styles['${sId}'].finisherIconPath = this.value" style="flex:1;">
                                        <button class="btn btn-secondary" style="padding:6px 10px; font-size:0.7rem;" onclick="triggerAssetUpload('${sId}', 'basic_finisher_icon')">🖼️ ÍCONO REMATE</button>
                                    </div>
                                </div>
                            </div>
                        </div>
                        <div class="field"><label>Activo (Sí/No)</label><input type="checkbox" ${st.enabled !== false ? 'checked' : ''} onchange="config.basicAttacksConfig.styles['${sId}'].enabled = this.checked"></div>
                        <div class="field full"><label>Sonido (res://)</label>
                            <div style="display:flex; gap:6px;">
                                <input type="text" value="${st.sound || ''}" onchange="config.basicAttacksConfig.styles['${sId}'].sound = this.value" style="flex:1;">
                                <button class="btn btn-secondary" style="padding:6px 10px; font-size:0.7rem;" onclick="triggerAssetUpload('${sId}', 'basic_style_sound')">🔊 SONIDO</button>
                            </div>
                        </div>
                        <div class="field"><label>Volumen Sonido (%)</label><input type="number" min="0" max="100" value="${st.soundVolumePercent ?? 75}" onchange="config.basicAttacksConfig.styles['${sId}'].soundVolumePercent = parseFloat(this.value) || 75"></div>
                        <div class="field"><label>Distancia Máx Audio (px)</label><input type="number" min="100" value="${st.soundMaxDist ?? 1000}" onchange="config.basicAttacksConfig.styles['${sId}'].soundMaxDist = parseInt(this.value) || 1000"></div>
                    </div>
                    ${typeof requirementsSectionHtml === 'function' ? requirementsSectionHtml(`ba_style_${domId}`, `config.basicAttacksConfig.styles['${sId}']`) : ''}
                </div>
            </div>
        `;
        grid.appendChild(card);
    }

    // Cabecera Pasivas
    const pasHeader = document.createElement('div');
    pasHeader.style.cssText = 'grid-column:1/-1; font-size:0.85rem; font-weight:700; color:#ffd166; letter-spacing:0.06em; margin-top:1rem;';
    pasHeader.textContent = `CONSTRUCTOR DINÁMICO DE PASIVAS ÚNICAS (${Object.keys(ba.passives).length})`;
    grid.appendChild(pasHeader);

    for (const [pId, pas] of Object.entries(ba.passives)) {
        if (!pas) continue;
        if (f && !`${pId} ${pas.name || ''} ${pas.desc || ''} ${pas.effectType || ''} ${pas.trigger || ''}`.toLowerCase().includes(f)) continue;
        if (!Array.isArray(pas.requirements)) pas.requirements = [];
        if (!Array.isArray(pas.allowedCategories)) pas.allowedCategories = [];
        if (!pas.effectParams || typeof pas.effectParams !== 'object') pas.effectParams = {};
        const domId = `pas_${pId.replace(/[^a-zA-Z0-9_-]/g, '_')}`;
        const isCol = _isBasicCollapsed(`passive:${pId}`);
        const acc = pas.color || '#ffd166';

        const trigOpts = Object.entries(BASIC_TRIGGERS_CATALOG).map(([tk, tl]) => `<option value="${tk}" ${pas.trigger === tk ? 'selected' : ''}>${tl}</option>`).join('');
        const effOpts = Object.entries(BASIC_EFFECTS_CATALOG).map(([ek, ev]) => `<option value="${ek}" ${pas.effectType === ek ? 'selected' : ''}>${ev.label}</option>`).join('');
        const catChecks = ['melee', 'ranged', 'boomerang', 'tesla'].map(c =>
            `<label style="display:inline-flex; align-items:center; gap:4px; font-size:0.72rem; margin-right:10px; cursor:pointer;"><input type="checkbox" ${pas.allowedCategories.includes(c) ? 'checked' : ''} onchange="toggleBasicPassiveAllowedCat('${pId}', '${c}', this.checked)"> ${c.toUpperCase()}</label>`
        ).join('');

        const card = document.createElement('div');
        card.className = 'card';
        card.style.padding = isCol ? '0.95rem 1.35rem' : '1.4rem';
        card.innerHTML = `
            <div class="mech-card-header" onclick="toggleBasicAttackCard('passive:${pId}', '${domId}')" style="gap:12px;">
                <span id="ba-chev-${domId}" class="mech-card-chevron ${isCol ? 'collapsed' : ''}" style="font-size:0.75rem; color:${acc};">▶</span>
                <span style="font-size:1.3rem;">${pas.icon || '✦'}</span>
                <div style="flex:1; min-width:0;">
                    <div style="font-weight:700; color:#fff;">${pas.name || pId} ${pas.enabled === false ? '<span style="color:#ef4444; font-size:0.7rem;">[INACTIVA]</span>' : ''}</div>
                    <div style="font-size:0.68rem; color:${acc}; opacity:0.85;">${BASIC_TRIGGERS_CATALOG[pas.trigger] || pas.trigger} → ${BASIC_EFFECTS_CATALOG[pas.effectType]?.label || pas.effectType}</div>
                </div>
            </div>
            <div id="ba-body-${domId}" class="mech-card-body ${isCol ? 'collapsed' : ''}">
                <div style="margin-top:1rem; padding-top:1rem; border-top:1px solid rgba(255,255,255,0.06);">
                    <div class="form-grid">
                        <div class="field"><label>Nombre Público</label><input type="text" value="${pas.name || pId}" onchange="config.basicAttacksConfig.passives['${pId}'].name = this.value"></div>
                        <div class="field"><label>Activa (Sí/No)</label><input type="checkbox" ${pas.enabled !== false ? 'checked' : ''} onchange="config.basicAttacksConfig.passives['${pId}'].enabled = this.checked"></div>
                        <div class="field full"><label>Descripción</label><input type="text" value="${pas.desc || ''}" onchange="config.basicAttacksConfig.passives['${pId}'].desc = this.value"></div>
                        <div class="field"><label>Ícono / Emoji</label><input type="text" value="${pas.icon || '✦'}" onchange="config.basicAttacksConfig.passives['${pId}'].icon = this.value"></div>
                        <div class="field"><label>Color</label><input type="color" value="${acc}" onchange="config.basicAttacksConfig.passives['${pId}'].color = this.value"></div>

                        <div class="field full"><label>Disparador (Trigger)</label>
                            <select onchange="config.basicAttacksConfig.passives['${pId}'].trigger = this.value; renderSkills();">${trigOpts}</select>
                        </div>
                        ${pas.trigger === 'every_n_hits' ? `<div class="field"><label>Cada N Impactos (uds)</label><input type="number" min="1" value="${pas.triggerEveryN ?? 3}" onchange="config.basicAttacksConfig.passives['${pId}'].triggerEveryN = parseInt(this.value) || 3"></div>` : ''}
                        ${pas.trigger === 'target_low_hp' ? `<div class="field"><label>Umbral Vida Baja (%)</label><input type="number" min="1" max="99" value="${pas.lowHpThresholdPct ?? 35}" onchange="config.basicAttacksConfig.passives['${pId}'].lowHpThresholdPct = parseFloat(this.value) || 35"></div>` : ''}
                        <div class="field"><label>Probabilidad de Activación (%)</label><input type="number" min="1" max="100" value="${pas.triggerChancePct ?? 100}" onchange="config.basicAttacksConfig.passives['${pId}'].triggerChancePct = parseFloat(this.value) || 100"></div>
                        <div class="field"><label>Cooldown Interno ICD (ms)</label><input type="number" min="0" value="${pas.icdMs ?? 0}" onchange="config.basicAttacksConfig.passives['${pId}'].icdMs = parseInt(this.value) || 0"></div>

                        <div class="field full"><label>Efecto Dinámico</label>
                            <select onchange="updateBasicPassiveEffectType('${pId}', this.value)">${effOpts}</select>
                        </div>
                        ${_renderPassiveEffectFields(pId, pas)}

                        <div class="field full"><label>Restringir a Arquetipos (vacío = compatible con todos)</label><div>${catChecks}</div></div>
                    </div>
                    ${typeof requirementsSectionHtml === 'function' ? requirementsSectionHtml(`ba_pas_${domId}`, `config.basicAttacksConfig.passives['${pId}']`) : ''}
                    <div style="display:flex; justify-content:flex-end; gap:8px; margin-top:1rem;">
                        <button class="btn btn-secondary" style="padding:6px 12px; font-size:0.72rem;" onclick="cloneBasicPassive('${pId}')">📋 Clonar</button>
                        <button class="btn btn-danger" style="padding:6px 12px; font-size:0.72rem;" onclick="deleteBasicPassive('${pId}')">🗑️ Eliminar</button>
                    </div>
                </div>
            </div>
        `;
        grid.appendChild(card);
    }
};
