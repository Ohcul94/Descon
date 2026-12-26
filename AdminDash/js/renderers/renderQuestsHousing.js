// Renderizado de Housing, Misiones y Catálogo/Picker Inline de Ítems (extraído de renderModes.js)

window.renderHousing = function() {
    if (!config.housingConfig) {
        config.housingConfig = JSON.parse(JSON.stringify(DEFAULT_HOUSING_CONFIG));
    }
    const hc = config.housingConfig;
    
    // Rellenar campos globales
    const minLvlInput = document.getElementById('housing-min-level');
    if (minLvlInput) minLvlInput.value = hc.levelRequired || 1;
    
    const costInput = document.getElementById('housing-cost');
    if (costInput) costInput.value = hc.cost || 0;
    
    const currencySelect = document.getElementById('housing-currency');
    if (currencySelect) currencySelect.value = hc.currency || 'hubs';
    
    const gridSizeInput = document.getElementById('housing-grid-size');
    if (gridSizeInput) gridSizeInput.value = hc.gridSize || 10;
    
    // Render catálogo de items
    const list = document.getElementById('housing-items-list');
    if (!list) return;
    list.innerHTML = '';
    
    const f = getFilter();
    
    (hc.placeableItems || []).forEach((item, idx) => {
        if (f && !item.name.toLowerCase().includes(f) && !item.id.toLowerCase().includes(f)) return;
        
        const div = document.createElement('div');
        div.className = 'card';
        div.style.background = 'rgba(255,255,255,0.02)';
        div.style.padding = '1.5rem';
        div.style.border = '1px solid rgba(255,255,255,0.05)';
        div.style.position = 'relative';
        
        div.innerHTML = `
            <div style="position:absolute; top:15px; right:15px;">
                <button class="btn btn-secondary" style="background:var(--danger); border:none; padding:4px 10px;" onclick="removeHousingItem(${idx})">✕ ELIMINAR</button>
            </div>
            <div class="form-grid" style="display:grid; grid-template-columns: 1fr 1fr 1fr 1fr; gap:15px;">
                <div class="field"><label>ID Objeto</label><input type="text" value="${item.id}" onchange="config.housingConfig.placeableItems[${idx}].id = this.value"></div>
                <div class="field"><label>Nombre</label><input type="text" value="${item.name}" onchange="config.housingConfig.placeableItems[${idx}].name = this.value"></div>
                <div class="field"><label>Costo</label><input type="number" value="${item.cost}" onchange="config.housingConfig.placeableItems[${idx}].cost = parseInt(this.value)"></div>
                <div class="field">
                    <label>Moneda</label>
                    <select onchange="config.housingConfig.placeableItems[${idx}].currency = this.value" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%; cursor:pointer;">
                        <option value="hubs" ${item.currency === 'hubs' ? 'selected' : ''}>HUBS</option>
                        <option value="ohcu" ${item.currency === 'ohcu' ? 'selected' : ''}>OHCU</option>
                    </select>
                </div>
            </div>
            
            <div class="field full" style="margin-top:15px;">
                <label>Ruta Modelo 3D (.glb)</label>
                <div style="display:flex; gap:8px; align-items:center; width:100%;">
                    <input type="text" value="${item.model}" onchange="config.housingConfig.placeableItems[${idx}].model = this.value" style="font-family:'JetBrains Mono'; flex-grow:1; margin:0;">
                    <button class="btn btn-primary" style="padding:8px 12px; font-size:0.75rem; flex-shrink:0; background:var(--accent); border-color:var(--accent);" onclick="triggerAssetUpload(${idx}, 'housing_glb')">📁 SELECCIONAR GLB</button>
                </div>
            </div>

            <h5 style="color:var(--accent); margin:15px 0 5px; font-size:0.75rem; border-bottom:1px solid rgba(6,182,212,0.15); padding-bottom:2px;">⚙️ ROTACIÓN 3D INICIAL</h5>
            <div class="form-grid" style="grid-template-columns: 1fr 1fr 1fr 1fr; gap:10px; margin-bottom:15px; display:grid; align-items:center;">
                <div class="field"><label>Rotación X (grados)</label><input type="number" value="${item.rotX || 0}" onchange="config.housingConfig.placeableItems[${idx}].rotX = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Rotación Y (grados)</label><input type="number" value="${item.rotY || 0}" onchange="config.housingConfig.placeableItems[${idx}].rotY = parseFloat(this.value) || 0"></div>
                <div class="field"><label>Rotación Z (grados)</label><input type="number" value="${item.rotZ || 0}" onchange="config.housingConfig.placeableItems[${idx}].rotZ = parseFloat(this.value) || 0"></div>
                <div class="field" style="display:flex; align-items:center; gap:10px; border:none; background:transparent; margin-top:20px; padding:0;">
                    <input type="checkbox" id="item-light-${idx}" ${item.isLight ? 'checked' : ''} onchange="config.housingConfig.placeableItems[${idx}].isLight = this.checked">
                    <label for="item-light-${idx}" style="margin-bottom:0; cursor:pointer; font-weight:bold;">¿Luz Dinámica?</label>
                </div>
            </div>
        `;
        list.appendChild(div);
    });
};

