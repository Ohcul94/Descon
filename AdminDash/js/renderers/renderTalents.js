// Creador y Mapeador Visual del Árbol de Talentos (extraído de renderModes.js)

window.renderTalentCreator = function() {
    const grid = document.getElementById('talents-creator-grid');
    if (!grid) return;
    grid.innerHTML = '';

    // Renderizar panel de progresión de puntos de talento por nivel
    const progPanel = document.getElementById('talent-progression-panel');
    if (progPanel) {
        if (!config.talentsConfig) config.talentsConfig = {};
        if (!config.talentsConfig.levelProgression || typeof config.talentsConfig.levelProgression !== 'object') {
            config.talentsConfig.levelProgression = {
                pointsPerLevel: 1,
                bonusEnabled: false,
                bonusEveryLevels: 5,
                bonusAmount: 1
            };
        }
        const lp = config.talentsConfig.levelProgression;
        const ptsPerLvl = lp.pointsPerLevel !== undefined ? Number(lp.pointsPerLevel) : 1;
        const bonusOn = lp.bonusEnabled === true;
        const everyN = Math.max(1, parseInt(lp.bonusEveryLevels) || 5);
        const bonusAmt = Math.max(0, parseInt(lp.bonusAmount) || 1);
        const previewLvls = [1, 2, 3, 4].map(k => 1 + k * everyN).join(', ');

        progPanel.innerHTML = `
            <div class="card" style="background:rgba(0,210,255,0.03); border:1px solid rgba(0,210,255,0.22);">
                <div style="display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:12px; margin-bottom:10px;">
                    <label style="color:#00d2ff; font-size:0.8rem; font-weight:bold; letter-spacing:1px;">
                        ⚡ PROGRESIÓN DE PUNTOS DE TALENTO POR NIVEL
                    </label>
                    <label style="display:flex; align-items:center; gap:8px; cursor:pointer; font-size:0.75rem; color:${bonusOn ? '#00ff88' : '#aaa'}; user-select:none;">
                        <input type="checkbox" ${bonusOn ? 'checked' : ''} onchange="config.talentsConfig.levelProgression.bonusEnabled = this.checked; renderTalentCreator();">
                        <span>Activar bonus cada ciertos niveles</span>
                    </label>
                </div>
                <div style="display:grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap:12px; align-items:end;">
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px;">Puntos base por cada nivel subido</label>
                        <input type="number" min="0" max="20" value="${ptsPerLvl}" style="width:100%;" onchange="config.talentsConfig.levelProgression.pointsPerLevel = Math.max(0, parseInt(this.value) || 0);">
                    </div>
                    ${bonusOn ? `
                        <div>
                            <label style="font-size:0.7rem; color:#00ff88; display:block; margin-bottom:4px;">Bonus cada cuántos niveles (ej. 5 → ${previewLvls}...)</label>
                            <input type="number" min="1" max="100" value="${everyN}" style="width:100%; border-color:rgba(0,255,136,0.35);" onchange="config.talentsConfig.levelProgression.bonusEveryLevels = Math.max(1, parseInt(this.value) || 1); renderTalentCreator();">
                        </div>
                        <div>
                            <label style="font-size:0.7rem; color:#00ff88; display:block; margin-bottom:4px;">Puntos extra otorgados en esos niveles</label>
                            <input type="number" min="0" max="50" value="${bonusAmt}" style="width:100%; border-color:rgba(0,255,136,0.35);" onchange="config.talentsConfig.levelProgression.bonusAmount = Math.max(0, parseInt(this.value) || 0);">
                        </div>
                    ` : ''}
                </div>
                <div style="font-size:0.68rem; color:#888; margin-top:8px;">
                    ${bonusOn
                        ? `Al subir de nivel otorga <strong style="color:#fff;">+${ptsPerLvl}</strong> pt(s), y en los niveles <strong style="color:#00ff88;">${previewLvls}...</strong> otorga <strong style="color:#00ff88;">+${ptsPerLvl + bonusAmt}</strong> pt(s) en total.`
                        : `Actualmente otorga <strong style="color:#fff;">+${ptsPerLvl}</strong> punto(s) por nivel. Activá el checkbox para configurar niveles con bonus extra.`}
                </div>
            </div>
        `;
    }

    // Renderizar panel de gestión de ramas dinámicas
    if (typeof renderCategoriesPanel === 'function') {
        renderCategoriesPanel();
    }

    const availableCats = (typeof getCategories === 'function') ? getCategories() : [];

    // Panel de talentos sellados
    if (!config.talentsLockedConfig) config.talentsLockedConfig = [];
    const lockedPanel = document.getElementById('talents-locked-panel');
    if (lockedPanel) {
        const rows = config.talentsLockedConfig.map((t, ti) => `
            <div style="display:flex; gap:8px; align-items:center; margin-bottom:6px; background:rgba(255,255,255,0.02); padding:6px; border-radius:6px; flex-wrap:wrap;">
                <select style="flex:1; min-width:120px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.talentsLockedConfig[${ti}].category = this.value">
                    ${availableCats.map(c => `<option value="${c.id}" ${t.category === c.id ? 'selected' : ''}>${c.emoji || '⭐'} ${c.name}</option>`).join('')}
                </select>
                <select style="flex:1; min-width:90px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.talentsLockedConfig[${ti}].index = parseInt(this.value)">
                    ${Array.from({length: 8}, (_, i) => `<option value="${i}" ${Number(t.index) === i ? 'selected' : ''}>Ranura ${i+1}</option>`).join('')}
                </select>
                <input type="text" value="${reqAttrEscape(t.name || '')}" placeholder="Nombre del talento sellado" style="flex:2; min-width:140px; background:#1a1a2e; color:#fff; border:1px solid rgba(255,255,255,0.15); border-radius:4px; padding:4px; font-size:0.7rem;" onchange="config.talentsLockedConfig[${ti}].name = this.value">
                <button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:11px;" title="Quitar talento sellado" onclick="config.talentsLockedConfig.splice(${ti}, 1); renderTalentCreator();">✕</button>
            </div>
        `).join('');
        const defaultLockedCat = availableCats[0]?.id || 'combat';
        lockedPanel.innerHTML = `
            <div class="card" style="background:rgba(255,215,0,0.03); border:1px solid rgba(255,215,0,0.2);">
                <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                    <label style="color:#ffd700; font-size:0.8rem; font-weight:bold; letter-spacing:1px;">🔒 TALENTOS SELLADOS (requieren misión para desbloquearse)</label>
                    <button class="btn btn-primary" style="padding:3px 10px; font-size:0.65rem; background:rgba(255,215,0,0.1); border:1px solid rgba(255,215,0,0.3);" onclick="config.talentsLockedConfig.push({category:'${defaultLockedCat}', index:0, name:'Talento Sellado'}); renderTalentCreator();">+ SELLAR TALENTO</button>
                </div>
                <div style="font-size:0.68rem; color:#888; margin-bottom:8px;">Los talentos sellados no se pueden invertir puntos hasta que una misión otorgue su desbloqueo.</div>
                ${rows || '<div style="font-size:0.68rem; opacity:0.45;">Ningún talento sellado.</div>'}
            </div>
        `;
    }

    const f = getFilter();
    const creatorSearch = (document.getElementById('talent-creator-search')?.value || '').toLowerCase();
    const filterTerm = f || creatorSearch;
    const talents = config.talentsConfig.talents || [];
    const nodes = config.talentsConfig.nodes || {};
    const connections = config.talentsConfig.connections || [];

    // ═══════════════════════════════════════════════════
    // RENDERIZAR TALENTOS (agrupados por ramas dinámicas)
    // ═══════════════════════════════════════════════════
    const filteredAll = talents.filter(t => {
        if (filterTerm && !t.name.toLowerCase().includes(filterTerm) && !t.desc.toLowerCase().includes(filterTerm) && !t.id.toLowerCase().includes(filterTerm)) return false;
        return true;
    });

    if (!window._collapsedCats) window._collapsedCats = new Set();

    // Recolectar ramas para agrupar (las configuradas + cualquier rama huérfana en uso)
    const allCatIdsInTalents = [...new Set(talents.map(t => t.category))];
    const allRenderCats = [...availableCats];
    allCatIdsInTalents.forEach(orphanId => {
        if (orphanId && !allRenderCats.some(c => c.id === orphanId)) {
            allRenderCats.push({ id: orphanId, name: orphanId.toUpperCase(), color: '#888888', emoji: '📁' });
        }
    });

    allRenderCats.forEach(catObj => {
        const cat = catObj.id;
        const catColor = catObj.color || '#00d2ff';
        const catEmoji = catObj.emoji || '⭐';
        const catName = catObj.name || cat;
        const catTalentsRaw = filteredAll.filter(t => t.category === cat);
        const catTalents = (typeof window.sortTalentsMappedAndSize === 'function')
            ? window.sortTalentsMappedAndSize(catTalentsRaw, nodes)
            : catTalentsRaw;
        if (catTalents.length === 0) return;

        const collapsed = window._collapsedCats.has(cat);

        // Separador de categoría (clickeable)
        const sep = document.createElement('div');
        sep.style.cssText = 'grid-column: 1 / -1; padding: 6px 12px; margin-top: 8px; border-radius: 6px; background: ' + catColor + '10; border: 1px solid ' + catColor + '30; cursor: pointer; user-select: none; transition: opacity 0.15s;';
        sep.innerHTML = `<span style="font-weight:bold; color:${catColor}; font-size:0.8rem; letter-spacing:1px;">${collapsed ? '▶' : '▼'} ${catEmoji} ${catName.toUpperCase()} (${catTalents.length})</span>`;
        sep.onmouseenter = () => sep.style.opacity = '0.8';
        sep.onmouseleave = () => sep.style.opacity = '1';
        sep.onclick = () => {
            if (window._collapsedCats.has(cat)) window._collapsedCats.delete(cat);
            else window._collapsedCats.add(cat);
            renderTalentCreator();
        };
        grid.appendChild(sep);

        if (collapsed) return;

        catTalents.forEach(t => {
            const idx = talents.indexOf(t);
            if (idx === -1) return;

            const isPlaced = !!nodes[t.id];
            const nd = nodes[t.id] || {};
            const nodeType = nd.nodeType || 'small';
            const nodeTypeLabel = nodeType === 'keystone' ? '🔴 Clave' : nodeType === 'notable' ? '🟡 Notable' : '🟢 Pequeño';
            const nodeTypeColor = nodeType === 'keystone' ? '#ffd700' : nodeType === 'notable' ? '#f0c040' : '#10b981';

            const incomingConns = connections.filter(c => c.to === t.id);
            const outgoingConns = connections.filter(c => c.from === t.id);
            const connectedNames = [...incomingConns, ...outgoingConns].map(c => {
                const otherId = c.from === t.id ? c.to : c.from;
                const other = talents.find(x => x.id === otherId);
                return other ? other.name : otherId;
            });

            const statusBadge = isPlaced
                ? `<span style="background:rgba(16,185,129,0.15); color:#10b981; border:1px solid rgba(16,185,129,0.3); padding:3px 8px; border-radius:4px; font-size:0.72rem; font-weight:bold;">📍 MAPEADO</span>`
                : `<span style="background:rgba(239,68,68,0.15); color:#ef4444; border:1px solid rgba(239,68,68,0.3); padding:3px 8px; border-radius:4px; font-size:0.72rem; font-weight:bold;">⚠️ SIN MAPEAR</span>`;

            const connInfo = connectedNames.length > 0
                ? `<div style="font-size:0.65rem; color:#666; margin-top:4px;">🔗 ${connectedNames.join(', ')}</div>`
                : '';

            const card = document.createElement('div');
            card.className = 'card';
            card.style.borderTop = `3px solid ${catColor}`;
            card.innerHTML = `
                <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:10px;">
                    <span style="font-size:0.72rem; font-family:'JetBrains Mono'; color:#888;">ID: ${t.id}</span>
                    <div style="display:flex; gap:6px; align-items:center;">
                        ${statusBadge}
                        <button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:14px;" onclick="deleteTalent('${t.id}')" title="Eliminar talento">🗑️</button>
                    </div>
                </div>

                <div style="display:flex; gap:10px; align-items:center; margin-bottom:10px;">
                    <div style="width:110px; text-align:center;">
                        <div style="margin-bottom:4px; display:flex; justify-content:center;">${assetIconHtml(t.icon, { size: 36, fallback: '🌀', emojiSize: '28px', emptyHtml: '🌳' })}</div>
                        <input type="text" value="${t.icon || '🌳'}" style="font-size:0.68rem; text-align:center; width:100%;" onchange="config.talentsConfig.talents[${idx}].icon = this.value; renderTalentCreator();">
                    </div>
                    <div style="flex:1;">
                        <div style="margin-bottom:6px;">
                            <label style="font-size:0.7rem; color:#aaa;">Nombre</label>
                            <input type="text" value="${t.name}" onchange="config.talentsConfig.talents[${idx}].name = this.value" style="width:100%;">
                        </div>
                        <div>
                            <label style="font-size:0.7rem; color:#aaa;">Descripción</label>
                            <textarea rows="2" style="width:100%; background:var(--surface); border:1px solid rgba(255,255,255,0.1); border-radius:6px; color:white; padding:6px; font-size:0.78rem;" onchange="config.talentsConfig.talents[${idx}].desc = this.value">${t.desc}</textarea>
                        </div>
                    </div>
                </div>

                <div style="display:grid; grid-template-columns: 1fr 1fr 1fr; gap:10px; margin-top:10px;">
                    <div>
                        <label style="font-size:0.7rem; color:#aaa;">Rama / Categoría</label>
                        <select onchange="config.talentsConfig.talents[${idx}].category = this.value; renderTalentCreator();" style="width:100%; background:var(--surface); border:1px solid rgba(255,255,255,0.1); border-radius:6px; color:white; padding:8px; font-size:0.78rem;">
                            ${availableCats.map(c => `<option value="${c.id}" ${t.category === c.id ? 'selected' : ''}>${c.emoji || '⭐'} ${c.name}</option>`).join('')}
                        </select>
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa;">Nivel Máximo</label>
                        <input type="number" value="${t.maxLevel || 5}" onchange="config.talentsConfig.talents[${idx}].maxLevel = parseInt(this.value)" style="width:100%;">
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa;">🏷️ Tipo de Nodo</label>
                        <select onchange="updateTalentCreatorNodeType('${t.id}', this.value)" style="width:100%; background:var(--surface); border:1px solid ${nodeTypeColor}40; border-radius:6px; color:${nodeTypeColor}; padding:8px; font-size:0.78rem; font-weight:bold;">
                            <option value="small" ${nodeType==='small'?'selected':''}>🟢 Pequeño</option>
                            <option value="notable" ${nodeType==='notable'?'selected':''}>🟡 Notable</option>
                            <option value="keystone" ${nodeType==='keystone'?'selected':''}>🔴 Clave</option>
                        </select>
                    </div>
                </div>

                ${connInfo}

                <div style="margin-top:12px; border-top:1px solid #333; padding-top:10px;">
                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                        <label style="color:var(--accent); font-size:0.73rem; font-weight:bold;">⚡ EFECTOS POR NIVEL</label>
                        <button class="btn btn-primary" style="padding:2px 8px; font-size:0.65rem;" onclick="addTalentEffect(${idx})">+ EFECTO</button>
                    </div>
                    <div style="display:flex; flex-direction:column; gap:5px;">
                        ${(() => {
                            const effectsEntries = Object.entries(t.effects || {});
                            // Agrupar efectos de habilidad por skillId: skill:SK_ID:attr
                            const skillGroups = {};
                            const otherEntries = [];

                            effectsEntries.forEach(([key, val]) => {
                                if (_isSkillEffect(key)) {
                                    const parsed = _parseDynamicKey(key);
                                    if (parsed && parsed.id) {
                                        if (!skillGroups[parsed.id]) skillGroups[parsed.id] = [];
                                        skillGroups[parsed.id].push({ key, val, attr: parsed.attr });
                                        return;
                                    }
                                }
                                otherEntries.push([key, val]);
                            });

                            let htmlStr = '';

                            // 1. Renderizar Bloques de Habilidades
                            Object.entries(skillGroups).forEach(([skId, items]) => {
                                const sk = (typeof config !== 'undefined' && config.skillsData) ? config.skillsData[skId] : null;
                                const skName = sk ? (sk.name || skId) : skId;
                                const skIconHtml = assetIconHtml((sk && sk.icon) ? sk.icon : '', {
                                    size: 26,
                                    fallback: '🌀',
                                    emojiSize: '18px',
                                    emptyHtml: '<span style="font-size:1.1rem;">🌀</span>'
                                });

                                htmlStr += `
                                <div style="background:rgba(249,115,22,0.06); border:1px solid rgba(249,115,22,0.3); border-radius:10px; padding:8px 10px; margin-bottom:6px;">
                                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:6px; border-bottom:1px solid rgba(249,115,22,0.15); padding-bottom:5px;">
                                        <div style="display:flex; align-items:center; gap:6px;">
                                            ${skIconHtml}
                                            <span style="font-size:0.8rem; font-weight:bold; color:#f97316;">${skName}</span>
                                            <span style="font-size:0.6rem; color:#888; font-family:'JetBrains Mono';">(${skId})</span>
                                        </div>
                                        <div style="display:flex; gap:6px; align-items:center;">
                                            <button type="button" class="btn" onclick="openSkillParamPickerModal(${idx}, '${skId.replace(/'/g, "\\'")}')" style="padding:2px 7px; font-size:0.62rem; background:rgba(249,115,22,0.2); border:1px solid #f97316; color:#f97316; border-radius:4px; font-weight:bold; cursor:pointer;" title="Agregar modificador de parámetro a esta habilidad">+ PARÁMETRO</button>
                                            <button type="button" style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:0.85rem; padding:1px 4px;" onclick="deleteTalentSkillGroup(${idx}, '${skId.replace(/'/g, "\\'")}')" title="Quitar todos los efectos de esta habilidad">✕</button>
                                        </div>
                                    </div>
                                    <div style="display:flex; flex-direction:column; gap:4px; padding-left:4px;">
                                        ${items.map(it => {
                                            const key = it.key;
                                            const val = it.val;
                                            const meta = (t.effectsMeta && t.effectsMeta[key]) ? t.effectsMeta[key] : { flat: false };
                                            const isFlat = meta.flat;
                                            const attrMeta = window.SKILL_ATTRS ? window.SKILL_ATTRS[it.attr] : null;
                                            const attrLabel = attrMeta ? attrMeta.label : it.attr;
                                            const attrIcon = attrMeta ? (attrMeta.icon || '⚡') : '⚡';
                                            const displayVal = isFlat ? (typeof formatCleanNumber === 'function' ? formatCleanNumber(val, 2) : val) : (typeof formatCleanNumber === 'function' ? formatCleanNumber(val * 100, 2) : (val * 100));
                                            const unitLabel = isFlat ? (attrMeta?.unit || 'pts') : '%';

                                            return `
                                            <div style="display:flex; gap:6px; align-items:center; background:rgba(0,0,0,0.25); padding:4px 8px; border-radius:6px; border:1px solid rgba(255,255,255,0.06);">
                                                <span style="font-size:0.9rem;">${attrIcon}</span>
                                                <div style="flex:1; min-width:0;">
                                                    <span style="font-size:0.73rem; font-weight:bold; color:#ddd;">${attrLabel}</span>
                                                    <span style="font-size:0.58rem; color:#777; font-family:'JetBrains Mono'; margin-left:4px;">${it.attr}</span>
                                                </div>
                                                <button type="button" onclick="toggleEffectFlat(${idx}, '${key}')" style="flex-shrink:0; padding:2px 6px; border-radius:4px; font-size:0.6rem; font-weight:bold; cursor:pointer; border:1px solid ${isFlat ? 'rgba(255,150,50,0.4)' : 'rgba(0,210,255,0.4)'}; background:${isFlat ? 'rgba(255,150,50,0.12)' : 'rgba(0,210,255,0.12)'}; color:${isFlat ? '#ff9632' : '#00d2ff'};" title="Alternar fijo / %">${isFlat ? 'FIJO' : '%'}</button>
                                                <input type="number" step="0.01" value="${displayVal}" style="width:75px; text-align:center; font-size:0.75rem; padding:3px 5px; border-radius:4px; background:rgba(255,255,255,0.05); border:1px solid rgba(255,255,255,0.12); color:white; font-family:'JetBrains Mono';" onchange="config.talentsConfig.talents[${idx}].effects['${key}'] = (${isFlat || false}) ? parseFloat(this.value) : (parseFloat(this.value) / 100)">
                                                <span style="font-size:0.6rem; color:#888; min-width:26px;">${unitLabel}</span>
                                                <button type="button" style="background:none; border:none; color:#ff6666; cursor:pointer; font-size:0.8rem; padding:1px 4px;" onclick="deleteTalentEffect(${idx}, '${key}')" title="Quitar parámetro">✕</button>
                                            </div>`;
                                        }).join('')}
                                    </div>
                                </div>`;
                            });

                            // 2. Renderizar Otros Efectos (Estadísticas, Desbloqueos, Armas, etc.)
                            htmlStr += otherEntries.map(([key, val]) => {
                                const meta = (t.effectsMeta && t.effectsMeta[key]) ? t.effectsMeta[key] : { flat: false };
                                const isUnlock = _isUnlockEffect(key);
                                const isWeaponFx = _isWeaponEffect(key);
                                const isAmmoFx = _isAmmoEffect(key);
                                const isBasicFx = _isBasicEffect(key);
                                const cat = TALENT_EFFECTS_CATALOG[key];
                                const isFlat = meta.flat || !!(cat && cat.isFlat) || (isBasicFx && key.endsWith(':bounces'));

                                let label = key;
                                let icon = '✨';
                                let catCol = '#888';

                                if (cat) {
                                    label = cat.label;
                                    icon = cat.icon;
                                    catCol = _effectCatColor(cat.cat);
                                } else if (isWeaponFx) {
                                    const parsed = _parseDynamicKey(key);
                                    const weps = config && config.shopItems && config.shopItems.weapons ? config.shopItems.weapons : [];
                                    const w = weps.find(x => x.id === parsed.id);
                                    const attrMeta = window.WEAPON_ATTRS ? window.WEAPON_ATTRS[parsed.attr] : null;
                                    label = `${w ? w.name : parsed.id} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                                    icon = '🔫';
                                    catCol = '#ef4444';
                                } else if (isAmmoFx) {
                                    const parsed = _parseDynamicKey(key);
                                    const attrMeta = window.AMMO_ATTRS ? window.AMMO_ATTRS[parsed.attr] : null;
                                    const ammoName = (window.AMMO_NAMES && window.AMMO_NAMES[parsed.id]) || (parsed.id ? (parsed.id.charAt(0).toUpperCase() + parsed.id.slice(1)) : '');
                                    label = `Munición ${ammoName} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                                    icon = '💥';
                                    catCol = '#ef4444';
                                } else if (isBasicFx) {
                                    const parsed = _parseDynamicKey(key);
                                    const styleName = (window.BASIC_STYLE_NAMES && window.BASIC_STYLE_NAMES[parsed.id]) || parsed.id;
                                    const attrMeta = window.BASIC_ATTRS ? window.BASIC_ATTRS[parsed.attr] : null;
                                    label = `Básico ${styleName} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                                    icon = '⚡';
                                    catCol = '#ff3131';
                                }

                                const displayVal = isUnlock ? '' : (isFlat ? (typeof formatCleanNumber === 'function' ? formatCleanNumber(val, 2) : val) : (typeof formatCleanNumber === 'function' ? formatCleanNumber(val * 100, 2) : (val * 100)));
                                const unitLabel = isUnlock ? 'SIEMPRE' : (isFlat ? '(fijo)' : '(%)');

                                return `
                                <div style="display:flex; gap:6px; align-items:center; margin-bottom:5px; background:rgba(255,255,255,0.02); padding:6px 10px; border-radius:8px; border:1px solid ${catCol}30; transition:all 0.15s;">
                                    <span style="font-size:1.1rem; flex-shrink:0;">${icon}</span>
                                    <div style="flex:1; min-width:0;">
                                        <div style="font-size:0.75rem; font-weight:bold; color:${catCol}; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${label}</div>
                                        <div style="font-size:0.6rem; color:#888; font-family:'JetBrains Mono';">${key}</div>
                                    </div>
                                    ${isUnlock ? `
                                        <span style="font-size:0.65rem; padding:2px 8px; border-radius:4px; background:rgba(168,85,247,0.15); color:#a855f7; border:1px solid rgba(168,85,247,0.3); font-weight:bold;">🔓 DESBLOQUEO</span>
                                    ` : `
                                        <button onclick="toggleEffectFlat(${idx}, '${key}')" style="flex-shrink:0; padding:3px 8px; border-radius:4px; font-size:0.65rem; font-weight:bold; cursor:pointer; border:1px solid ${isFlat ? 'rgba(255,150,50,0.4)' : 'rgba(0,210,255,0.4)'}; background:${isFlat ? 'rgba(255,150,50,0.12)' : 'rgba(0,210,255,0.12)'}; color:${isFlat ? '#ff9632' : '#00d2ff'};" title="Clic para alternar entre fijo y porcentual">${isFlat ? 'FIJO' : '%'}</button>
                                        <input type="number" step="0.01" value="${displayVal}" style="width:80px; text-align:center; font-size:0.8rem; padding:4px 6px; border-radius:4px; background:rgba(255,255,255,0.05); border:1px solid rgba(255,255,255,0.12); color:white; font-family:'JetBrains Mono';" onchange="config.talentsConfig.talents[${idx}].effects['${key}'] = (${isFlat || false}) ? parseFloat(this.value) : (parseFloat(this.value) / 100)">
                                        <span style="font-size:0.65rem; color:#888; min-width:28px;">${unitLabel}</span>
                                    `}
                                    <button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:0.9rem; flex-shrink:0; padding:2px 6px;" onclick="deleteTalentEffect(${idx}, '${key}')" title="Eliminar efecto">✕</button>
                                </div>`;
                            }).join('');

                            return htmlStr;
                        })()}
                    </div>
                </div>
            `;
            grid.appendChild(card);
        });
    });

    if (filteredAll.length === 0) {
        grid.innerHTML += '<div style="grid-column:1/-1; text-align:center; padding:2rem; color:var(--text-dim); font-size:0.85rem;">No se encontraron talentos.</div>';
    }
};

// Actualizar nodeType desde el Creador (sincroniza con Mapper)
window.updateTalentCreatorNodeType = function(talentId, newType) {
    if (!config.talentsConfig.nodes) config.talentsConfig.nodes = {};
    if (!config.talentsConfig.nodes[talentId]) {
        config.talentsConfig.nodes[talentId] = { x: 100, y: 100 };
    }
    config.talentsConfig.nodes[talentId].nodeType = newType;
    renderTalentCreator();
    if (typeof renderTalentMapper === 'function') renderTalentMapper();
};

// ═══════════════════════════════════════════════════════════
// CATÁLOGO UNIFICADO DE EFECTOS DE TALENTOS
// ═══════════════════════════════════════════════════════════
window.TALENT_EFFECTS_CATALOG = {
    // ── COMBATE ──
    dmg_pct:                 { label: 'Daño Total',                   icon: '💥', cat: 'combate',   defaultValue: 0.02 },
    laser_dmg_pct:           { label: 'Daño Láser',                   icon: '🔫', cat: 'combate',   defaultValue: 0.02 },
    fire_rate_pct:           { label: 'Cadencia de Disparo',          icon: '⚔️', cat: 'combate',   defaultValue: 0.02 },
    weapon_equip_pct:        { label: 'Efectividad de Armas',         icon: '🔧', cat: 'combate',   defaultValue: 0.05 },
    basic_dmg_pct:           { label: 'Daño Ataques Básicos',         icon: '⚡', cat: 'combate',   defaultValue: 0.05 },
    basic_finisher_dmg_pct:  { label: 'Daño Remate Básico',           icon: '🎯', cat: 'combate',   defaultValue: 0.08 },
    basic_passive_power_pct: { label: 'Potencia Pasiva Básica',       icon: '✨', cat: 'combate',   defaultValue: 0.10 },
    bonus_slot_w:            { label: 'Slot de Arma Extra (W)',       icon: '🔫', cat: 'combate',   defaultValue: 1, isFlat: true },
    // ── DEFENSA ──
    hp_pct:                  { label: 'Vida Máxima',                  icon: '❤️', cat: 'defensa',   defaultValue: 0.03 },
    sh_pct:                  { label: 'Escudo Máximo',                icon: '🛡️', cat: 'defensa',   defaultValue: 0.03 },
    hp_regen:                { label: 'Regen. Vida',                  icon: '🔧', cat: 'defensa',   defaultValue: 0.04 },
    shield_regen:            { label: 'Regen. Escudo',                icon: '🔋', cat: 'defensa',   defaultValue: 0.05 },
    shield_equip_pct:        { label: 'Efectividad de Escudos',       icon: '🛡️', cat: 'defensa',   defaultValue: 0.08 },
    bonus_slot_s:            { label: 'Slot de Escudo Extra (S)',     icon: '🛡️', cat: 'defensa',   defaultValue: 1, isFlat: true },
    keystone_battery_pct:    { label: 'Conversión Vida → Escudo',     icon: '⚡', cat: 'defensa',   defaultValue: 0.40 },
    // ── CURACIÓN ──
    heal_pct:                { label: 'Curación Total',               icon: '💚', cat: 'curación',  defaultValue: 0.03 },
    // ── UTILIDAD ──
    speed_pct:               { label: 'Velocidad de Movimiento',      icon: '🚀', cat: 'utilidad',  defaultValue: 0.03 },
    cooldown_reduction:      { label: 'Reducción CD Global',          icon: '❄️', cat: 'utilidad',  defaultValue: 0.03 },
    cast_time_reduction:     { label: 'Reducción Cast Time Global',   icon: '⏱️', cat: 'utilidad',  defaultValue: 0.03 },
    engine_equip_pct:        { label: 'Efectividad de Motores',       icon: '🚀', cat: 'utilidad',  defaultValue: 0.08 },
    sphere_stats_pct:        { label: 'Efectividad de Esferas',       icon: '🔮', cat: 'utilidad',  defaultValue: 0.08 },
    ult_passive_pct:         { label: 'Potencia Pasiva Definitiva',   icon: '👑', cat: 'utilidad',  defaultValue: 0.12 },
    combo_duration_pct:      { label: 'Duración de Combos',           icon: '🔗', cat: 'utilidad',  defaultValue: 0.10 },
    bonus_slot_e:            { label: 'Slot de Motor Extra (E)',      icon: '🚀', cat: 'utilidad',  defaultValue: 1, isFlat: true },
};

// Helpers de efectos
function _isUnlockEffect(key) { return key && key.startsWith('unlock:'); }
function _isSkillEffect(key) { return key && key.startsWith('skill:'); }
function _isWeaponEffect(key) { return key && key.startsWith('weapon:'); }
function _isAmmoEffect(key) { return key && key.startsWith('ammo:'); }
function _isBasicEffect(key) { return key && key.startsWith('basic:'); }
function _isDynamicEffect(key) { return _isSkillEffect(key) || _isWeaponEffect(key) || _isAmmoEffect(key) || _isBasicEffect(key); }

function _parseDynamicKey(key) {
    if (!key) return null;
    const parts = key.split(':');
    if (parts.length >= 3 && ['skill','weapon','ammo','basic'].includes(parts[0])) {
        return { type: parts[0], id: parts[1], attr: parts.slice(2).join(':') };
    }
    return null;
}

window.BASIC_STYLE_NAMES = {
    melee_sable: 'Sable Orbital',
    ranged_kinetic: 'Cañón Cinético',
    special_boomerang: 'Disco Bumerán',
    special_tesla: 'Arco Voltaico'
};

window.BASIC_ATTRS = {
    damage:     { label: 'Daño',          unit: '%',   icon: '💥' },
    range:      { label: 'Alcance',       unit: '%',   icon: '📏' },
    fireRate:   { label: 'Cadencia',      unit: '%',   icon: '⚔️' },
    castTimeMs: { label: 'Casteo',        unit: '%',   icon: '⏳' },
    bounces:    { label: 'Rebotes Extra', unit: 'pts', icon: '⚡', isFlat: true }
};

window.SKILL_ATTRS = {
    cd:              { label: 'Cooldown',         unit: 'ms',   icon: '⏱️' },
    castTimeMs:      { label: 'Casteo',           unit: 'ms',   icon: '⏳' },
    amount:          { label: 'Poder (pts)',       unit: 'pts',  icon: '💪' },
    range:           { label: 'Rango',            unit: 'px',   icon: '📏' },
    duration:        { label: 'Duración',         unit: 'ms',   icon: '⏳' },
    radius:          { label: 'Radio/Área',       unit: 'px',   icon: '⭕' },
    speed:           { label: 'Velocidad',        unit: 'px/s', icon: '🚀' },
    startSpeed:      { label: 'Vel. Inicial',     unit: 'px/s', icon: '🛫' },
    rampUpMs:        { label: 'Subida Progresiva',unit: 'ms',   icon: '📈' },
    holdMaxMs:       { label: 'Tiempo en Máx.',   unit: 'ms',   icon: '⏸️' },
    rampDownMs:      { label: 'Descenso Progresivo', unit: 'ms', icon: '📉' },
    width:           { label: 'Ancho',            unit: 'px',   icon: '↔️' },
    heal_amount:     { label: 'Sanación',         unit: 'pts',  icon: '💚' },
    pulse_interval:  { label: 'Int. Pulso',       unit: 'ms',   icon: '〰️' },
    tickInterval:    { label: 'Int. Tick',        unit: 'ms',   icon: '⏱️' },
    taunt_duration:  { label: 'Provocación',      unit: 'ms',   icon: '💢' },
    breakRange:      { label: 'Rango Ruptura',    unit: 'px',   icon: '💥' },
    revive_hp_pct:   { label: 'Vida Revivir',     unit: '%',    icon: '❤️' },
    revive_shield_pct:{ label: 'Escudo Revivir',  unit: '%',    icon: '🛡️' }
};

window.WEAPON_ATTRS = {
    base:            { label: 'Daño Base',        unit: '%',   icon: '💥' },
    speedMod:        { label: 'Mod. Velocidad',   unit: 'x',    icon: '🚀' },
};

window.AMMO_ATTRS = {
    damage:          { label: 'Daño Extra',       unit: '%',    icon: '💥' },
    cooldown:        { label: 'Enfriamiento (CD)', unit: '%',   icon: '⏱️' },
    bulletSpeed:     { label: 'Vel. Proyectil',   unit: 'px/s', icon: '🚀' },
    range:           { label: 'Alcance',          unit: 'px',   icon: '📏' },
    castTimeMs:      { label: 'Vel. Casteo',      unit: '%',    icon: '⏳' },
};

function _findSkillById(skillId) {
    const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
    const data = cfg.skillsData || null;
    if (!data || !skillId) return null;
    if (data[skillId]) {
        const s = data[skillId];
        return { name: s.name || skillId, raw: s };
    }
    for (const k in data) {
        const s = data[k];
        if (s && s.id === skillId) return { name: s.name || k, raw: s };
    }
    return null;
}

// Descripción en español de los efectos de un talento (para panel lateral / UI)
window.describeTalentEffects = function(talent) {
    if (!talent || !talent.effects) return [];
    const entries = Object.entries(talent.effects);
    if (!entries.length) return [];
    const maxLvl = talent.maxLevel || 5;
    const catalog = window.TALENT_EFFECTS_CATALOG || {};
    const fmt = (typeof formatCleanStat === 'function')
        ? formatCleanStat
        : (v, isFlat, showPlus) => {
            const n = parseFloat(v) || 0;
            const sign = (n > 0 && showPlus) ? '+' : '';
            return isFlat ? sign + n : sign + (n * 100) + '%';
        };

    return entries.map(([key, rawVal]) => {
        const numVal = parseFloat(rawVal) || 0;
        const meta = (talent.effectsMeta && talent.effectsMeta[key]) ? talent.effectsMeta[key] : null;
        const cat = catalog[key];
        const isFlat = !!(meta && meta.flat) || !!(cat && cat.isFlat) || String(key).endsWith('_flat') || String(key).endsWith(':bounces');
        let label = key;
        let icon = '✨';

        if (cat) {
            label = cat.label;
            icon = cat.icon;
        } else if (typeof _parseDynamicKey === 'function') {
            const parsed = _parseDynamicKey(key);
            if (parsed) {
                if (parsed.type === 'skill') {
                    const sk = _findSkillById(parsed.id);
                    const attrMeta = window.SKILL_ATTRS ? window.SKILL_ATTRS[parsed.attr] : null;
                    label = `${sk ? sk.name : parsed.id} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                    icon = attrMeta ? (attrMeta.icon || '🌀') : '🌀';
                } else if (parsed.type === 'weapon') {
                    const weps = (typeof config !== 'undefined' && config.shopItems && config.shopItems.weapons) ? config.shopItems.weapons : [];
                    const w = weps.find(x => x.id === parsed.id);
                    const attrMeta = window.WEAPON_ATTRS ? window.WEAPON_ATTRS[parsed.attr] : null;
                    label = `${w ? w.name : parsed.id} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                    icon = attrMeta ? (attrMeta.icon || '🔫') : '🔫';
                } else if (parsed.type === 'ammo') {
                    const attrMeta = window.AMMO_ATTRS ? window.AMMO_ATTRS[parsed.attr] : null;
                    const ammoName = (window.AMMO_NAMES && window.AMMO_NAMES[parsed.id]) || (parsed.id ? (parsed.id.charAt(0).toUpperCase() + parsed.id.slice(1)) : '');
                    label = `Munición ${ammoName} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                    icon = attrMeta ? (attrMeta.icon || '💣') : '💣';
                } else if (parsed.type === 'basic') {
                    const styleName = (window.BASIC_STYLE_NAMES && window.BASIC_STYLE_NAMES[parsed.id]) || parsed.id;
                    const attrMeta = window.BASIC_ATTRS ? window.BASIC_ATTRS[parsed.attr] : null;
                    label = `Básico ${styleName} → ${attrMeta ? attrMeta.label : parsed.attr}`;
                    icon = attrMeta ? (attrMeta.icon || '⚡') : '⚡';
                }
            }
        }

        const perLvl = fmt(numVal, isFlat, true);
        const maxTotal = fmt(numVal * maxLvl, isFlat, true);
        return {
            key,
            icon,
            label,
            perLvl,
            maxTotal,
            html: `${icon} ${perLvl}/niv ${label} <span style="color:#8899aa;">(máx ${maxTotal})</span>`
        };
    });
};

