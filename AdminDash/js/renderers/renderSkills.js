// AdminDash/js/renderers/renderSkills.js
function renderCombosSection(grid) {
    if (!config.combatCombosConfig) config.combatCombosConfig = {};
    const defs = {
        ruptura: { name: 'Ruptura Criogénica', triggerAmmos: ['missile', 'melee'], bonusDmgPct: 35, stunMs: 500, stunImmuneMs: 6000, consumeSlow: true },
        cortocircuito: { name: 'Cortocircuito EMP', triggerAmmos: ['laser', 'electron', 'missile'], bonusDmgPct: 25, bonusShieldDmgPct: 40, cdRefundMs: 800 },
        hemorragia: { name: 'Hemorragia Vampírica', triggerAmmos: ['siphon', 'melee'], bonusDmgPct: 15, extraHealPct: 45 },
        emboscada: { name: 'Emboscada Cinética', triggerSkills: ['BLINK', 'HYPER-DASH', 'TURBO-IMPULSO', 'STEALTH', 'SMOKE-BOMB', 'ULT_FANTASMA'], triggerAmmos: ['laser', 'melee', 'missile', 'electron', 'siphon', 'emp'], windowMs: 3500, bonusDmgPct: 30, slowAmount: 35, slowMs: 1500 }
    };
    for (const key of Object.keys(defs)) {
        if (!config.combatCombosConfig[key]) config.combatCombosConfig[key] = { enabled: true, ...defs[key] };
        const c = config.combatCombosConfig[key];
        const card = document.createElement('div');
        card.className = 'card';
        const isProgressiveSpeed = (name === 'TURBO-IMPULSO' || s.rampUpMs !== undefined);
        if (isProgressiveSpeed) {
            if (s.speed === undefined) s.speed = 280;
            if (s.startSpeed === undefined) s.startSpeed = 0;
            if (s.rampUpMs === undefined) s.rampUpMs = 1500;
            if (s.holdMaxMs === undefined) s.holdMaxMs = 500;
            if (s.rampDownMs === undefined) s.rampDownMs = 2000;
            if (s.speedCurve === undefined) s.speedCurve = 'smooth';
            s.duration = (parseInt(s.rampUpMs) || 0) + (parseInt(s.holdMaxMs) || 0) + (parseInt(s.rampDownMs) || 0);
        }
        const safeJsKey = name.replace(/\\/g, '\\\\').replace(/'/g, "\\'");

        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:0.8rem;">
                <div>
                    <div style="color:var(--accent); font-weight:bold; font-size:0.95rem;">⚡ ${c.name || key}</div>
                    <div style="font-size:0.72rem; opacity:0.7;">${c.desc || ''}</div>
                </div>
                <label style="display:flex; align-items:center; gap:6px; font-size:0.75rem;">
                    <input type="checkbox" ${c.enabled !== false ? 'checked' : ''} onchange="config.combatCombosConfig['${key}'].enabled = this.checked"> Activo
                </label>
            </div>
            <div class="form-grid">
                <div class="field"><label>Daño Extra (%)</label><input type="number" value="${c.bonusDmgPct ?? 0}" onchange="config.combatCombosConfig['${key}'].bonusDmgPct = parseFloat(this.value) || 0"></div>
                <div class="field full"><label>Municiones Detonadoras (separadas por coma)</label><input type="text" value="${(c.triggerAmmos || []).join(', ')}" onchange="config.combatCombosConfig['${key}'].triggerAmmos = this.value.split(',').map(x=>x.trim().toLowerCase()).filter(Boolean)"></div>
                ${key === 'ruptura' ? `
                    <div class="field"><label>Micro-Stun (ms)</label><input type="number" value="${c.stunMs ?? 500}" onchange="config.combatCombosConfig['${key}'].stunMs = parseInt(this.value) || 0"></div>
                    <div class="field"><label>Inmunidad Stun (ms)</label><input type="number" value="${c.stunImmuneMs ?? 6000}" onchange="config.combatCombosConfig['${key}'].stunImmuneMs = parseInt(this.value) || 1000"></div>
                    <div class="field"><label>Consumir Slow</label><input type="checkbox" ${c.consumeSlow !== false ? 'checked' : ''} onchange="config.combatCombosConfig['${key}'].consumeSlow = this.checked"></div>
                ` : ''}
                ${key === 'cortocircuito' ? `
                    <div class="field"><label>Daño Extra vs Escudo (%)</label><input type="number" value="${c.bonusShieldDmgPct ?? 40}" onchange="config.combatCombosConfig['${key}'].bonusShieldDmgPct = parseFloat(this.value) || 0"></div>
                    <div class="field"><label>Reducción CD Habilidades (ms)</label><input type="number" value="${c.cdRefundMs ?? 800}" onchange="config.combatCombosConfig['${key}'].cdRefundMs = parseInt(this.value) || 0"></div>
                ` : ''}
                ${key === 'hemorragia' ? `
                    <div class="field"><label>Curación Extra (% del daño)</label><input type="number" value="${c.extraHealPct ?? 45}" onchange="config.combatCombosConfig['${key}'].extraHealPct = parseFloat(this.value) || 0"></div>
                ` : ''}
                ${key === 'emboscada' ? `
                    <div class="field"><label>Ventana tras Skill (ms)</label><input type="number" value="${c.windowMs ?? 3500}" onchange="config.combatCombosConfig['${key}'].windowMs = parseInt(this.value) || 1000"></div>
                    <div class="field"><label>Slow Aplicado (%)</label><input type="number" value="${c.slowAmount ?? 35}" onchange="config.combatCombosConfig['${key}'].slowAmount = parseFloat(this.value) || 0"></div>
                    <div class="field"><label>Duración Slow (ms)</label><input type="number" value="${c.slowMs ?? 1500}" onchange="config.combatCombosConfig['${key}'].slowMs = parseInt(this.value) || 0"></div>
                    <div class="field full"><label>Skills Activadoras (coma)</label><input type="text" value="${(c.triggerSkills || []).join(', ')}" onchange="config.combatCombosConfig['${key}'].triggerSkills = this.value.split(',').map(x=>x.trim()).filter(Boolean)"></div>
                ` : ''}
            </div>
        `;
        grid.appendChild(card);
    }
}

const ADMIN_SKILLS_COLLAPSED_KEY = 'admin_skills_collapsed_v1';

function _getSkillsCollapseMap() {
    try {
        const raw = localStorage.getItem(ADMIN_SKILLS_COLLAPSED_KEY);
        if (!raw) return {};
        const parsed = JSON.parse(raw);
        return (parsed && typeof parsed === 'object') ? parsed : {};
    } catch (e) {
        return {};
    }
}

function _saveSkillsCollapseMap(map) {
    try {
        localStorage.setItem(ADMIN_SKILLS_COLLAPSED_KEY, JSON.stringify(map || {}));
    } catch (e) {}
}

function _isSkillCollapsed(skillKey) {
    const map = _getSkillsCollapseMap();
    if (Object.prototype.hasOwnProperty.call(map, skillKey)) {
        return !!map[skillKey];
    }
    return true;
}

function _setSkillCollapsed(skillKey, collapsed) {
    const map = _getSkillsCollapseMap();
    map[skillKey] = !!collapsed;
    _saveSkillsCollapseMap(map);
}

window.toggleSkillCard = function(skillKey) {
    const nextCollapsed = !_isSkillCollapsed(skillKey);
    _setSkillCollapsed(skillKey, nextCollapsed);
    const domId = typeof reqSectionIdSanitize === 'function'
        ? reqSectionIdSanitize(skillKey)
        : String(skillKey).replace(/[^a-zA-Z0-9_-]/g, '_');
    const chevron = document.getElementById(`skill-chevron-${domId}`);
    const body = document.getElementById(`skill-body-${domId}`);
    const card = document.getElementById(`skill-card-${domId}`);
    if (chevron) chevron.classList.toggle('collapsed', nextCollapsed);
    if (body) body.classList.toggle('collapsed', nextCollapsed);
    if (card) card.style.padding = nextCollapsed ? '0.95rem 1.35rem' : '1.5rem';
    _updateSkillsCollapseSummary();
};

function _getVisibleSkillEntries(filterStr) {
    const out = [];
    if (!config || !config.skillsData) return out;
    for (const name in config.skillsData) {
        const s = config.skillsData[name];
        if (!s) continue;
        if (currentSkillTab === 'Definitivas') {
            if (!s.isUltimate) continue;
        } else if (currentSkillTab !== 'Combos') {
            if (s.isUltimate || s.type !== currentSkillTab) continue;
        }
        if (filterStr && !name.toLowerCase().includes(filterStr) && !JSON.stringify(s).toLowerCase().includes(filterStr)) continue;
        out.push([name, s]);
    }
    return out;
}

function _updateSkillsCollapseSummary() {
    const el = document.getElementById('skills-collapse-summary');
    if (!el) return;
    const f = typeof getFilter === 'function' ? getFilter() : '';
    const visibleEntries = _getVisibleSkillEntries(f);
    const openCount = visibleEntries.filter(([k]) => !_isSkillCollapsed(k)).length;
    el.textContent = `${visibleEntries.length} ${currentSkillTab === 'Definitivas' ? 'definitivas' : 'habilidades'} · ${openCount} abierta${openCount === 1 ? '' : 's'}`;
}

window.toggleAllSkillCards = function(collapse) {
    if (!config || !config.skillsData) return;
    const f = typeof getFilter === 'function' ? getFilter() : '';
    const map = _getSkillsCollapseMap();
    for (const [name] of _getVisibleSkillEntries(f)) {
        map[name] = !!collapse;
    }
    _saveSkillsCollapseMap(map);
    renderSkills();
};

function createNewUltimatePrompt() {
    const raw = prompt('ID interno de la nueva Definitiva (ej: ULT_METEORO):');
    if (!raw) return;
    const key = raw.trim().toUpperCase().replace(/\s+/g, '_');
    if (!key) return;
    if (!config.skillsData) config.skillsData = {};
    if (config.skillsData[key]) { alert('Ya existe una skill con ese ID.'); return; }
    config.skillsData[key] = {
        id: 'ULT-' + key.slice(0, 8),
        name: key.replace('ULT_', '').replace(/_/g, ' '),
        type: 'Ataque',
        isUltimate: true,
        ultEffect: 'overload_burst',
        desc: 'Nueva Definitiva configurable.',
        cd: 35000,
        castTimeMs: 0,
        amount: 400,
        range: 260,
        duration: 5000,
        aimType: 3,
        canTargetOthers: false,
        icon: '',
        sound: '',
        requirements: [],
        passive: { requirements: [], stats: {} }
    };
    _setSkillCollapsed(key, false);
    renderSkills();
}

function _renderProgressiveSpeedSvg(s) {
    const startSpd = Math.max(0, Number(s.startSpeed !== undefined ? s.startSpeed : 0));
    const maxSpd = Math.max(1, Number(s.speed !== undefined ? s.speed : 280));
    const up = Math.max(0, Number(s.rampUpMs !== undefined ? s.rampUpMs : 1500));
    const hold = Math.max(0, Number(s.holdMaxMs !== undefined ? s.holdMaxMs : 500));
    const down = Math.max(0, Number(s.rampDownMs !== undefined ? s.rampDownMs : 2000));
    const curve = s.speedCurve === 'smooth' ? 'smooth' : 'linear';
    const total = Math.max(1, up + hold + down);
    const w = 260, h = 64, padX = 6, padY = 8;
    const innerW = w - padX * 2, innerH = h - padY * 2;
    const maxYVal = Math.max(maxSpd, startSpd, 1);

    const ease = (r) => {
        const c = Math.max(0, Math.min(1, r));
        return curve === 'smooth' ? c * c * (3 - 2 * c) : c;
    };
    const evalSpd = (ms) => {
        if (ms < up && up > 0) return startSpd + (maxSpd - startSpd) * ease(ms / up);
        if (ms < up + hold) return maxSpd;
        if (down > 0) return maxSpd * (1 - ease((ms - up - hold) / down));
        return 0;
    };

    const pts = [];
    const steps = 40;
    for (let i = 0; i <= steps; i++) {
        const t = (i / steps) * total;
        const v = evalSpd(t);
        const x = padX + (t / total) * innerW;
        const y = padY + innerH - (v / maxYVal) * innerH;
        pts.push(`${x.toFixed(1)},${y.toFixed(1)}`);
    }
    const areaPts = `${padX},${padY + innerH} ${pts.join(' ')} ${padX + innerW},${padY + innerH}`;
    return `<svg viewBox="0 0 ${w} ${h}" style="width:100%; height:64px; background:rgba(0,0,0,0.28); border-radius:6px; border:1px solid rgba(250,204,21,0.18); display:block;">
        <polygon points="${areaPts}" fill="rgba(250,204,21,0.16)"></polygon>
        <polyline points="${pts.join(' ')}" fill="none" stroke="#facc15" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"></polyline>
    </svg>`;
}

window.updateProgressiveSpeedField = function(skillKey, field, rawVal) {
    if (!config || !config.skillsData || !config.skillsData[skillKey]) return;
    const s = config.skillsData[skillKey];
    if (field === 'speedCurve') {
        s.speedCurve = rawVal === 'smooth' ? 'smooth' : 'linear';
    } else {
        s[field] = Math.max(0, parseInt(rawVal) || 0);
    }
    const up = Math.max(0, parseInt(s.rampUpMs) || 0);
    const hold = Math.max(0, parseInt(s.holdMaxMs) || 0);
    const down = Math.max(0, parseInt(s.rampDownMs) || 0);
    s.duration = up + hold + down;

    const domId = typeof reqSectionIdSanitize === 'function'
        ? reqSectionIdSanitize(skillKey)
        : String(skillKey).replace(/[^a-zA-Z0-9_-]/g, '_');
    const durEl = document.getElementById(`prog-total-dur-${domId}`);
    if (durEl) durEl.value = s.duration;
    const svgEl = document.getElementById(`prog-curve-preview-${domId}`);
    if (svgEl) svgEl.innerHTML = _renderProgressiveSpeedSvg(s);
};

function renderSkills() {
    const grid = document.getElementById('skills-grid'); grid.innerHTML = '';
    if (currentSkillTab === 'Combos') {
        grid.style.alignItems = '';
        renderCombosSection(grid);
        return;
    }
    if (currentSkillTab === 'AtaquesBasicos' && typeof renderBasicAttacksSection === 'function') {
        renderBasicAttacksSection(grid);
        return;
    }
    grid.style.alignItems = 'start';
    const f = getFilter();
    const visibleEntries = _getVisibleSkillEntries(f);

    const bar = document.createElement('div');
    bar.style.cssText = 'grid-column:1/-1; display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:8px; margin-bottom:0.25rem;';
    const openCount = visibleEntries.filter(([k]) => !_isSkillCollapsed(k)).length;
    bar.innerHTML = `
        <span id="skills-collapse-summary" style="font-size:0.72rem; color:var(--text-dim); letter-spacing:0.5px;">
            ${visibleEntries.length} ${currentSkillTab === 'Definitivas' ? 'definitivas' : 'habilidades'} · ${openCount} abierta${openCount === 1 ? '' : 's'}
        </span>
        <div style="display:flex; gap:8px; align-items:center; flex-wrap:wrap;">
            <button class="btn" style="padding:5px 10px; font-size:0.68rem; background:rgba(6,182,212,0.1); border:1px solid rgba(6,182,212,0.28); color:var(--accent);" onclick="toggleAllSkillCards(false)">▼ Expandir todas</button>
            <button class="btn" style="padding:5px 10px; font-size:0.68rem; background:rgba(255,255,255,0.06); border:1px solid rgba(255,255,255,0.16); color:rgba(255,255,255,0.8);" onclick="toggleAllSkillCards(true)">▶ Colapsar todas</button>
            ${currentSkillTab === 'Definitivas' ? `<button class="btn" style="background:rgba(255,209,102,0.14); border:1px solid rgba(255,209,102,0.45); color:#ffd166; padding:6px 14px; font-size:0.75rem;" onclick="createNewUltimatePrompt()">+ NUEVA DEFINITIVA</button>` : ''}
        </div>
    `;
    grid.appendChild(bar);

    for (const [name, s] of visibleEntries) {
        const isCollapsed = _isSkillCollapsed(name);
        const domId = reqSectionIdSanitize(name);
        const safeAttrKey = name.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/"/g, '&quot;');
        const card = document.createElement('div');
        card.className = 'card';
        card.id = `skill-card-${domId}`;
        card.style.padding = isCollapsed ? '0.95rem 1.35rem' : '1.5rem';
        if(!s.targetFilters) s.targetFilters = { allies: true, enemies: false, bosses: false, players: true, clan: false, blockProjectiles: false };
        if(s.targetFilters.clan === undefined) s.targetFilters.clan = false;
        if(s.targetFilters.blockProjectiles === undefined) s.targetFilters.blockProjectiles = false;

        const branchColorMap = {
            'Ataque': '#ef4444',
            'Defensa': '#38bdf8',
            'Curación': '#34d399',
            'Utilidad': '#facc15'
        };
        const accentCol = s.isUltimate ? '#ffd166' : (branchColorMap[s.type] || 'var(--accent)');

        const miniIconHtml = assetIconHtml(s.icon || '', {
            size: 38,
            fallback: s.emojiIcon || (s.isUltimate ? '👑' : '🌀'),
            emptyHtml: `<div style="width:38px; height:38px; border:1px dashed rgba(255,255,255,0.16); border-radius:8px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.85); font-size:${s.emojiIcon ? '1.35rem' : '0.95rem'}; flex-shrink:0; background:rgba(0,0,0,0.2);">${s.emojiIcon || (s.isUltimate ? '👑' : '🌀')}</div>`
        });
        // Store the mini icon HTML with a class for toggling visibility
        const miniIconWithClass = miniIconHtml.replace('<span', '<span class="mini-icon"').replace('<img', '<img class="mini-icon"');

        // Ícono actual (vista expandida)
        const iconPreviewHtml = assetIconHtml(s.icon || '', {
            size: 72,
            fallback: s.emojiIcon || (s.isUltimate ? '👑' : '🌀'),
            emptyHtml: `<div style="width:72px; height:72px; border:1px dashed rgba(255,255,255,0.15); border-radius:10px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.8); font-size:${s.emojiIcon ? '2rem' : '0.7rem'}; text-align:center; padding:4px; box-sizing:border-box;">${s.emojiIcon || 'Sin Ícono'}</div>`
        });

        const isProgressiveSpeed = (name === 'TURBO-IMPULSO' || s.rampUpMs !== undefined);
        if (isProgressiveSpeed) {
            if (s.speed === undefined) s.speed = 280;
            if (s.startSpeed === undefined) s.startSpeed = 0;
            if (s.rampUpMs === undefined) s.rampUpMs = 1500;
            if (s.holdMaxMs === undefined) s.holdMaxMs = 500;
            if (s.rampDownMs === undefined) s.rampDownMs = 2000;
            if (s.speedCurve === undefined) s.speedCurve = 'smooth';
            s.duration = (parseInt(s.rampUpMs) || 0) + (parseInt(s.holdMaxMs) || 0) + (parseInt(s.rampDownMs) || 0);
        }
        const safeJsKey = name.replace(/\\/g, '\\\\').replace(/'/g, "\\'");

        card.innerHTML = `
            <div class="mech-card-header" onclick="toggleSkillCard('${safeAttrKey}')" style="gap:12px;">
                <span id="skill-chevron-${domId}" class="mech-card-chevron ${isCollapsed ? 'collapsed' : ''}" style="font-size:0.75rem; color:${accentCol};">▶</span>
                <div style="flex-shrink:0; display:flex; align-items:center;">${miniIconWithClass}</div>
                <div style="min-width:0; flex:1;">
                    <div style="font-weight:700; font-size:0.95rem; color:#fff; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${s.name || name}</div>
                    <div style="font-size:0.65rem; color:${accentCol}; opacity:0.8; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${s.isUltimate ? '👑 Definitiva' : (s.type || 'Skill')} · ${name}</div>
                </div>
            </div>
            <div id="skill-body-${domId}" class="mech-card-body ${isCollapsed ? 'collapsed' : ''}">
            <div style="margin-top:1.1rem; padding-top:1rem; border-top:1px solid rgba(255,255,255,0.06);">
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                <!-- Columna ícono -->
                <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
                    ${iconPreviewHtml}
                    <button class="btn" style="padding:4px 8px; font-size:0.62rem; background:rgba(0,210,255,0.08); border:1px solid rgba(0,210,255,0.25); color:var(--primary); cursor:pointer; border-radius:4px; white-space:nowrap;" onclick="triggerAssetUpload('${safeAttrKey}', 'skill_icon')">🖼️ ÍCONO</button>
                    ${s.icon ? `<button class="btn" style="padding:2px 6px; font-size:0.58rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060; cursor:pointer; border-radius:4px;" onclick="config.skillsData['${safeAttrKey}'].icon=''; renderSkills();">✕ Quitar</button>` : ''}
                </div>
                <!-- Columna nombre + tipo -->
                <div style="flex-grow:1;">
                    <div class="field" style="margin-bottom:0.5rem;"><label>Protocolo (ID Interno)</label><input type="text" value="${name}" style="color:var(--accent); font-weight:bold; background:transparent; border:none;" readonly></div>
                    <div class="field full" style="margin-bottom:0.5rem;"><label>Nombre Público</label><input type="text" value="${s.name || name}" onchange="config.skillsData['${safeAttrKey}'].name = this.value; renderAll();"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${s.desc || ''}" onchange="config.skillsData['${safeAttrKey}'].desc = this.value"></div>
                </div>
            </div>
            <div class="form-grid">
                <div class="field"><label>Tipo</label><select onchange="config.skillsData['${name}'].type = this.value"><option value="Defensa" ${s.type==='Defensa'?'selected':''}>Defensa</option><option value="Curación" ${s.type==='Curación'?'selected':''}>Curación</option><option value="Ataque" ${s.type==='Ataque'?'selected':''}>Ataque</option><option value="Utilidad" ${s.type==='Utilidad'?'selected':''}>Utilidad</option></select></div>
                <div class="field"><label>Es Definitiva</label><input type="checkbox" ${s.isUltimate ? 'checked' : ''} onchange="config.skillsData['${name}'].isUltimate = this.checked; if(this.checked && !config.skillsData['${name}'].passive) config.skillsData['${name}'].passive = { requirements: [], stats: {} }; renderSkills();"></div>
                <div class="field"><label>Cooldown (ms)</label><input type="number" value="${s.cd}" onchange="config.skillsData['${name}'].cd = parseInt(this.value)"></div>
                <div class="field"><label>Casteo (ms)</label><input type="number" min="0" max="5000" step="50" value="${s.castTimeMs || 0}" onchange="config.skillsData['${name}'].castTimeMs = parseInt(this.value) || 0"></div>
                ${(s.type !== 'Utilidad' || s.isUltimate || (s.amount !== undefined && !isProgressiveSpeed && name !== 'HYPER-DASH')) ? `<div class="field"><label>${s.ultEffect === 'phantom_surge' ? 'Impulso Velocidad (%)' : s.type === 'Ataque' ? 'Daño (pts)' : s.type === 'Curación' ? 'Sanación (pts)' : s.type === 'Defensa' ? 'Escudo (pts)' : 'Puntos (pts)'}</label><input type="number" value="${s.amount || 0}" onchange="config.skillsData['${name}'].amount = parseInt(this.value)"></div>` : ''}
                <div class="field"><label>Rango (px)</label><input type="number" value="${s.range || 0}" onchange="config.skillsData['${name}'].range = parseInt(this.value)"></div>
                <div class="field"><label>Apuntar a otros</label><input type="checkbox" ${s.canTargetOthers ? 'checked' : ''} onchange="config.skillsData['${name}'].canTargetOthers = this.checked"></div>
                <div class="field"><label>Modo de apunte</label><select onchange="config.skillsData['${name}'].aimType = parseInt(this.value)"><option value="-1" ${s.aimType === undefined || s.aimType === -1 ? 'selected' : ''}>Auto</option><option value="0" ${s.aimType === 0 ? 'selected' : ''}>Direccional</option><option value="1" ${s.aimType === 1 ? 'selected' : ''}>Punto (click)</option><option value="2" ${s.aimType === 2 ? 'selected' : ''}>Área</option><option value="3" ${s.aimType === 3 ? 'selected' : ''}>Instantáneo (self)</option></select></div>
                ${!isProgressiveSpeed && s.duration !== undefined ? `<div class="field"><label>Duración (ms)</label><input type="number" value="${s.duration}" onchange="config.skillsData['${name}'].duration = parseInt(this.value)"></div>` : ''}
                ${!isProgressiveSpeed && s.speed !== undefined ? `<div class="field"><label>Velocidad Extra (px/s)</label><input type="number" value="${s.speed}" onchange="config.skillsData['${name}'].speed = parseInt(this.value)"></div>` : ''}
                ${s.pull_speed !== undefined ? `<div class="field"><label>Vel. Arrastre (px/s)</label><input type="number" value="${s.pull_speed}" onchange="config.skillsData['${name}'].pull_speed = parseInt(this.value)"></div>` : ''}
                ${s.slow_amount !== undefined ? `<div class="field"><label>Slow (0-1)</label><input type="number" step="0.05" min="0" max="0.95" value="${s.slow_amount}" onchange="config.skillsData['${name}'].slow_amount = parseFloat(this.value)"></div>` : ''}
                ${s.width !== undefined ? `<div class="field"><label>Ancho (px)</label><input type="number" value="${s.width}" onchange="config.skillsData['${name}'].width = parseInt(this.value)"></div>` : ''}
                ${s.breakRange !== undefined ? `<div class="field"><label>Rango de Ruptura (px)</label><input type="number" value="${s.breakRange}" onchange="config.skillsData['${name}'].breakRange = parseInt(this.value)"></div>` : ''}
                ${s.tickInterval !== undefined ? `<div class="field"><label>Intervalo Tick (ms)</label><input type="number" value="${s.tickInterval}" onchange="config.skillsData['${name}'].tickInterval = parseInt(this.value)"></div>` : ''}
                ${s.pulse_interval !== undefined ? `<div class="field"><label>Intervalo Pulso (ms)</label><input type="number" value="${s.pulse_interval}" onchange="config.skillsData['${name}'].pulse_interval = parseInt(this.value)"></div>` : ''}
                ${s.heal_amount !== undefined ? `<div class="field"><label>Sanación Onda</label><input type="number" value="${s.heal_amount}" onchange="config.skillsData['${name}'].heal_amount = parseInt(this.value)"></div>` : ''}
                ${s.taunt_duration !== undefined ? `<div class="field"><label>Duración Provocación (ms)</label><input type="number" value="${s.taunt_duration}" onchange="config.skillsData['${name}'].taunt_duration = parseInt(this.value)"></div>` : ''}
                ${s.revive_hp_pct !== undefined ? `<div class="field"><label>Vida al Revivir (%)</label><input type="number" value="${s.revive_hp_pct}" onchange="config.skillsData['${name}'].revive_hp_pct = parseInt(this.value)"></div>` : ''}
                ${s.revive_shield_pct !== undefined ? `<div class="field"><label>Escudo al Revivir (%)</label><input type="number" value="${s.revive_shield_pct}" onchange="config.skillsData['${name}'].revive_shield_pct = parseInt(this.value)"></div>` : ''}
            </div>
            ${isProgressiveSpeed ? `
            <div style="margin-top:1rem; padding:1rem; background:rgba(250,204,21,0.06); border:1px solid rgba(250,204,21,0.28); border-radius:8px;">
                <label style="color:#facc15; font-size:0.65rem; font-weight:bold; letter-spacing:1px; display:flex; align-items:center; gap:6px; margin-bottom:0.75rem;">
                    🚀 CURVA DE VELOCIDAD PROGRESIVA (ACELERA HASTA MÁXIMO Y DESCIENDE)
                </label>
                <div class="form-grid">
                    <div class="field"><label>Velocidad Extra Máx. (px/s)</label><input type="number" min="0" step="10" value="${s.speed ?? 280}" oninput="updateProgressiveSpeedField('${safeJsKey}', 'speed', this.value)" onchange="updateProgressiveSpeedField('${safeJsKey}', 'speed', this.value)"></div>
                    <div class="field"><label>Velocidad Inicial Extra (px/s)</label><input type="number" min="0" step="10" value="${s.startSpeed ?? 0}" oninput="updateProgressiveSpeedField('${safeJsKey}', 'startSpeed', this.value)" onchange="updateProgressiveSpeedField('${safeJsKey}', 'startSpeed', this.value)"></div>
                    <div class="field"><label>Tiempo de Subida (ms)</label><input type="number" min="0" step="100" value="${s.rampUpMs ?? 1500}" oninput="updateProgressiveSpeedField('${safeJsKey}', 'rampUpMs', this.value)" onchange="updateProgressiveSpeedField('${safeJsKey}', 'rampUpMs', this.value)"></div>
                    <div class="field"><label>Tiempo en Máximo (ms)</label><input type="number" min="0" step="100" value="${s.holdMaxMs ?? 500}" oninput="updateProgressiveSpeedField('${safeJsKey}', 'holdMaxMs', this.value)" onchange="updateProgressiveSpeedField('${safeJsKey}', 'holdMaxMs', this.value)"></div>
                    <div class="field"><label>Tiempo de Descenso (ms)</label><input type="number" min="0" step="100" value="${s.rampDownMs ?? 2000}" oninput="updateProgressiveSpeedField('${safeJsKey}', 'rampDownMs', this.value)" onchange="updateProgressiveSpeedField('${safeJsKey}', 'rampDownMs', this.value)"></div>
                    <div class="field"><label>Curva de Progresión</label><select onchange="updateProgressiveSpeedField('${safeJsKey}', 'speedCurve', this.value)"><option value="linear" ${s.speedCurve === 'linear' ? 'selected' : ''}>Lineal (constante)</option><option value="smooth" ${s.speedCurve !== 'linear' ? 'selected' : ''}>Suave (acelera/desacelera gradual)</option></select></div>
                    <div class="field"><label>Duración Total (ms)</label><input id="prog-total-dur-${domId}" type="number" value="${s.duration ?? 4000}" readonly style="opacity:0.75; cursor:default;"></div>
                </div>
                <div style="margin-top:0.65rem;">
                    <div style="font-size:0.62rem; color:rgba(255,255,255,0.6); margin-bottom:4px;">Vista previa de velocidad extra en el tiempo:</div>
                    <div id="prog-curve-preview-${domId}">${_renderProgressiveSpeedSvg(s)}</div>
                </div>
            </div>` : ''}
            <div style="margin-top: 1.5rem; padding-top: 1rem; border-top: 1px solid rgba(255,255,255,0.05); background: rgba(0,0,0,0.1); border-radius: 8px; padding: 12px;">
                <label style="color:var(--accent); font-size: 0.6rem; font-weight:bold; display:flex; align-items:center; gap:5px; margin-bottom:1rem; letter-spacing: 1px; opacity: 0.8;">
                    <span style="font-size:10px;">🎯</span> PROTOCOLOS DE FILTRADO
                </label>
                <div style="display:grid; grid-template-columns: 1fr 1fr; gap: 12px;">
                    <div style="display:flex; align-items:center; gap:8px; cursor:pointer;" onclick="this.querySelector('input').click()">
                        <input type="checkbox" style="width:14px; height:14px; cursor:pointer; accent-color:var(--accent);" ${s.targetFilters.allies?'checked':''} onchange="config.skillsData['${name}'].targetFilters.allies = this.checked; if(config.skillsData['${name}'].ultEffect==='disruptor_pulse'||config.skillsData['${name}'].ultEffect==='fortress_pulse') renderSkills();" onclick="event.stopPropagation()">
                        <span style="font-size:0.75rem; color:rgba(255,255,255,0.7); font-weight:500;">Aliados</span>
                    </div>
                    <div style="display:flex; align-items:center; gap:8px; cursor:pointer;" onclick="this.querySelector('input').click()">
                        <input type="checkbox" style="width:14px; height:14px; cursor:pointer; accent-color:var(--accent);" ${s.targetFilters.enemies?'checked':''} onchange="config.skillsData['${name}'].targetFilters.enemies = this.checked" onclick="event.stopPropagation()">
                        <span style="font-size:0.75rem; color:rgba(255,255,255,0.7); font-weight:500;">Enemigos</span>
                    </div>
                    <div style="display:flex; align-items:center; gap:8px; cursor:pointer;" onclick="this.querySelector('input').click()">
                        <input type="checkbox" style="width:14px; height:14px; cursor:pointer; accent-color:var(--accent);" ${s.targetFilters.bosses?'checked':''} onchange="config.skillsData['${name}'].targetFilters.bosses = this.checked" onclick="event.stopPropagation()">
                        <span style="font-size:0.75rem; color:rgba(255,255,255,0.7); font-weight:500;">Bosses</span>
                    </div>
                    <div style="display:flex; align-items:center; gap:8px; cursor:pointer;" onclick="this.querySelector('input').click()">
                        <input type="checkbox" style="width:14px; height:14px; cursor:pointer; accent-color:var(--accent);" ${s.targetFilters.players?'checked':''} onchange="config.skillsData['${name}'].targetFilters.players = this.checked" onclick="event.stopPropagation()">
                        <span style="font-size:0.75rem; color:rgba(255,255,255,0.7); font-weight:500;">Jugadores</span>
                    </div>
                    <div style="display:flex; align-items:center; gap:8px; cursor:pointer;" onclick="this.querySelector('input').click()">
                        <input type="checkbox" style="width:14px; height:14px; cursor:pointer; accent-color:var(--accent);" ${s.targetFilters.clan?'checked':''} onchange="config.skillsData['${name}'].targetFilters.clan = this.checked; if(config.skillsData['${name}'].ultEffect==='disruptor_pulse'||config.skillsData['${name}'].ultEffect==='fortress_pulse') renderSkills();" onclick="event.stopPropagation()">
                        <span style="font-size:0.75rem; color:rgba(255,255,255,0.7); font-weight:500;">Gente del Clan</span>
                    </div>
                    <div style="display:flex; align-items:center; gap:8px; cursor:pointer;" onclick="this.querySelector('input').click()">
                        <input type="checkbox" style="width:14px; height:14px; cursor:pointer; accent-color:var(--accent);" ${s.targetFilters.blockProjectiles?'checked':''} onchange="config.skillsData['${name}'].targetFilters.blockProjectiles = this.checked" onclick="event.stopPropagation()">
                        <span style="font-size:0.75rem; color:rgba(255,255,255,0.7); font-weight:500;">Detener Proyectiles</span>
                    </div>
                </div>
            </div>
            <div style="margin-top:1rem; padding:1rem; background:rgba(168,85,247,0.06); border:1px solid rgba(168,85,247,0.2); border-radius:8px;">
                <label style="color:#a855f7; font-size:0.65rem; font-weight:bold; letter-spacing:1px; display:flex; align-items:center; gap:6px;">SONIDO DE HABILIDAD (Sonido/sfx/Habilidades/)</label>
                <div style="display:flex; gap:8px; align-items:center; margin-top:0.6rem; flex-wrap:wrap;">
                    <input type="text" placeholder="res://Sonido/sfx/Habilidades/ej.ogg" value="${s.sound || ''}" style="flex:1; min-width:200px; font-size:0.7rem;" onchange="config.skillsData['${name}'].sound = this.value; renderSkills();">
                    <button class="btn" style="padding:6px 10px; font-size:0.65rem; background:rgba(168,85,247,0.12); border:1px solid rgba(168,85,247,0.3); color:#a855f7;" onclick="triggerAssetUpload('${name}', 'skill_sound')">SONIDO</button>
                    ${s.sound ? `<button class="btn" style="padding:2px 6px; font-size:0.58rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060;" onclick="config.skillsData['${name}'].sound=''; renderSkills();">Quitar</button><audio id="skill-audio-${name.replace(/[^a-zA-Z0-9]/g,'_')}" controls preload="none" src="${resolveAssetWebUrl(s.sound)}" onplay="this.volume=Math.max(0,Math.min(1,(config.skillsData['${name}'].soundVolumePercent ?? 50)/100))" onloadedmetadata="this.volume=Math.max(0,Math.min(1,(config.skillsData['${name}'].soundVolumePercent ?? 50)/100))" style="height:28px; width:140px;"></audio>` : ''}
                </div>
                <div style="display:grid; grid-template-columns:1fr 1fr; gap:8px; margin-top:0.6rem;">
                    <div class="field"><label>Volumen <input type="number" id="skill-vol-input-${name.replace(/[^a-zA-Z0-9]/g,'_')}" min="0" max="100" value="${s.soundVolumePercent !== undefined ? s.soundVolumePercent : (s.soundVolume || 50)}" style="width:55px; display:inline-block; background:rgba(0,0,0,0.35); border:1px solid var(--accent); color:var(--accent); font-size:0.65rem; padding:2px 4px; border-radius:4px; text-align:center;" oninput="let v=Math.max(0,Math.min(100,parseInt(this.value)||0)); this.value=v; config.skillsData['${name}'].soundVolumePercent=v; let s2=document.getElementById('skill-vol-slider-${name.replace(/[^a-zA-Z0-9]/g,'_')}'); if(s2) s2.value=v; let au=document.getElementById('skill-audio-${name.replace(/[^a-zA-Z0-9]/g,'_')}'); if(au) au.volume=v/100;" onchange="let v=Math.max(0,Math.min(100,parseInt(this.value)||0)); this.value=v; config.skillsData['${name}'].soundVolumePercent=v; let s2=document.getElementById('skill-vol-slider-${name.replace(/[^a-zA-Z0-9]/g,'_')}'); if(s2) s2.value=v; let au=document.getElementById('skill-audio-${name.replace(/[^a-zA-Z0-9]/g,'_')}'); if(au) au.volume=v/100;"> %</label><input type="range" id="skill-vol-slider-${name.replace(/[^a-zA-Z0-9]/g,'_')}" min="0" max="100" value="${s.soundVolumePercent !== undefined ? s.soundVolumePercent : (s.soundVolume || 50)}" oninput="config.skillsData['${name}'].soundVolumePercent=parseFloat(this.value); let inp=document.getElementById('skill-vol-input-${name.replace(/[^a-zA-Z0-9]/g,'_')}'); if(inp) inp.value=this.value; let au=document.getElementById('skill-audio-${name.replace(/[^a-zA-Z0-9]/g,'_')}'); if(au) au.volume=parseFloat(this.value)/100;"></div>
                    <div class="field"><label>Distancia Max (px)</label><input type="number" step="50" value="${s.soundMaxDist || 1400}" onchange="config.skillsData['${name}'].soundMaxDist = parseInt(this.value) || 1400"></div>
                </div>
            </div>
            ${s.isUltimate ? (() => {
                if (!s.passive) s.passive = { requirements: [], stats: {} };
                if (!s.passive.stats) s.passive.stats = {};
                const ps = s.passive.stats;
                const safeKey = name.replace(/\\/g, '\\\\').replace(/"/g, '\\"');
                return `
                <div style="margin-top:1rem; padding:1rem; background:rgba(255,200,40,0.06); border:1px solid rgba(255,200,40,0.28); border-radius:8px;">
                    <label style="color:#ffd166; font-size:0.65rem; font-weight:bold; letter-spacing:1px; display:block; margin-bottom:0.6rem;">👑 DEFINITIVA & PASIVA DE ESPECIALIZACIÓN</label>
                    <div class="form-grid">
                        <div class="field"><label>Dibujito / Emoji (sin PNG)</label><input type="text" value="${s.emojiIcon || ''}" placeholder="💥 🛡️ 🌿 ⚡" style="width:90px;" onchange="config.skillsData['${safeKey}'].emojiIcon = this.value; renderSkills();"></div>
                        <div class="field"><label>Efecto Activo</label>
                            <select onchange="config.skillsData['${safeKey}'].ultEffect = this.value; renderSkills();">
                                <option value="overload_burst" ${s.ultEffect==='overload_burst'?'selected':''}>Ataque: Sobrecarga (Explosión + Buff Daño)</option>
                                <option value="execution_strike" ${s.ultEffect==='execution_strike'?'selected':''}>Ataque: Ejecución (Daño por Vida Faltante)</option>
                                <option value="fortress_pulse" ${s.ultEffect==='fortress_pulse'?'selected':''}>Tanque: Bastión (Escudo + Onda Slow)</option>
                                <option value="disruptor_pulse" ${s.ultEffect==='disruptor_pulse'?'selected':''}>Tanque: Vórtice (Silencio + Reducción Daño)</option>
                                <option value="phantom_surge" ${s.ultEffect==='phantom_surge'?'selected':''}>Utilidad: Fantasma (Limpia Slow + Velocidad)</option>
                                <option value="temporal_overclock" ${s.ultEffect==='temporal_overclock'?'selected':''}>Utilidad: Overclock (Reset CD Habilidades)</option>
                                <option value="vital_bloom" ${s.ultEffect==='vital_bloom'?'selected':''}>Curación: Florecer (Curación en Área Aliada)</option>
                                <option value="purify_sanctuary" ${s.ultEffect==='purify_sanctuary'?'selected':''}>Curación: Santuario (Cleanse Debuffs + Cura)</option>
                            </select>
                        </div>
                        ${s.ultEffect === 'execution_strike' ? `<div class="field"><label>Bonus Ejecución Máx (%)</label><input type="number" step="5" value="${s.executeBonusPct !== undefined ? s.executeBonusPct : 75}" onchange="config.skillsData['${safeKey}'].executeBonusPct = parseFloat(this.value) || 0"></div>` : ''}
                        ${s.ultEffect === 'fortress_pulse' && s.targetFilters && (s.targetFilters.allies || s.targetFilters.clan) ? `<div class="field"><label>Escudo Aliados (pts)</label><input type="number" step="50" min="0" value="${s.allyShieldAmount !== undefined ? s.allyShieldAmount : (s.amount || 400)}" onchange="config.skillsData['${safeKey}'].allyShieldAmount = Math.max(0, parseFloat(this.value) || 0)"></div>` : ''}
                        ${s.ultEffect === 'disruptor_pulse' ? `<div class="field"><label>Silencio (ms)</label><input type="number" step="100" value="${s.silenceMs !== undefined ? s.silenceMs : 1500}" onchange="config.skillsData['${safeKey}'].silenceMs = parseInt(this.value) || 0"></div><div class="field"><label>Reducción Daño Propia (%)</label><input type="number" step="5" value="${s.dmgReductionPct !== undefined ? s.dmgReductionPct : 30}" onchange="config.skillsData['${safeKey}'].dmgReductionPct = parseFloat(this.value) || 0"></div>${(s.targetFilters && (s.targetFilters.allies || s.targetFilters.clan)) ? `<div class="field"><label>Reducción Daño Aliados (%)</label><input type="number" step="5" min="0" max="80" value="${s.allyDrPct !== undefined ? s.allyDrPct : 20}" onchange="config.skillsData['${safeKey}'].allyDrPct = parseFloat(this.value) || 0"></div><div class="field"><label>Máx. Aliados (0 = Sin límite)</label><input type="number" step="1" min="0" value="${s.allyDrMaxTargets !== undefined ? s.allyDrMaxTargets : 0}" onchange="config.skillsData['${safeKey}'].allyDrMaxTargets = Math.max(0, parseInt(this.value) || 0)"></div>` : ''}` : ''}
                        ${s.ultEffect === 'temporal_overclock' ? `<div class="field"><label>Reset CD Habilidades (%)</label><input type="number" step="5" min="10" max="100" value="${s.cdResetPct !== undefined ? s.cdResetPct : 100}" onchange="config.skillsData['${safeKey}'].cdResetPct = parseFloat(this.value) || 100"></div>` : ''}
                        <div class="field"><label>Pasiva +% Vida</label><input type="number" step="1" value="${ps.hpPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.hpPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Escudo</label><input type="number" step="1" value="${ps.shieldPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.shieldPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Daño</label><input type="number" step="1" value="${ps.dmgPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.dmgPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Cadencia Disparo</label><input type="number" step="1" value="${ps.fireRatePct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.fireRatePct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Curación</label><input type="number" step="1" value="${ps.healPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.healPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Velocidad</label><input type="number" step="1" value="${ps.speedPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.speedPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Reducción CD</label><input type="number" step="1" value="${ps.cooldownReduction || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.cooldownReduction = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Daño &lt;40% HP</label><input type="number" step="1" value="${ps.executeDmgPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.executeDmgPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva -% Duración CC</label><input type="number" step="1" value="${ps.ccReductionPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.ccReductionPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva +% Vel. al Curar</label><input type="number" step="1" value="${ps.healSpeedBuffPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.healSpeedBuffPct = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Pasiva -% Casteo</label><input type="number" step="1" value="${ps.castTimeReductionPct || 0}" onchange="config.skillsData['${safeKey}'].passive.stats.castTimeReductionPct = parseFloat(this.value) || 0"></div>
                    </div>
                    <div style="margin-top:0.6rem;">
                        <label style="color:#ffd166; font-size:0.6rem; font-weight:bold; opacity:0.85;">REQUISITOS PARA ACTIVAR LA PASIVA (si no los cumple, solo usa la Activa):</label>
                        ${requirementsSectionHtml('req_ult_passive_' + reqSectionIdSanitize(name), `config.skillsData["${safeKey}"].passive`)}
                    </div>
                </div>`;
            })() : ''}
            ${requirementsSectionHtml('req_skill_' + reqSectionIdSanitize(name), `config.skillsData["${name.replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"]`)}
            </div>
            </div>
        `;
        grid.appendChild(card);
    }
}
let lastSessionsData = [];
let lastOnlineData = [];