window.addHousingItem = function() {
    if (!config.housingConfig.placeableItems) config.housingConfig.placeableItems = [];
    config.housingConfig.placeableItems.push({
        id: "decor_" + Date.now().toString().slice(-4),
        name: "Nuevo Objeto 3D",
        cost: 100,
        currency: "hubs",
        model: "res://assets/3d/decor.glb",
        rotX: 0,
        rotY: 0,
        rotZ: 0,
        isLight: false
    });
    renderHousing();
};

window.removeHousingItem = function(idx) {
    if (!config.housingConfig.placeableItems) return;
    config.housingConfig.placeableItems.splice(idx, 1);
    renderHousing();
};

if (!window._questCollapsed) window._questCollapsed = {};
window.toggleQuestCollapse = function(idx) {
    window._questCollapsed[idx] = !window._questCollapsed[idx];
    const chevron = document.getElementById('qchevron-' + idx);
    const body = document.getElementById('qbody-' + idx);
    if (chevron) chevron.classList.toggle('collapsed', !!window._questCollapsed[idx]);
    if (body) body.classList.toggle('collapsed', !!window._questCollapsed[idx]);
};
window.toggleAllQuests = function(collapse) {
    config.questsConfig.forEach((_, i) => { window._questCollapsed[i] = collapse; });
    renderQuests();
};