function _effectCatColor(cat) {
    const m = { combate:'#ff3131', defensa:'#00d2ff', utilidad:'#f0c040', economía:'#10b981', 'curación':'#4ade80', unlock:'#a855f7', desbloqueo:'#a855f7', skill:'#f97316', skills:'#f97316', weapon:'#ef4444', armas:'#ef4444', ammo:'#f43f5e', custom:'#38bdf8' };
    return m[cat] || '#888';
}

// ═══════════════════════════════════════════════════════════
// MODAL UNIFICADO Y DINÁMICO DE SELECCIÓN DE EFECTOS
// ═══════════════════════════════════════════════════════════
window._effectModalTalentIdx = null;
window._effectModalCallback = null;
window._effectModalFilter = '';
window._effectModalCategory = 'all';

window.openEffectPickerModal = function(talentIdxOrNull, onSelectCallback = null) {
    window._effectModalTalentIdx = talentIdxOrNull;
    window._effectModalCallback = onSelectCallback;
    window._effectModalFilter = '';
    window._effectModalCategory = 'all';
    _renderEffectPickerModal();
};

window._renderEffectPickerModal = function() {
    const idx = window._effectModalTalentIdx;
    const cb = window._effectModalCallback;
    if (idx === null && !cb) return;

    let existingKeys = [];
    if (idx !== null && config?.talentsConfig?.talents?.[idx]) {
        existingKeys = Object.keys(config.talentsConfig.talents[idx].effects || {});
    } else if (Array.isArray(window._cmEffects)) {
        existingKeys = window._cmEffects.map(e => e.key);
    }

    const filter = (window._effectModalFilter || '').toLowerCase().trim();
    const activeCategory = window._effectModalCategory || 'all';

    // Compilar todas las opciones disponibles
    const allItems = [];

    // 1. Estadísticas fijas del catálogo
    for (const [key, meta] of Object.entries(window.TALENT_EFFECTS_CATALOG || {})) {
        allItems.push({
            key: key,
            label: meta.label,
            icon: meta.icon,
            cat: meta.cat,
            sub: `Atributo • ${meta.cat}`,
            defaultValue: meta.defaultValue || 0.01,
            isFlat: !!meta.isFlat
        });
    }

    // 2. Habilidades dinámicas (se listan como Habilidad individual, los parámetros se agregan luego)
    const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
    const skills = cfg.skillsData || {};
    for (const [skId, sk] of Object.entries(skills)) {
        const skName = sk.name || skId;
        allItems.push({
            key: `skill_group:${skId}`,
            skillId: skId,
            label: skName,
            icon: sk.icon || '🌀',
            cat: 'skill',
            sub: `Habilidad • ID: ${skId} • Configurar parámetros`,
            defaultValue: 0,
            isFlat: false,
            isSkillGroup: true
        });
    }

    // 3. Armas
    const weapons = (cfg.shopItems && cfg.shopItems.weapons) ? cfg.shopItems.weapons : [];
    weapons.forEach(w => {
        const wName = w.name || w.id;
        for (const [attrKey, attrMeta] of Object.entries(window.WEAPON_ATTRS || {})) {
            allItems.push({
                key: `weapon:${w.id}:${attrKey}`,
                label: `${wName} → ${attrMeta.label}`,
                icon: attrMeta.icon || '🔫',
                cat: 'weapon',
                sub: `Arma • ID: ${w.id} • Unidad: ${attrMeta.unit}`,
                defaultValue: attrKey === 'base' ? 5 : 0.05,
                isFlat: attrKey === 'base'
            });
        }
    });

    // 4. Municiones
    const ammo = (cfg.shopItems && cfg.shopItems.ammo) ? cfg.shopItems.ammo : {};
    for (const [ammoType, ammoData] of Object.entries(ammo)) {
        const ammoName = (window.AMMO_NAMES && window.AMMO_NAMES[ammoType]) || (ammoType.charAt(0).toUpperCase() + ammoType.slice(1));
        for (const [attrKey, attrMeta] of Object.entries(window.AMMO_ATTRS || {})) {
            allItems.push({
                key: `ammo:${ammoType}:${attrKey}`,
                label: `Munición ${ammoName} → ${attrMeta.label}`,
                icon: attrMeta.icon || '💥',
                cat: 'ammo',
                sub: `Munición • ${ammoType} • Unidad: ${attrMeta.unit}`,
                defaultValue: attrKey === 'bulletSpeed' ? 50 : 0.05,
                isFlat: attrKey === 'bulletSpeed' || attrKey === 'range'
            });
        }
    }

    // 5. Desbloqueos
    weapons.forEach(w => {
        allItems.push({
            key: `unlock:weapon:${w.id}`,
            label: `Desbloquear Arma: ${w.name || w.id}`,
            icon: '🔫',
            cat: 'unlock',
            sub: `Desbloqueo • Arma ID: ${w.id}`,
            defaultValue: 1,
            isFlat: true
        });
    });
    const shields = (cfg.shopItems && cfg.shopItems.shields) ? cfg.shopItems.shields : [];
    shields.forEach(s => {
        allItems.push({
            key: `unlock:shield:${s.id}`,
            label: `Desbloquear Escudo: ${s.name || s.id}`,
            icon: '🛡️',
            cat: 'unlock',
            sub: `Desbloqueo • Escudo ID: ${s.id}`,
            defaultValue: 1,
            isFlat: true
        });
    });
    const engines = (cfg.shopItems && cfg.shopItems.engines) ? cfg.shopItems.engines : [];
    engines.forEach(e => {
        allItems.push({
            key: `unlock:engine:${e.id}`,
            label: `Desbloquear Motor: ${e.name || e.id}`,
            icon: '🚀',
            cat: 'unlock',
            sub: `Desbloqueo • Motor ID: ${e.id}`,
            defaultValue: 1,
            isFlat: true
        });
    });
    const ships = (cfg.shipModels) ? cfg.shipModels : [];
    ships.forEach(ship => {
        allItems.push({
            key: `unlock:ship:${ship.id}`,
            label: `Desbloquear Nave: ${ship.name || ship.id}`,
            icon: '🛸',
            cat: 'unlock',
            sub: `Desbloqueo • Nave ID: ${ship.id}`,
            defaultValue: 1,
            isFlat: true
        });
    });
    for (const [skId, sk] of Object.entries(skills)) {
        allItems.push({
            key: `unlock:skill:${skId}`,
            label: `Desbloquear Habilidad: ${sk.name || skId}`,
            icon: '🌀',
            cat: 'unlock',
            sub: `Desbloqueo • Habilidad ID: ${skId}`,
            defaultValue: 1,
            isFlat: true
        });
    }

    // Filtrar elementos ya existentes en el talento
    const availableItems = allItems.filter(item => {
        if (item.isSkillGroup) {
            // Solo ocultar la habilidad si ya tiene TODOS los atributos de SKILL_ATTRS agregados
            const allAttrKeys = Object.keys(window.SKILL_ATTRS || {});
            const hasAll = allAttrKeys.length > 0 && allAttrKeys.every(ak => existingKeys.includes(`skill:${item.skillId}:${ak}`));
            return !hasAll;
        }
        return !existingKeys.includes(item.key);
    });

    // Filtrar por categoría activa
    let filteredItems = availableItems;
    if (activeCategory !== 'all' && activeCategory !== 'custom') {
        filteredItems = availableItems.filter(item => {
            if (activeCategory === 'skill') {
                return item.cat === 'skill' || (item.cat === 'unlock' && item.key.startsWith('unlock:skill:'));
            }
            if (activeCategory === 'weapon') {
                return item.cat === 'weapon' || (item.cat === 'unlock' && item.key.startsWith('unlock:weapon:'));
            }
            return item.cat === activeCategory;
        });
    }

    // Filtrar por término de búsqueda
    if (filter) {
        filteredItems = filteredItems.filter(item => 
            item.label.toLowerCase().includes(filter) ||
            item.key.toLowerCase().includes(filter) ||
            item.sub.toLowerCase().includes(filter)
        );
    }

    const categoryTabs = [
        { id: 'all', label: '✨ Todas' },
        { id: 'combate', label: '⚔️ Combate', color: '#ff3131' },
        { id: 'defensa', label: '🛡️ Defensa', color: '#00d2ff' },
        { id: 'curación', label: '💚 Curación', color: '#4ade80' },
        { id: 'utilidad', label: '🚀 Utilidad', color: '#f0c040' },
        { id: 'skill', label: '🌀 Habilidades', color: '#f97316' },
        { id: 'weapon', label: '🔫 Armas', color: '#ef4444' },
        { id: 'ammo', label: '💥 Munición', color: '#f43f5e' },
        { id: 'unlock', label: '🔓 Desbloqueos', color: '#a855f7' },
        { id: 'custom', label: '⚙️ Personalizado', color: '#38bdf8' }
    ];

    let contentHtml = '';

    if (activeCategory === 'custom') {
        // Vista de Efecto Personalizado
        contentHtml = `
            <div style="background:rgba(255,255,255,0.02); border:1px solid rgba(0,210,255,0.2); border-radius:12px; padding:20px; display:flex; flex-direction:column; gap:16px;">
                <div style="display:flex; align-items:center; gap:10px;">
                    <span style="font-size:1.6rem;">⚙️</span>
                    <div>
                        <h4 style="margin:0; color:var(--primary); font-size:1rem; letter-spacing:0.5px;">Crear Efecto Personalizado Libre</h4>
                        <div style="font-size:0.72rem; color:#888; margin-top:2px;">Podés vincular cualquier clave de estadística, modificador especial o desbloqueo sin límites.</div>
                    </div>
                </div>

                <div style="display:grid; grid-template-columns:1fr 1fr; gap:12px;">
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px; font-weight:bold;">CLAVE INTERNA (KEY) *</label>
                        <input type="text" id="custom-effect-key" placeholder="ej: stealth_duration, crit_multiplier, bonus_xp" style="width:100%; font-family:'JetBrains Mono'; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.15); border-radius:6px; padding:8px 10px; color:white; font-size:0.8rem;">
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px; font-weight:bold;">NOMBRE VISIBLE / ETIQUETA *</label>
                        <input type="text" id="custom-effect-label" placeholder="ej: Duración de Sigilo, Multiplicador Crítico" style="width:100%; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.15); border-radius:6px; padding:8px 10px; color:white; font-size:0.8rem;">
                    </div>
                </div>

                <div style="display:grid; grid-template-columns:80px 1fr 1fr; gap:12px; align-items:flex-end;">
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px; font-weight:bold;">ICONO</label>
                        <input type="text" id="custom-effect-icon" value="✨" style="width:100%; text-align:center; font-size:1.4rem; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.15); border-radius:6px; padding:4px;">
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px; font-weight:bold;">VALOR BASE POR NIVEL</label>
                        <input type="number" step="0.01" id="custom-effect-val" value="0.05" style="width:100%; font-family:'JetBrains Mono'; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.15); border-radius:6px; padding:8px 10px; color:white; font-size:0.8rem;">
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px; font-weight:bold;">TIPO DE CÁLCULO</label>
                        <div style="display:flex; gap:6px;">
                            <button type="button" id="btn-custom-flat" onclick="window._customEffectFlat=true; document.getElementById('btn-custom-flat').style.background='rgba(255,150,50,0.2)'; document.getElementById('btn-custom-flat').style.borderColor='#ff9632'; document.getElementById('btn-custom-pct').style.background='rgba(255,255,255,0.05)'; document.getElementById('btn-custom-pct').style.borderColor='rgba(255,255,255,0.1)';" style="flex:1; padding:8px; font-size:0.75rem; font-weight:bold; border-radius:6px; border:1px solid rgba(255,255,255,0.1); background:rgba(255,255,255,0.05); color:#ff9632; cursor:pointer;">FIJO (pts)</button>
                            <button type="button" id="btn-custom-pct" onclick="window._customEffectFlat=false; document.getElementById('btn-custom-pct').style.background='rgba(0,210,255,0.2)'; document.getElementById('btn-custom-pct').style.borderColor='#00d2ff'; document.getElementById('btn-custom-flat').style.background='rgba(255,255,255,0.05)'; document.getElementById('btn-custom-flat').style.borderColor='rgba(255,255,255,0.1)';" style="flex:1; padding:8px; font-size:0.75rem; font-weight:bold; border-radius:6px; border:1px solid #00d2ff; background:rgba(0,210,255,0.2); color:#00d2ff; cursor:pointer;">% (Porcentual)</button>
                        </div>
                    </div>
                </div>

                <div style="display:flex; justify-content:flex-end; margin-top:10px;">
                    <button type="button" class="btn btn-primary" onclick="submitCustomEffect()" style="padding:10px 24px; font-size:0.85rem; font-weight:bold;">➕ AGREGAR ESTE EFECTO AL TALENTO</button>
                </div>
            </div>
        `;
    } else {
        // Lista de efectos disponibles
        if (filteredItems.length === 0) {
            contentHtml = `
                <div style="text-align:center; padding:3rem 1rem; color:#777;">
                    <div style="font-size:2rem; margin-bottom:8px;">🔍</div>
                    <div style="font-size:0.9rem; color:#aaa;">No se encontraron efectos coincidentes.</div>
                    <div style="font-size:0.75rem; margin-top:4px;">Podés buscar otra palabra o usar la pestaña <b>⚙️ Personalizado</b> para crear uno nuevo.</div>
                </div>
            `;
        } else {
            contentHtml = `
                <div style="display:grid; grid-template-columns:repeat(auto-fill, minmax(320px, 1fr)); gap:8px;">
                    ${filteredItems.map(item => {
                        const col = _effectCatColor(item.cat);
                        const isUnlock = item.cat === 'unlock';
                        return `
                        <div onclick="selectEffectFromPicker('${item.key}', ${item.defaultValue}, ${item.isFlat}, '${item.label.replace(/'/g, "\\'")}', '${item.icon.replace(/'/g, "\\'")}')" 
                             style="display:flex; align-items:center; gap:12px; padding:10px 14px; border-radius:10px; cursor:pointer; background:rgba(255,255,255,0.02); border:1px solid ${col}25; transition:all 0.15s;"
                             onmouseover="this.style.background='${col}12'; this.style.borderColor='${col}80'; this.style.transform='translateY(-1px);'"
                             onmouseout="this.style.background='rgba(255,255,255,0.02)'; this.style.borderColor='${col}25'; this.style.transform='none';">
                            <span style="font-size:1.6rem; flex-shrink:0; display:inline-flex; width:28px; height:28px; align-items:center; justify-content:center;">${assetIconHtml(item.icon, { size: 28, fallback: '🌀', emojiSize: '22px', emptyHtml: '🌀' })}</span>
                            <div style="flex:1; min-width:0;">
                                <div style="font-size:0.82rem; font-weight:bold; color:var(--text); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${item.label}</div>
                                <div style="font-size:0.65rem; color:#888; font-family:'JetBrains Mono'; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${item.key}</div>
                                <div style="font-size:0.6rem; color:${col}; margin-top:2px;">${item.sub}</div>
                            </div>
                            <div style="flex-shrink:0;">
                                ${item.isSkillGroup 
                                    ? `<span style="font-size:0.65rem; font-weight:bold; padding:3px 8px; border-radius:4px; background:rgba(249,115,22,0.15); color:#f97316; border:1px solid rgba(249,115,22,0.4);">HABILIDAD ⚙️</span>`
                                    : (isUnlock 
                                        ? `<span style="font-size:0.6rem; font-weight:bold; padding:2px 8px; border-radius:4px; background:rgba(168,85,247,0.15); color:#a855f7; border:1px solid rgba(168,85,247,0.3);">DESBLOQUEO</span>`
                                        : `<span style="font-size:0.65rem; font-weight:bold; padding:2px 6px; border-radius:4px; background:${item.isFlat ? 'rgba(255,150,50,0.12)' : 'rgba(0,210,255,0.12)'}; color:${item.isFlat ? '#ff9632' : '#00d2ff'}; border:1px solid ${item.isFlat ? 'rgba(255,150,50,0.3)' : 'rgba(0,210,255,0.3)'};">${item.isFlat ? 'FIJO' : '%'}</span>`
                                    )
                                }
                            </div>
                        </div>`;
                    }).join('')}
                </div>
            `;
        }
    }

    let html = `
    <div id="effect-picker-overlay" style="position:fixed; inset:0; background:rgba(0,0,0,0.85); backdrop-filter:blur(10px); z-index:100001; display:flex; align-items:center; justify-content:center; padding:1.5rem;" onclick="if(event.target===this)closeEffectPickerModal()">
        <div style="width:100%; max-width:760px; max-height:88vh; display:flex; flex-direction:column; background:#0b0f1a; border:1px solid rgba(0,210,255,0.3); border-radius:18px; box-shadow:0 30px 90px rgba(0,0,0,0.85); overflow:hidden;">
            <!-- Cabecera -->
            <div style="padding:1.2rem 1.6rem; border-bottom:1px solid rgba(255,255,255,0.06); display:flex; justify-content:space-between; align-items:center; background:rgba(0,210,255,0.04);">
                <div style="display:flex; align-items:center; gap:10px;">
                    <span style="font-size:1.4rem;">⚡</span>
                    <div>
                        <h3 style="color:var(--primary); font-size:1.15rem; margin:0; letter-spacing:0.04em;">SELECTOR DINÁMICO DE EFECTOS</h3>
                        <div style="font-size:0.7rem; color:#888;">Elegí o creá un efecto para este talento (${availableItems.length} disponibles)</div>
                    </div>
                </div>
                <button onclick="closeEffectPickerModal()" style="background:rgba(255,255,255,0.05); border:1px solid rgba(255,255,255,0.1); color:#aaa; cursor:pointer; width:32px; height:32px; border-radius:8px; font-size:1rem; display:flex; align-items:center; justify-content:center; transition:all 0.15s;" onmouseover="this.style.color='#fff'; this.style.borderColor='rgba(255,255,255,0.3)'" onmouseout="this.style.color='#aaa'; this.style.borderColor='rgba(255,255,255,0.1)'">✕</button>
            </div>

            <!-- Buscador + Categorías -->
            <div style="padding:1rem 1.6rem; border-bottom:1px solid rgba(255,255,255,0.05); background:rgba(0,0,0,0.25); display:flex; flex-direction:column; gap:10px;">
                <input type="text" id="effect-picker-search" placeholder="🔍 Buscar por nombre, atributo, arma o habilidad..." value="${filter}" oninput="window._effectModalFilter=this.value; _renderEffectPickerModal()" style="width:100%; background:rgba(255,255,255,0.04); border:1px solid rgba(0,210,255,0.25); border-radius:8px; padding:10px 14px; color:white; font-size:0.85rem; outline:none; box-sizing:border-box;">
                
                <!-- Chips de Categoría -->
                <div style="display:flex; gap:6px; flex-wrap:wrap; overflow-x:auto; padding-bottom:2px;">
                    ${categoryTabs.map(cat => {
                        const isActive = activeCategory === cat.id;
                        const col = cat.color || 'var(--primary)';
                        return `
                        <button onclick="window._effectModalCategory='${cat.id}'; _renderEffectPickerModal()" style="padding:4px 10px; font-size:0.7rem; border-radius:6px; cursor:pointer; font-weight:${isActive ? 'bold' : 'normal'}; border:1px solid ${isActive ? col : 'rgba(255,255,255,0.1)'}; background:${isActive ? col + '22' : 'rgba(255,255,255,0.03)'}; color:${isActive ? col : '#aaa'}; transition:all 0.15s; white-space:nowrap;">
                            ${cat.label}
                        </button>`;
                    }).join('')}
                </div>
            </div>

            <!-- Contenido Scrollable -->
            <div style="flex:1; overflow-y:auto; padding:1.2rem 1.6rem;">
                ${contentHtml}
            </div>
        </div>
    </div>`;

    const existing = document.getElementById('effect-picker-overlay');
    if (existing) existing.remove();
    document.body.insertAdjacentHTML('beforeend', html);

    if (activeCategory !== 'custom') {
        setTimeout(() => {
            const s = document.getElementById('effect-picker-search');
            if (s) { s.focus(); s.setSelectionRange(s.value.length, s.value.length); }
        }, 50);
    }
};

