// AdminDash/js/renderers/renderTutorial.js
// Módulo de Guía de Juego / Tutorial Interactivo y Mascota 3D

window._tutorialCollapsed = window._tutorialCollapsed || {};

const TUTORIAL_TRIGGERS = [
    { value: 'on_login', label: '🚀 Al entrar al juego (Inicio)' },
    { value: 'manual_next', label: '🖱️ Avance manual (Botón Siguiente)' },
    { value: 'player_move', label: '🛸 Al mover la nave (Click derecho / Joystick)' },
    { value: 'player_stop', label: '🛑 Al frenar la nave (tecla S)' },
    { value: 'select_target', label: '🎯 Al fijar un objetivo (Click izquierdo)' },
    { value: 'player_fire', label: '🔫 Al disparar / atacar (A / Q / W / E o barra)' },
    { value: 'use_skill', label: '✨ Al usar una habilidad / esfera (E / R / D / F)' },
    { value: 'open_inventory', label: '🎒 Al abrir Equipamiento / Inventario (tecla V)' },
    { value: 'open_logistics', label: '🏪 Al abrir Logística / Tienda / Crafteo (tecla F1)' },
    { value: 'open_quests', label: '📜 Al abrir Misiones (tecla L)' },
    { value: 'open_sector_map', label: '🧭 Al abrir el Mapa del Sector (tecla TAB)' },
    { value: 'open_map', label: '🗺️ Al abrir Navegación Galáctica / Saltos (tecla M)' },
    { value: 'open_talents', label: '🌳 Al abrir Árbol de Talentos (tecla T)' },
    { value: 'open_combos', label: '⚡ Al abrir Combos y Sinergias (tecla K)' },
    { value: 'open_stats', label: '📊 Al abrir Estadísticas del Piloto (tecla C)' },
    { value: 'open_inspect', label: '🔍 Al inspeccionar objetivo (tecla Y)' },
    { value: 'open_clan', label: '🛡️ Al abrir el panel de Clan (tecla G)' },
    { value: 'open_party', label: '👥 Al abrir Escuadrón / Grupo (tecla P)' }
];

const TUTORIAL_EMOTIONS = [
    { value: 'neutral', label: '🤖 Neutral (Flotación suave)' },
    { value: 'happy', label: '😊 Entusiasta / Bienvenida' },
    { value: 'explain', label: '💡 Explicando / Táctico' },
    { value: 'alert', label: '⚠️ Alerta / Combate' },
    { value: 'celebrate', label: '🎉 Celebración / Logro' }
];

const TUTORIAL_HUD_HIGHLIGHTS = [
    { value: '', label: 'Ninguno' },
    { value: 'Skills', label: '⚔️ Barra de Habilidades y Munición (Skills)' },
    { value: 'ControlBar', label: '🎛️ Barra de Iconos y Controles (ControlBar)' },
    { value: 'RadarWindow', label: '🛰️ Minimapa / Radar (RadarWindow)' },
    { value: 'ChatUI', label: '💬 Ventana de Chat (ChatUI)' },
    { value: 'PartyHUD', label: '👥 Panel de Escuadrón (PartyHUD)' }
];

function ensureTutorialConfig() {
    if (!config.tutorialConfig || typeof config.tutorialConfig !== 'object') {
        config.tutorialConfig = JSON.parse(JSON.stringify(DEFAULT_TUTORIAL_CONFIG));
    }
    const tc = config.tutorialConfig;
    if (tc.enabled === undefined) tc.enabled = true;
    if (tc.companionName === undefined) tc.companionName = 'K.O.B.I.';
    if (tc.companionTitle === undefined) tc.companionTitle = 'Asistente Táctico Orbital';
    if (tc.companionGlb === undefined) tc.companionGlb = '';
    if (tc.companionScale === undefined) tc.companionScale = 1.0;
    if (tc.companionRotY === undefined) tc.companionRotY = 0;
    if (tc.companionOffsetY === undefined) tc.companionOffsetY = 0.0;
    if (tc.skipDelaySeconds === undefined) tc.skipDelaySeconds = 2.0;
    if (tc.showOnFirstLogin === undefined) tc.showOnFirstLogin = true;
    if (tc.allowReplayFromMenu === undefined) tc.allowReplayFromMenu = true;
    if (!Array.isArray(tc.steps)) tc.steps = [];
    return tc;
}