window.renderQuests = function() {
    if (!config.questsConfig) {
        config.questsConfig = JSON.parse(JSON.stringify(DEFAULT_QUESTS_CONFIG));
    }
    if (!config.questsGlobalConfig) {
        config.questsGlobalConfig = JSON.parse(JSON.stringify(DEFAULT_QUESTS_GLOBAL_CONFIG));
    }

    const maxActiveInput = document.getElementById('quests-max-active');
    if (maxActiveInput) {
        maxActiveInput.value = config.questsGlobalConfig.maxActiveQuests || 3;
    }
    
    const list = document.getElementById('quests-list');
    if (!list) return;
    list.innerHTML = '';
    
    const catOptionsHTML = window.getItemPickerCategoryOptions();
    
    const f = getFilter();
    
    config.questsConfig.forEach((quest, idx) => {
        if (f && !quest.name.toLowerCase().includes(f) && !quest.id.toLowerCase().includes(f) && !quest.desc.toLowerCase().includes(f)) return;
        
        const isCollapsed = !!window._questCollapsed[idx];
        
        const div = document.createElement('div');
        div.className = 'card';
        div.style.background = 'rgba(255,255,255,0.02)';
        div.style.padding = '0';
        div.style.border = '1px solid rgba(255,255,255,0.05)';
        div.style.position = 'relative';
        
        // Items render helper
        if (!quest.reward) quest.reward = { exp: 0, hubs: 0, ohcu: 0, items: [], unlocks: [] };
        if (!quest.reward.items) quest.reward.items = [];
        if (!quest.reward.unlocks) quest.reward.unlocks = [];
        if (quest.portalGate === undefined) quest.portalGate = "";

        // Estado del desplegable inline de ítems para esta misión
        const ip = window._inlineItemPicker;
        const ipOpen = !!(ip && ip.open && ip.idx === idx);
        const ipQuery = ipOpen ? (ip.query || '') : '';
        
        let rewardItemsHTML = (quest.reward.items || []).map((item, itemIdx) => {
            const iname = getItemCatalogName(item.id);
            const isKnown = window.getMasterItemCatalog().some(c => c.id === String(item.id));
            const isEditingThis = !!(ip && ip.open && ip.idx === idx && ip.itemIdx === itemIdx);
            return `
            <div style="display:flex; gap:8px; align-items:center; margin-bottom:5px; background:${isEditingThis ? 'rgba(0,210,255,0.12)' : 'rgba(255,255,255,0.02)'}; padding:5px; border-radius:6px; border:1px solid ${isEditingThis ? 'rgba(0,210,255,0.35)' : 'transparent'};">
                <div onclick="toggleInlineItemPicker(${idx}, ${itemIdx})" title="Clic para cambiar este ítem" style="flex:2; min-width:0; cursor:pointer; border-radius:6px; padding:4px 6px; transition:background 0.15s; ${isEditingThis ? 'background:rgba(0,210,255,0.08);' : ''}" onmouseover="if(!${isEditingThis}) this.style.background='rgba(0,210,255,0.08)'" onmouseout="if(!${isEditingThis}) this.style.background='transparent'">
                    <div style="font-size:0.78rem; color:#fff; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${iname}</div>
                    <div style="font-size:0.62rem; color:${isKnown ? '#5fd' : '#e88'}; font-family:'JetBrains Mono';">${item.id || '(sin id)'}</div>
                </div>
                <div class="field" style="margin:0; flex:1;" onclick="event.stopPropagation()"><label style="font-size:9px;">Cant.</label><input type="number" min="1" value="${item.qty}" style="font-size:0.75rem; padding:4px;" onchange="config.questsConfig[${idx}].reward.items[${itemIdx}].qty = Math.floor(Math.max(1, parseInt(this.value) || 1))"></div>
                <button class="btn" style="background:var(--danger); border:none; padding:4px 8px; font-size:10px; margin-top:15px; cursor:pointer;" onclick="event.stopPropagation(); config.questsConfig[${idx}].reward.items.splice(${itemIdx}, 1); renderQuests();" title="Quitar ítem">✕</button>
            </div>`;
        }).join('');

        // v600.0: Render de desbloqueos de recompensa (🔓)
        let unlockRowsHTML = (quest.reward.unlocks || []).map((u, uIdx) => {
            const uType = String(u.type || 'generic').toLowerCase();
            let targetField = '';
            if (uType === 'map') {
                let opts = `<option value="" ${!u.targetId ? 'selected' : ''}>-- Mapa --</option>`;
                for (let mid in config.mapsConfig) {
                    opts += `<option value="${mid}" ${String(u.targetId) === String(mid) ? 'selected' : ''}>[Sector ${mid}] ${config.mapsConfig[mid].name}</option>`;
                }
                targetField = `<select style="flex:2; min-width:130px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].targetId = this.value">${opts}</select>`;
            } else if (uType === 'skill') {
                let opts = `<option value="" ${!u.targetId ? 'selected' : ''}>-- Habilidad --</option>`;
                for (let sName in config.skillsData) {
                    opts += `<option value="${reqAttrEscape(sName)}" ${String(u.targetId) === String(sName) ? 'selected' : ''}>${reqAttrEscape((config.skillsData[sName].name || sName))}</option>`;
                }
                targetField = `<select style="flex:2; min-width:130px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].targetId = this.value">${opts}</select>`;
            } else if (uType === 'talent') {
                const lockedTalents = (config.talentsLockedConfig || []);
                if (lockedTalents.length > 0) {
                    let opts = `<option value="" ${!u.targetId ? 'selected' : ''}>-- Talento sellado --</option>`;
                    lockedTalents.forEach((t, ti) => {
                        const tKey = `${t.category}:${t.index}`;
                        opts += `<option value="${tKey}" ${String(u.targetId) === tKey ? 'selected' : ''}>⭐ ${reqAttrEscape(t.name || tKey)} (${tKey})</option>`;
                    });
                    targetField = `<select style="flex:2; min-width:130px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].targetId = this.value">${opts}</select>`;
                } else {
                    targetField = `<input type="text" value="${reqAttrEscape(u.targetId || '')}" placeholder="categoria:indice (ej: combat:0)" title="Primero declara talentos sellados en la pestaña Talentos" style="flex:2; min-width:130px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].targetId = this.value">`;
                }
            } else {
                const ph = (uType === 'item') ? 'ID del ítem (ej: w_laser_1)' : 'Clave personalizada';
                targetField = `<input type="text" value="${reqAttrEscape(u.targetId || '')}" placeholder="${ph}" style="flex:2; min-width:130px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].targetId = this.value">`;
            }
            const typeOptions = Object.keys(UNLOCK_TYPES_LIB).map(k => `<option value="${k}" ${uType === k ? 'selected' : ''}>${UNLOCK_TYPES_LIB[k].label}</option>`).join('');
            return `
                <div style="display:flex; gap:8px; align-items:center; margin-bottom:6px; background:rgba(255,255,255,0.02); padding:6px; border-radius:6px; flex-wrap:wrap;">
                    <select style="flex:1; min-width:120px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].type = this.value; config.questsConfig[${idx}].reward.unlocks[${uIdx}].targetId = ''; renderQuests();">${typeOptions}</select>
                    ${targetField}
                    <input type="text" value="${reqAttrEscape(u.label || '')}" placeholder="Nombre visible" title="Nombre que verá el jugador" style="flex:1; min-width:110px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.questsConfig[${idx}].reward.unlocks[${uIdx}].label = this.value">
                    <button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:11px;" title="Quitar desbloqueo" onclick="config.questsConfig[${idx}].reward.unlocks.splice(${uIdx}, 1); renderQuests();">✕</button>
                </div>`;
        }).join('');

        // Generar Select HTML para Objetivo según el tipo
        let targetSelectorHTML = '';
        if (quest.targetType === 'explore') {
            let mapOptions = `<option value="" ${!quest.targetId ? 'selected' : ''}>-- Seleccionar Mapa --</option>`;
            for (let mapId in config.mapsConfig) {
                mapOptions += `<option value="${mapId}" ${String(quest.targetId).trim().toLowerCase() === String(mapId).trim().toLowerCase() ? 'selected' : ''}>[Sector ${mapId}] ${config.mapsConfig[mapId].name}</option>`;
            }
            targetSelectorHTML = `
                <div class="field">
                    <label>Mapa a Explorar</label>
                    <select onchange="config.questsConfig[${idx}].targetId = this.value; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                        ${mapOptions}
                    </select>
                </div>
                <div class="form-grid" style="grid-template-columns: 1fr 1fr; gap:10px; width: 100%;">
                    <div class="field"><label>Coordenada X (Opcional)</label><input type="number" value="${quest.targetX !== undefined ? quest.targetX : ''}" placeholder="Ej: 2000" onchange="config.questsConfig[${idx}].targetX = this.value ? Math.floor(parseInt(this.value)) : undefined"></div>
                    <div class="field"><label>Coordenada Y (Opcional)</label><input type="number" value="${quest.targetY !== undefined ? quest.targetY : ''}" placeholder="Ej: 2000" onchange="config.questsConfig[${idx}].targetY = this.value ? Math.floor(parseInt(this.value)) : undefined"></div>
                </div>
            `;
        } else if (quest.targetType === 'kill') {
            let enemyOptions = `<option value="" ${!quest.targetId ? 'selected' : ''}>-- Seleccionar Enemigo --</option>`;
            for (let enemyId in config.enemyModels) {
                // Traer absolutamente todos los monstruos incluyendo sub-tiers (1-D, 2-C, etc)
                enemyOptions += `<option value="${enemyId}" ${String(quest.targetId).trim().toLowerCase() === String(enemyId).trim().toLowerCase() ? 'selected' : ''}>[ID ${enemyId}] ${config.enemyModels[enemyId].name}</option>`;
            }
            targetSelectorHTML = `
                <div class="field">
                    <label>Monstruo / Enemigo</label>
                    <select onchange="config.questsConfig[${idx}].targetId = this.value; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                        ${enemyOptions}
                    </select>
                </div>
            `;
        } else if (quest.targetType === 'event') {
            const eventOptions = `
                <option value="" ${!quest.targetId ? 'selected' : ''}>-- Seleccionar Evento --</option>
                <option value="extraction_win" ${String(quest.targetId).trim().toLowerCase() === 'extraction_win' ? 'selected' : ''}>🏆 Ganar Extracción (F2)</option>
                <option value="altar_defense_win" ${String(quest.targetId).trim().toLowerCase() === 'altar_defense_win' ? 'selected' : ''}>🗼 Completar Defensa del Altar</option>
                <option value="arena_win" ${String(quest.targetId).trim().toLowerCase() === 'arena_win' ? 'selected' : ''}>⚔️ Ganar Arena PVP</option>
            `;
            targetSelectorHTML = `
                <div class="field">
                    <label>Evento Requerido</label>
                    <select onchange="config.questsConfig[${idx}].targetId = this.value; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                        ${eventOptions}
                    </select>
                </div>
            `;
        } else if (quest.targetType === 'housing') {
            let housingOptions = `<option value="" ${!quest.targetId ? 'selected' : ''}>-- Seleccionar Objeto --</option>`;
            if (config.housingConfig && Array.isArray(config.housingConfig.placeableItems)) {
                config.housingConfig.placeableItems.forEach(item => {
                    housingOptions += `<option value="${item.id}" ${String(quest.targetId).trim().toLowerCase() === String(item.id).trim().toLowerCase() ? 'selected' : ''}>🏠 ${item.name} (ID: ${item.id})</option>`;
                });
            }
            targetSelectorHTML = `
                <div class="field">
                    <label>Objeto de Housing</label>
                    <select onchange="config.questsConfig[${idx}].targetId = this.value; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                        ${housingOptions}
                    </select>
                </div>
            `;
        } else {
            // Recolectar items o genérico
            targetSelectorHTML = `
                <div class="field">
                    <label>ID del Ítem</label>
                    <input type="text" value="${quest.targetId || ''}" placeholder="Ej: w_laser_1" onchange="config.questsConfig[${idx}].targetId = this.value">
                </div>
            `;
        }

        // v600.2: Portal específico a sellar — formato "zona|etiqueta" (ej: "2|Puerta Norte")
        // Si no hay "|" → sella TODO el acceso al sector (compatibilidad con v600.1)
        const pgRaw = String(quest.portalGate || '');
        const pgParts = pgRaw.split('|');
        const pgZone = pgParts[0] || '';
        const pgLabel = pgParts.length > 1 ? pgParts.slice(1).join('|') : '';

        let pgZoneOptions = `<option value="" ${!pgZone ? 'selected' : ''}>-- Sector donde está el portal --</option>`;
        for (let mapId in config.mapsConfig) {
            pgZoneOptions += `<option value="${mapId}" ${String(pgZone) === String(mapId) ? 'selected' : ''}>[Sector ${mapId}] ${config.mapsConfig[mapId].name}</option>`;
        }

        let pgPortalOptions = '<option value="" disabled>Primero elegí el sector</option>';
        let pgDest = '';
        if (pgZone) {
            const zoneDoors = (config.mapsConfig[pgZone]?.objects || []).filter(o => o && o.type === 'door');
            const pgZoneOnlyMatch = (pgRaw === String(pgZone) || pgRaw === String(pgZone) + '|');
            pgPortalOptions = `<option value="${pgZone}" ${pgZoneOnlyMatch && !pgLabel ? 'selected' : ''}>🚫 Todo el acceso al Sector ${pgZone}</option>`;
            zoneDoors.forEach((d, di) => {
                const dLabel = String(d.label || ('Puerta ' + (di + 1)));
                const dDestName = d.targetZoneId ? `[Sector ${d.targetZoneId}] ${(config.mapsConfig[d.targetZoneId]?.name || '')}` : '?';
                const dVal = `${pgZone}|${dLabel}`;
                pgPortalOptions += `<option value="${dVal}" ${pgRaw === dVal ? 'selected' : ''}>🚪 ${dLabel} → ${dDestName}</option>`;
            });
            if (pgLabel) {
                const sealedDoor = zoneDoors.find(d => String(d.label || '') === pgLabel);
                if (sealedDoor && sealedDoor.targetZoneId) pgDest = String(sealedDoor.targetZoneId);
            }
            if (zoneDoors.length === 0) pgPortalOptions += '<option value="" disabled>⚠️ No hay portales (puertas) en este sector</option>';
        }

        let portalGateHint = 'El portal queda SELLADO SIEMPRE mientras exista esta misión configurada, y se desbloquea al COMPLETARLA (no hace falta aceptarla). Elegí "Todo el acceso" para bloquear todo el sector, o un portal específico para sellar SOLO ese portal (los demás siguen funcionando). Si quitás el portalGate, el portal queda libre.';
        if (pgLabel) portalGateHint = `🔒 Sella SIEMPRE el portal "${pgLabel}" del Sector ${pgZone} (los demás portales del sector siguen funcionando). Se desbloquea solo al completar esta misión.`;
        else if (pgZone) portalGateHint = `🔒 Sella SIEMPRE todo el acceso al Sector ${pgZone}. Se desbloquea solo al completar esta misión.`;
        if (quest.targetType === 'explore' && pgDest && String(quest.targetId) === pgDest) {
            portalGateHint = '⚠️ El objetivo de la misión es explorar el mismo destino del portal sellado: se permitirá la entrada (no se auto-bloquea).';
        }

        const targetTypeLabels = { kill: '⚔️ Matar', collect: '📦 Recolectar', explore: '🗺️ Explorar', event: '🏆 Evento', housing: '🏠 Housing' };
        const targetTypeLabel = targetTypeLabels[quest.targetType] || quest.targetType;
        const targetSummary = quest.targetId ? `${targetTypeLabel} ${quest.targetAmount || 1}x ${quest.targetId}` : targetTypeLabel;

        div.innerHTML = `
            <div class="quest-card-header" onclick="toggleQuestCollapse(${idx})">
                <span id="qchevron-${idx}" class="quest-card-chevron ${isCollapsed ? 'collapsed' : ''}">▼</span>
                <div class="quest-card-summary">
                    <span class="qcs-id">${quest.id || '?'}</span>
                    <span class="qcs-name">${quest.name || 'Sin nombre'}</span>
                    <span class="qcs-type" data-type="${quest.type}">${quest.type === 'story' ? 'Historia' : quest.type === 'daily' ? 'Diaria' : 'Semanal'}</span>
                    <span class="qcs-target">${targetSummary}</span>
                </div>
                <button class="btn btn-secondary" style="background:var(--danger); border:none; padding:4px 10px; font-size:0.7rem; white-space:nowrap; pointer-events:auto;" onclick="event.stopPropagation(); removeQuest(${idx})">✕ ELIMINAR</button>
            </div>
            <div id="qbody-${idx}" class="quest-card-body ${isCollapsed ? 'collapsed' : ''}" style="padding: 0 1.5rem 1.5rem 1.5rem;">
                <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:15px;">
                    <div class="form-grid" style="grid-template-columns: 1fr 1fr 1fr; gap:15px; flex:1;">
                        <div class="field"><label>ID Misión</label><input type="text" value="${quest.id}" onchange="config.questsConfig[${idx}].id = this.value"></div>
                        <div class="field"><label>Nombre</label><input type="text" value="${quest.name}" onchange="config.questsConfig[${idx}].name = this.value"></div>
                        <div class="field">
                            <label>Clasificación</label>
                            <select onchange="config.questsConfig[${idx}].type = this.value; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                                <option value="story" ${quest.type === 'story' ? 'selected' : ''}>Historia 📖</option>
                                <option value="daily" ${quest.type === 'daily' ? 'selected' : ''}>Diaria ⏳</option>
                                <option value="weekly" ${quest.type === 'weekly' ? 'selected' : ''}>Semanal 📅</option>
                            </select>
                        </div>
                    </div>
                </div>

                <div class="field" style="margin-top:12px;"><label>Descripción</label><input type="text" value="${quest.desc}" onchange="config.questsConfig[${idx}].desc = this.value"></div>

                <div style="display:grid; grid-template-columns: 1.15fr 1fr; gap:1.5rem; margin-top:1.5rem;">
                    <!-- ══ COLUMNA IZQUIERDA ══ -->
                    <div style="display:flex; flex-direction:column; gap:1.2rem;">
                        <!-- 🎯 OBJETIVO -->
                        <div style="border:1px solid rgba(0,210,255,0.15); border-radius:12px; padding:1rem 1.2rem; background:rgba(0,210,255,0.03);">
                            <h4 style="color:var(--accent); font-size:0.8rem; font-weight:bold; margin-bottom:12px;">🎯 OBJETIVO DE LA MISIÓN</h4>
                            <div class="form-grid" style="grid-template-columns: 1fr; gap:12px;">
                                <div class="field">
                                    <label>Tipo de Objetivo</label>
                                    <select onchange="config.questsConfig[${idx}].targetType = this.value; config.questsConfig[${idx}].targetId = ''; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                                        <option value="kill" ${quest.targetType === 'kill' ? 'selected' : ''}>⚔️ Matar Enemigos</option>
                                        <option value="collect" ${quest.targetType === 'collect' ? 'selected' : ''}>📦 Recolectar Ítems</option>
                                        <option value="explore" ${quest.targetType === 'explore' ? 'selected' : ''}>🗺️ Explorar Zona</option>
                                        <option value="event" ${quest.targetType === 'event' ? 'selected' : ''}>🏆 Evento Especial</option>
                                        <option value="housing" ${quest.targetType === 'housing' ? 'selected' : ''}>🏠 Colocar Housing</option>
                                    </select>
                                </div>
                                ${targetSelectorHTML}
                                <div class="field">
                                    <label>Cantidad Requerida</label>
                                    <input type="number" value="${quest.targetAmount || 1}" onchange="config.questsConfig[${idx}].targetAmount = Math.floor(Math.max(1, parseInt(this.value) || 1))">
                                </div>
                            </div>
                        </div>

                    </div>

                    <!-- ══ COLUMNA DERECHA: RECOMPENSAS ══ -->
                    <div style="border:1px solid rgba(0,255,170,0.15); border-radius:12px; padding:1rem 1.2rem; background:rgba(0,255,170,0.03); align-self:start;">
                        <h4 style="color:var(--success); font-size:0.8rem; font-weight:bold; margin-bottom:12px;">🎁 RECOMPENSAS</h4>
                        <div class="form-grid" style="grid-template-columns: 1fr 1fr 1fr; gap:10px; margin-bottom:15px;">
                            <div class="field"><label>EXP</label><input type="number" value="${quest.reward.exp}" onchange="config.questsConfig[${idx}].reward.exp = Math.floor(Math.max(0, parseInt(this.value) || 0))"></div>
                            <div class="field"><label>HUBS</label><input type="number" value="${quest.reward.hubs}" onchange="config.questsConfig[${idx}].reward.hubs = Math.floor(Math.max(0, parseInt(this.value) || 0))"></div>
                            <div class="field"><label>OHCU</label><input type="number" value="${quest.reward.ohcu}" onchange="config.questsConfig[${idx}].reward.ohcu = Math.floor(Math.max(0, parseInt(this.value) || 0))"></div>
                        </div>

                        <div>
                            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                                <label style="font-size:0.75rem; color:#aaa; font-weight:bold;">📦 Ítems Recompensa</label>
                                <button class="btn btn-primary" style="padding:3px 10px; font-size:0.7rem;" onclick="toggleInlineItemPicker(${idx})">+ Agregar Ítem</button>
                            </div>
                            <div style="max-height:120px; overflow-y:auto; padding-right:5px;">
                                ${rewardItemsHTML}
                            </div>
                            <div id="item-inline-picker-${idx}" style="display:${ipOpen ? 'block' : 'none'}; margin-top:8px; border:1px solid rgba(0,210,255,0.25); border-radius:10px; padding:10px; background:rgba(0,210,255,0.05);">
                                <div id="item-inline-mode-${idx}" style="display:none; font-size:0.72rem; color:#9fe; font-weight:bold; margin-bottom:8px; padding:6px 10px; background:rgba(0,210,255,0.1); border-radius:6px;"></div>
                                <input id="item-inline-search-${idx}" type="text" placeholder="🔍 Buscar por nombre o ID (ej: Arma Laser)..." value="${ipQuery}" oninput="updateInlineItemPickerQuery(${idx}, this.value)" style="width:100%; box-sizing:border-box; background:rgba(255,255,255,0.06); border:1px solid rgba(255,255,255,0.14); border-radius:8px; padding:10px 14px; color:white; font-size:0.9rem; outline:none; margin-bottom:8px;">
                                <select id="item-inline-cat-${idx}" onchange="updateInlineItemPickerCat(${idx}, this.value)" style="width:100%; box-sizing:border-box; background:#0b0f19; border:1px solid rgba(255,255,255,0.12); color:white; padding:8px 12px; border-radius:8px; font-size:0.85rem; cursor:pointer; margin-bottom:8px;">
                                    ${catOptionsHTML}
                                </select>
                                <div id="item-inline-list-${idx}" style="max-height:240px; overflow-y:auto; display:flex; flex-direction:column; gap:6px; padding-right:4px;"></div>
                                <div style="margin-top:8px; text-align:right;">
                                    <button class="btn btn-secondary" style="padding:4px 14px; font-size:0.72rem;" onclick="toggleInlineItemPicker(${idx}, ${(ip && ip.itemIdx !== null && ip.itemIdx !== undefined) ? ip.itemIdx : 'null'})">CERRAR</button>
                                </div>
                            </div>
                            <div style="margin-top:10px; padding-top:10px; border-top:1px dashed rgba(255,255,255,0.1);">
                                <div style="display:flex; align-items:center; justify-content:space-between; gap:8px;">
                                    <label style="font-size:0.72rem; color:#9fe; font-weight:bold;">🎯 ¿Cuántos ítems puede elegir el usuario?</label>
                                    <input type="number" min="0" value="${quest.reward.selectableCount || 0}" style="width:64px; background:#0f172a; border:1px solid rgba(0,210,255,0.25); border-radius:6px; padding:4px 6px; color:white; font-size:0.78rem; text-align:center;" onchange="config.questsConfig[${idx}].reward.selectableCount = Math.max(0, parseInt(this.value) || 0); renderQuests();">
                                </div>
                                <div style="font-size:0.64rem; color:#889; margin-top:5px; line-height:1.45;">0 = se entregan <b>TODOS</b> automáticamente. Si ponés un número menor a la cantidad de ítems, al cobrar la misión el jugador elegirá esa cantidad (recompensa por elección).</div>
                            </div>
                        </div>

                        <div style="margin-top:1.2rem;">
                            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                                <label style="font-size:0.75rem; color:#ffd700; font-weight:bold;">🔓 DESBLOQUEOS DE RECOMPENSA</label>
                                <button class="btn btn-primary" style="padding:2px 8px; font-size:9px; background:rgba(255,215,0,0.1); border:1px solid rgba(255,215,0,0.3);" onclick="config.questsConfig[${idx}].reward.unlocks.push({type:'map', targetId:'', label:''}); renderQuests();">+ Añadir Desbloqueo</button>
                            </div>
                            <div style="font-size:0.68rem; color:#888; margin-bottom:6px;">Habilita portales, armas, habilidades o talentos al completar la misión. Ej: 🗺️ Portal al Sector 2, 🔫 Cañón de Plasma, ⭐ Talento sellado.</div>
                            <div style="max-height:150px; overflow-y:auto; padding-right:5px;">
                                ${unlockRowsHTML || '<div style="font-size:0.68rem; opacity:0.45;">Sin desbloqueos: solo EXP, HUBS, OHCU e ítems.</div>'}
                            </div>
                        </div>

                        <!-- 🔒 PORTAL SELLADO (dentro de recompensas) -->
                        <div style="margin-top:1.2rem; padding-top:1rem; border-top:1px solid rgba(255,255,255,0.05);">
                            <label style="font-size:0.75rem; color:#ffb347; font-weight:bold; display:flex; align-items:center; gap:5px; margin-bottom:8px;">
                                <span style="font-size:10px;">🔒</span> PORTAL SELLADO (opcional)
                            </label>
                            <div class="form-grid" style="grid-template-columns: 1fr; gap:8px;">
                                <div class="field">
                                    <label>Sector donde está el portal</label>
                                    <select onchange="config.questsConfig[${idx}].portalGate = this.value === '' ? '' : this.value + '|'; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;">
                                        ${pgZoneOptions}
                                    </select>
                                </div>
                                <div class="field">
                                    <label>Portal a sellar</label>
                                    <select onchange="config.questsConfig[${idx}].portalGate = this.value; renderQuests();" style="background:#0f172a; border:1px solid rgba(255,255,255,0.1); border-radius:8px; padding:8px; color:white; outline:none; width: 100%;" ${!pgZone ? 'disabled' : ''}>
                                        ${pgPortalOptions}
                                    </select>
                                </div>
                                <div style="font-size:9px; color:#888; margin-top:2px; line-height:1.5; padding:6px 8px; background:rgba(255,170,0,0.06); border-radius:6px;">${portalGateHint}</div>
                            </div>
                        </div>
                    </div>
                </div>
            </div>
        `;
        list.appendChild(div);
    });

    // Poblar el listado del desplegable inline si quedó abierto
    if (window._inlineItemPicker && window._inlineItemPicker.open) {
        window.renderInlineItemPickerList(window._inlineItemPicker.idx);
    }
};