window.submitCustomEffect = function() {
    const keyInput = document.getElementById('custom-effect-key');
    const labelInput = document.getElementById('custom-effect-label');
    const iconInput = document.getElementById('custom-effect-icon');
    const valInput = document.getElementById('custom-effect-val');

    if (!keyInput || !keyInput.value.trim()) {
        if (keyInput) { keyInput.focus(); keyInput.style.borderColor = '#ff4444'; }
        return;
    }

    const key = keyInput.value.trim().toLowerCase().replace(/\s+/g, '_');
    const label = labelInput ? (labelInput.value.trim() || key) : key;
    const icon = iconInput ? (iconInput.value.trim() || '✨') : '✨';
    const isFlat = (window._customEffectFlat !== undefined) ? window._customEffectFlat : false;
    const val = parseFloat(valInput ? valInput.value : 0.05) || 0.01;

    selectEffectFromPicker(key, val, isFlat, label, icon);
};

window.closeEffectPickerModal = function() {
    const el = document.getElementById('effect-picker-overlay');
    if (el) el.remove();
    window._effectModalTalentIdx = null;
    window._effectModalCallback = null;
};

window.selectEffectFromPicker = function(key, defaultVal, isFlat, label, icon) {
    const idx = window._effectModalTalentIdx;
    const cb = window._effectModalCallback;
    const val = (typeof defaultVal === 'number') ? defaultVal : 0.01;
    const flat = !!isFlat;

    // Si es un grupo de habilidad, abrimos directamente el selector de parámetros para esa habilidad
    if (key.startsWith('skill_group:')) {
        const skId = key.replace('skill_group:', '');
        closeEffectPickerModal();
        if (idx !== null) {
            openSkillParamPickerModal(idx, skId);
        }
        return;
    }

    if (cb) {
        cb({ key, val, flat, label, icon });
    } else if (idx !== null && config?.talentsConfig?.talents?.[idx]) {
        const t = config.talentsConfig.talents[idx];
        if (!t.effects) t.effects = {};
        if (!t.effectsMeta) t.effectsMeta = {};
        t.effects[key] = val;
        t.effectsMeta[key] = { flat: flat };
        renderTalentCreator();
    }
    closeEffectPickerModal();
};