window.escapeHtmlAttr = window.escapeHtmlAttr || function(str) {
    return String(str ?? '')
        .replace(/&/g, '&amp;')
        .replace(/"/g, '&quot;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;');
};

window.renderTutorial = function() {
    const tc = ensureTutorialConfig();
    const companionBox = document.getElementById('tutorial-companion-container');
    const stepsContainer = document.getElementById('tutorial-steps-list');
    if (!companionBox || !stepsContainer) return;

    const search = (document.getElementById('global-filter')?.value || '').trim().toLowerCase();
    const hasGlb = !!(tc.companionGlb && tc.companionGlb.trim());

    companionBox.innerHTML = `
        <div class="card" style="width:100%;">
            <div style="display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:1rem; margin-bottom:1.25rem;">
                <div>
                    <h3 style="color: var(--accent); margin:0;">🤖 MASCOTA GUÍA 3D Y REGLAS DEL TUTORIAL</h3>
                    <p style="font-size:0.82rem; color:var(--text-dim); margin:0.35rem 0 0 0;">
                        Mientras no asignes un <code>.glb</code>, el cliente muestra un Dron Holográfico 3D procedural. En cuanto subas tu asset GLB, se cargará automáticamente.
                    </p>
                </div>
                <span class="card-tag" style="background:${hasGlb ? 'rgba(16,185,129,0.18)' : 'rgba(245,158,11,0.18)'}; color:${hasGlb ? 'var(--success)' : 'var(--warning)'}; border:1px solid ${hasGlb ? 'rgba(16,185,129,0.4)' : 'rgba(245,158,11,0.4)'}; padding:6px 12px; border-radius:999px;">
                    ${hasGlb ? '✅ GLB ASIGNADO' : '🌀 MODO PLACEHOLDER 3D'}
                </span>
            </div>

            <div class="form-grid" style="grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));">
                <div class="field">
                    <label>Activar Guía de Juego (Sí/No)</label>
                    <select onchange="config.tutorialConfig.enabled = (this.value === 'true')">
                        <option value="true" ${tc.enabled ? 'selected' : ''}>Sí — Activo</option>
                        <option value="false" ${!tc.enabled ? 'selected' : ''}>No — Desactivado</option>
                    </select>
                </div>
                <div class="field">
                    <label>Mostrar Automáticamente al 1er Login (Sí/No)</label>
                    <select onchange="config.tutorialConfig.showOnFirstLogin = (this.value === 'true')">
                        <option value="true" ${tc.showOnFirstLogin ? 'selected' : ''}>Sí — Al entrar por 1ra vez</option>
                        <option value="false" ${!tc.showOnFirstLogin ? 'selected' : ''}>No — Solo bajo demanda</option>
                    </select>
                </div>
                <div class="field">
                    <label>Permitir Repetir desde Menú ESC (Sí/No)</label>
                    <select onchange="config.tutorialConfig.allowReplayFromMenu = (this.value === 'true')">
                        <option value="true" ${tc.allowReplayFromMenu ? 'selected' : ''}>Sí — Mostrar en menú ESC</option>
                        <option value="false" ${!tc.allowReplayFromMenu ? 'selected' : ''}>No — Ocultar en menú ESC</option>
                    </select>
                </div>
                <div class="field">
                    <label>Tiempo para habilitar "Saltar Diálogo" (s)</label>
                    <input type="number" step="0.5" min="0" max="30" value="${Number(tc.skipDelaySeconds ?? 2.0)}"
                        onchange="config.tutorialConfig.skipDelaySeconds = Math.max(0, parseFloat(this.value) || 0)">
                </div>

                <div class="field">
                    <label>Nombre de la Mascota</label>
                    <input type="text" value="${escapeHtmlAttr(tc.companionName)}"
                        onchange="config.tutorialConfig.companionName = this.value">
                </div>
                <div class="field">
                    <label>Rol / Subtítulo de la Mascota</label>
                    <input type="text" value="${escapeHtmlAttr(tc.companionTitle)}"
                        onchange="config.tutorialConfig.companionTitle = this.value">
                </div>

                <div class="field full">
                    <label>Modelo 3D de la Mascota (.glb)</label>
                    <div style="display:flex; gap:8px; align-items:center; flex-wrap:wrap;">
                        <input type="text" id="tutorial-glb-path" value="${escapeHtmlAttr(tc.companionGlb)}"
                            placeholder="Ej: res://assets/Tutorial/mascota.glb (vacío = Dron Holográfico placeholder)"
                            onchange="config.tutorialConfig.companionGlb = this.value.trim(); renderTutorial();"
                            style="font-family:'JetBrains Mono'; flex:1; min-width:260px;">
                        <button type="button" class="btn btn-primary" onclick="triggerTutorialGlbUpload()" style="white-space:nowrap;">
                            📁 SUBIR / ELEGIR GLB
                        </button>
                        ${hasGlb ? `<button type="button" class="btn btn-secondary" onclick="config.tutorialConfig.companionGlb=''; renderTutorial();" title="Volver al placeholder 3D">🧹 Quitar GLB</button>` : ''}
                    </div>
                </div>

                <div class="field">
                    <label>Escala del Modelo 3D (x)</label>
                    <input type="number" step="0.05" min="0.05" max="10" value="${Number(tc.companionScale ?? 1.0)}"
                        onchange="config.tutorialConfig.companionScale = Math.max(0.05, parseFloat(this.value) || 1.0)">
                </div>
                <div class="field">
                    <label>Rotación Y Inicial (grados)</label>
                    <input type="number" step="5" min="-360" max="360" value="${Number(tc.companionRotY ?? 0)}"
                        onchange="config.tutorialConfig.companionRotY = parseFloat(this.value) || 0">
                </div>
                <div class="field">
                    <label>Desplazamiento Vertical Y (m)</label>
                    <input type="number" step="0.05" min="-5" max="5" value="${Number(tc.companionOffsetY ?? 0)}"
                        onchange="config.tutorialConfig.companionOffsetY = parseFloat(this.value) || 0">
                </div>
            </div>
        </div>
    `;

    stepsContainer.innerHTML = '';
    if (tc.steps.length === 0) {
        stepsContainer.innerHTML = `<div style="padding:1.5rem; text-align:center; color:var(--text-dim); border:1px dashed rgba(255,255,255,0.12); border-radius:12px;">No hay pasos configurados todavía. Hacé clic en <strong>+ AGREGAR PASO</strong> para comenzar.</div>`;
        return;
    }

    tc.steps.forEach((step, idx) => {
        if (search) {
            const hay = `${step.id || ''} ${step.title || ''} ${step.dialogue || ''} ${step.trigger || ''}`.toLowerCase();
            if (!hay.includes(search)) return;
        }
        const isCollapsed = !!window._tutorialCollapsed[idx];
        const isHidden = !!step.hidden;
        const card = document.createElement('div');
        card.className = 'card';
        card.style.padding = '1.25rem 1.5rem';
        if (isHidden) {
            card.style.opacity = '0.62';
            card.style.borderColor = 'rgba(245, 158, 11, 0.35)';
        }

        const trigOpts = TUTORIAL_TRIGGERS.map(t =>
            `<option value="${t.value}" ${step.trigger === t.value ? 'selected' : ''}>${t.label}</option>`
        ).join('');
        const emoOpts = TUTORIAL_EMOTIONS.map(e =>
            `<option value="${e.value}" ${step.emotion === e.value ? 'selected' : ''}>${e.label}</option>`
        ).join('');
        const hudOpts = TUTORIAL_HUD_HIGHLIGHTS.map(h =>
            `<option value="${h.value}" ${(step.highlightHud || '') === h.value ? 'selected' : ''}>${h.label}</option>`
        ).join('');

        card.innerHTML = `
            <div class="quest-card-header" onclick="toggleTutorialStepCollapse(${idx})" style="display:flex; justify-content:space-between; align-items:center; gap:1rem; cursor:pointer; user-select:none;">
                <div style="display:flex; align-items:center; gap:10px; min-width:0;">
                    <span class="quest-card-chevron ${isCollapsed ? 'collapsed' : ''}" style="display:inline-block; transition:transform 0.2s; transform:${isCollapsed ? 'rotate(-90deg)' : 'rotate(0deg)'};">▼</span>
                    <span class="card-tag" style="background:rgba(6,182,212,0.15); color:var(--accent); padding:3px 9px; border-radius:6px;">#${idx + 1}</span>
                    <strong style="color:var(--text); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${escapeHtmlAttr(step.title || 'Paso sin título')}</strong>
                    <span style="font-size:0.75rem; color:var(--text-dim); font-family:'JetBrains Mono';">[${escapeHtmlAttr(step.trigger || 'manual_next')}]</span>
                </div>
                <div style="display:flex; gap:6px; align-items:center;" onclick="event.stopPropagation()">
                    <button type="button" onclick="toggleTutorialStepVisibility(${idx})" title="${isHidden ? 'Mostrar paso en el juego' : 'Ocultar paso en el juego'}"
                        style="background:rgba(0,0,0,0.28); border:1px solid ${isHidden ? 'rgba(255,159,10,0.45)' : 'rgba(0,210,255,0.4)'}; border-radius:6px; color:${isHidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.72rem; font-weight:700; padding:4px 9px;">
                        ${isHidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                    </button>
                    <button type="button" class="btn btn-secondary" style="padding:4px 8px; font-size:0.72rem;" onclick="moveTutorialStep(${idx}, -1)" ${idx === 0 ? 'disabled' : ''} title="Subir paso">▲</button>
                    <button type="button" class="btn btn-secondary" style="padding:4px 8px; font-size:0.72rem;" onclick="moveTutorialStep(${idx}, 1)" ${idx === tc.steps.length - 1 ? 'disabled' : ''} title="Bajar paso">▼</button>
                    <button type="button" class="btn btn-danger" style="padding:4px 10px; font-size:0.72rem;" onclick="removeTutorialStep(${idx})">✕</button>
                </div>
            </div>

            <div class="quest-card-body ${isCollapsed ? 'collapsed' : ''}" style="margin-top:${isCollapsed ? '0' : '1.1rem'}; display:${isCollapsed ? 'none' : 'block'};">
                <div class="form-grid" style="grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));">
                    <div class="field">
                        <label>ID del Paso</label>
                        <input type="text" value="${escapeHtmlAttr(step.id || '')}"
                            onchange="config.tutorialConfig.steps[${idx}].id = this.value.trim()">
                    </div>
                    <div class="field">
                        <label>Título Visible del Paso</label>
                        <input type="text" value="${escapeHtmlAttr(step.title || '')}"
                            onchange="config.tutorialConfig.steps[${idx}].title = this.value; renderTutorial();">
                    </div>
                    <div class="field">
                        <label>Disparador para Avanzar (Trigger)</label>
                        <select onchange="config.tutorialConfig.steps[${idx}].trigger = this.value; renderTutorial();">
                            ${trigOpts}
                        </select>
                    </div>
                    <div class="field">
                        <label>Expresión / Actitud de la Mascota</label>
                        <select onchange="config.tutorialConfig.steps[${idx}].emotion = this.value">
                            ${emoOpts}
                        </select>
                    </div>
                    <div class="field">
                        <label>Resaltar Panel del HUD</label>
                        <select onchange="config.tutorialConfig.steps[${idx}].highlightHud = this.value">
                            ${hudOpts}
                        </select>
                    </div>
                    <div class="field">
                        <label>Etiqueta del Botón / Objetivo</label>
                        <input type="text" value="${escapeHtmlAttr(step.actionLabel || '')}"
                            placeholder="Ej: Siguiente / Mové tu nave"
                            onchange="config.tutorialConfig.steps[${idx}].actionLabel = this.value">
                    </div>
                    <div class="field full">
                        <label>Diálogo de la Mascota (Español Latinoamericano — teclas se resaltan en color; usá <code>{PLATFORM_SETTINGS_GUIDE}</code> para recomendación PC/Android)</label>
                        <textarea rows="3" style="width:100%; background:#020617; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:0.75rem; color:var(--text); font-family:'Outfit', sans-serif; resize:vertical;"
                            onchange="config.tutorialConfig.steps[${idx}].dialogue = this.value">${escapeHtmlAttr(step.dialogue || '')}</textarea>
                    </div>
                    <div class="field full" style="background:rgba(0,0,0,0.22); border:1px solid rgba(255,255,255,0.08); border-radius:10px; padding:0.85rem;">
                        <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:0.65rem; gap:8px; flex-wrap:wrap;">
                            <label style="margin:0; color:var(--accent);">🎯 Misiones / Objetivos con Check (si agregás 1 o más, el piloto debe completar TODOS para avanzar)</label>
                            <button type="button" class="btn btn-primary" style="padding:4px 10px; font-size:0.72rem;" onclick="addTutorialObjective(${idx})">+ AGREGAR CHECK</button>
                        </div>
                        <div style="display:flex; flex-direction:column; gap:6px;">
                            ${renderTutorialObjectivesHtml(idx, step)}
                        </div>
                    </div>
                </div>
            </div>
        `;
        stepsContainer.appendChild(card);
    });
};

window.toggleTutorialStepVisibility = function(idx) {
    const tc = ensureTutorialConfig();
    if (!tc.steps[idx]) return;
    tc.steps[idx].hidden = !tc.steps[idx].hidden;
    renderTutorial();
};

window.toggleTutorialStepCollapse = function(idx) {
    window._tutorialCollapsed[idx] = !window._tutorialCollapsed[idx];
    renderTutorial();
};

function renderTutorialObjectivesHtml(stepIdx, step) {
    const objs = Array.isArray(step.objectives) ? step.objectives : [];
    if (objs.length === 0) {
        return `<div style="font-size:0.78rem; color:var(--text-dim);">Sin checklist múltiple — usa el "Disparador para Avanzar" único de arriba.</div>`;
    }
    const interactiveTrigs = TUTORIAL_TRIGGERS.filter(t => t.value !== 'on_login' && t.value !== 'manual_next');
    return objs.map((o, oIdx) => {
        const opts = interactiveTrigs.map(t =>
            `<option value="${t.value}" ${o.trigger === t.value ? 'selected' : ''}>${t.label}</option>`
        ).join('');
        return `
            <div style="display:flex; gap:8px; align-items:center; flex-wrap:wrap;">
                <span style="color:var(--accent); font-family:'JetBrains Mono'; font-size:0.75rem;">☐ #${oIdx + 1}</span>
                <select style="min-width:220px; flex:1;" onchange="config.tutorialConfig.steps[${stepIdx}].objectives[${oIdx}].trigger = this.value">
                    ${opts}
                </select>
                <input type="text" style="min-width:220px; flex:1.4;" placeholder="Texto del objetivo (ej: Frená con la tecla S)"
                    value="${escapeHtmlAttr(o.label || '')}"
                    onchange="config.tutorialConfig.steps[${stepIdx}].objectives[${oIdx}].label = this.value">
                <button type="button" class="btn btn-danger" style="padding:4px 8px; font-size:0.72rem;" onclick="removeTutorialObjective(${stepIdx}, ${oIdx})">✕</button>
            </div>
        `;
    }).join('');
}

window.addTutorialObjective = function(stepIdx) {
    const tc = ensureTutorialConfig();
    const step = tc.steps[stepIdx];
    if (!step) return;
    if (!Array.isArray(step.objectives)) step.objectives = [];
    step.objectives.push({ trigger: 'player_move', label: '' });
    renderTutorial();
};

window.removeTutorialObjective = function(stepIdx, objIdx) {
    const tc = ensureTutorialConfig();
    const step = tc.steps[stepIdx];
    if (!step || !Array.isArray(step.objectives)) return;
    step.objectives.splice(objIdx, 1);
    renderTutorial();
};

window.toggleAllTutorialSteps = function(collapse) {
    const tc = ensureTutorialConfig();
    tc.steps.forEach((_, idx) => { window._tutorialCollapsed[idx] = !!collapse; });
    renderTutorial();
};

window.addTutorialStep = function() {
    const tc = ensureTutorialConfig();
    const num = tc.steps.length + 1;
    tc.steps.push({
        id: `paso_${num}`,
        title: `Nuevo Paso ${num}`,
        hidden: false,
        trigger: 'manual_next',
        dialogue: 'Escribí acá el diálogo breve y directo que le va a mostrar la mascota al jugador.',
        emotion: 'explain',
        actionLabel: 'Continuar',
        highlightHud: ''
    });
    window._tutorialCollapsed[tc.steps.length - 1] = false;
    renderTutorial();
};

window.removeTutorialStep = function(idx) {
    const tc = ensureTutorialConfig();
    tc.steps.splice(idx, 1);
    window._tutorialCollapsed = {};
    renderTutorial();
};

window.moveTutorialStep = function(idx, dir) {
    const tc = ensureTutorialConfig();
    const nextIdx = idx + dir;
    if (nextIdx < 0 || nextIdx >= tc.steps.length) return;
    const tmp = tc.steps[idx];
    tc.steps[idx] = tc.steps[nextIdx];
    tc.steps[nextIdx] = tmp;
    renderTutorial();
};

window.triggerTutorialGlbUpload = function() {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.glb';
    input.onchange = async (e) => {
        const file = e.target.files && e.target.files[0];
        if (!file) return;
        const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';
        try {
            // 1. Si el archivo ya existe dentro de descon/assets, resolvemos su ruta sin duplicarlo
            const findRes = await fetch(`${activeURL}/api/find-asset?fileName=${encodeURIComponent(file.name)}`, {
                headers: window.getAdminAuthHeaders()
            });
            const findJson = await findRes.json();
            if (findJson && findJson.success && findJson.path) {
                config.tutorialConfig.companionGlb = findJson.path;
                renderTutorial();
                if (typeof showToast === 'function') showToast(`GLB vinculado: ${findJson.path}`, 'success');
                return;
            }
        } catch (err) {
            console.warn('[TUTORIAL-GLB] find-asset falló, intentando upload directo:', err);
        }

        // 2. Si no existe aún en el proyecto, lo subimos directamente a descon/assets/Tutorial/
        const reader = new FileReader();
        reader.onload = async () => {
            try {
                const base64Data = String(reader.result || '').split(',')[1];
                const upRes = await fetch(`${activeURL}/api/upload-asset`, {
                    method: 'POST',
                    headers: window.getAdminAuthHeaders({ 'Content-Type': 'application/json' }),
                    body: JSON.stringify({
                        fileName: file.name,
                        fileData: base64Data,
                        folder: 'Tutorial'
                    })
                });
                const upJson = await upRes.json();
                if (upJson && upJson.success && upJson.path) {
                    config.tutorialConfig.companionGlb = upJson.path;
                    renderTutorial();
                    if (typeof showToast === 'function') showToast(`GLB subido a ${upJson.path}`, 'success');
                } else {
                    alert('Error al subir el GLB: ' + (upJson?.error || 'Respuesta inválida del servidor'));
                }
            } catch (uploadErr) {
                console.error(uploadErr);
                alert('No se pudo subir el GLB al servidor local (' + activeURL + ').');
            }
        };
        reader.readAsDataURL(file);
    };
    input.click();
};