window.addNewQuest = function() {
    if (!config.questsConfig) config.questsConfig = [];
    config.questsConfig.push({
        id: "quest_" + Date.now().toString().slice(-4),
        name: "Nueva Misión Galáctica",
        desc: "Descripción de la misión.",
        type: "story",
        targetType: "kill",
        targetId: "",
        targetAmount: 5,
        portalGate: "",
        reward: {
            exp: 100,
            hubs: 500,
            ohcu: 1,
            items: [],
            unlocks: []
        }
    });
    renderQuests();
};

window.removeQuest = function(idx) {
    if (!config.questsConfig) return;
    config.questsConfig.splice(idx, 1);
    renderQuests();
};

// más la lista de crafteo si existe. Todos los objetos "adquiribles".
window.getMasterItemCatalog = function() {
    const cat = [];
    const seen = {};
    const pushArr = (arr, catName) => {
        if (!Array.isArray(arr)) return;
        arr.forEach(it => {
            if (it && it.id != null && it.id !== '') {
                const idStr = String(it.id);
                if (seen[idStr]) return;
                seen[idStr] = true;
                cat.push({ id: idStr, name: it.name || idStr, category: catName, icon: it.icon || '' });
            }
        });
    };
    if (config && config.shopItems) {
        pushArr(config.shopItems.weapons, 'Armas');
        pushArr(config.shopItems.shields, 'Escudos');
        pushArr(config.shopItems.engines, 'Motores');
        pushArr(config.shopItems.extra, 'Extras');
        pushArr(config.shopItems.resources, 'Recursos');
        const ammo = config.shopItems.ammo || {};
        Object.keys(ammo).forEach(type => pushArr(ammo[type], 'Munición'));
    }
    if (config && Array.isArray(config.craftingResources)) {
        pushArr(config.craftingResources, 'Crafteo');
    }
    if (config && Array.isArray(config.craftingRecipes)) {
        pushArr(config.craftingRecipes, 'Recetas');
    }
    return cat;
};