// ═══════════════════════════════════════════════════════════
// SELECTOR DE PARÁMETROS ESPECÍFICOS DE HABILIDAD
// ═══════════════════════════════════════════════════════════
window.openSkillParamPickerModal = function(talentIdx, skId) {
    const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
    const skills = cfg.skillsData || {};
    const sk = skills[skId] || {};
    const skName = sk.name || skId;
    const t = cfg.talentsConfig?.talents?.[talentIdx];
    if (!t) return;

    const existingEffects = t.effects || {};
    const availableAttrs = Object.entries(window.SKILL_ATTRS || {}).filter(([attrKey]) => {
        return existingEffects[`skill:${skId}:${attrKey}`] === undefined;
    });

    let itemsHtml = '';
    if (availableAttrs.length === 0) {
        itemsHtml = `
            <div style="text-align:center; padding:2rem 1rem; color:#888;">
                <div style="font-size:2rem; margin-bottom:8px;">✅</div>
                <div style="font-size:0.9rem; color:#aaa;">Esta habilidad ya tiene todos los parámetros configurados en este talento.</div>
            </div>
        `;
    } else {
        itemsHtml = `
            <div style="display:grid; grid-template-columns:repeat(auto-fill, minmax(280px, 1fr)); gap:10px;">
                ${availableAttrs.map(([attrKey, attrMeta]) => {
                    const defaultVal = attrKey === 'cd' ? -0.1 : 0.05;
                    const isFlat = false;
                    return `
                    <div onclick="addSkillParamToTalent(${talentIdx}, '${skId.replace(/'/g, "\\'")}', '${attrKey}', ${defaultVal}, ${isFlat})"
                         style="display:flex; align-items:center; gap:12px; padding:12px 14px; border-radius:10px; cursor:pointer; background:rgba(249,115,22,0.05); border:1px solid rgba(249,115,22,0.25); transition:all 0.15s;"
                         onmouseover="this.style.background='rgba(249,115,22,0.15)'; this.style.borderColor='rgba(249,115,22,0.8)'; this.style.transform='translateY(-1px)';"
                         onmouseout="this.style.background='rgba(249,115,22,0.05)'; this.style.borderColor='rgba(249,115,22,0.25)'; this.style.transform='none';">
                        <span style="font-size:1.8rem; flex-shrink:0;">${attrMeta.icon || '⚡'}</span>
                        <div style="flex:1; min-width:0;">
                            <div style="font-size:0.85rem; font-weight:bold; color:white;">${attrMeta.label}</div>
                            <div style="font-size:0.68rem; color:#f97316; font-family:'JetBrains Mono'; margin-top:2px;">skill:${skId}:${attrKey}</div>
                            <div style="font-size:0.62rem; color:#888; margin-top:1px;">Unidad base: ${attrMeta.unit || 'pts'}</div>
                        </div>
                        <span style="font-size:1rem; color:#f97316;">➕</span>
                    </div>`;
                }).join('')}
            </div>
        `;
    }

    const modalHtml = `
    <div id="skill-param-picker-overlay" style="position:fixed; inset:0; background:rgba(0,0,0,0.85); backdrop-filter:blur(10px); z-index:100002; display:flex; align-items:center; justify-content:center; padding:1.5rem;" onclick="if(event.target===this)closeSkillParamPickerModal()">
        <div style="width:100%; max-width:680px; max-height:85vh; display:flex; flex-direction:column; background:#0e121e; border:1px solid rgba(249,115,22,0.4); border-radius:18px; box-shadow:0 30px 90px rgba(0,0,0,0.9); overflow:hidden;">
            <!-- Cabecera -->
            <div style="padding:1.2rem 1.6rem; border-bottom:1px solid rgba(249,115,22,0.15); display:flex; justify-content:space-between; align-items:center; background:rgba(249,115,22,0.06);">
                <div style="display:flex; align-items:center; gap:10px;">
                    <span style="font-size:1.6rem;">🌀</span>
                    <div>
                        <h3 style="color:#f97316; font-size:1.1rem; margin:0; letter-spacing:0.04em;">MODIFICAR PARÁMETRO: ${skName.toUpperCase()}</h3>
                        <div style="font-size:0.72rem; color:#aaa;">Elegí qué atributo de la habilidad querés alterar con este talento</div>
                    </div>
                </div>
                <button onclick="closeSkillParamPickerModal()" style="background:rgba(255,255,255,0.05); border:1px solid rgba(255,255,255,0.1); color:#aaa; cursor:pointer; width:32px; height:32px; border-radius:8px; font-size:1rem; display:flex; align-items:center; justify-content:center; transition:all 0.15s;" onmouseover="this.style.color='#fff'; this.style.borderColor='rgba(255,255,255,0.3)'" onmouseout="this.style.color='#aaa'; this.style.borderColor='rgba(255,255,255,0.1)'">✕</button>
            </div>

            <!-- Contenido -->
            <div style="flex:1; overflow-y:auto; padding:1.4rem 1.6rem;">
                ${itemsHtml}
            </div>
        </div>
    </div>`;

    const existing = document.getElementById('skill-param-picker-overlay');
    if (existing) existing.remove();
    document.body.insertAdjacentHTML('beforeend', modalHtml);
};