// Devuelve el nombre visible de un ítem a partir de su ID
window.getItemCatalogName = function(id) {
    if (id === '' || id == null) return '(sin ítem)';
    const cat = window.getMasterItemCatalog();
    const found = cat.find(c => c.id === String(id));
    return found ? found.name : ('Ítem ' + id);
};

// ─── SELECTOR DE ÍTEM (desplegable inline, por nombre) ──────────────────────
// Estado del desplegable inline (un único picker abierto a la vez).
// itemIdx: null = modo "agregar"; número = modo "editar" ese índice.
window._inlineItemPicker = { idx: -1, itemIdx: null, open: false, query: '', cat: '' };

window.getItemPickerCategoryOptions = function() {
    const cats = [...new Set(window.getMasterItemCatalog().map(c => c.category))];
    return '<option value="">📁 Todas las categorías</option>' +
        cats.map(c => `<option value="${c}">${c}</option>`).join('');
};

window.toggleInlineItemPicker = function(idx, itemIdx = null) {
    const cur = window._inlineItemPicker;
    const same = cur.open && cur.idx === idx && cur.itemIdx === itemIdx;
    if (same) {
        window._inlineItemPicker.open = false;
        window._inlineItemPicker.itemIdx = null;
    } else {
        window._inlineItemPicker = { idx: idx, itemIdx: itemIdx, open: true, query: '', cat: '' };
    }
    renderQuests();
};

window.updateInlineItemPickerQuery = function(idx, val) {
    window._inlineItemPicker.idx = idx;
    window._inlineItemPicker.open = true;
    if (window._inlineItemPicker.itemIdx === undefined) window._inlineItemPicker.itemIdx = null;
    window._inlineItemPicker.query = val;
    window.renderInlineItemPickerList(idx);
};

window.updateInlineItemPickerCat = function(idx, val) {
    window._inlineItemPicker.idx = idx;
    window._inlineItemPicker.open = true;
    if (window._inlineItemPicker.itemIdx === undefined) window._inlineItemPicker.itemIdx = null;
    window._inlineItemPicker.cat = val;
    window.renderInlineItemPickerList(idx);
};

window.renderInlineItemPickerList = function(idx) {
    const state = window._inlineItemPicker;
    if (!state || state.idx !== idx || !state.open) return;
    const list = document.getElementById('item-inline-list-' + idx);
    if (!list) return;
    const catSel = document.getElementById('item-inline-cat-' + idx);
    if (catSel) catSel.value = state.cat || '';
    // Indicador de modo (agregar vs editar)
    const modeLabel = document.getElementById('item-inline-mode-' + idx);
    if (modeLabel) {
        if (state.itemIdx !== null && state.itemIdx !== undefined) {
            const curItem = (config.questsConfig[idx]?.reward?.items || [])[state.itemIdx];
            const curName = curItem ? getItemCatalogName(curItem.id) : '';
            modeLabel.textContent = `✏️ Cambiando: ${curName} → seleccioná el nuevo ítem`;
            modeLabel.style.display = 'block';
        } else {
            modeLabel.textContent = '➕ Agregando nuevo ítem — seleccioná uno:';
            modeLabel.style.display = 'block';
        }
    }
    const query = (state.query || '').toLowerCase().trim();
    const catFilter = state.cat || '';
    const catalog = window.getMasterItemCatalog();
    const filtered = catalog.filter(c => {
        const mq = !query || c.name.toLowerCase().includes(query) || c.id.toLowerCase().includes(query);
        const mc = !catFilter || c.category === catFilter;
        return mq && mc;
    });
    list.innerHTML = '';
    if (filtered.length === 0) {
        list.innerHTML = '<div style="padding:1.2rem; text-align:center; color:#777; font-size:0.82rem;">No se encontraron ítems con ese filtro.</div>';
        return;
    }
    filtered.forEach(c => {
        const el = document.createElement('div');
        el.style.cssText = 'display:flex; align-items:center; gap:12px; padding:9px 12px; background:rgba(255,255,255,0.03); border:1px solid rgba(255,255,255,0.06); border-radius:8px; cursor:pointer; transition:background 0.15s, border-color 0.15s;';
        el.innerHTML = `
            <span style="font-size:0.62rem; color:#0b0f1a; background:var(--accent); padding:2px 8px; border-radius:20px; white-space:nowrap; font-weight:bold;">${(typeof getCategoryName === 'function' ? getCategoryName(c.category) : c.category)}</span>
            <span style="flex:1; min-width:0; color:#fff; font-size:0.88rem; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${c.name}</span>
            <span style="font-size:0.72rem; color:#888; font-family:'JetBrains Mono';">${c.id}</span>
        `;
        el.onmouseover = () => { el.style.background = 'rgba(0,210,255,0.12)'; el.style.borderColor = 'rgba(0,210,255,0.4)'; };
        el.onmouseout = () => { el.style.background = 'rgba(255,255,255,0.03)'; el.style.borderColor = 'rgba(255,255,255,0.06)'; };
        el.onclick = () => window.selectItemForQuestReward(idx, c.id);
        list.appendChild(el);
    });
};

window.selectItemForQuestReward = function(idx, id) {
    if (!config.questsConfig[idx].reward.items) config.questsConfig[idx].reward.items = [];
    const state = window._inlineItemPicker;
    const editIdx = (state && state.itemIdx !== null && state.itemIdx !== undefined) ? state.itemIdx : null;
    if (editIdx !== null && config.questsConfig[idx].reward.items[editIdx]) {
        config.questsConfig[idx].reward.items[editIdx].id = id;
        window._inlineItemPicker.open = false;
        window._inlineItemPicker.itemIdx = null;
    } else {
        config.questsConfig[idx].reward.items.push({ id: id, qty: 1 });
        // en modo agregar, mantener el picker abierto para seguir agregando
    }
    renderQuests();
};

// compatibilidad: alias del nombre anterior
window.addItemToQuestReward = window.selectItemForQuestReward;