window.closeSkillParamPickerModal = function() {
    const el = document.getElementById('skill-param-picker-overlay');
    if (el) el.remove();
};

window.addSkillParamToTalent = function(talentIdx, skId, attrKey, defaultVal, isFlat) {
    const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
    const t = cfg.talentsConfig?.talents?.[talentIdx];
    if (!t) return;
    if (!t.effects) t.effects = {};
    if (!t.effectsMeta) t.effectsMeta = {};

    const fullKey = `skill:${skId}:${attrKey}`;
    t.effects[fullKey] = defaultVal;
    t.effectsMeta[fullKey] = { flat: !!isFlat };

    closeSkillParamPickerModal();
    renderTalentCreator();
};

window.deleteTalentSkillGroup = function(talentIdx, skId) {
    const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
    const t = cfg.talentsConfig?.talents?.[talentIdx];
    if (!t || !t.effects) return;

    const prefix = `skill:${skId}:`;
    Object.keys(t.effects).forEach(key => {
        if (key.startsWith(prefix)) {
            delete t.effects[key];
            if (t.effectsMeta && t.effectsMeta[key]) {
                delete t.effectsMeta[key];
            }
        }
    });

    renderTalentCreator();
};

// ═══════════════════════════════════════════════════════════
// TOGGLE FLAT / PERCENTUAL POR EFECTO
// ═══════════════════════════════════════════════════════════
window.toggleEffectFlat = function(talentIdx, key) {
    const t = config.talentsConfig.talents[talentIdx];
    if (!t.effectsMeta) t.effectsMeta = {};
    if (!t.effectsMeta[key]) t.effectsMeta[key] = { flat: false };
    const wasFlat = !!t.effectsMeta[key].flat;
    t.effectsMeta[key].flat = !wasFlat;
    if (t.effects && t.effects[key] !== undefined) {
        t.effects[key] = wasFlat ? (t.effects[key] / 100) : (t.effects[key] * 100);
    }
    renderTalentCreator();
};

// ═══════════════════════════════════════════════════════════
// FUNCIONES CRUD DE EFECTOS
// ═══════════════════════════════════════════════════════════
window.addTalentEffect = function(talentIdx) {
    window.openEffectPickerModal(talentIdx);
};

window.updateTalentEffectKey = function(talentIdx, oldKey, newKey) {
    const t = config.talentsConfig.talents[talentIdx];
    if (t.effects[newKey] !== undefined) return;
    const val = t.effects[oldKey];
    delete t.effects[oldKey];
    t.effects[newKey] = val;
    if (t.effectsMeta) {
        if (t.effectsMeta[oldKey]) { t.effectsMeta[newKey] = t.effectsMeta[oldKey]; delete t.effectsMeta[oldKey]; }
    }
    renderTalentCreator();
};

window.deleteTalentEffect = function(talentIdx, key) {
    const t = config.talentsConfig.talents[talentIdx];
    delete t.effects[key];
    if (t.effectsMeta && t.effectsMeta[key]) delete t.effectsMeta[key];
    renderTalentCreator();
};

window.renderTalentMapper = function(connectingMousePos = null, opts = null) {
    const canvas = document.getElementById('talent-mapper-canvas');
    if (!canvas) return;
    const ctx = canvas.getContext('2d');

    // Inicializar canvas y listeners del mapper si aún no están listos
    if (!canvas._talentMapperInitialized && typeof initTalentMapper === 'function') {
        initTalentMapper();
        // Aun en init, rellenar el panel lateral
        try { renderTalentMapperSideList(); } catch (e) { console.error(e); }
        return;
    }

    // Sincronizar dimensiones con resolución HiDPI / Retina
    const { w, h, dpr } = (typeof syncTalentCanvasSize === 'function') 
        ? syncTalentCanvasSize() 
        : { w: canvas.width, h: canvas.height, dpr: 1 };

    // Resetear transformada a píxeles lógicos con escala de alta definición
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const talentZoom = (typeof window.talentZoom !== 'undefined') ? window.talentZoom : (typeof window['talentZoom'] !== 'undefined' ? window['talentZoom'] : 1.0);
    const talentPanOffset = (typeof window.talentPanOffset !== 'undefined') ? window.talentPanOffset : (typeof window['talentPanOffset'] !== 'undefined' ? window['talentPanOffset'] : { x: 0, y: 0 });

    // Limpiar canvas
    ctx.clearRect(0, 0, w, h);

    // Helper: world to screen conversion (en coordenadas lógicas)
    const worldToScreen = (wx, wy) => ({
        x: wx * talentZoom + talentPanOffset.x,
        y: wy * talentZoom + talentPanOffset.y
    });

    // ─── REJILLA TÁCTICA SCI-FI ANCLADA AL MUNDO ───
    const minorStep = 40;
    const majorStep = 200;
    const minWorldX = -talentPanOffset.x / talentZoom;
    const maxWorldX = (w - talentPanOffset.x) / talentZoom;
    const minWorldY = -talentPanOffset.y / talentZoom;
    const maxWorldY = (h - talentPanOffset.y) / talentZoom;

    // Cuadrícula menor (se atenúa suavemente al alejar la cámara)
    if (talentZoom > 0.35) {
        const minorAlpha = Math.min(0.06, (talentZoom - 0.35) * 0.12);
        ctx.strokeStyle = `rgba(0, 210, 255, ${minorAlpha})`;
        ctx.lineWidth = 1;
        ctx.beginPath();
        const startX = Math.floor(minWorldX / minorStep) * minorStep;
        for (let wx = startX; wx <= maxWorldX; wx += minorStep) {
            const sx = Math.round(wx * talentZoom + talentPanOffset.x);
            ctx.moveTo(sx, 0);
            ctx.lineTo(sx, h);
        }
        const startY = Math.floor(minWorldY / minorStep) * minorStep;
        for (let wy = startY; wy <= maxWorldY; wy += minorStep) {
            const sy = Math.round(wy * talentZoom + talentPanOffset.y);
            ctx.moveTo(0, sy);
            ctx.lineTo(w, sy);
        }
        ctx.stroke();
    }

    // Cuadrícula mayor (siempre nítida y sutil)
    ctx.strokeStyle = 'rgba(0, 210, 255, 0.12)';
    ctx.lineWidth = 1.2;
    ctx.beginPath();
    const startMajorX = Math.floor(minWorldX / majorStep) * majorStep;
    for (let wx = startMajorX; wx <= maxWorldX; wx += majorStep) {
        const sx = Math.round(wx * talentZoom + talentPanOffset.x);
        ctx.moveTo(sx, 0);
        ctx.lineTo(sx, h);
    }
    const startMajorY = Math.floor(minWorldY / majorStep) * majorStep;
    for (let wy = startMajorY; wy <= maxWorldY; wy += majorStep) {
        const sy = Math.round(wy * talentZoom + talentPanOffset.y);
        ctx.moveTo(0, sy);
        ctx.lineTo(w, sy);
    }
    ctx.stroke();

    // Ejes cartesianos de origen (0, 0)
    const axisX = Math.round(talentPanOffset.x);
    const axisY = Math.round(talentPanOffset.y);
    ctx.strokeStyle = 'rgba(0, 210, 255, 0.25)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    if (axisX >= 0 && axisX <= w) {
        ctx.moveTo(axisX, 0);
        ctx.lineTo(axisX, h);
    }
    if (axisY >= 0 && axisY <= h) {
        ctx.moveTo(0, axisY);
        ctx.lineTo(w, axisY);
    }
    ctx.stroke();

    // Datos del mapper
    const connections = config.talentsConfig.connections || [];
    const nodes = config.talentsConfig.nodes || {};
    const talents = config.talentsConfig.talents || [];

    // ═══ Bounds del árbol + Centro visual (centro siempre en 0,0) ═══
    const ctr = worldToScreen(0, 0);
    const treeNodes = Object.values(nodes);

    // Bounds solo si hay nodos
    if (treeNodes.length > 0) {
        let bMinX = 0, bMinY = 0, bMaxX = 0, bMaxY = 0;
        for (const p of treeNodes) {
            bMinX = Math.min(bMinX, p.x); bMinY = Math.min(bMinY, p.y);
            bMaxX = Math.max(bMaxX, p.x); bMaxY = Math.max(bMaxY, p.y);
        }

        const PAD = 200;
        const tl = worldToScreen(bMinX - PAD, bMinY - PAD);
        const br = worldToScreen(bMaxX + PAD, bMaxY + PAD);

        ctx.strokeStyle = 'rgba(0, 210, 255, 0.12)';
        ctx.lineWidth = 1;
        ctx.setLineDash([8, 6]);
        ctx.strokeRect(tl.x, tl.y, br.x - tl.x, br.y - tl.y);
        ctx.setLineDash([]);
    }

    // Centro visual siempre visible en (0,0)
    const MARK = 18;
    ctx.strokeStyle = 'rgba(255, 215, 0, 0.45)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(ctr.x - MARK, ctr.y);
    ctx.lineTo(ctr.x + MARK, ctr.y);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(ctr.x, ctr.y - MARK);
    ctx.lineTo(ctr.x, ctr.y + MARK);
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(ctr.x, ctr.y, MARK * 0.6, 0, Math.PI * 2);
    ctx.stroke();
    ctx.fillStyle = 'rgba(255, 215, 0, 0.6)';
    ctx.beginPath();
    ctx.arc(ctr.x, ctr.y, 3, 0, Math.PI * 2);
    ctx.fill();
    ctx.font = '9px Outfit, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'bottom';
    ctx.fillStyle = 'rgba(255, 215, 0, 0.5)';
    ctx.fillText('CENTRO (0,0)', ctr.x, ctr.y - MARK * 0.6 - 4);

    // Conexiones de talentos (Estilo conductos de energía estelar)
    connections.forEach(conn => {
        const fromNode = nodes[conn.from];
        const toNode = nodes[conn.to];
        if (!fromNode || !toNode) return;

        const start = worldToScreen(fromNode.x, fromNode.y);
        const end = worldToScreen(toNode.x, toNode.y);

        const fromTalent = talents.find(t => t.id === conn.from);
        const toTalent = talents.find(t => t.id === conn.to);
        const col1 = fromTalent ? (getCategoryColor(fromTalent.category) || '#00d2ff') : '#00d2ff';
        const col2 = toTalent ? (getCategoryColor(toTalent.category) || '#00d2ff') : '#00d2ff';

        const lineW = Math.max(2, Math.min(5, 3 * talentZoom));

        ctx.save();
        const grad = ctx.createLinearGradient(start.x, start.y, end.x, end.y);
        grad.addColorStop(0, col1);
        grad.addColorStop(1, col2);

        // Resplandor exterior
        ctx.strokeStyle = grad;
        ctx.lineWidth = lineW;
        ctx.shadowColor = col1;
        ctx.shadowBlur = Math.max(4, 10 * talentZoom);
        ctx.beginPath();
        ctx.moveTo(start.x, start.y);
        ctx.lineTo(end.x, end.y);
        ctx.stroke();

        // Núcleo brillante de plasma blanco
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.45)';
        ctx.lineWidth = Math.max(1, lineW * 0.35);
        ctx.shadowBlur = 0;
        ctx.stroke();
        ctx.restore();
    });

    // Dibujar previsualización de conexión en progreso
    if (connectStartNodeId && connectingMousePos && nodes[connectStartNodeId]) {
        const startNode = nodes[connectStartNodeId];
        const start = worldToScreen(startNode.x, startNode.y);

        ctx.strokeStyle = 'rgba(255, 215, 0, 0.8)';
        ctx.lineWidth = 2;
        ctx.setLineDash([5, 5]);
        ctx.beginPath();
        ctx.moveTo(start.x, start.y);
        ctx.lineTo(connectingMousePos.x, connectingMousePos.y);
        ctx.stroke();
        ctx.setLineDash([]);
    }

    // Dibujar Nodos
    ctx.shadowBlur = 0;

    const searchTerm = talentMapperSearchTerm || '';

    for (const [id, pos] of Object.entries(nodes)) {
        const t = talents.find(x => x.id === id);
        if (!t) continue;

        const screen = worldToScreen(pos.x, pos.y);
        const nodeType = pos.nodeType || 'small';
        const typeInfo = NODE_TYPES[nodeType] || NODE_TYPES.small;
        // Tamaños con mínimo para que no desaparezcan al zoom out
        const radius = Math.max(typeInfo.radius * talentZoom, typeInfo.radius * 0.35);
        const iconSize = Math.max(Math.round(parseInt(typeInfo.iconSize) * talentZoom), Math.round(parseInt(typeInfo.iconSize) * 0.35));
        const labelSize = Math.max(Math.round(parseInt(typeInfo.labelSize) * talentZoom), 8);

        // Aplicar filtro de búsqueda
        if (searchTerm && !t.name.toLowerCase().includes(searchTerm) && !t.id.toLowerCase().includes(searchTerm)) {
            ctx.globalAlpha = 0.2;
            ctx.fillStyle = '#1a1a2e';
            ctx.beginPath();
            ctx.arc(screen.x, screen.y, radius * 0.6, 0, Math.PI * 2);
            ctx.fill();
            ctx.globalAlpha = 1.0;
            continue;
        }

        // Colores dinámicos por rama/categoría
        const catColor = (typeof getCategoryColor === 'function') ? (getCategoryColor(t.category) || '#00d2ff') : '#00d2ff';
        const catColorDark = (typeof darkenHexColor === 'function') ? darkenHexColor(catColor, 0.35) : '#005a7a';

        const isSelected = selectedTalentNodeId === id;
        const isHovered = talentMapperHoveredNode === id;
        const time = Date.now() / 1000;

        // ═══════════════════════════════════════════════════════
        // SMALL NODE - Círculo simple, minimalista
        // ═══════════════════════════════════════════════════════
        if (nodeType === 'small') {
            // Glow sutil
            if (isSelected || isHovered) {
                ctx.shadowColor = catColor;
                ctx.shadowBlur = 12 * (isSelected ? 1.5 : 1);
            }

            // Borde exterior
            ctx.strokeStyle = isSelected ? '#ffffff' : catColor;
            ctx.lineWidth = typeInfo.borderWidth;
            ctx.fillStyle = '#060d1a';
            ctx.beginPath();
            ctx.arc(screen.x, screen.y, radius, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
            ctx.shadowBlur = 0;

            // Línea decorativa sutil (anillo interior)
            ctx.strokeStyle = 'rgba(255,255,255,0.06)';
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.arc(screen.x, screen.y, radius - 4 * talentZoom, 0, Math.PI * 2);
            ctx.stroke();

    // Icono: textura si el icon es ruta, emoji si no
            if (typeof window._talentIconCache === 'undefined') window._talentIconCache = {};
            const iconIsPath = t.icon && (t.icon.indexOf('res://') !== -1 || /assets\//.test(t.icon) || /\.(png|jpg|jpeg|webp|gif|svg)$/i.test(t.icon));
            if (iconIsPath) {
                const iconUrl = (typeof resolveAssetWebUrl === 'function') ? resolveAssetWebUrl(t.icon) : t.icon;
                let img = window._talentIconCache[iconUrl];
                if (img === undefined) {
                    img = new Image();
                    img.onload = () => { /* se redibuja en el próximo frame del bucle */ };
                    window._talentIconCache[iconUrl] = img;
                    img.src = iconUrl;
                }
                if (img && img.complete && img.naturalWidth > 0) {
                    const sz = Math.min(radius * 1.1, iconSize * 1.1);
                    ctx.drawImage(img, screen.x - sz / 2, screen.y - sz / 2, sz, sz);
                } else {
                    ctx.font = `${iconSize}px Arial`;
                    ctx.textAlign = 'center';
                    ctx.textBaseline = 'middle';
                    ctx.fillText('🌀', screen.x, screen.y);
                }
            } else {
                ctx.font = `${iconSize}px Arial`;
                ctx.textAlign = 'center';
                ctx.textBaseline = 'middle';
                ctx.fillText(t.icon || '🌳', screen.x, screen.y);
            }
        }

        // ═══════════════════════════════════════════════════════
        // NOTABLE NODE - Hexágono con gradiente y brillo
        // ═══════════════════════════════════════════════════════
        else if (nodeType === 'notable') {
            const glowPulse = 0.7 + Math.sin(time * 2) * 0.3;

            // Glow exterior animado
            if (isSelected || isHovered) {
                ctx.shadowColor = catColor;
                ctx.shadowBlur = 22 * (isSelected ? 1.5 : 1);
            } else {
                ctx.shadowColor = catColor;
                ctx.shadowBlur = 8 * glowPulse;
            }

            // Borde hexagonal exterior
            ctx.strokeStyle = isSelected ? '#ffffff' : catColor;
            ctx.lineWidth = typeInfo.borderWidth;
            ctx.beginPath();
            for (let i = 0; i < 6; i++) {
                const angle = (Math.PI / 3) * i - Math.PI / 6;
                const hx = screen.x + radius * Math.cos(angle);
                const hy = screen.y + radius * Math.sin(angle);
                i === 0 ? ctx.moveTo(hx, hy) : ctx.lineTo(hx, hy);
            }
            ctx.closePath();

            // Relleno con gradiente radial
            const gradBg = ctx.createRadialGradient(screen.x, screen.y - radius * 0.3, 0, screen.x, screen.y, radius);
            gradBg.addColorStop(0, '#0f2035');
            gradBg.addColorStop(1, '#060d1a');
            ctx.fillStyle = gradBg;
            ctx.fill();
            ctx.stroke();
            ctx.shadowBlur = 0;

            // Borde interior decorativo
            ctx.strokeStyle = 'rgba(255,255,255,0.08)';
            ctx.lineWidth = 1;
            ctx.beginPath();
            for (let i = 0; i < 6; i++) {
                const angle = (Math.PI / 3) * i - Math.PI / 6;
                const hx = screen.x + (radius - 5 * talentZoom) * Math.cos(angle);
                const hy = screen.y + (radius - 5 * talentZoom) * Math.sin(angle);
                i === 0 ? ctx.moveTo(hx, hy) : ctx.lineTo(hx, hy);
            }
            ctx.closePath();
            ctx.stroke();

            // Líneas de esquina decorativas (peak marks)
            ctx.strokeStyle = catColor;
            ctx.lineWidth = 1.5;
            ctx.globalAlpha = 0.4;
            for (let i = 0; i < 6; i++) {
                const angle = (Math.PI / 3) * i - Math.PI / 6;
                const innerR = radius - 3 * talentZoom;
                const outerR = radius + 4 * talentZoom;
                ctx.beginPath();
                ctx.moveTo(screen.x + innerR * Math.cos(angle), screen.y + innerR * Math.sin(angle));
                ctx.lineTo(screen.x + outerR * Math.cos(angle), screen.y + outerR * Math.sin(angle));
                ctx.stroke();
            }
            ctx.globalAlpha = 1.0;

            // Icono
            if (typeof window._talentIconCache === 'undefined') window._talentIconCache = {};
            const iconIsPath = t.icon && (t.icon.indexOf('res://') !== -1 || /assets\//.test(t.icon) || /\.(png|jpg|jpeg|webp|gif|svg)$/i.test(t.icon));
            if (iconIsPath) {
                const iconUrl = (typeof resolveAssetWebUrl === 'function') ? resolveAssetWebUrl(t.icon) : t.icon;
                let img = window._talentIconCache[iconUrl];
                if (img === undefined) {
                    img = new Image();
                    window._talentIconCache[iconUrl] = img;
                    img.src = iconUrl;
                }
                if (img && img.complete && img.naturalWidth > 0) {
                    const sz = Math.min(radius * 1.1, iconSize * 1.1);
                    ctx.drawImage(img, screen.x - sz / 2, screen.y - sz / 2, sz, sz);
                } else {
                    ctx.font = `${iconSize}px Arial`;
                    ctx.textAlign = 'center';
                    ctx.textBaseline = 'middle';
                    ctx.fillText('🌀', screen.x, screen.y);
                }
            } else {
                ctx.font = `${iconSize}px Arial`;
                ctx.textAlign = 'center';
                ctx.textBaseline = 'middle';
                ctx.fillText(t.icon || '🌳', screen.x, screen.y);
            }
        }

        // ═══════════════════════════════════════════════════════
        // KEYSTONE NODE - Escudo ornamental con aura animada
        // ═══════════════════════════════════════════════════════
        else if (nodeType === 'keystone') {
            const glowPulse = 0.6 + Math.sin(time * 1.5) * 0.4;
            const rotateAngle = time * 0.3;

            // Aura exterior animada (anillo rotatorio)
            ctx.save();
            ctx.translate(screen.x, screen.y);
            ctx.rotate(rotateAngle);
            ctx.strokeStyle = catColor;
            ctx.lineWidth = 1.5;
            ctx.globalAlpha = 0.2 * glowPulse;
            ctx.beginPath();
            for (let i = 0; i < 12; i++) {
                const a = (Math.PI / 6) * i;
                const r1 = radius + 12 * talentZoom;
                const r2 = radius + 16 * talentZoom;
                ctx.moveTo(r1 * Math.cos(a), r1 * Math.sin(a));
                ctx.lineTo(r2 * Math.cos(a), r2 * Math.sin(a));
            }
            ctx.stroke();
            ctx.globalAlpha = 1.0;
            ctx.restore();

            // Anillo exterior decorativo
            ctx.strokeStyle = 'rgba(255,215,0,0.2)';
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.arc(screen.x, screen.y, radius + 10 * talentZoom, 0, Math.PI * 2);
            ctx.stroke();

            // Glow
            if (isSelected || isHovered) {
                ctx.shadowColor = catColor;
                ctx.shadowBlur = 30 * (isSelected ? 1.5 : 1);
            } else {
                ctx.shadowColor = '#ffd700';
                ctx.shadowBlur = 14 * glowPulse;
            }

            // Borde principal - forma de escudo octogonal
            const outerR = radius;
            const innerR = radius * 0.82;
            ctx.beginPath();
            for (let i = 0; i < 8; i++) {
                const aOuter = (Math.PI / 4) * i - Math.PI / 8;
                const aInner = aOuter + Math.PI / 8;
                const ox = screen.x + outerR * Math.cos(aOuter);
                const oy = screen.y + outerR * Math.sin(aOuter);
                const ix = screen.x + innerR * Math.cos(aInner);
                const iy = screen.y + innerR * Math.sin(aInner);
                i === 0 ? ctx.moveTo(ox, oy) : ctx.lineTo(ox, oy);
                ctx.lineTo(ix, iy);
            }
            ctx.closePath();

            // Relleno con gradiente premium
            const gradKeystone = ctx.createRadialGradient(screen.x, screen.y - radius * 0.4, 0, screen.x, screen.y, radius);
            gradKeystone.addColorStop(0, '#1a2840');
            gradKeystone.addColorStop(0.5, '#0d1a2d');
            gradKeystone.addColorStop(1, '#050a14');
            ctx.fillStyle = gradKeystone;
            ctx.fill();

            // Borde dorado/colored
            const gradBorder = ctx.createLinearGradient(screen.x - radius, screen.y - radius, screen.x + radius, screen.y + radius);
            gradBorder.addColorStop(0, catColor);
            gradBorder.addColorStop(0.5, '#ffd700');
            gradBorder.addColorStop(1, catColor);
            ctx.strokeStyle = gradBorder;
            ctx.lineWidth = typeInfo.borderWidth + 1;
            ctx.stroke();
            ctx.shadowBlur = 0;

            // Borde interior brillante
            ctx.strokeStyle = 'rgba(255,215,0,0.15)';
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.arc(screen.x, screen.y, radius - 6 * talentZoom, 0, Math.PI * 2);
            ctx.stroke();

            // Brillo superior (simula reflejo de cristal)
            const gradShine = ctx.createLinearGradient(screen.x, screen.y - radius, screen.x, screen.y - radius * 0.3);
            gradShine.addColorStop(0, 'rgba(255,255,255,0.12)');
            gradShine.addColorStop(1, 'rgba(255,255,255,0)');
            ctx.fillStyle = gradShine;
            ctx.beginPath();
            ctx.arc(screen.x, screen.y, radius - 2 * talentZoom, -Math.PI * 0.8, -Math.PI * 0.2);
            ctx.lineTo(screen.x + (radius - 2 * talentZoom) * Math.cos(-Math.PI * 0.2), screen.y + (radius - 2 * talentZoom) * Math.sin(-Math.PI * 0.2));
            ctx.arc(screen.x, screen.y, radius * 0.4, -Math.PI * 0.2, -Math.PI * 0.8, true);
            ctx.closePath();
            ctx.fill();

            // Esquinas decorativas (diamantes pequeños)
            ctx.fillStyle = catColor;
            ctx.globalAlpha = 0.6 * glowPulse;
            for (let i = 0; i < 4; i++) {
                const a = (Math.PI / 2) * i + Math.PI / 4;
                const dx = screen.x + (radius + 6 * talentZoom) * Math.cos(a);
                const dy = screen.y + (radius + 6 * talentZoom) * Math.sin(a);
                ctx.save();
                ctx.translate(dx, dy);
                ctx.rotate(Math.PI / 4);
                ctx.fillRect(-2.5 * talentZoom, -2.5 * talentZoom, 5 * talentZoom, 5 * talentZoom);
                ctx.restore();
            }
            ctx.globalAlpha = 1.0;

            // Icono
            if (typeof window._talentIconCache === 'undefined') window._talentIconCache = {};
            const iconIsPath = t.icon && (t.icon.indexOf('res://') !== -1 || /assets\//.test(t.icon) || /\.(png|jpg|jpeg|webp|gif|svg)$/i.test(t.icon));
            if (iconIsPath) {
                const iconUrl = (typeof resolveAssetWebUrl === 'function') ? resolveAssetWebUrl(t.icon) : t.icon;
                let img = window._talentIconCache[iconUrl];
                if (img === undefined) {
                    img = new Image();
                    window._talentIconCache[iconUrl] = img;
                    img.src = iconUrl;
                }
                if (img && img.complete && img.naturalWidth > 0) {
                    const sz = Math.min(radius * 1.15, iconSize * 1.15);
                    ctx.drawImage(img, screen.x - sz / 2, screen.y - sz / 2, sz, sz);
                } else {
                    ctx.font = `${iconSize}px Arial`;
                    ctx.textAlign = 'center';
                    ctx.textBaseline = 'middle';
                    ctx.fillText('🌀', screen.x, screen.y);
                }
            } else {
                ctx.font = `${iconSize}px Arial`;
                ctx.textAlign = 'center';
                ctx.textBaseline = 'middle';
                ctx.fillText(t.icon || '🌳', screen.x, screen.y);
            }
        }

        ctx.shadowBlur = 0;

        // Nombre del talento abajo (con sombra para nitidez cristalina)
        if (talentZoom > 0.28) {
            ctx.save();
            ctx.font = `bold ${labelSize}px Outfit, -apple-system, sans-serif`;
            ctx.textAlign = 'center';
            ctx.textBaseline = 'top';
            ctx.fillStyle = 'rgba(0, 0, 0, 0.9)';
            ctx.fillText(t.name, screen.x + 1, screen.y + radius + 8 * talentZoom + 1);
            ctx.fillStyle = isSelected ? '#ffffff' : (isHovered ? '#00ffff' : 'rgba(240, 248, 255, 0.9)');
            ctx.fillText(t.name, screen.x, screen.y + radius + 8 * talentZoom);
            ctx.restore();
        }
    }

    // Actualizar estadísticas de ramas
    try { if (typeof updateBranchStats === 'function') updateBranchStats(); } catch (e) { console.warn('updateBranchStats', e); }

    // Panel lateral SOLO si no es un repintado de canvas (anim/hover/pan).
    // Si no, el loop de anim destruye los botones cada frame y los clics no llegan.
    const canvasOnly = !!(opts && opts.canvasOnly);
    if (!canvasOnly) {
        try { renderTalentMapperSideList(); } catch (e) { console.error('renderTalentMapperSideList', e); }
    }
};

window.renderTalentMapperSideList = function() {
    const unplacedList = document.getElementById('talent-mapper-unplaced-list');
    if (!unplacedList) return;

    const nodes = (config.talentsConfig && config.talentsConfig.nodes) || {};
    const talents = (config.talentsConfig && config.talentsConfig.talents) || [];
    const searchTerm = (typeof talentMapperSearchTerm !== 'undefined' && talentMapperSearchTerm) || window.talentMapperSearchTerm || '';

    unplacedList.innerHTML = '';
    const cats = (typeof getCategories === 'function') ? getCategories() : [];
    const allTalents = talents.filter(t => {
        if (searchTerm && !t.name.toLowerCase().includes(searchTerm) && !t.id.toLowerCase().includes(searchTerm)) return false;
        return true;
    });

    if (!window._mapperCollapsedCats) window._mapperCollapsedCats = new Set();

    // Recolectar ramas en orden
    const catIds = [...new Set([...cats.map(c => c.id), ...allTalents.map(t => t.category)])];

    catIds.forEach(catId => {
        const catObj = cats.find(c => c.id === catId) || { id: catId, name: catId.toUpperCase(), color: '#00d2ff', emoji: '📁' };
        const catColor = catObj.color || '#00d2ff';
        const catEmoji = catObj.emoji || '📁';
        const catName = catObj.name || catId;

        const branchTalents = allTalents.filter(t => t.category === catId);
        if (branchTalents.length === 0) return;

        // Ordenar: primero los ya mapeados, luego no mapeados, ambos por tamaño (keystone > notable > small)
        const sortedBranch = (typeof window.sortTalentsMappedAndSize === 'function')
            ? window.sortTalentsMappedAndSize(branchTalents, nodes)
            : branchTalents;

        const mappedCount = sortedBranch.filter(t => !!nodes[t.id]).length;
        const isCollapsed = window._mapperCollapsedCats.has(catId);

        // Encabezado de rama (clic = expandir / colapsar) — inline onclick estilo crafting (probado)
        const groupHeader = document.createElement('div');
        groupHeader.className = 'talent-branch-header';
        groupHeader.dataset.catId = catId;
        groupHeader.setAttribute('role', 'button');
        groupHeader.setAttribute('tabindex', '0');
        groupHeader.title = isCollapsed ? 'Click para expandir' : 'Click para colapsar';
        groupHeader.style.cssText = `padding: 10px 12px; margin-top: 6px; margin-bottom: 2px; border-radius: 6px; background: ${catColor}18; border: 1px solid ${catColor}45; display: flex; justify-content: space-between; align-items: center; cursor: pointer; user-select: none; min-height: 40px; flex-shrink: 0; pointer-events: auto; position: relative; z-index: 3;`;
        groupHeader.innerHTML = `
            <span style="font-weight: bold; color: ${catColor}; font-size: 0.82rem; display: flex; align-items: center; gap: 6px; min-width: 0;">
                <span style="font-size: 0.75rem; opacity: 0.95; flex-shrink: 0; width: 12px; text-align: center;">${isCollapsed ? '▶' : '▼'}</span>
                <span style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">${catEmoji} ${catName.toUpperCase()}</span>
            </span>
            <span style="font-size: 0.7rem; color: #ccc; flex-shrink: 0; margin-left: 8px; font-weight: bold;">${mappedCount}/${sortedBranch.length}</span>
        `;
        const toggleBranch = (ev) => {
            ev.preventDefault();
            ev.stopPropagation();
            const id = catId;
            if (window._mapperCollapsedCats.has(id)) window._mapperCollapsedCats.delete(id);
            else window._mapperCollapsedCats.add(id);
            // Repintar solo la lista (no depende del canvas)
            try { renderTalentMapperSideList(); } catch (e) { console.error(e); }
        };
        groupHeader.onclick = toggleBranch;
        groupHeader.onkeydown = (e) => { if (e.key === 'Enter' || e.key === ' ') toggleBranch(e); };
        unplacedList.appendChild(groupHeader);

        if (isCollapsed) return;

        sortedBranch.forEach(t => {
            const isPlaced = !!nodes[t.id];
            const nd = nodes[t.id] || {};
            const nodeType = nd.nodeType || t.nodeType || 'small';
            const typeLabel = nodeType === 'keystone' ? '🔴 Clave' : (nodeType === 'notable' ? '🟡 Notable' : '🟢 Pequeño');

            const item = document.createElement('div');
            item.className = 'card talent-list-item';
            item.dataset.talentId = t.id;
            item.style.cssText = `
                padding: 10px 12px !important;
                margin: 0 !important;
                min-height: 56px;
                display: flex;
                align-items: center;
                justify-content: space-between;
                gap: 8px;
                border: ${isPlaced ? `1px solid ${catColor}40` : '1px dashed rgba(255,255,255,0.15)'};
                background: ${isPlaced ? 'rgba(255,255,255,0.035)' : 'rgba(255,255,255,0.015)'};
                border-radius: 8px;
                cursor: ${isPlaced ? 'pointer' : 'grab'};
                overflow: visible !important;
                flex-shrink: 0;
                line-height: 1.35;
                transform: none !important;
                pointer-events: auto;
                position: relative;
            `;

            if (!isPlaced) {
                item.draggable = true;
                item.ondragstart = (ev) => {
                    ev.dataTransfer.setData('text/plain', t.id);
                    ev.dataTransfer.effectAllowed = 'copy';
                };
                item.ondblclick = () => placeTalentOnMap(t.id);
            } else {
                item.onclick = (ev) => {
                    if (ev && ev.target && ev.target.closest && ev.target.closest('.talent-list-action')) return;
                    focusTalentNodeInMap(t.id);
                };
            }

            item.onmouseenter = () => { item.style.background = 'rgba(255,255,255,0.08)'; item.style.borderColor = catColor; };
            item.onmouseleave = () => { item.style.background = isPlaced ? 'rgba(255,255,255,0.035)' : 'rgba(255,255,255,0.015)'; item.style.borderColor = isPlaced ? `${catColor}40` : 'rgba(255,255,255,0.15)'; };

            const actionBtn = isPlaced
                ? `<button type="button" class="btn btn-secondary talent-list-action" data-action="focus" data-id="${t.id}" title="Centrar el mapa en este nodo y abrir su edición" style="padding: 6px 10px; font-size: 0.7rem; margin: 0; border-color: ${catColor}70; color: ${catColor}; flex-shrink: 0; line-height: 1; min-height: 28px; display: inline-flex; align-items: center;">📍 Centrar</button>`
                : `<button type="button" class="btn btn-primary talent-list-action" data-action="place" data-id="${t.id}" title="Colocar este talento en el mapa" style="padding: 6px 10px; font-size: 0.7rem; margin: 0; flex-shrink: 0; line-height: 1; min-height: 28px; display: inline-flex; align-items: center;">+ Colocar</button>`;

            const statusTag = isPlaced
                ? `<span style="font-size: 0.68rem; color: #10b981; font-weight: bold; white-space: nowrap;">📍 Mapeado</span>`
                : `<span style="font-size: 0.68rem; color: #ef4444; font-weight: bold; white-space: nowrap;">⚠️ Sin Mapear</span>`;

            const effectLines = (typeof window.describeTalentEffects === 'function')
                ? window.describeTalentEffects(t)
                : [];
            const effectsHtml = effectLines.length
                ? `<div class="talent-effect-summary" style="margin-top: 3px; padding-top: 3px; border-top: 1px dashed rgba(255,255,255,0.08); font-size: 0.68rem; color: #10b981; line-height: 1.4; white-space: normal; overflow: visible; word-break: break-word;">${effectLines.map(l => `<div style="white-space: normal; overflow: visible; word-break: break-word;">${l.html}</div>`).join('')}</div>`
                : '';

            item.innerHTML = `
                <div style="display:flex; gap:10px; align-items:center; flex: 1; min-width: 0;">
                    <span style="font-size: 1.5rem; flex-shrink: 0; line-height: 1;">${assetIconHtml(t.icon, { size: 24, fallback: '🌀', emojiSize: '20px', emptyHtml: '🌳', style: 'width:24px;height:24px;object-fit:contain;border-radius:6px;border:1px solid rgba(255,255,255,0.1);background:rgba(0,0,0,0.25);' })}</span>
                    <div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px; justify-content: center;">
                        <div style="font-weight: bold; font-size: 0.9rem; color: var(--text); white-space: normal; overflow: visible; line-height: 1.25;">${t.name}</div>
                        <div style="font-size: 0.7rem; color: #bbb; display: flex; gap: 6px; align-items: center; flex-wrap: wrap; min-width: 0; line-height: 1.3;">
                            <span style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">${typeLabel}</span>
                            <span style="opacity: 0.5; flex-shrink: 0;">•</span>
                            <span style="opacity: 0.75; white-space: nowrap;">Máx. ${t.maxLevel || 5} niv.</span>
                            <span style="opacity: 0.5; flex-shrink: 0;">•</span>
                            ${statusTag}
                        </div>
                        ${effectsHtml}
                    </div>
                </div>
                ${actionBtn}
            `;
            unplacedList.appendChild(item);
        });
    });

    if (unplacedList.children.length === 0) {
        unplacedList.innerHTML = '<div style="color:var(--text-dim); text-align:center; padding:2rem; font-size:0.85rem;">No se encontraron talentos.</div>';
    }
};

// Delegación de clicks en el panel lateral (sobrevive a re-renders)
(function bindTalentSideList() {
    const attach = () => {
        const list = document.getElementById('talent-mapper-unplaced-list');
        if (!list || list._talentSideBound) return;
        list._talentSideBound = true;
        list.addEventListener('click', (ev) => {
            const btn = ev.target && ev.target.closest ? ev.target.closest('.talent-list-action') : null;
            if (!btn) return;
            ev.preventDefault();
            ev.stopPropagation();
            const id = btn.getAttribute('data-id');
            const action = btn.getAttribute('data-action');
            if (!id) return;
            if (action === 'focus') focusTalentNodeInMap(id);
            else if (action === 'place') placeTalentOnMap(id);
        });
    };
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', attach);
    else attach();
})();

// Centra el mapa en un nodo, lo selecciona y abre el editor
window.focusTalentNodeInMap = function(nodeId) {
    if (!nodeId) return;
    const nodes = (config.talentsConfig && config.talentsConfig.nodes) || {};
    const talents = (config.talentsConfig && config.talentsConfig.talents) || [];
    const talent = talents.find(t => t.id === nodeId);
    if (!talent || !nodes[nodeId]) return;

    window.selectedTalentNodeId = nodeId;
    selectedTalentNodeId = nodeId;

    const canvas = document.getElementById('talent-mapper-canvas');
    if (canvas && nodes[nodeId]) {
        const { w, h } = (typeof syncTalentCanvasSize === 'function') ? syncTalentCanvasSize() : { w: 800, h: 600 };
        const z = (typeof window.talentZoom !== 'undefined') ? window.talentZoom : 1;
        talentPanOffset.x = w / 2 - nodes[nodeId].x * z;
        talentPanOffset.y = h / 2 - nodes[nodeId].y * z;
        if (typeof clampPanOffset === 'function') clampPanOffset();
    }

    if (typeof showTalentNodeEditor === 'function') showTalentNodeEditor(nodeId);
    if (typeof renderTalentMapper === 'function') renderTalentMapper();
    try { renderTalentMapperSideList(); } catch (e) { console.error(e); }

    // Feedback visual: scroll del nodo en la lista
    const el = unplacedListRowById(nodeId);
    if (el) {
        try { el.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); } catch (e) { el.scrollIntoView(); }
        el.style.outline = '2px solid #06b6d4';
        setTimeout(() => { el.style.outline = 'none'; }, 900);
    }
};

function unplacedListRowById(id) {
    const list = document.getElementById('talent-mapper-unplaced-list');
    if (!list) return null;
    return list.querySelector('[data-talent-id="' + String(id).replace(/"/g, '') + '"]');
}
