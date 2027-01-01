// AdminDash/js/renderers/renderItems.js
function renderMarket() {
    const container = document.getElementById('market-config-container');
    if (!container) return;
    if (!config.marketConfig) config.marketConfig = JSON.parse(JSON.stringify(DEFAULT_MARKET_CONFIG));
    const cfg = config.marketConfig;

    container.innerHTML = `
        <div class="card">
            <div class="card-tag">CONFIGURACIÓN GLOBAL</div>
            <div style="display:flex; gap:12px; align-items:center; margin-bottom:1rem;">
                <div class="field" style="margin:0; flex-shrink:0;"><label>Habilitado</label><input type="checkbox" ${cfg.enabled ? 'checked' : ''} onchange="config.marketConfig.enabled = this.checked"></div>
                <div class="field" style="margin:0;"><label>Zona de Acceso (ID)</label><input type="number" value="${cfg.accessZoneId}" onchange="config.marketConfig.accessZoneId = parseInt(this.value) || 1"></div>
                <div class="field" style="margin:0;"><label>Duración Publicación (horas)</label><input type="number" value="${cfg.listingDurationHours}" onchange="config.marketConfig.listingDurationHours = parseInt(this.value) || 24"></div>
                <div class="field" style="margin:0;"><label>Impuesto de Venta (%)</label><input type="number" min="0" max="100" value="${cfg.sellTaxPercent}" onchange="config.marketConfig.sellTaxPercent = parseFloat(this.value) || 0"></div>
            </div>
            <div class="form-grid">
                <div class="field"><label>Máx. Publicaciones por Jugador</label><input type="number" min="1" value="${cfg.maxActiveListingsPerPlayer}" onchange="config.marketConfig.maxActiveListingsPerPlayer = parseInt(this.value) || 1"></div>
                <div class="field"><label>Intervalo Expiración (ms)</label><input type="number" min="5000" value="${cfg.expiryCheckIntervalMs}" onchange="config.marketConfig.expiryCheckIntervalMs = parseInt(this.value) || 60000"></div>
                <div class="field"><label>Intervalo Cache Activas (ms)</label><input type="number" min="5000" value="${cfg.cacheRefreshIntervalMs}" onchange="config.marketConfig.cacheRefreshIntervalMs = parseInt(this.value) || 300000"></div>
                <div class="field"><label>Tarifa Publicación (Hubs)</label><input type="number" min="0" value="${cfg.listingFeeHubs}" onchange="config.marketConfig.listingFeeHubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Tarifa Publicación (Ohcu)</label><input type="number" min="0" value="${cfg.listingFeeOhcu}" onchange="config.marketConfig.listingFeeOhcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Mín (Hubs)</label><input type="number" min="0" value="${cfg.minPriceHubs}" onchange="config.marketConfig.minPriceHubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Máx (Hubs · 0 = sin tope)</label><input type="number" min="0" value="${cfg.maxPriceHubs}" onchange="config.marketConfig.maxPriceHubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Mín (Ohcu)</label><input type="number" min="0" value="${cfg.minPriceOhcu}" onchange="config.marketConfig.minPriceOhcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Máx (Ohcu · 0 = sin tope)</label><input type="number" min="0" value="${cfg.maxPriceOhcu}" onchange="config.marketConfig.maxPriceOhcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>Permitir AutoCompra</label><input type="checkbox" ${cfg.allowSelfBuy ? 'checked' : ''} onchange="config.marketConfig.allowSelfBuy = this.checked"></div>
                <div class="field full"><label>IDs Bloqueados (separados por coma)</label><input type="text" value="${(cfg.blockedItemIds || []).join(', ')}" onchange="config.marketConfig.blockedItemIds = this.value.split(',').map(s => s.trim()).filter(Boolean)"></div>
            </div>
        </div>
        <div class="card">
            <div class="card-tag">MODERACIÓN DE PUBLICACIONES</div>
            <div style="display:flex; gap:10px; align-items:center; margin-bottom:1rem;">
                <select id="market-status-filter" onchange="window.marketListings = []; renderMarketListingsTable();">
                    <option value="active">Activas</option>
                    <option value="expired">Expiradas</option>
                    <option value="cancelled">Canceladas</option>
                    <option value="sold">Vendidas</option>
                    <option value="all">Todas</option>
                </select>
                <button class="btn btn-primary" onclick="socket.emit('adminGetMarketListings', { limit: 50, status: document.getElementById('market-status-filter').value })">🔄 ACTUALIZAR LISTA</button>
                <span style="font-size:0.7rem; color:#888;">Cancelar una publicación devuelve el ítem al buzón del vendedor.</span>
            </div>
            <div id="market-listings-table-container"></div>
        </div>
    `;
    renderMarketListingsTable();
}

function renderMarketListingsTable() {
    const wrapper = document.getElementById('market-listings-table-container');
    if (!wrapper) return;
    const listings = window.marketListings || [];
    if (listings.length === 0) {
        wrapper.innerHTML = `<div style="font-size:0.8rem; color:#888; padding:1rem;">Sin publicaciones. Presiona "ACTUALIZAR LISTA" para consultar el mercado.</div>`;
        return;
    }
    const statusLabel = { active: '🟢 Activa', sold: '🟣 Vendida', expired: '🟡 Expirada', cancelled: '🔴 Cancelada' };
    wrapper.innerHTML = `
        <div class="card" style="width: 100%; padding: 0; overflow: hidden;">
            <table style="width: 100%; border-collapse: collapse; font-size: 0.8rem;">
                <thead style="background: rgba(255,255,255,0.05); text-align: left;">
                    <tr>
                        <th style="padding: 1rem;">VENDEDOR</th>
                        <th style="padding: 1rem;">ÍTEM</th>
                        <th style="padding: 1rem;">CANT.</th>
                        <th style="padding: 1rem;">PRECIO</th>
                        <th style="padding: 1rem;">MONEDA</th>
                        <th style="padding: 1rem;">ESTADO</th>
                        <th style="padding: 1rem;">EXPIRA</th>
                        <th style="padding: 1rem;">ACCIÓN</th>
                    </tr>
                </thead>
                <tbody>
                    ${listings.map(l => {
                        const safeId = String(l._id || '').replace(/[^a-fA-F0-9]/g, '');
                        return `
                        <tr style="border-top: 1px solid rgba(255,255,255,0.05);">
                            <td style="padding: 0.8rem 1rem;">${escapeHtml(l.sellerName || '—')}</td>
                            <td style="padding: 0.8rem 1rem;">${escapeHtml((l.item && l.item.name) || '—')}</td>
                            <td style="padding: 0.8rem 1rem;">${Number(l.amount) || 0}</td>
                            <td style="padding: 0.8rem 1rem;">${(Number(l.price) || 0).toLocaleString()}</td>
                            <td style="padding: 0.8rem 1rem; text-transform: uppercase;">${escapeHtml(l.currency || '')}</td>
                            <td style="padding: 0.8rem 1rem;">${statusLabel[l.status] || escapeHtml(l.status || '')}</td>
                            <td style="padding: 0.8rem 1rem;">${l.status === 'active' && l.expiresAt ? new Date(l.expiresAt).toLocaleString() : '—'}</td>
                            <td style="padding: 0.8rem 1rem;">${l.status === 'active' ? `<button class="btn" style="background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.3); color:#ff6060; cursor:pointer;" onclick="socket.emit('adminCancelMarketListing', { listingId: '${safeId}' }); setTimeout(() => socket.emit('adminGetMarketListings', { limit: 50, status: document.getElementById('market-status-filter').value }), 800);">✕ CANCELAR</button>` : ''}</td>
                        </tr>
                    `; }).join('')}
                </tbody>
            </table>
        </div>
    `;
}

function renderAmmo() {
    const grid = document.getElementById('ammo-grid');
    if (!grid) return;
    grid.innerHTML = '';
    const f = getFilter();
    
    const type = currentAmmoTab || 'laser';
    const multipliers = (config.ammoMultipliers && config.ammoMultipliers[type]) ? config.ammoMultipliers[type] : [];
    const shopItems = (config.shopItems && config.shopItems.ammo && config.shopItems.ammo[type]) ? config.shopItems.ammo[type] : [];

    const ammoName = (window.AMMO_NAMES && window.AMMO_NAMES[type]) || (type ? (type.charAt(0).toUpperCase() + type.slice(1)) : 'Munición');
    const ammoColor = (window.AMMO_COLORS && window.AMMO_COLORS[type]) || 'var(--primary)';

    // 3. Tarjeta de Configuración
    const i = 0;
    const m = (config.ammoMultipliers && config.ammoMultipliers[type] && config.ammoMultipliers[type][0] !== undefined) ? config.ammoMultipliers[type][0] : 1;
    const item = shopItems[i] || { name: ammoName, range: 0, cooldown: 1000, prices: { hubs:0, ohcu:0 } };
    if(item.cooldown === undefined) item.cooldown = 1000;
    if(item.bulletSpeed === undefined) item.bulletSpeed = 800;
    if(!item.mechanics) item.mechanics = [];
    
    if(f && !item.name.toLowerCase().includes(f) && !JSON.stringify(item).toLowerCase().includes(f)) return;

    const ammoIconKey = type + '_' + i;
    if (!config.shopItems) config.shopItems = {};
    if (!config.shopItems.ammo_icons) config.shopItems.ammo_icons = {};
    const defaultGameIcon = (window.AMMO_GAME_ICONS && window.AMMO_GAME_ICONS[type]) || '';
    const ammoIconPath = config.shopItems.ammo_icons[ammoIconKey] || item.icon || defaultGameIcon || '';
    const ammoIconWeb = resolveAssetWebUrl(ammoIconPath);
    const ammoIconPreview = ammoIconWeb
        ? `<img src="${ammoIconWeb}" style="width:68px; height:68px; object-fit:contain; border-radius:8px; border:1px solid rgba(255,255,255,0.12); background:rgba(0,0,0,0.3); padding:4px;" onerror="this.style.display='none';">`
        : `<div style="width:68px; height:68px; border:1px dashed rgba(255,255,255,0.15); border-radius:8px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.2); font-size:0.6rem; text-align:center; padding:2px;">Sin Ícono</div>`;

    let extraFieldsHTML = '';
    if (type === 'electron') {
        extraFieldsHTML = `
            <div class="field full" style="margin-top: 1rem;">
                <label>Radio de Explosión (px)</label>
                <input type="number" value="${item.explosionRadius !== undefined ? item.explosionRadius : 120}" onchange="config.shopItems.ammo['${type}'][0].explosionRadius = parseInt(this.value)">
            </div>
        `;
    }

    const card = document.createElement('div'); card.className = 'card';
    card.innerHTML = `
        <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px;">
            <div class="card-tag" style="border-color:${ammoColor}; color:${ammoColor};">MUNICIÓN ${ammoName.toUpperCase()}</div>
            <button style="background:none; border:none; color:${item.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="toggleAmmoVisibility('${type}', 0)">
                ${item.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
            </button>
        </div>
        <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
            <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
                ${ammoIconPreview}
                <button class="btn" style="padding:4px 8px; font-size:0.62rem; background:rgba(0,210,255,0.08); border:1px solid rgba(0,210,255,0.25); color:var(--primary); cursor:pointer; border-radius:4px; white-space:nowrap;" onclick="triggerAssetUpload('${ammoIconKey}', 'ammo_icon')">🖼️ CAMBIAR ÍCONO</button>
                ${ammoIconPath && ammoIconPath !== defaultGameIcon ? `<button class="btn" style="padding:2px 6px; font-size:0.58rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060; cursor:pointer; border-radius:4px;" onclick="config.shopItems.ammo_icons['${ammoIconKey}']='${defaultGameIcon}'; if(config.shopItems.ammo['${type}'][0]) config.shopItems.ammo['${type}'][0].icon='${defaultGameIcon}'; renderAmmo();">↺ Restaurar Oficial</button>` : ''}
            </div>
            <div style="flex-grow:1;">
                <div class="field full"><label>Nombre Comercial</label><input type="text" value="${item.name}" onchange="config.shopItems.ammo['${type}'][0].name = this.value"></div>
                <div style="font-size:0.75rem; color:#888; margin-top:0.5rem;">Ícono oficial del juego: <span style="font-family:'JetBrains Mono'; color:${ammoColor};">${defaultGameIcon}</span></div>
            </div>
        </div>
        
        <div class="form-grid" style="margin-top:1.5rem;">
            <div class="field"><label>Mult. Daño (x)</label><input type="number" step="0.1" value="${m}" style="color:var(--accent); font-weight:bold;" onchange="config.ammoMultipliers['${type}'][0] = parseFloat(this.value)"></div>
            <div class="field"><label>Alcance (px)</label><input type="number" value="${item.range || 0}" onchange="config.shopItems.ammo['${type}'][0].range = parseInt(this.value)"></div>
            <div class="field"><label>Vel. Bala (px/s)</label><input type="number" value="${item.bulletSpeed}" onchange="config.shopItems.ammo['${type}'][0].bulletSpeed = parseInt(this.value)"></div>
            <div class="field"><label>Cooldown (ms)</label><input type="number" value="${item.cooldown}" onchange="config.shopItems.ammo['${type}'][0].cooldown = parseInt(this.value)"></div>
            <div class="field"><label>Casteo (ms)</label><input type="number" min="0" max="5000" step="50" value="${item.castTimeMs || 0}" onchange="config.shopItems.ammo['${type}'][0].castTimeMs = parseInt(this.value) || 0"></div>
        </div>

        ${extraFieldsHTML}
        <div style="margin-top:0.8rem; padding:0.7rem; background:rgba(251,191,36,0.06); border:1px solid rgba(251,191,36,0.15); border-radius:6px;">
            <label style="color:#fbbf24; font-size:0.6rem; font-weight:bold;">SONIDO DE DISPARO (Sonido/sfx/Mecanicas/)</label>
            <div style="display:flex; gap:6px; align-items:center; margin-top:0.4rem;">
                <input type="text" placeholder="res://Sonido/sfx/Mecanicas/ej.ogg" value="${item.sound || ''}" style="flex:1; font-size:0.65rem;" onchange="config.shopItems.ammo['${type}'][0].sound = this.value; renderAmmo();">
                <button class="btn" style="padding:4px 8px; font-size:0.6rem; background:rgba(251,191,36,0.12); border:1px solid rgba(251,191,36,0.25); color:#fbbf24;" onclick="triggerAssetUpload('${type}_0', 'ammo_sound')">SONIDO</button>
                ${item.sound ? `<button class="btn" style="padding:2px 6px; font-size:0.55rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060;" onclick="config.shopItems.ammo['${type}'][0].sound=''; renderAmmo();">X</button>` : ''}
            </div>
            ${item.sound ? `<audio id="ammo-audio-${type}-0" controls preload="none" src="${resolveAssetWebUrl(item.sound)}" onplay="this.volume=Math.max(0,Math.min(1,(config.shopItems.ammo['${type}'][0].soundVolumePercent ?? 50)/100))" onloadedmetadata="this.volume=Math.max(0,Math.min(1,(config.shopItems.ammo['${type}'][0].soundVolumePercent ?? 50)/100))" style="width:100%; height:26px; margin-top:0.4rem;"></audio>` : ''}
            <div style="display:grid; grid-template-columns:1fr 1fr; gap:6px; margin-top:0.4rem;">
                <div class="field"><label>Volumen <input type="number" id="ammo-vol-input-${type}-0" min="0" max="100" value="${item.soundVolumePercent !== undefined ? item.soundVolumePercent : 50}" style="width:55px; display:inline-block; background:rgba(0,0,0,0.35); border:1px solid var(--accent); color:var(--accent); font-size:0.65rem; padding:2px 4px; border-radius:4px; text-align:center;" oninput="let v=Math.max(0,Math.min(100,parseInt(this.value)||0)); this.value=v; config.shopItems.ammo['${type}'][0].soundVolumePercent=v; let s=document.getElementById('ammo-vol-slider-${type}-0'); if(s) s.value=v; let au=document.getElementById('ammo-audio-${type}-0'); if(au) au.volume=v/100;" onchange="let v=Math.max(0,Math.min(100,parseInt(this.value)||0)); this.value=v; config.shopItems.ammo['${type}'][0].soundVolumePercent=v; let s=document.getElementById('ammo-vol-slider-${type}-0'); if(s) s.value=v; let au=document.getElementById('ammo-audio-${type}-0'); if(au) au.volume=v/100;"> %</label><input type="range" id="ammo-vol-slider-${type}-0" min="0" max="100" value="${item.soundVolumePercent !== undefined ? item.soundVolumePercent : 50}" oninput="config.shopItems.ammo['${type}'][0].soundVolumePercent=parseFloat(this.value); let inp=document.getElementById('ammo-vol-input-${type}-0'); if(inp) inp.value=this.value; let au=document.getElementById('ammo-audio-${type}-0'); if(au) au.volume=parseFloat(this.value)/100;"></div>
                <div class="field"><label>Dist Max (px)</label><input type="number" step="50" value="${item.soundMaxDist || 1000}" onchange="config.shopItems.ammo['${type}'][0].soundMaxDist = parseInt(this.value) || 1000"></div>
            </div>
        </div>
        
        <div style="margin-top: 1.5rem; padding-top: 1rem; border-top: 1px solid #333;">
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:1rem;">
                <label style="color:var(--accent); font-size: 0.7rem; font-weight:bold;">✨ EFECTOS DE IMPACTO</label>
                <button class="btn btn-primary" style="padding: 2px 8px; font-size: 0.6rem;" onclick="addAmmoMechanic('${type}', 0)">+ EFECTO</button>
            </div>
            <div id="ammo-mech-${type}-0">
                ${(item.mechanics || []).map((me, midx) => {
                    const mDef = AMMO_MECH_LIB[me.type] || AMMO_MECH_LIB.slow || { fields: [], label: me.type, icon: '✨' };
                    const fieldLabels = {
                        duration: "Duración (ms)",
                        amount: "Ralentización (pts)",
                        slowAmount: "Ralentización (pts)",
                        damagePerSecond: "DPS",
                        chance: "Probabilidad (%)",
                        radius: "Radio (px)",
                        healPctPvE: "Cura PvE (%)",
                        healPctVictimPvP: "Cura Aliado PvP (%)",
                        healPctAttackerPvP: "Cura Propia PvP (%)",
                        siphonPct: "Robo de Vida (%)",
                        speedBuffPct: "Velocidad (%)",
                        speedBuffDurationMs: "Duración Buff (ms)",
                        speedBuffMaxStacks: "Stacks Máx."
                    };
                    return `
                    <div style="background:rgba(255,255,255,0.03); padding:8px; border-radius:6px; margin-bottom:8px; border:1px solid rgba(255,255,255,0.05); position:relative;">
                        <button style="position:absolute; top:4px; right:4px; background:none; border:none; color:#ff4444; cursor:pointer; font-size:10px;" onclick="config.shopItems.ammo['${type}'][0].mechanics.splice(${midx},1); renderAmmo();">✕</button>
                        <select style="background:transparent; border:none; color:var(--accent); font-size:0.7rem; font-weight:bold; cursor:pointer;" onchange="updateAmmoMechanicType('${type}', 0, ${midx}, this.value)">
                            ${Object.keys(AMMO_MECH_LIB).map(mt => `<option value="${mt}" ${me.type===mt?'selected':''}>${AMMO_MECH_LIB[mt].icon} ${AMMO_MECH_LIB[mt].label}</option>`).join('')}
                        </select>
                        <div style="display:grid; grid-template-columns: 1fr 1fr; gap:5px; margin-top:5px;">
                            ${mDef.fields.map(fld => `
                                <div class="field" style="margin:0;"><label style="font-size:9px;">${fieldLabels[fld] || fld}</label><input type="number" value="${me[fld] !== undefined ? me[fld] : 0}" style="font-size:10px; height:20px;" onchange="config.shopItems.ammo['${type}'][0].mechanics[${midx}].${fld} = parseInt(this.value)"></div>
                            `).join('')}
                        </div>
                    </div>
                    `;
                }).join('')}
            </div>
        </div>

        <div class="price-group" style="margin-top:1rem; border-top:1px solid #333; padding-top:1rem;">
            <div class="field"><label>Precio Hubs</label><input type="number" value="${item.prices.hubs}" onchange="config.shopItems.ammo['${type}'][0].prices.hubs = parseInt(this.value)"></div>
            <div class="field"><label>Precio Ohcu</label><input type="number" value="${item.prices.ohcu}" onchange="config.shopItems.ammo['${type}'][0].prices.ohcu = parseInt(this.value)"></div>
            <div class="field"><label>No Comerciable</label><input type="checkbox" ${item.soulbound ? 'checked' : ''} onchange="config.shopItems.ammo['${type}'][0].soulbound = this.checked"></div>
        </div>

        ${requirementsSectionHtml('req_ammo_' + reqSectionIdSanitize(type) + '_0', `config.shopItems.ammo["${type.replace(/\\/g, '\\\\').replace(/"/g, '\\\"')}"][0]`)}
    `;
    grid.appendChild(card);
}

function _equipRoleAccent(role) {
    switch ((role || '').toLowerCase()) {
        case 'ataque':   return '#ef4444';
        case 'defensa':  return '#38bdf8';
        case 'curacion': return '#22c55e';
        case 'utilidad': return '#facc15';
        default:         return 'rgba(255,255,255,0.18)';
    }
}

function _buildEquipmentVisualPreview(item, idx, glbUploadType, iconUploadType, clearIconJs) {
    const accent = _equipRoleAccent(item.role);
    const glbWeb = item.assetPath ? resolveAssetWebUrl(item.assetPath) : '';
    const iconWeb = resolveAssetWebUrl(item.icon || '');
    let mediaHtml = '';
    if (glbWeb && /\.glb($|\?)/i.test(glbWeb)) {
        mediaHtml = `
            <model-viewer
                src="${glbWeb}"
                auto-rotate
                rotation-per-second="30deg"
                camera-controls
                disable-zoom
                interaction-prompt="none"
                shadow-intensity="0.4"
                exposure="1.25"
                style="width:116px; height:116px; border-radius:10px; border:1px solid ${accent}; background:radial-gradient(circle at 50% 45%, rgba(255,255,255,0.09), rgba(5,8,16,0.92)); display:block;">
            </model-viewer>`;
    } else if (iconWeb) {
        mediaHtml = `<img src="${iconWeb}" style="width:116px; height:116px; object-fit:contain; border-radius:10px; border:1px solid ${accent}; background:rgba(0,0,0,0.35); padding:4px;" onerror="this.style.display='none';">`;
    } else {
        mediaHtml = `<div style="width:116px; height:116px; border:1px dashed rgba(255,255,255,0.18); border-radius:10px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.28); font-size:0.7rem; text-align:center; padding:6px;">Sin Modelo 3D</div>`;
    }
    return `
        <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
            ${mediaHtml}
            <button class="btn" style="padding:4px 8px; font-size:0.62rem; background:rgba(250,204,21,0.10); border:1px solid rgba(250,204,21,0.35); color:#facc15; cursor:pointer; border-radius:4px; white-space:nowrap;" onclick="triggerAssetUpload(${idx}, '${glbUploadType}')">📦 ELEGIR GLB</button>
            <button class="btn" style="padding:3px 7px; font-size:0.58rem; background:rgba(0,210,255,0.08); border:1px solid rgba(0,210,255,0.22); color:var(--primary); cursor:pointer; border-radius:4px; white-space:nowrap;" onclick="triggerAssetUpload(${idx}, '${iconUploadType}')">🖼️ ICONO 2D</button>
            ${item.icon ? `<button class="btn" style="padding:2px 6px; font-size:0.56rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060; cursor:pointer; border-radius:4px;" onclick="${clearIconJs}">✕ Quitar 2D</button>` : ''}
        </div>`;
}

function renderWeapons() {
    const grid = document.getElementById('weapons-grid'); grid.innerHTML = '';
    const f = getFilter();
    config.shopItems.weapons.forEach((w, i) => {
        if(f && !(w.name||'').toLowerCase().includes(f) && !(w.id||'').toLowerCase().includes(f) && !JSON.stringify(w).toLowerCase().includes(f)) return;
        if (!w.prices) w.prices = { hubs: 0, ohcu: 0 };
        const accent = _equipRoleAccent(w.role);
        const card = document.createElement('div'); card.className = 'card';
        card.style.borderTop = `2px solid ${accent}`;
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px; gap:8px;">
                <div style="display:flex; align-items:center; gap:6px; flex-wrap:wrap;">
                    <div class="card-tag">ID: ${w.id}</div>
                    ${w.inShop === false ? `<span style="font-size:0.62rem; padding:2px 6px; border-radius:4px; background:rgba(148,163,184,0.12); color:#94a3b8; border:1px solid rgba(148,163,184,0.25);">FUERA DE TIENDA</span>` : ''}
                </div>
                <button style="background:none; border:none; color:${w.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="toggleWeaponVisibility(${i})">
                    ${w.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                </button>
            </div>
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                ${_buildEquipmentVisualPreview(w, i, 'weapon_glb', 'weapon_icon', `config.shopItems.weapons[${i}].icon=''; renderWeapons();`)}
                <div style="flex-grow:1; min-width:0;">
                    <div class="field full"><label>Nombre del Arma</label><input type="text" value="${w.name || ''}" onchange="config.shopItems.weapons[${i}].name = this.value"></div>
                    <div style="display:flex; gap:8px;">
                        <div class="field" style="flex:1;"><label>Grado</label><input type="number" min="1" max="5" value="${w.tier || 1}" onchange="config.shopItems.weapons[${i}].tier = parseInt(this.value) || 1"></div>
                        <div class="field" style="flex:2;"><label>Rol / Habilidades</label><select onchange="config.shopItems.weapons[${i}].role = this.value; renderWeapons();"><option value="ataque" ${(w.role||'ataque')==='ataque'?'selected':''}>⚔️ Ataque (Rojo)</option><option value="defensa" ${w.role==='defensa'?'selected':''}>🛡️ Defensa (Azul)</option><option value="curacion" ${w.role==='curacion'?'selected':''}>💚 Curación (Verde)</option><option value="utilidad" ${w.role==='utilidad'?'selected':''}>⚡ Utilidad (Amarillo)</option></select></div>
                    </div>
                    <div class="field full"><label>Modelo 3D (.glb)</label><input type="text" value="${w.assetPath || ''}" placeholder="res://assets/Armas/T1/Arma_T1_Ataque.glb" onchange="config.shopItems.weapons[${i}].assetPath = this.value.trim(); renderWeapons();"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${w.desc || ''}" placeholder="Descripción en español..." onchange="config.shopItems.weapons[${i}].desc = this.value"></div>
                </div>
            </div>
            <div class="form-grid" style="margin-top:0.5rem;">
                <div class="field"><label>Daño Base (pts)</label><input type="number" value="${w.base || 0}" onchange="config.shopItems.weapons[${i}].base = parseInt(this.value) || 0"></div>
                <div class="field full"><label>Mod. Daño</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.dmgMod || 0}" onchange="config.shopItems.weapons[${i}].dmgMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.weapons[${i}].dmgModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(w.dmgModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(w.dmgModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Escudo</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.shieldMod || 0}" onchange="config.shopItems.weapons[${i}].shieldMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.weapons[${i}].shieldModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(w.shieldModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(w.shieldModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Velocidad</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.speedMod || 0}" onchange="config.shopItems.weapons[${i}].speedMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.weapons[${i}].speedModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(w.speedModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(w.speedModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Vida</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.hpMod || 0}" onchange="config.shopItems.weapons[${i}].hpMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.weapons[${i}].hpModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(w.hpModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(w.hpModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field"><label>Precio Hubs</label><input type="number" value="${w.prices.hubs || 0}" onchange="config.shopItems.weapons[${i}].prices.hubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Ohcu</label><input type="number" value="${w.prices.ohcu || 0}" onchange="config.shopItems.weapons[${i}].prices.ohcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>En Tienda</label><input type="checkbox" ${w.inShop !== false ? 'checked' : ''} onchange="config.shopItems.weapons[${i}].inShop = this.checked; renderWeapons();"></div>
                <div class="field"><label>No Comerciable</label><input type="checkbox" ${w.soulbound ? 'checked' : ''} onchange="config.shopItems.weapons[${i}].soulbound = this.checked"></div>
            </div>
            ${requirementsSectionHtml('req_weapon_' + i, `config.shopItems.weapons[${i}]`)}
        `;
        grid.appendChild(card);
    });
}

function renderShields() {
    const grid = document.getElementById('shields-grid'); grid.innerHTML = '';
    const f = getFilter();
    config.shopItems.shields.forEach((s, i) => {
        if(f && !(s.name||'').toLowerCase().includes(f) && !(s.id||'').toLowerCase().includes(f) && !JSON.stringify(s).toLowerCase().includes(f)) return;
        if (!s.prices) s.prices = { hubs: 0, ohcu: 0 };
        const accent = _equipRoleAccent(s.role);
        const card = document.createElement('div'); card.className = 'card';
        card.style.borderTop = `2px solid ${accent}`;
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px; gap:8px;">
                <div style="display:flex; align-items:center; gap:6px; flex-wrap:wrap;">
                    <div class="card-tag">ID: ${s.id}</div>
                    ${s.inShop === false ? `<span style="font-size:0.62rem; padding:2px 6px; border-radius:4px; background:rgba(148,163,184,0.12); color:#94a3b8; border:1px solid rgba(148,163,184,0.25);">FUERA DE TIENDA</span>` : ''}
                </div>
                <button style="background:none; border:none; color:${s.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="toggleShieldVisibility(${i})">
                    ${s.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                </button>
            </div>
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                ${_buildEquipmentVisualPreview(s, i, 'shield_glb', 'shield_icon', `config.shopItems.shields[${i}].icon=''; renderShields();`)}
                <div style="flex-grow:1; min-width:0;">
                    <div class="field full"><label>Nombre del Escudo</label><input type="text" value="${s.name || ''}" onchange="config.shopItems.shields[${i}].name = this.value"></div>
                    <div style="display:flex; gap:8px;">
                        <div class="field" style="flex:1;"><label>Grado</label><input type="number" min="1" max="5" value="${s.tier || 1}" onchange="config.shopItems.shields[${i}].tier = parseInt(this.value) || 1"></div>
                        <div class="field" style="flex:2;"><label>Rol / Habilidades</label><select onchange="config.shopItems.shields[${i}].role = this.value; renderShields();"><option value="defensa" ${(s.role||'defensa')==='defensa'?'selected':''}>🛡️ Defensa (Azul)</option><option value="curacion" ${s.role==='curacion'?'selected':''}>💚 Curación (Verde)</option><option value="ataque" ${s.role==='ataque'?'selected':''}>⚔️ Ataque (Rojo)</option><option value="utilidad" ${s.role==='utilidad'?'selected':''}>⚡ Utilidad (Amarillo)</option></select></div>
                    </div>
                    <div class="field full"><label>Modelo 3D (.glb)</label><input type="text" value="${s.assetPath || ''}" placeholder="res://assets/Escudos/T1/Escudo_T1_Defensa.glb" onchange="config.shopItems.shields[${i}].assetPath = this.value.trim(); renderShields();"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${s.desc || ''}" placeholder="Descripción en español..." onchange="config.shopItems.shields[${i}].desc = this.value"></div>
                </div>
            </div>
            <div class="form-grid" style="margin-top:0.5rem;">
                <div class="field"><label>Escudo Base (pts)</label><input type="number" value="${s.base || 0}" onchange="config.shopItems.shields[${i}].base = parseInt(this.value) || 0"></div>
                <div class="field full"><label>Mod. Vida</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${s.hpMod || 0}" onchange="config.shopItems.shields[${i}].hpMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.shields[${i}].hpModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(s.hpModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(s.hpModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Escudo</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${s.shieldMod || 0}" onchange="config.shopItems.shields[${i}].shieldMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.shields[${i}].shieldModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(s.shieldModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(s.shieldModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Velocidad</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${s.speedMod || 0}" onchange="config.shopItems.shields[${i}].speedMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.shields[${i}].speedModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(s.speedModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(s.speedModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Daño</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${s.dmgMod || 0}" onchange="config.shopItems.shields[${i}].dmgMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.shields[${i}].dmgModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(s.dmgModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(s.dmgModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field"><label>Precio Hubs</label><input type="number" value="${s.prices.hubs || 0}" onchange="config.shopItems.shields[${i}].prices.hubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Ohcu</label><input type="number" value="${s.prices.ohcu || 0}" onchange="config.shopItems.shields[${i}].prices.ohcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>En Tienda</label><input type="checkbox" ${s.inShop !== false ? 'checked' : ''} onchange="config.shopItems.shields[${i}].inShop = this.checked; renderShields();"></div>
                <div class="field"><label>No Comerciable</label><input type="checkbox" ${s.soulbound ? 'checked' : ''} onchange="config.shopItems.shields[${i}].soulbound = this.checked"></div>
            </div>
            ${requirementsSectionHtml('req_shield_' + i, `config.shopItems.shields[${i}]`)}
        `;
        grid.appendChild(card);
    });
}

function renderEngines() {
    const grid = document.getElementById('engines-grid'); grid.innerHTML = '';
    const f = getFilter();
    config.shopItems.engines.forEach((e, i) => {
        if(f && !(e.name||'').toLowerCase().includes(f) && !(e.id||'').toLowerCase().includes(f) && !JSON.stringify(e).toLowerCase().includes(f)) return;
        if (!e.prices) e.prices = { hubs: 0, ohcu: 0 };
        const accent = _equipRoleAccent(e.role);
        const card = document.createElement('div'); card.className = 'card';
        card.style.borderTop = `2px solid ${accent}`;
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px; gap:8px;">
                <div style="display:flex; align-items:center; gap:6px; flex-wrap:wrap;">
                    <div class="card-tag">ID: ${e.id}</div>
                    ${e.inShop === false ? `<span style="font-size:0.62rem; padding:2px 6px; border-radius:4px; background:rgba(148,163,184,0.12); color:#94a3b8; border:1px solid rgba(148,163,184,0.25);">FUERA DE TIENDA</span>` : ''}
                </div>
                <button style="background:none; border:none; color:${e.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="toggleEngineVisibility(${i})">
                    ${e.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                </button>
            </div>
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                ${_buildEquipmentVisualPreview(e, i, 'engine_glb', 'engine_icon', `config.shopItems.engines[${i}].icon=''; renderEngines();`)}
                <div style="flex-grow:1; min-width:0;">
                    <div class="field full"><label>Nombre del Propulsor</label><input type="text" value="${e.name || ''}" onchange="config.shopItems.engines[${i}].name = this.value"></div>
                    <div style="display:flex; gap:8px;">
                        <div class="field" style="flex:1;"><label>Grado</label><input type="number" min="1" max="5" value="${e.tier || 1}" onchange="config.shopItems.engines[${i}].tier = parseInt(this.value) || 1"></div>
                        <div class="field" style="flex:2;"><label>Rol / Habilidades</label><select onchange="config.shopItems.engines[${i}].role = this.value; renderEngines();"><option value="utilidad" ${(e.role||'utilidad')==='utilidad'?'selected':''}>⚡ Utilidad (Amarillo)</option><option value="defensa" ${e.role==='defensa'?'selected':''}>🛡️ Defensa (Azul)</option><option value="ataque" ${e.role==='ataque'?'selected':''}>⚔️ Ataque (Rojo)</option><option value="curacion" ${e.role==='curacion'?'selected':''}>💚 Curación (Verde)</option></select></div>
                    </div>
                    <div class="field full"><label>Modelo 3D (.glb)</label><input type="text" value="${e.assetPath || ''}" placeholder="res://assets/Motores/T1/Motor_T1_Utilidad.glb" onchange="config.shopItems.engines[${i}].assetPath = this.value.trim(); renderEngines();"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${e.desc || ''}" placeholder="Descripción en español..." onchange="config.shopItems.engines[${i}].desc = this.value"></div>
                </div>
            </div>
            <div class="form-grid" style="margin-top:0.5rem;">
                <div class="field"><label>Velocidad Base (px/s)</label><input type="number" value="${e.base || 0}" onchange="config.shopItems.engines[${i}].base = parseInt(this.value) || 0"></div>
                <div class="field full"><label>Mod. Escudo</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${e.shieldMod || 0}" onchange="config.shopItems.engines[${i}].shieldMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.engines[${i}].shieldModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(e.shieldModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(e.shieldModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Vida</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${e.hpMod || 0}" onchange="config.shopItems.engines[${i}].hpMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.engines[${i}].hpModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(e.hpModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(e.hpModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Velocidad</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${e.speedMod || 0}" onchange="config.shopItems.engines[${i}].speedMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.engines[${i}].speedModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(e.speedModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(e.speedModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field full"><label>Mod. Daño</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${e.dmgMod || 0}" onchange="config.shopItems.engines[${i}].dmgMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.engines[${i}].dmgModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="percent" ${(e.dmgModType||'percent')==='percent'?'selected':''}>%</option><option value="flat" ${(e.dmgModType||'percent')==='flat'?'selected':''}>FIJO</option></select></div></div>
                <div class="field"><label>Precio Hubs</label><input type="number" value="${e.prices.hubs || 0}" onchange="config.shopItems.engines[${i}].prices.hubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Ohcu</label><input type="number" value="${e.prices.ohcu || 0}" onchange="config.shopItems.engines[${i}].prices.ohcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>En Tienda</label><input type="checkbox" ${e.inShop !== false ? 'checked' : ''} onchange="config.shopItems.engines[${i}].inShop = this.checked; renderEngines();"></div>
                <div class="field"><label>No Comerciable</label><input type="checkbox" ${e.soulbound ? 'checked' : ''} onchange="config.shopItems.engines[${i}].soulbound = this.checked"></div>
            </div>
            ${requirementsSectionHtml('req_engine_' + i, `config.shopItems.engines[${i}]`)}
        `;
        grid.appendChild(card);
    });
}

// ==========================================
// CATÁLOGO DE ESTADÍSTICAS PARA ESFERAS (Iconos y categorías unificados con Talentos)
// ==========================================
const SPHERE_STATS_CATALOG = [
    // Combate
    { key: 'dmg_pct',           label: 'Daño Total',            icon: '💥', cat: 'combate',   defaultVal: 0.05, desc: 'Aumenta el daño total infligido.' },
    { key: 'laser_dmg_pct',     label: 'Daño Láser',            icon: '🔫', cat: 'combate',   defaultVal: 0.05, desc: 'Aumenta el daño de armamento láser.' },
    { key: 'fire_rate_pct',     label: 'Cadencia de Fuego',     icon: '⚔️', cat: 'combate',   defaultVal: 0.05, desc: 'Aumenta la velocidad de disparo.' },
    { key: 'ignore_shield_pct', label: 'Perforación de Escudo', icon: '⚡', cat: 'combate',   defaultVal: 0.05, desc: 'Porcentaje del daño que penetra directo a la estructura/vida.' },
    { key: 'ammo_bonus_pct',    label: 'Munición Extra',        icon: '💣', cat: 'combate',   defaultVal: 0.05, desc: 'Aumenta la capacidad de munición.' },
    { key: 'crit_chance',       label: 'Probabilidad Crítica',  icon: '💎', cat: 'combate',   defaultVal: 0.05, desc: 'Chance de acertar un impacto crítico.' },
    { key: 'crit_dmg',          label: 'Daño Crítico',          icon: '💥', cat: 'combate',   defaultVal: 0.20, desc: 'Multiplicador de daño al asestar un crítico.' },
    { key: 'accuracy_pct',      label: 'Precisión',             icon: '🎯', cat: 'combate',   defaultVal: 0.05, desc: 'Reduce la dispersión de los disparos.' },

    // Defensa
    { key: 'hp_pct',            label: 'Vida Máxima',           icon: '🛡️', cat: 'defensa',   defaultVal: 0.05, desc: 'Aumenta la vida/estructura máxima de la nave.' },
    { key: 'sh_pct',            label: 'Escudo Máximo',         icon: '🛡️', cat: 'defensa',   defaultVal: 0.05, desc: 'Aumenta la capacidad de escudo de la nave.' },
    { key: 'hp_regen',          label: 'Regen. Vida',           icon: '🔧', cat: 'defensa',   defaultVal: 2,    desc: 'Puntos de vida regenerados por segundo.' },
    { key: 'shield_regen',      label: 'Regen. Escudo',         icon: '🔋', cat: 'defensa',   defaultVal: 3,    desc: 'Puntos de escudo regenerados por segundo.' },
    { key: 'armor_pct',         label: 'Armadura / Mitigación', icon: '🔒', cat: 'defensa',   defaultVal: 0.03, desc: 'Reduce el daño recibido.' },
    { key: 'evasion_pct',       label: 'Evasión',               icon: '🌀', cat: 'defensa',   defaultVal: 0.04, desc: 'Chance de eludir un ataque por completo.' },
    { key: 'stability',         label: 'Estabilidad',           icon: '🛸', cat: 'defensa',   defaultVal: 0.05, desc: 'Resistencia a desestabilizaciones y empujes.' },

    // Utilidad
    { key: 'speed_pct',          label: 'Velocidad',             icon: '🚀', cat: 'utilidad',  defaultVal: 0.05, desc: 'Aumenta la velocidad de desplazamiento.' },
    { key: 'cooldown_reduction', label: 'Reducción CD Global',   icon: '❄️', cat: 'utilidad',  defaultVal: 0.05, desc: 'Reduce el tiempo de enfriamiento de habilidades.' },
    { key: 'cast_time_reduction',label: 'Reducción Cast Time',   icon: '⏱️', cat: 'utilidad',  defaultVal: 0.05, desc: 'Reduce el tiempo de casteo de habilidades.' },
    { key: 'dash_distance',      label: 'Distancia Dash',        icon: '🌀', cat: 'utilidad',  defaultVal: 0.10, desc: 'Aumenta el alcance del impulso/dash.' },
    { key: 'minimap_range',      label: 'Rango Radar',           icon: '📡', cat: 'utilidad',  defaultVal: 100,  desc: 'Aumenta el rango de detección del minimapa.' },
    { key: 'energy_efficiency',  label: 'Eficiencia Energía',    icon: '⚛️', cat: 'utilidad',  defaultVal: 0.05, desc: 'Disminuye el consumo de energía.' },

    // Economía
    { key: 'ohcu_kill_bonus',      label: 'Bonus OHCU por Bajas',  icon: '💎', cat: 'economía',  defaultVal: 0.05, desc: 'Mayor recompensa de OHCU al eliminar objetivos.' },
    { key: 'shop_discount',        label: 'Descuento Tiendas',     icon: '🏪', cat: 'economía',  defaultVal: 0.05, desc: 'Descuento al adquirir ítems en tiendas.' },
    { key: 'repair_cost_reduction',label: 'Costo Reparación',      icon: '💸', cat: 'economía',  defaultVal: 0.05, desc: 'Reduce el costo de reparación de nave.' },
    { key: 'boss_loot_bonus',      label: 'Loot Bosses',           icon: '👑', cat: 'economía',  defaultVal: 0.10, desc: 'Mayor botín al derrotar jefes de zona.' },
    { key: 'group_bonus',          label: 'Bonus Escuadrón',       icon: '👥', cat: 'economía',  defaultVal: 0.05, desc: 'Bonificaciones adicionales al jugar en grupo.' }
];

const SPHERE_STAT_KEYS = SPHERE_STATS_CATALOG.map(s => ({ k: s.key, l: `${s.icon} ${s.label}` }));

function _isSphereStatPct(key, val) {
    if (window._sphereStatsMeta && window._sphereStatsMeta[key] && window._sphereStatsMeta[key].flat !== undefined) {
        return !window._sphereStatsMeta[key].flat;
    }
    if (key.endsWith('Pct') || key.endsWith('Chance') || key.endsWith('Dmg') || 
        key === 'evasion' || key === 'armor' || key === 'fireRate' || 
        key === 'accuracy' || key === 'dashDistance' || key === 'ignoreShield' || 
        key === 'shopDiscount' || key === 'bossLootBonus' || key === 'cooldownReduction' ||
        key.endsWith('_pct') || key.endsWith('_bonus') || key === 'crit_chance' || key === 'crit_dmg') {
        return true;
    }
    const catItem = SPHERE_STATS_CATALOG.find(x => x.key === key);
    if (catItem && catItem.isPct !== undefined) return catItem.isPct;
    if (typeof val === 'number' && val > 0 && val <= 1 && !key.endsWith('Mod') && !key.endsWith('Regen') && !key.endsWith('Range') && !key.endsWith('_regen') && !key.endsWith('_range')) {
        return true;
    }
    return false;
}

function _getSphereStatMeta(key) {
    const found = SPHERE_STATS_CATALOG.find(x => x.key === key);
    if (found) return found;

    // Chequear claves dinámicas (skill:..., weapon:..., ammo:...)
    if (typeof _parseDynamicKey === 'function') {
        const parsed = _parseDynamicKey(key);
        if (parsed) {
            const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
            if (parsed.type === 'skill') {
                const sk = cfg.skillsData ? cfg.skillsData[parsed.id] : null;
                const attrMeta = window.SKILL_ATTRS ? window.SKILL_ATTRS[parsed.attr] : null;
                return {
                    key: key,
                    label: `${sk ? sk.name : parsed.id} → ${attrMeta ? attrMeta.label : parsed.attr}`,
                    icon: attrMeta ? (attrMeta.icon || '🌀') : '🌀',
                    cat: 'dynamic',
                    isPct: !(attrMeta && attrMeta.flat),
                    desc: 'Modificador de habilidad'
                };
            } else if (parsed.type === 'weapon') {
                const weps = cfg.shopItems && cfg.shopItems.weapons ? cfg.shopItems.weapons : [];
                const w = weps.find(x => x.id === parsed.id);
                const attrMeta = window.WEAPON_ATTRS ? window.WEAPON_ATTRS[parsed.attr] : null;
                return {
                    key: key,
                    label: `${w ? w.name : parsed.id} → ${attrMeta ? attrMeta.label : parsed.attr}`,
                    icon: attrMeta ? (attrMeta.icon || '🔫') : '🔫',
                    cat: 'dynamic',
                    isPct: !(attrMeta && attrMeta.flat),
                    desc: 'Modificador de arma'
                };
            } else if (parsed.type === 'ammo') {
                const attrMeta = window.AMMO_ATTRS ? window.AMMO_ATTRS[parsed.attr] : null;
                const ammoName = (window.AMMO_NAMES && window.AMMO_NAMES[parsed.id]) || (parsed.id ? (parsed.id.charAt(0).toUpperCase() + parsed.id.slice(1)) : '');
                return {
                    key: key,
                    label: `Munición ${ammoName} → ${attrMeta ? attrMeta.label : parsed.attr}`,
                    icon: attrMeta ? (attrMeta.icon || '💣') : '💣',
                    cat: 'dynamic',
                    isPct: !(attrMeta && attrMeta.flat),
                    desc: 'Modificador de munición'
                };
            }
        }
    }

    // Mapeo específico para estadísticas legacy/existentes de esferas (mismos nombres que el catálogo)
    const SPHERE_LEGACY_LABELS = {
        dmgMod:     { label: 'Daño Total',                icon: '💥', cat: 'combate' },
        dmgPct:     { label: 'Daño Total',                icon: '💥', cat: 'combate' },
        dmg_pct:    { label: 'Daño Total',                icon: '💥', cat: 'combate' },
        shieldMod:  { label: 'Escudo Máximo',             icon: '🛡️', cat: 'defensa' },
        shieldPct:  { label: 'Escudo Máximo',             icon: '🛡️', cat: 'defensa' },
        sh_pct:     { label: 'Escudo Máximo',             icon: '🛡️', cat: 'defensa' },
        hpMod:      { label: 'Vida Máxima',               icon: '🛡️', cat: 'defensa' },
        hpPct:      { label: 'Vida Máxima',               icon: '🛡️', cat: 'defensa' },
        hp_pct:     { label: 'Vida Máxima',               icon: '🛡️', cat: 'defensa' },
        healPct:    { label: 'Poder de Curación',         icon: '💚', cat: 'defensa' },
        healMod:    { label: 'Poder de Curación',         icon: '💚', cat: 'defensa' },
        speedMod:   { label: 'Velocidad',                 icon: '🚀', cat: 'utilidad' },
        speedPct:   { label: 'Velocidad',                 icon: '🚀', cat: 'utilidad' },
        speed_pct:  { label: 'Velocidad',                 icon: '🚀', cat: 'utilidad' },
        energyPct:  { label: 'Eficiencia Energía',        icon: '⚛️', cat: 'utilidad' },
        energyMod:  { label: 'Eficiencia Energía',        icon: '⚛️', cat: 'utilidad' },
        evasion:    { label: 'Evasión',                   icon: '🌀', cat: 'defensa' },
        armor:      { label: 'Armadura / Mitigación',     icon: '🔒', cat: 'defensa' }
    };

    if (SPHERE_LEGACY_LABELS[key]) {
        const leg = SPHERE_LEGACY_LABELS[key];
        return {
            key: key,
            label: leg.label,
            icon: leg.icon,
            cat: leg.cat,
            isPct: _isSphereStatPct(key, 0),
            desc: 'Modificador de esfera'
        };
    }

    // Traductor amigable para claves técnicas en camelCase o snake_case
    const SPHERE_TRANSLATIONS = {
        dmg: 'Daño',
        damage: 'Daño',
        laser: 'Láser',
        shield: 'Escudo',
        hp: 'Vida',
        heal: 'Curación',
        speed: 'Velocidad',
        regen: 'Regeneración',
        rate: 'Cadencia',
        range: 'Rango',
        crit: 'Crítico',
        chance: 'Probabilidad',
        armor: 'Armadura',
        evasion: 'Evasión',
        energy: 'Energía',
        discount: 'Descuento',
        bonus: 'Bono',
        loot: 'Botín',
        repair: 'Reparación'
    };

    let prettyLabel = key;
    // Si contiene snake_case o camelCase, intentar traducir palabras
    const words = key.replace(/([A-Z])/g, ' $1').replace(/_/g, ' ').toLowerCase().trim().split(/\s+/);
    const translatedWords = words.map(w => {
        if (w === 'pct') return '(%)';
        if (w === 'mod') return '(Mod)';
        return SPHERE_TRANSLATIONS[w] || (w.charAt(0).toUpperCase() + w.slice(1));
    });
    prettyLabel = translatedWords.join(' ');

    // Detectar icono según el tipo de stat
    let fallbackIcon = '✨';
    const keyLower = key.toLowerCase();
    if (keyLower.includes('dmg') || keyLower.includes('damage') || keyLower.includes('ataque')) fallbackIcon = '💥';
    else if (keyLower.includes('shield') || keyLower.includes('escudo')) fallbackIcon = '🛡️';
    else if (keyLower.includes('hp') || keyLower.includes('vida')) fallbackIcon = '🛡️';
    else if (keyLower.includes('heal') || keyLower.includes('cura')) fallbackIcon = '💚';
    else if (keyLower.includes('speed') || keyLower.includes('vel')) fallbackIcon = '🚀';
    else if (keyLower.includes('crit')) fallbackIcon = '💎';
    else if (keyLower.includes('armor') || keyLower.includes('mitig')) fallbackIcon = '🔒';
    else if (keyLower.includes('energy')) fallbackIcon = '⚛️';
    else if (keyLower.includes('laser')) fallbackIcon = '🔫';

    return {
        key: key,
        label: prettyLabel,
        icon: fallbackIcon,
        cat: 'custom',
        isPct: _isSphereStatPct(key, 0),
        desc: 'Estadística personalizada'
    };
}

function _getSphereCatColor(cat) {
    const colors = {
        combate: '#ef4444',
        combat: '#ef4444',
        defensa: '#3b82f6',
        defense: '#3b82f6',
        utilidad: '#10b981',
        utility: '#10b981',
        economía: '#eab308',
        economy: '#eab308',
        dynamic: '#f97316',
        custom: '#a855f7'
    };
    return colors[cat] || '#888888';
}

function renderSphereStatsBox(sphereIdx) {
    const s = config.shopItems.spheres[sphereIdx];
    if (!s) return '';
    const stats = s.stats || {};
    const statsMeta = s.statsMeta || {};
    const entries = Object.entries(stats);
    const count = entries.length;

    let statsListHtml = '';
    if (count === 0) {
        statsListHtml = `
            <div style="background:rgba(255,255,255,0.02); border:1px dashed rgba(255,255,255,0.08); border-radius:8px; padding:14px; text-align:center;">
                <div style="font-size:0.75rem; color:#777; margin-bottom:4px;">🔮 Sin estadísticas configuradas</div>
                <div style="font-size:0.65rem; color:#555;">Hacé clic en <b>+ AGREGAR ESTADÍSTICA</b> para añadir un modificador pasivo a esta esfera.</div>
            </div>
        `;
    } else {
        statsListHtml = entries.map(([key, val]) => {
            const isFlatExplicit = statsMeta[key] && statsMeta[key].flat === true;
            const isPct = !isFlatExplicit && _isSphereStatPct(key, val);
            const displayVal = isPct ? (val * 100) : val;
            const cleanVal = (typeof formatCleanNumber === 'function')
                ? formatCleanNumber(displayVal, 2)
                : (Number.isInteger(displayVal) ? displayVal : parseFloat(displayVal.toFixed(2)));
            
            const meta = _getSphereStatMeta(key);
            const catColor = _getSphereCatColor(meta.cat);

            return `
            <div style="display:flex; gap:8px; align-items:center; background:rgba(255,255,255,0.03); padding:6px 10px; border-radius:8px; border:1px solid ${catColor}33; transition:all 0.15s;">
                <span style="font-size:1.15rem; flex-shrink:0;">${meta.icon}</span>
                <div style="flex:1; min-width:0;">
                    <div style="font-size:0.75rem; font-weight:bold; color:#fff; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${meta.label}</div>
                    <div style="font-size:0.6rem; color:#888; font-family:'JetBrains Mono',monospace; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${key}</div>
                </div>
                <div style="display:flex; align-items:center; gap:5px; flex-shrink:0;">
                    <input type="number" step="0.01" value="${cleanVal}" 
                        style="width:75px; text-align:right; font-size:0.75rem; padding:4px 6px; background:#141724; border:1px solid rgba(255,255,255,0.12); color:#fff; border-radius:4px; font-family:'JetBrains Mono',monospace;" 
                        onchange="updateSphereStatVal(${sphereIdx}, '${key}', this.value, ${isPct})">
                    <button type="button" onclick="toggleSphereStatType(${sphereIdx}, '${key}')" 
                        style="min-width:40px; padding:3px 6px; font-size:0.65rem; border-radius:4px; cursor:pointer; font-weight:bold; border:1px solid ${isPct ? 'rgba(0,210,255,0.4)' : 'rgba(255,150,50,0.4)'}; background:${isPct ? 'rgba(0,210,255,0.15)' : 'rgba(255,150,50,0.15)'}; color:${isPct ? '#00d2ff' : '#ff9632'};"
                        title="Hacé clic para alternar entre Porcentaje (%) y Valor Fijo (pts)">
                        ${isPct ? '%' : 'FIJO'}
                    </button>
                    <button type="button" onclick="removeSphereStat(${sphereIdx}, '${key}')" 
                        style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:0.9rem; padding:2px 6px; opacity:0.8; transition:opacity 0.15s;" 
                        onmouseover="this.style.opacity='1'" onmouseout="this.style.opacity='0.8'"
                        title="Eliminar estadística">✕</button>
                </div>
            </div>`;
        }).join('');
    }

    return `
        <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:0.8rem;">
            <div>
                <label style="color:var(--accent); font-size:0.72rem; font-weight:bold; letter-spacing:0.5px; display:flex; align-items:center; gap:6px;">
                    <span>📊 MODIFICADORES DE ESTADÍSTICAS</span>
                    <span style="font-size:0.6rem; padding:1px 6px; border-radius:10px; background:rgba(255,255,255,0.06); color:#aaa;">${count}</span>
                </label>
                <p style="font-size:0.63rem; color:#777; margin:2px 0 0;">Se aplican de forma pasiva al equipar esta esfera en un slot orbital.</p>
            </div>
            <button class="btn" type="button" style="padding:4px 10px; font-size:0.68rem; background:linear-gradient(135deg, rgba(0,210,255,0.15), rgba(168,85,247,0.15)); border:1px solid rgba(0,210,255,0.4); color:var(--primary); border-radius:6px; font-weight:600; cursor:pointer; display:flex; align-items:center; gap:4px; box-shadow:0 2px 8px rgba(0,210,255,0.1);" 
                onclick="openSphereStatPickerModal(${sphereIdx})">
                <span>+</span> AGREGAR ESTADÍSTICA
            </button>
        </div>
        <div style="display:flex; flex-direction:column; gap:6px;">
            ${statsListHtml}
        </div>
    `;
}

function refreshSphereStatsBox(sphereIdx) {
    const el = document.getElementById('sphere-stats-box-' + sphereIdx);
    if (el) {
        el.innerHTML = renderSphereStatsBox(sphereIdx);
    }
}

function renderSpheres() {
    const grid = document.getElementById('spheres-grid'); grid.innerHTML = '';
    const f = getFilter();
    if (!config.shopItems.spheres) config.shopItems.spheres = [];
    config.shopItems.spheres.forEach((s, i) => {
        if(f && !s.name.toLowerCase().includes(f) && !s.id.toLowerCase().includes(f) && !JSON.stringify(s).toLowerCase().includes(f)) return;

        const iconWeb = resolveAssetWebUrl(s.icon || '');
        const iconPreview = iconWeb
            ? `<img src="${iconWeb}" style="width:80px; height:80px; object-fit:contain; border-radius:8px; border:1px solid rgba(255,255,255,0.12); background:rgba(0,0,0,0.3);" onerror="this.style.display='none';">`
            : `<div style="width:80px; height:80px; border:1px dashed rgba(255,255,255,0.15); border-radius:8px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.2); font-size:0.7rem; text-align:center; padding:4px;">Sin Ícono</div>`;

        const sphereColorOptions = [
            { value: 'roja', label: '🔴 Roja (Ataque)', color: '#ff4444' },
            { value: 'azul', label: '🔵 Azul (Defensa)', color: '#4488ff' },
            { value: 'verde', label: '🟢 Verde (Curación)', color: '#44cc44' },
            { value: 'amarilla', label: '🟡 Amarilla (Utilidad)', color: '#ffcc00' }
        ];

        const card = document.createElement('div'); card.className = 'card';
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px;">
                <div class="card-tag">ID: ${s.id}</div>
                <button style="background:none; border:none; color:${s.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="toggleSphereVisibility(${i})">
                    ${s.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                </button>
            </div>
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
                    ${iconPreview}
                    <button class="btn" style="padding:4px 8px; font-size:0.62rem; background:rgba(0,210,255,0.08); border:1px solid rgba(0,210,255,0.25); color:var(--primary); cursor:pointer; border-radius:4px; white-space:nowrap;" onclick="triggerAssetUpload(${i}, 'sphere_icon')">🖼️ ICONO</button>
                    ${s.icon ? `<button class="btn" style="padding:2px 6px; font-size:0.58rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060; cursor:pointer; border-radius:4px;" onclick="config.shopItems.spheres[${i}].icon=''; renderSpheres();">✕ Quitar</button>` : ''}
                </div>
                <div style="flex-grow:1;">
                    <div class="field full"><label>Nombre de la Esfera</label><input type="text" value="${s.name}" onchange="config.shopItems.spheres[${i}].name = this.value"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${s.desc || ''}" onchange="config.shopItems.spheres[${i}].desc = this.value"></div>
                    <div style="display:flex; gap:10px; margin-top:8px;">
                        <div class="field" style="margin:0; flex:1;">
                            <label>ID Ítem</label>
                            <input type="text" value="${s.id}" onchange="config.shopItems.spheres[${i}].id = this.value" style="font-family:'JetBrains Mono',monospace;">
                        </div>
                        <div class="field" style="margin:0; flex:1;">
                            <label>Color Visual (Hex)</label>
                            <div style="display:flex; gap:6px; align-items:center;">
                                <input type="color" value="${s.color || '#ffffff'}" onchange="config.shopItems.spheres[${i}].color = this.value" style="width:36px; height:32px; padding:2px; cursor:pointer; border:1px solid rgba(255,255,255,0.15); border-radius:4px; background:transparent;">
                                <input type="text" value="${s.color || '#ffffff'}" onchange="config.shopItems.spheres[${i}].color = this.value" style="flex:1; font-family:'JetBrains Mono',monospace; font-size:0.75rem;">
                            </div>
                        </div>
                    </div>
                </div>
            </div>

            <div style="margin-top:0.5rem; padding:0.7rem; background:rgba(168,85,247,0.06); border:1px solid rgba(168,85,247,0.15); border-radius:6px;">
                <label style="color:#a855f7; font-size:0.65rem; font-weight:bold; letter-spacing:1px;">🎨 TIPO / COLOR DE ESFERA</label>
                <div style="display:flex; gap:8px; margin-top:0.5rem; flex-wrap:wrap;">
                    ${sphereColorOptions.map(opt => `
                        <button style="padding:4px 12px; font-size:0.7rem; border-radius:6px; cursor:pointer; border:2px solid ${(s.sphereColor || 'roja') === opt.value ? opt.color : 'rgba(255,255,255,0.1)'}; background:${(s.sphereColor || 'roja') === opt.value ? opt.color + '22' : 'rgba(255,255,255,0.03)'}; color:${(s.sphereColor || 'roja') === opt.value ? opt.color : '#888'}; font-weight:${(s.sphereColor || 'roja') === opt.value ? 'bold' : 'normal'}; transition:all 0.2s;" onclick="config.shopItems.spheres[${i}].sphereColor = '${opt.value}'; config.shopItems.spheres[${i}].color = '${opt.color}'; renderSpheres();">
                            ${opt.label}
                        </button>
                    `).join('')}
                </div>
            </div>

            <div id="sphere-stats-box-${i}" style="margin-top:1rem; padding-top:1rem; border-top: 1px solid rgba(255,255,255,0.05);">
                ${renderSphereStatsBox(i)}
            </div>

            <div class="price-group" style="display:flex; gap:15px; margin-top:1rem; border-top:1px solid #333; padding-top:1rem; align-items:flex-end;">
                <div class="field" style="flex:1;"><label>Precio Hubs (qty)</label><input type="number" value="${s.prices ? s.prices.hubs : 0}" onchange="if(!config.shopItems.spheres[${i}].prices) config.shopItems.spheres[${i}].prices = {hubs:0,ohcu:0}; config.shopItems.spheres[${i}].prices.hubs = parseInt(this.value)"></div>
                <div class="field" style="flex:1;"><label>Precio Ohcu (qty)</label><input type="number" value="${s.prices ? s.prices.ohcu : 0}" onchange="if(!config.shopItems.spheres[${i}].prices) config.shopItems.spheres[${i}].prices = {hubs:0,ohcu:0}; config.shopItems.spheres[${i}].prices.ohcu = parseInt(this.value)"></div>
                <div class="field" style="flex:1;"><label title="Vender en la Tienda NPC">Comerciable en Tienda</label><input type="checkbox" ${s.inShop !== false ? 'checked' : ''} onchange="config.shopItems.spheres[${i}].inShop = this.checked"></div>
                <div class="field" style="flex:1;"><label title="Permitir intercambio y venta entre jugadores (Soulbound)">Comerciable en Trade</label><input type="checkbox" ${!s.soulbound ? 'checked' : ''} onchange="config.shopItems.spheres[${i}].soulbound = !this.checked"></div>
            </div>

            ${requirementsSectionHtml('req_sphere_' + i, `config.shopItems.spheres[${i}]`)}
        `;
        grid.appendChild(card);
    });
}

// ==========================================
// MODAL SELECTOR DE ESTADÍSTICAS PARA ESFERAS
// ==========================================
window._activeSphereIdx = null;
window._sphereStatActiveTab = 'all';

window.openSphereStatPickerModal = function(sphereIdx) {
    window._activeSphereIdx = sphereIdx;
    window._sphereStatActiveTab = 'all';

    const s = config.shopItems.spheres[sphereIdx];
    const titleEl = document.getElementById('sphere-picker-title');
    if (titleEl && s) {
        titleEl.innerHTML = `<span>🔮</span> Agregar Estadística a: <span style="color:#fff; font-weight:bold; margin-left:6px;">${s.name || s.id}</span>`;
    }

    const searchInput = document.getElementById('sphere-stat-search');
    if (searchInput) searchInput.value = '';

    _renderSphereStatPickerModal();

    const modal = document.getElementById('sphere-stat-picker-modal');
    if (modal) modal.style.display = 'flex';
};

window.closeSphereStatPickerModal = function() {
    const modal = document.getElementById('sphere-stat-picker-modal');
    if (modal) modal.style.display = 'none';
    window._activeSphereIdx = null;
};

window._setSphereStatPickerTab = function(tab) {
    window._sphereStatActiveTab = tab;
    _renderSphereStatPickerModal();
};

window._filterSphereStatPicker = function() {
    _renderSphereStatPickerModal();
};

window._renderSphereStatPickerModal = function() {
    const sphereIdx = window._activeSphereIdx;
    if (sphereIdx === null || !config.shopItems.spheres || !config.shopItems.spheres[sphereIdx]) return;

    const s = config.shopItems.spheres[sphereIdx];
    const currentStats = s.stats || {};
    const searchVal = (document.getElementById('sphere-stat-search')?.value || '').trim().toLowerCase();
    const activeTab = window._sphereStatActiveTab || 'all';

    // Tabs
    const tabsContainer = document.getElementById('sphere-stat-cat-tabs');
    if (tabsContainer) {
        const tabs = [
            { id: 'all', label: 'Todas', icon: '🌐' },
            { id: 'combate', label: 'Combate', icon: '⚔️' },
            { id: 'defensa', label: 'Defensa', icon: '🛡️' },
            { id: 'utilidad', label: 'Utilidad', icon: '🚀' },
            { id: 'economía', label: 'Economía', icon: '💎' },
            { id: 'dynamic', label: 'Dinámicas', icon: '🌀' },
            { id: 'custom', label: 'Personalizada', icon: '✨' }
        ];

        tabsContainer.innerHTML = tabs.map(t => {
            const isActive = activeTab === t.id;
            return `
                <button type="button" onclick="_setSphereStatPickerTab('${t.id}')"
                    style="padding:5px 12px; font-size:0.75rem; border-radius:6px; cursor:pointer; font-weight:${isActive ? 'bold' : 'normal'}; border:1px solid ${isActive ? 'rgba(0,210,255,0.5)' : 'rgba(255,255,255,0.1)'}; background:${isActive ? 'rgba(0,210,255,0.18)' : 'rgba(255,255,255,0.03)'}; color:${isActive ? '#00d2ff' : '#aaa'}; transition:all 0.15s; display:flex; align-items:center; gap:5px;">
                    <span>${t.icon}</span> ${t.label}
                </button>
            `;
        }).join('');
    }

    const optionsContainer = document.getElementById('sphere-stat-options-container');
    if (!optionsContainer) return;

    // Caso 1: Pestaña Personalizada
    if (activeTab === 'custom') {
        optionsContainer.innerHTML = `
            <div style="background:rgba(255,255,255,0.02); border:1px solid rgba(168,85,247,0.3); border-radius:10px; padding:18px; display:flex; flex-direction:column; gap:12px;">
                <div style="font-size:0.85rem; font-weight:bold; color:#a855f7; display:flex; align-items:center; gap:6px;">
                    <span>✨</span> Crear Estadística Libre
                </div>
                <div style="font-size:0.7rem; color:#888;">
                    Podés definir cualquier estadística para esta esfera (ej: un multiplicador especial, un atributo nuevo o una stat custom).
                </div>
                <div style="display:grid; grid-template-columns:1fr 1fr; gap:12px;">
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px;">Clave Técnica (Key)</label>
                        <input type="text" id="custom-sphere-stat-key" placeholder="ej: laser_burn_dmg o hp_pct" 
                            style="width:100%; padding:8px; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.12); border-radius:6px; color:#fff; font-family:'JetBrains Mono',monospace; font-size:0.75rem;">
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px;">Nombre Visible (Etiqueta)</label>
                        <input type="text" id="custom-sphere-stat-label" placeholder="ej: Quema de Láser" 
                            style="width:100%; padding:8px; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.12); border-radius:6px; color:#fff; font-size:0.75rem;">
                    </div>
                </div>
                <div style="display:grid; grid-template-columns:1fr 1fr; gap:12px; align-items:flex-end;">
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px;">Ícono</label>
                        <input type="text" id="custom-sphere-stat-icon" value="🔮" 
                            style="width:100%; padding:6px; text-align:center; font-size:1.3rem; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.12); border-radius:6px; color:#fff;">
                    </div>
                    <div>
                        <label style="font-size:0.7rem; color:#aaa; display:block; margin-bottom:4px;">Valor Inicial</label>
                        <input type="number" step="0.01" id="custom-sphere-stat-val" value="0.05" 
                            style="width:100%; padding:8px; background:rgba(0,0,0,0.3); border:1px solid rgba(255,255,255,0.12); border-radius:6px; color:#fff; font-family:'JetBrains Mono',monospace; font-size:0.75rem;">
                    </div>
                </div>
                <div style="display:flex; justify-content:flex-end; margin-top:8px;">
                    <button type="button" onclick="submitCustomSphereStat(${sphereIdx})" 
                        class="btn btn-primary" style="padding:8px 22px; font-size:0.8rem;">
                        + Agregar a la Esfera
                    </button>
                </div>
            </div>
        `;
        return;
    }

    // Caso 2: Pestaña Dinámicas (Skills, Armas, Munición)
    if (activeTab === 'dynamic') {
        const cfg = (typeof config !== 'undefined' ? config : (window.config || {})) || {};
        const skillsList = cfg.skillsData ? Object.values(cfg.skillsData) : [];
        const weaponsList = cfg.shopItems && cfg.shopItems.weapons ? cfg.shopItems.weapons : [];
        const ammosList = [
            { id: 'laser', name: 'Láser' },
            { id: 'missile', name: 'Misil' },
            { id: 'mine', name: 'Mina' },
            { id: 'melee', name: 'Melee' },
            { id: 'heal', name: 'Curativa' },
            { id: 'siphon', name: 'Robo de Vida' },
            { id: 'emp', name: 'Pulso EMP' },
            { id: 'electron', name: 'Electrón' }
        ];

        const skillAttrs = window.SKILL_ATTRS || {
            cd:              { label: 'Cooldown',         icon: '⏱️' },
            castTimeMs:      { label: 'Casteo',           icon: '⏳' },
            amount:          { label: 'Poder (pts)',       icon: '💪' },
            range:           { label: 'Rango',            icon: '📏' },
            duration:        { label: 'Duración',         icon: '⏳' },
            radius:          { label: 'Radio/Área',       icon: '⭕' },
            speed:           { label: 'Velocidad',        icon: '🚀' }
        };

        const weaponAttrs = window.WEAPON_ATTRS || {
            base:            { label: 'Daño Base',        icon: '💥' },
            speedMod:        { label: 'Mod. Velocidad',   icon: '🚀' }
        };

        const ammoAttrs = window.AMMO_ATTRS || {
            cooldown:        { label: 'Cadencia',         icon: '⏱️' },
            bulletSpeed:     { label: 'Vel. Proyectil',   icon: '🚀' },
            range:           { label: 'Alcance',          icon: '📏' }
        };

        optionsContainer.innerHTML = `
            <div style="display:flex; flex-direction:column; gap:12px;">
                <!-- Habilidades -->
                <div style="background:rgba(255,255,255,0.02); border:1px solid rgba(249,115,22,0.3); border-radius:8px; padding:12px;">
                    <div style="font-size:0.8rem; font-weight:bold; color:#f97316; margin-bottom:8px;">🌀 Potenciar Habilidad Específica</div>
                    <div style="display:grid; grid-template-columns:1fr 1fr auto; gap:8px; align-items:center;">
                        <select id="sphere-dyn-skill-id" style="padding:6px; background:#141724; border:1px solid rgba(255,255,255,0.12); border-radius:4px; color:#fff; font-size:0.75rem;">
                            ${skillsList.map(s => `<option value="${s.id}">${s.name || s.id}</option>`).join('')}
                        </select>
                        <select id="sphere-dyn-skill-attr" style="padding:6px; background:#141724; border:1px solid rgba(255,255,255,0.12); border-radius:4px; color:#fff; font-size:0.75rem;">
                            ${Object.entries(skillAttrs).map(([k, v]) => `<option value="${k}">${v.label || k}</option>`).join('')}
                        </select>
                        <button type="button" class="btn" style="padding:6px 12px; font-size:0.7rem; background:rgba(249,115,22,0.2); border:1px solid #f97316; color:#fff; border-radius:4px;"
                            onclick="selectSphereDynamic('skill', document.getElementById('sphere-dyn-skill-id').value, document.getElementById('sphere-dyn-skill-attr').value)">
                            + Agregar
                        </button>
                    </div>
                </div>

                <!-- Armas -->
                <div style="background:rgba(255,255,255,0.02); border:1px solid rgba(239,68,68,0.3); border-radius:8px; padding:12px;">
                    <div style="font-size:0.8rem; font-weight:bold; color:#ef4444; margin-bottom:8px;">🔫 Potenciar Arma Específica</div>
                    <div style="display:grid; grid-template-columns:1fr 1fr auto; gap:8px; align-items:center;">
                        <select id="sphere-dyn-wep-id" style="padding:6px; background:#141724; border:1px solid rgba(255,255,255,0.12); border-radius:4px; color:#fff; font-size:0.75rem;">
                            ${weaponsList.map(w => `<option value="${w.id}">${w.name || w.id}</option>`).join('')}
                        </select>
                        <select id="sphere-dyn-wep-attr" style="padding:6px; background:#141724; border:1px solid rgba(255,255,255,0.12); border-radius:4px; color:#fff; font-size:0.75rem;">
                            ${Object.entries(weaponAttrs).map(([k, v]) => `<option value="${k}">${v.label || k}</option>`).join('')}
                        </select>
                        <button type="button" class="btn" style="padding:6px 12px; font-size:0.7rem; background:rgba(239,68,68,0.2); border:1px solid #ef4444; color:#fff; border-radius:4px;"
                            onclick="selectSphereDynamic('weapon', document.getElementById('sphere-dyn-wep-id').value, document.getElementById('sphere-dyn-wep-attr').value)">
                            + Agregar
                        </button>
                    </div>
                </div>

                <!-- Munición -->
                <div style="background:rgba(255,255,255,0.02); border:1px solid rgba(244,63,94,0.3); border-radius:8px; padding:12px;">
                    <div style="font-size:0.8rem; font-weight:bold; color:#f43f5e; margin-bottom:8px;">💣 Potenciar Tipo de Munición</div>
                    <div style="display:grid; grid-template-columns:1fr 1fr auto; gap:8px; align-items:center;">
                        <select id="sphere-dyn-ammo-id" style="padding:6px; background:#141724; border:1px solid rgba(255,255,255,0.12); border-radius:4px; color:#fff; font-size:0.75rem;">
                            ${ammosList.map(a => `<option value="${a.id}">${a.name || a.id}</option>`).join('')}
                        </select>
                        <select id="sphere-dyn-ammo-attr" style="padding:6px; background:#141724; border:1px solid rgba(255,255,255,0.12); border-radius:4px; color:#fff; font-size:0.75rem;">
                            ${Object.entries(ammoAttrs).map(([k, v]) => `<option value="${k}">${v.label || k}</option>`).join('')}
                        </select>
                        <button type="button" class="btn" style="padding:6px 12px; font-size:0.7rem; background:rgba(244,63,94,0.2); border:1px solid #f43f5e; color:#fff; border-radius:4px;"
                            onclick="selectSphereDynamic('ammo', document.getElementById('sphere-dyn-ammo-id').value, document.getElementById('sphere-dyn-ammo-attr').value)">
                            + Agregar
                        </button>
                    </div>
                </div>
            </div>
        `;
        return;
    }

    // Caso 3: Catálogo Normal (all, combate, defensa, utilidad, economía)
    const filtered = SPHERE_STATS_CATALOG.filter(item => {
        if (activeTab !== 'all' && item.cat !== activeTab) return false;
        if (searchVal) {
            const matchesKey = item.key.toLowerCase().includes(searchVal);
            const matchesLabel = item.label.toLowerCase().includes(searchVal);
            const matchesDesc = (item.desc || '').toLowerCase().includes(searchVal);
            if (!matchesKey && !matchesLabel && !matchesDesc) return false;
        }
        return true;
    });

    if (filtered.length === 0) {
        optionsContainer.innerHTML = `
            <div style="text-align:center; padding:30px; color:#666;">
                <div style="font-size:1.5rem; margin-bottom:6px;">🔍</div>
                <div style="font-size:0.8rem;">No se encontraron estadísticas para esa búsqueda.</div>
                <div style="font-size:0.7rem; margin-top:6px; color:#888;">Podés crear una nueva en la pestaña <b>Personalizada</b>.</div>
            </div>
        `;
        return;
    }

    optionsContainer.innerHTML = `
        <div style="display:grid; grid-template-columns:1fr 1fr; gap:8px;">
            ${filtered.map(item => {
                const isAlreadyAdded = currentStats.hasOwnProperty(item.key);
                const catColor = _getSphereCatColor(item.cat);
                return `
                <div style="background:rgba(255,255,255,0.025); border:1px solid ${isAlreadyAdded ? 'rgba(0,210,255,0.4)' : catColor + '25'}; border-radius:8px; padding:10px 12px; display:flex; align-items:center; justify-content:space-between; gap:10px; cursor:${isAlreadyAdded ? 'default' : 'pointer'}; transition:all 0.15s; ${isAlreadyAdded ? 'opacity:0.85;' : ''}"
                    ${!isAlreadyAdded ? `onclick="selectSphereStat(${sphereIdx}, '${item.key}', ${item.defaultVal})"` : ''}
                    onmouseover="if(!${isAlreadyAdded}) { this.style.borderColor='${catColor}'; this.style.background='rgba(255,255,255,0.05)'; }"
                    onmouseout="if(!${isAlreadyAdded}) { this.style.borderColor='${catColor}25'; this.style.background='rgba(255,255,255,0.025)'; }">
                    <div style="display:flex; align-items:center; gap:10px; min-width:0; flex:1;">
                        <span style="font-size:1.4rem; flex-shrink:0;">${item.icon}</span>
                        <div style="min-width:0;">
                            <div style="font-size:0.78rem; font-weight:bold; color:#fff; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${item.label}</div>
                            <div style="font-size:0.62rem; color:#777; font-family:'JetBrains Mono',monospace; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${item.key}</div>
                            <div style="font-size:0.62rem; color:#999; margin-top:2px; line-height:1.2;">${item.desc}</div>
                        </div>
                    </div>
                    <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:flex-end; gap:4px;">
                        ${isAlreadyAdded ? `
                            <span style="font-size:0.65rem; color:#00d2ff; font-weight:bold;">✓ Activa</span>
                        ` : `
                            <span style="font-size:0.68rem; color:#aaa; padding:3px 8px; border-radius:4px; background:rgba(255,255,255,0.04); border:1px solid rgba(255,255,255,0.1);">+ Agregar</span>
                        `}
                    </div>
                </div>`;
            }).join('')}
        </div>
    `;
};

window.selectSphereStat = function(sphereIdx, key, defaultVal) {
    const s = config.shopItems.spheres[sphereIdx];
    if (!s) return;
    if (!s.stats) s.stats = {};
    s.stats[key] = (typeof defaultVal === 'number') ? defaultVal : 0.05;
    closeSphereStatPickerModal();
    refreshSphereStatsBox(sphereIdx);
};

window.selectSphereDynamic = function(type, id, attr) {
    const sphereIdx = window._activeSphereIdx;
    if (sphereIdx === null || !config.shopItems.spheres || !config.shopItems.spheres[sphereIdx]) return;
    const s = config.shopItems.spheres[sphereIdx];
    if (!s.stats) s.stats = {};

    const key = `${type}:${id}:${attr}`;
    s.stats[key] = 0.05;
    closeSphereStatPickerModal();
    refreshSphereStatsBox(sphereIdx);
};

window.submitCustomSphereStat = function(sphereIdx) {
    const s = config.shopItems.spheres[sphereIdx];
    if (!s) return;
    if (!s.stats) s.stats = {};

    const keyInput = document.getElementById('custom-sphere-stat-key');
    const valInput = document.getElementById('custom-sphere-stat-val');

    let key = (keyInput ? keyInput.value : '').trim();
    if (!key) {
        if (keyInput) keyInput.style.borderColor = '#ff4444';
        return;
    }

    const rawVal = parseFloat(valInput ? valInput.value : 0.05) || 0.05;
    s.stats[key] = rawVal;
    closeSphereStatPickerModal();
    refreshSphereStatsBox(sphereIdx);
};

window.updateSphereStatVal = function(sphereIdx, key, newVal, isPct) {
    const s = config.shopItems.spheres[sphereIdx];
    if (!s) return;
    if (!s.stats) s.stats = {};
    const parsed = parseFloat(newVal) || 0;
    s.stats[key] = isPct ? (parsed / 100) : parsed;
};

window.toggleSphereStatType = function(sphereIdx, key) {
    const s = config.shopItems.spheres[sphereIdx];
    if (!s || !s.stats) return;
    if (!s.statsMeta) s.statsMeta = {};
    if (!s.statsMeta[key]) s.statsMeta[key] = {};

    const currentVal = s.stats[key] || 0;
    const isCurrentlyFlat = s.statsMeta[key].flat === true;

    // Invertir flag flat en statsMeta
    s.statsMeta[key].flat = !isCurrentlyFlat;

    // Si pasa a flat (fijo), el valor se multiplica por 100 si era porcentaje
    // Si pasa a pct (%), el valor se divide por 100 si era fijo
    if (!isCurrentlyFlat) {
        // Ahora es FIJO
        s.stats[key] = currentVal * 100;
    } else {
        // Ahora es %
        s.stats[key] = currentVal / 100;
    }

    refreshSphereStatsBox(sphereIdx);
};

window.removeSphereStat = function(sphereIdx, key) {
    const s = config.shopItems.spheres[sphereIdx];
    if (s && s.stats) {
        delete s.stats[key];
        if (s.statsMeta && s.statsMeta[key]) delete s.statsMeta[key];
        refreshSphereStatsBox(sphereIdx);
    }
};

// Retrocompatibilidad con nombres anteriores
window.addSphereStat = function(sphereIdx) {
    openSphereStatPickerModal(sphereIdx);
};
window.updateSphereStatKey = function(sphereIdx, oldKey, newKey) {
    const s = config.shopItems.spheres[sphereIdx];
    if (!s || !s.stats) return;
    if (s.stats[newKey] !== undefined) return;
    const val = s.stats[oldKey];
    delete s.stats[oldKey];
    s.stats[newKey] = val;
    refreshSphereStatsBox(sphereIdx);
};

function ensureBaseShipStructure() {
    if (!config || !Array.isArray(config.shipModels) || config.shipModels.length === 0) return null;
    let base = config.shipModels.find(s => s && s.isBase === true)
        || config.shipModels.find(s => s && Number(s.id) === 1)
        || config.shipModels[0];
    if (!base) return null;

    base.isBase = true;
    delete base.inheritsBase;
    base.slots = { w: 1, s: 1, e: 1, x: 1 };
    if (!base.slotLimits || typeof base.slotLimits !== 'object') {
        base.slotLimits = { maxW: 5, maxS: 5, maxE: 5, maxTotal: 8, respecEnabled: true, respecCostHubs: 50000, respecCostOhcu: 0, respecRefundItems: false };
    }
    base.slotLimits.maxW = Math.max(1, parseInt(base.slotLimits.maxW) || 1);
    base.slotLimits.maxS = Math.max(1, parseInt(base.slotLimits.maxS) || 1);
    base.slotLimits.maxE = Math.max(1, parseInt(base.slotLimits.maxE) || 1);
    base.slotLimits.maxTotal = Math.max(3, parseInt(base.slotLimits.maxTotal) || 3);
    if (base.slotLimits.respecEnabled === undefined) base.slotLimits.respecEnabled = true;
    base.slotLimits.respecCostHubs = Math.max(0, parseInt(base.slotLimits.respecCostHubs) || 0);
    base.slotLimits.respecCostOhcu = Math.max(0, parseInt(base.slotLimits.respecCostOhcu) || 0);
    base.slotLimits.respecRefundItems = base.slotLimits.respecRefundItems === true;
    if (!base.prices || typeof base.prices !== 'object') base.prices = { hubs: 0, ohcu: 0 };

    config.shipModels.forEach(s => {
        if (!s || s === base) return;
        s.isBase = false;
        s.inheritsBase = true;
        delete s.hp;
        delete s.shield;
        delete s.speed;
        delete s.vision;
        delete s.baseDmg;
        delete s.base_damage;
        delete s.slots;
        delete s.slotLimits;
        if (!s.prices || typeof s.prices !== 'object') s.prices = { hubs: 0, ohcu: 0 };
    });
    return base;
}

window.ensureBaseShipStructure = ensureBaseShipStructure;

window.updateShipSlotLimit = function(baseIdx, field, rawVal) {
    const ship = config.shipModels && config.shipModels[baseIdx];
    if (!ship) return;
    if (!ship.slotLimits) ship.slotLimits = { maxW: 5, maxS: 5, maxE: 5, maxTotal: 8 };
    const minVal = (field === 'maxTotal') ? 3 : 1;
    let val = parseInt(rawVal);
    if (isNaN(val) || val < minVal) val = minVal;
    ship.slotLimits[field] = val;

    const inputEl = document.getElementById(`base-slot-${field}`);
    if (inputEl && parseInt(inputEl.value) !== val) inputEl.value = val;

    refreshShipSlotSummary(baseIdx);
};

function refreshShipSlotSummary(baseIdx) {
    const box = document.getElementById(`ship-slot-summary-${baseIdx}`);
    const ship = config.shipModels && config.shipModels[baseIdx];
    if (!box || !ship || !ship.slotLimits) return;
    const { maxW, maxS, maxE, maxTotal } = ship.slotLimits;
    const sumIndividual = maxW + maxS + maxE;
    const craftable = Math.max(0, maxTotal - 3);
    const exceedsNote = maxTotal > sumIndividual
        ? `<div style="color:#fbbf24; margin-top:4px;">⚠️ El máximo total (${maxTotal}) supera la suma de máximos individuales (${sumIndividual}): el tope efectivo real sería ${sumIndividual}.</div>`
        : `<div style="color:#4ade80; margin-top:4px;">✅ Máx. ${craftable} slot(s) extra crafteables (3 base + ${craftable} = ${maxTotal} total), respetando el tope de cada categoría.</div>`;

    box.innerHTML = `
        <div style="display:flex; flex-wrap:wrap; gap:12px; font-size:0.78rem; color:#cbd5e1;">
            <span>🧱 Base fija: <strong style="color:#fff;">3</strong> (1W + 1S + 1E) + <strong style="color:#c084fc;">1 Extra</strong></span>
            <span>🧮 Suma máx. individuales (W+S+E): <strong style="color:#38bdf8;">${sumIndividual}</strong></span>
            <span>🎯 Tope total configurado: <strong style="color:#34d399;">${maxTotal}</strong> (${craftable} crafteables)</span>
        </div>
        ${exceedsNote}
    `;
}

const ADMIN_SHIPS_COLLAPSED_KEY = 'admin_ships_collapsed_v1';

function _getShipsCollapseMap() {
    try {
        const raw = localStorage.getItem(ADMIN_SHIPS_COLLAPSED_KEY);
        if (!raw) return {};
        const parsed = JSON.parse(raw);
        return (parsed && typeof parsed === 'object') ? parsed : {};
    } catch (e) {
        return {};
    }
}

function _saveShipsCollapseMap(map) {
    try {
        localStorage.setItem(ADMIN_SHIPS_COLLAPSED_KEY, JSON.stringify(map || {}));
    } catch (e) {}
}

function _isShipCollapsed(ship) {
    if (!ship) return true;
    const map = _getShipsCollapseMap();
    const key = String(ship.id);
    if (Object.prototype.hasOwnProperty.call(map, key)) {
        return !!map[key];
    }
    // Por defecto: la Nave Básica abierta y las Skins colapsadas
    return !ship.isBase;
}

function _setShipCollapsed(shipId, collapsed) {
    const map = _getShipsCollapseMap();
    map[String(shipId)] = !!collapsed;
    _saveShipsCollapseMap(map);
}

function _getVisibleShipsOrdered() {
    const f = typeof getFilter === 'function' ? getFilter() : '';
    const baseShip = ensureBaseShipStructure();
    if (!baseShip) return [];
    const ordered = [];
    config.shipModels.forEach((ship, idx) => {
        if (ship === baseShip) ordered.unshift({ ship, idx, isBase: true });
        else ordered.push({ ship, idx, isBase: false });
    });
    return ordered.filter(({ ship }) => {
        if (!f) return true;
        return (ship.name || '').toLowerCase().includes(f) || String(ship.id).includes(f);
    });
}

function _updateShipsCollapseSummary() {
    const el = document.getElementById('ships-collapse-summary');
    if (!el) return;
    const visible = _getVisibleShipsOrdered();
    const openCount = visible.filter(({ ship }) => !_isShipCollapsed(ship)).length;
    el.textContent = `${visible.length} nave${visible.length === 1 ? '' : 's'} · ${openCount} abierta${openCount === 1 ? '' : 's'}`;
}

window.toggleShipCard = function(shipId) {
    const ship = (config.shipModels || []).find(s => String(s.id) === String(shipId));
    const nextCollapsed = !_isShipCollapsed(ship || { id: shipId, isBase: false });
    _setShipCollapsed(shipId, nextCollapsed);
    const domId = String(shipId).replace(/[^a-zA-Z0-9_-]/g, '_');
    const chevron = document.getElementById(`ship-chevron-${domId}`);
    const body = document.getElementById(`ship-body-${domId}`);
    const card = document.getElementById(`ship-card-${domId}`);
    if (chevron) chevron.classList.toggle('collapsed', nextCollapsed);
    if (body) body.classList.toggle('collapsed', nextCollapsed);
    if (card) card.style.padding = nextCollapsed ? '0.95rem 1.35rem' : '1.5rem';
    _updateShipsCollapseSummary();
};

window.toggleAllShipCards = function(collapse) {
    const visible = _getVisibleShipsOrdered();
    const map = _getShipsCollapseMap();
    visible.forEach(({ ship }) => {
        map[String(ship.id)] = !!collapse;
    });
    _saveShipsCollapseMap(map);
    renderShips();
};

function renderShips() {
    const grid = document.getElementById('ships-grid'); grid.innerHTML = '';
    grid.style.alignItems = 'start';
    const baseShip = ensureBaseShipStructure();
    if (!baseShip) return;

    const visibleOrdered = _getVisibleShipsOrdered();

    const bar = document.createElement('div');
    bar.style.cssText = 'grid-column:1/-1; display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:8px; margin-bottom:0.25rem;';
    const openCount = visibleOrdered.filter(({ ship }) => !_isShipCollapsed(ship)).length;
    bar.innerHTML = `
        <span id="ships-collapse-summary" style="font-size:0.72rem; color:var(--text-dim); letter-spacing:0.5px;">
            ${visibleOrdered.length} nave${visibleOrdered.length === 1 ? '' : 's'} · ${openCount} abierta${openCount === 1 ? '' : 's'}
        </span>
        <div style="display:flex; gap:8px; align-items:center; flex-wrap:wrap;">
            <button class="btn" style="padding:5px 10px; font-size:0.68rem; background:rgba(6,182,212,0.1); border:1px solid rgba(6,182,212,0.28); color:var(--accent);" onclick="toggleAllShipCards(false)">▼ Expandir todas</button>
            <button class="btn" style="padding:5px 10px; font-size:0.68rem; background:rgba(255,255,255,0.06); border:1px solid rgba(255,255,255,0.16); color:rgba(255,255,255,0.8);" onclick="toggleAllShipCards(true)">▶ Colapsar todas</button>
        </div>
    `;
    grid.appendChild(bar);

    visibleOrdered.forEach(({ ship, idx, isBase }) => {
        const isCollapsed = _isShipCollapsed(ship);
        const domId = String(ship.id).replace(/[^a-zA-Z0-9_-]/g, '_');

        const shipIconWeb = resolveAssetWebUrl(ship.icon || '');
        const previewHtml = shipIconWeb ? `<img src="${shipIconWeb}" style="width:80px; height:80px; object-fit:contain; border-radius:6px; border:1px solid rgba(255,255,255,0.1); background:rgba(0,0,0,0.2);" onerror="this.style.display='none';">` : `<div style="width:80px; height:80px; border:1px dashed rgba(255,255,255,0.15); border-radius:6px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.2); font-size:0.75rem;">Sin Icono</div>`;
        const miniIconHtml = (typeof assetIconHtml === 'function')
            ? assetIconHtml(ship.icon || '', {
                size: 38,
                fallback: '🚀',
                emptyHtml: `<div style="width:38px; height:38px; border:1px dashed rgba(255,255,255,0.16); border-radius:8px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.85); font-size:0.95rem; flex-shrink:0; background:rgba(0,0,0,0.2);">🚀</div>`
            })
            : `<div style="width:38px; height:38px; border:1px dashed rgba(255,255,255,0.16); border-radius:8px; display:flex; align-items:center; justify-content:center;">🚀</div>`;

        const card = document.createElement('div');
        card.className = 'card';
        card.id = `ship-card-${domId}`;
        card.style.position = 'relative';
        card.style.padding = isCollapsed ? '0.95rem 1.35rem' : '1.5rem';
        if (isBase) {
            card.style.gridColumn = '1 / -1';
            card.style.border = '1px solid rgba(0, 210, 255, 0.45)';
            card.style.boxShadow = '0 0 24px rgba(0, 210, 255, 0.08)';
        }

        const accentCol = isBase ? '#38bdf8' : '#c084fc';
        const roleBadge = isBase
            ? `<span style="background:rgba(0,210,255,0.15); color:#38bdf8; border:1px solid rgba(0,210,255,0.35); border-radius:4px; padding:2px 7px; font-size:0.65rem; font-weight:bold;">⭐ NAVE BÁSICA</span>`
            : `<span style="background:rgba(168,85,247,0.14); color:#c084fc; border:1px solid rgba(168,85,247,0.3); border-radius:4px; padding:2px 7px; font-size:0.65rem; font-weight:bold;">🎨 SKIN</span>`;

        const deleteBtnHtml = isBase
            ? `<span style="color:#64748b; font-size:0.68rem; font-style:italic;">Protegida</span>`
            : `<button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:0.75rem; font-weight:bold;" onclick="event.stopPropagation(); removeShip(${idx})">✕ ELIMINAR</button>`;

        const limits = ship.slotLimits || { maxW: 5, maxS: 5, maxE: 5, maxTotal: 8 };
        const headerSubtitle = isBase
            ? `HP ${ship.hp} · ESC ${ship.shield} · VEL ${ship.speed} · Máx. Slots ${limits.maxTotal}`
            : `Hubs: ${(ship.prices && ship.prices.hubs) || 0} · Ohcu: ${(ship.prices && ship.prices.ohcu) || 0}`;

        const statsAndSlotsHtml = isBase ? `
            <h5 style="color:var(--primary); margin:15px 0 5px; font-size:0.75rem; border-bottom:1px solid rgba(0,210,255,0.15); padding-bottom:2px;">📊 ESTADÍSTICAS BASE (HEREDADAS POR TODAS LAS SKINS)</h5>
            <div class="form-grid" style="margin-top: 0.5rem; display:grid;">
                <div class="field"><label>HP Total (pts)</label><input type="number" value="${ship.hp}" onchange="config.shipModels[${idx}].hp = parseInt(this.value) || 0"></div>
                <div class="field"><label>Escudo Total (pts)</label><input type="number" value="${ship.shield}" onchange="config.shipModels[${idx}].shield = parseInt(this.value) || 0"></div>
                <div class="field"><label>Velocidad (px/s)</label><input type="number" value="${ship.speed}" onchange="config.shipModels[${idx}].speed = parseInt(this.value) || 0"></div>
                <div class="field"><label>Rango de Visión (px)</label><input type="number" value="${ship.vision || 1300}" onchange="config.shipModels[${idx}].vision = parseInt(this.value) || 1300"></div>
                <div class="field"><label>Daño Base (sin armas)</label><input type="number" value="${ship.baseDmg !== undefined ? ship.baseDmg : 100}" onchange="config.shipModels[${idx}].baseDmg = parseInt(this.value) || 0"></div>
            </div>

            <h5 style="color:#34d399; margin:18px 0 6px; font-size:0.75rem; border-bottom:1px solid rgba(52,211,153,0.2); padding-bottom:2px;">🧩 LÍMITES DINÁMICOS DE SLOTS (Base fija: 1W + 1S + 1E = 3 | Extras: 1 fijo)</h5>
            <div class="form-grid" style="margin-top: 0.5rem; display:grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap:12px;">
                <div class="field">
                    <label>Máx. Slots Armas (W) [Min 1]</label>
                    <input id="base-slot-maxW" type="number" min="1" value="${limits.maxW}" oninput="updateShipSlotLimit(${idx}, 'maxW', this.value)" onchange="updateShipSlotLimit(${idx}, 'maxW', this.value)">
                </div>
                <div class="field">
                    <label>Máx. Slots Escudos (S) [Min 1]</label>
                    <input id="base-slot-maxS" type="number" min="1" value="${limits.maxS}" oninput="updateShipSlotLimit(${idx}, 'maxS', this.value)" onchange="updateShipSlotLimit(${idx}, 'maxS', this.value)">
                </div>
                <div class="field">
                    <label>Máx. Slots Motores (E) [Min 1]</label>
                    <input id="base-slot-maxE" type="number" min="1" value="${limits.maxE}" oninput="updateShipSlotLimit(${idx}, 'maxE', this.value)" onchange="updateShipSlotLimit(${idx}, 'maxE', this.value)">
                </div>
                <div class="field">
                    <label>Máx. Slots Totales (W+S+E) [Min 3]</label>
                    <input id="base-slot-maxTotal" type="number" min="3" value="${limits.maxTotal}" oninput="updateShipSlotLimit(${idx}, 'maxTotal', this.value)" onchange="updateShipSlotLimit(${idx}, 'maxTotal', this.value)">
                </div>
            </div>
            <div id="ship-slot-summary-${idx}" style="margin-top:10px; padding:10px 12px; border-radius:8px; background:rgba(15,23,42,0.7); border:1px solid rgba(56,189,248,0.18); font-size:0.75rem;"></div>

            <h5 style="color:#a855f7; margin:16px 0 6px; font-size:0.75rem; border-bottom:1px solid rgba(168,85,247,0.22); padding-bottom:2px;">🔄 RECONFIGURACIÓN DE CHASIS (RESPEC DE SLOTS A 1+1+1)</h5>
            <div class="form-grid" style="margin-top: 0.5rem; display:grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap:12px; align-items:end;">
                <div class="field">
                    <label>Permitir Resetear Slots</label>
                    <input type="checkbox" ${limits.respecEnabled !== false ? 'checked' : ''} onchange="config.shipModels[${idx}].slotLimits.respecEnabled = this.checked">
                </div>
                <div class="field">
                    <label>Costo Respec Hubs</label>
                    <input type="number" min="0" value="${limits.respecCostHubs || 0}" onchange="config.shipModels[${idx}].slotLimits.respecCostHubs = Math.max(0, parseInt(this.value) || 0)">
                </div>
                <div class="field">
                    <label>Costo Respec Ohcu</label>
                    <input type="number" min="0" value="${limits.respecCostOhcu || 0}" onchange="config.shipModels[${idx}].slotLimits.respecCostOhcu = Math.max(0, parseInt(this.value) || 0)">
                </div>
                <div class="field">
                    <label title="Si se marca, al resetear devuelve a la mochila los expansores consumidos">Devolver Expansores al Resetear</label>
                    <input type="checkbox" ${limits.respecRefundItems === true ? 'checked' : ''} onchange="config.shipModels[${idx}].slotLimits.respecRefundItems = this.checked">
                </div>
            </div>
        ` : `
            <div style="margin-top:12px; padding:10px 12px; border-radius:8px; background:rgba(168,85,247,0.06); border:1px dashed rgba(168,85,247,0.28); font-size:0.75rem; color:#cbd5e1;">
                📊 <strong>Herencia activa:</strong> HP (${baseShip.hp}), Escudo (${baseShip.shield}), Velocidad (${baseShip.speed}), Visión (${baseShip.vision || 1300}), Daño Base (${baseShip.baseDmg ?? 100}) y slots de <strong>${baseShip.name}</strong>.
            </div>
        `;

        card.innerHTML = `
            <div class="mech-card-header" onclick="toggleShipCard('${domId}')" style="gap:12px; justify-content:space-between; flex-wrap:wrap;">
                <div style="display:flex; align-items:center; gap:10px; min-width:0; flex:1;">
                    <span id="ship-chevron-${domId}" class="mech-card-chevron ${isCollapsed ? 'collapsed' : ''}" style="font-size:0.75rem; color:${accentCol};">▶</span>
                    <div style="flex-shrink:0; display:flex; align-items:center;">${miniIconHtml}</div>
                    <div style="min-width:0; flex:1;">
                        <div style="display:flex; align-items:center; gap:6px; flex-wrap:wrap;">
                            <span style="background:rgba(255,255,255,0.06); color:#888; border:1px solid rgba(255,255,255,0.1); border-radius:4px; padding:1px 5px; font-size:0.68rem; font-family:'JetBrains Mono'; font-weight:bold;">#${ship.id}</span>
                            ${roleBadge}
                            <span id="ship-title-${domId}" style="font-weight:700; font-size:0.95rem; color:#fff; white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">${ship.name}</span>
                        </div>
                        <div id="ship-sub-${domId}" style="font-size:0.68rem; color:${accentCol}; opacity:0.85; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; margin-top:2px;">${headerSubtitle}</div>
                    </div>
                </div>
                <div style="display:flex; gap:12px; align-items:center; flex-shrink:0;">
                    <button style="background:none; border:none; color:${ship.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="event.stopPropagation(); toggleShipVisibility(${idx})">
                        ${ship.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                    </button>
                    ${deleteBtnHtml}
                </div>
            </div>

            <div id="ship-body-${domId}" class="mech-card-body ${isCollapsed ? 'collapsed' : ''}">
                <div style="margin-top:1.1rem; padding-top:1rem; border-top:1px solid rgba(255,255,255,0.06);">
                    <div style="display:flex; gap:15px; align-items:flex-start;">
                        <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
                            ${previewHtml}
                            <button class="btn" style="padding:4px 8px; font-size:0.65rem; background:rgba(0,210,255,0.08); border:1px solid rgba(0,210,255,0.2); color:var(--primary); cursor:pointer; border-radius:4px;" onclick="openAssetPicker(${idx}, 'ship_icon')">🖼️ ICONO</button>
                        </div>
                        <div style="flex-grow:1; display:flex; flex-direction:column; gap:10px;">
                            <div class="field"><label>${isBase ? 'Nombre de la Nave Básica' : 'Nombre de la Skin / Nave'}</label><input type="text" value="${ship.name}" onchange="config.shipModels[${idx}].name = this.value; const t=document.getElementById('ship-title-${domId}'); if(t) t.textContent=this.value;"></div>
                            <div class="field">
                                <label>Ruta Asset 3D (.glb)</label>
                                <div style="display:flex; gap:8px; align-items:center; width:100%;">
                                    <input type="text" value="${ship.assetPath || ''}" placeholder="res://assets/Personajes/3D/Nave..." onchange="config.shipModels[${idx}].assetPath = this.value" style="flex-grow:1; margin:0;">
                                    <button class="btn btn-primary" style="padding:8px 12px; font-size:0.75rem; flex-shrink:0; background:var(--accent); border-color:var(--accent);" onclick="triggerAssetUpload(${idx}, 'ship_glb')">📁 SELECCIONAR GLB</button>
                                </div>
                            </div>
                        </div>
                    </div>

                    <h5 style="color:var(--accent); margin:15px 0 5px; font-size:0.75rem; border-bottom:1px solid rgba(6,182,212,0.15); padding-bottom:2px;">⚙️ ROTACIÓN 3D INICIAL</h5>
                    <div class="form-grid" style="grid-template-columns: 1fr 1fr 1fr; gap:10px; margin-bottom:15px; display:grid;">
                        <div class="field"><label>Rotación X (grados)</label><input type="number" value="${ship.rotX || 0}" onchange="config.shipModels[${idx}].rotX = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Rotación Y (grados)</label><input type="number" value="${ship.rotY || 0}" onchange="config.shipModels[${idx}].rotY = parseFloat(this.value) || 0"></div>
                        <div class="field"><label>Rotación Z (grados)</label><input type="number" value="${ship.rotZ || 0}" onchange="config.shipModels[${idx}].rotZ = parseFloat(this.value) || 0"></div>
                    </div>

                    ${statsAndSlotsHtml}

                    <div class="price-group" style="display:flex; gap:15px; margin-top:1rem;">
                        <div class="field" style="flex:1;"><label>Precio Hubs (qty)</label><input type="number" value="${ship.prices.hubs || 0}" onchange="config.shipModels[${idx}].prices.hubs = parseInt(this.value) || 0; const sub=document.getElementById('ship-sub-${domId}'); if(sub && !${isBase}) sub.textContent='Hubs: '+(config.shipModels[${idx}].prices.hubs||0)+' · Ohcu: '+(config.shipModels[${idx}].prices.ohcu||0);"></div>
                        <div class="field" style="flex:1;"><label>Precio Ohcu (qty)</label><input type="number" value="${ship.prices.ohcu || 0}" onchange="config.shipModels[${idx}].prices.ohcu = parseInt(this.value) || 0; const sub=document.getElementById('ship-sub-${domId}'); if(sub && !${isBase}) sub.textContent='Hubs: '+(config.shipModels[${idx}].prices.hubs||0)+' · Ohcu: '+(config.shipModels[${idx}].prices.ohcu||0);"></div>
                    </div>
                </div>
            </div>
        `;
        grid.appendChild(card);
        if (isBase) refreshShipSlotSummary(idx);
    });
}

window.toggleShipVisibility = function(idx) {
    config.shipModels[idx].hidden = !config.shipModels[idx].hidden;
    renderShips();
};

window.toggleAmmoVisibility = function(type, i) {
    if (!config.shopItems.ammo[type][i]) config.shopItems.ammo[type][i] = {};
    config.shopItems.ammo[type][i].hidden = !config.shopItems.ammo[type][i].hidden;
    renderAmmo();
};

window.toggleWeaponVisibility = function(i) {
    if (!config.shopItems.weapons[i]) config.shopItems.weapons[i] = {};
    config.shopItems.weapons[i].hidden = !config.shopItems.weapons[i].hidden;
    renderWeapons();
};

window.toggleShieldVisibility = function(i) {
    if (!config.shopItems.shields[i]) config.shopItems.shields[i] = {};
    config.shopItems.shields[i].hidden = !config.shopItems.shields[i].hidden;
    renderShields();
};

window.toggleEngineVisibility = function(i) {
    if (!config.shopItems.engines[i]) config.shopItems.engines[i] = {};
    config.shopItems.engines[i].hidden = !config.shopItems.engines[i].hidden;
    renderEngines();
};

window.toggleSphereVisibility = function(i) {
    if (!config.shopItems.spheres[i]) config.shopItems.spheres[i] = {};
    config.shopItems.spheres[i].hidden = !config.shopItems.spheres[i].hidden;
    renderSpheres();
};

window.addNewSphere = function() {
    if (!config.shopItems.spheres) config.shopItems.spheres = [];
    let maxIdx = config.shopItems.spheres.length;
    const sphereColors = ['roja', 'azul', 'verde', 'amarilla'];
    const nextColor = sphereColors[maxIdx % sphereColors.length];
    const colorHexMap = { roja: '#ff4444', azul: '#4488ff', verde: '#44cc44', amarilla: '#ffcc00' };
    const newSphere = {
        id: 'esfera_' + (maxIdx + 1),
        name: 'Esfera Nueva ' + (maxIdx + 1),
        desc: 'Nueva esfera configurable.',
        type: 'sphere',
        icon: '',
        color: colorHexMap[nextColor] || '#ffffff',
        sphereColor: nextColor,
        maxStack: 1,
        soulbound: false,
        prices: { hubs: 5000, ohcu: 25 },
        stats: {}
    };
    config.shopItems.spheres.push(newSphere);
    renderSpheres();
};

function renderSlotExpanders() {
    const grid = document.getElementById('slot-expanders-grid');
    if (!grid) return;
    grid.innerHTML = '';
    const f = getFilter();
    if (!config.shopItems) config.shopItems = {};
    if (!Array.isArray(config.shopItems.slotExpanders)) config.shopItems.slotExpanders = [];

    const slotOptions = [
        { value: 'w', label: '⚔️ Armas (W)', color: '#ff4444' },
        { value: 's', label: '🛡️ Escudos (S)', color: '#00d2ff' },
        { value: 'e', label: '🚀 Motores (E)', color: '#ffcc00' }
    ];

    config.shopItems.slotExpanders.forEach((exp, i) => {
        if (f && !(exp.name || '').toLowerCase().includes(f) && !(exp.id || '').toLowerCase().includes(f)) return;
        const iconWeb = resolveAssetWebUrl(exp.icon || '');
        const iconPreview = iconWeb
            ? `<img src="${iconWeb}" style="width:76px; height:76px; object-fit:contain; border-radius:8px; border:1px solid rgba(255,255,255,0.12); background:rgba(0,0,0,0.3);" onerror="this.style.display='none';">`
            : `<div style="width:76px; height:76px; border:1px dashed rgba(255,255,255,0.15); border-radius:8px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.35); font-size:1.6rem;">🧩</div>`;

        const card = document.createElement('div');
        card.className = 'card';
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px;">
                <div class="card-tag">ID: ${exp.id}</div>
                <div style="display:flex; gap:10px; align-items:center;">
                    <button style="background:none; border:none; color:${exp.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold;" onclick="toggleSlotExpanderVisibility(${i})">
                        ${exp.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                    </button>
                    <button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size:0.75rem; font-weight:bold;" onclick="removeSlotExpander(${i})">
                        ✕ ELIMINAR
                    </button>
                </div>
            </div>

            <div style="display:flex; gap:14px; align-items:flex-start; margin-bottom:0.85rem;">
                <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
                    ${iconPreview}
                    <button class="btn" style="padding:4px 8px; font-size:0.62rem; background:rgba(0,210,255,0.08); border:1px solid rgba(0,210,255,0.25); color:var(--primary); cursor:pointer; border-radius:4px;" onclick="triggerAssetUpload(${i}, 'slot_expander_icon')">🖼️ ICONO</button>
                    ${exp.icon ? `<button class="btn" style="padding:2px 6px; font-size:0.58rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060; cursor:pointer; border-radius:4px;" onclick="config.shopItems.slotExpanders[${i}].icon=''; renderSlotExpanders();">✕ Quitar</button>` : ''}
                </div>
                <div style="flex-grow:1;">
                    <div class="field full"><label>Nombre del Expansor</label><input type="text" value="${exp.name || ''}" onchange="config.shopItems.slotExpanders[${i}].name = this.value"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${exp.desc || ''}" onchange="config.shopItems.slotExpanders[${i}].desc = this.value"></div>
                    <div style="display:flex; gap:10px; margin-top:8px;">
                        <div class="field" style="margin:0; flex:1;">
                            <label>ID Ítem (ej: exp_slot_w)</label>
                            <input type="text" value="${exp.id || ''}" onchange="config.shopItems.slotExpanders[${i}].id = this.value" style="font-family:'JetBrains Mono',monospace;">
                        </div>
                        <div class="field" style="margin:0; flex:1;">
                            <label>Color Borde (Hex)</label>
                            <div style="display:flex; gap:6px; align-items:center;">
                                <input type="color" value="${exp.color || '#34d399'}" onchange="config.shopItems.slotExpanders[${i}].color = this.value" style="width:36px; height:32px; padding:2px; cursor:pointer; border:1px solid rgba(255,255,255,0.15); border-radius:4px; background:transparent;">
                                <input type="text" value="${exp.color || '#34d399'}" onchange="config.shopItems.slotExpanders[${i}].color = this.value" style="flex:1; font-family:'JetBrains Mono',monospace; font-size:0.75rem;">
                            </div>
                        </div>
                    </div>
                </div>
            </div>

            <div style="margin-top:0.5rem; padding:0.7rem; background:rgba(52,211,153,0.06); border:1px solid rgba(52,211,153,0.18); border-radius:6px;">
                <label style="color:#34d399; font-size:0.65rem; font-weight:bold; letter-spacing:1px;">🧩 RANURA QUE DESBLOQUEA (+1)</label>
                <div style="display:flex; gap:8px; margin-top:0.5rem; flex-wrap:wrap;">
                    ${slotOptions.map(opt => `
                        <button type="button" style="padding:5px 12px; font-size:0.72rem; border-radius:6px; cursor:pointer; border:2px solid ${(exp.grantSlot || 'w') === opt.value ? opt.color : 'rgba(255,255,255,0.1)'}; background:${(exp.grantSlot || 'w') === opt.value ? opt.color + '22' : 'rgba(255,255,255,0.03)'}; color:${(exp.grantSlot || 'w') === opt.value ? opt.color : '#888'}; font-weight:${(exp.grantSlot || 'w') === opt.value ? 'bold' : 'normal'}; transition:all 0.2s;" onclick="config.shopItems.slotExpanders[${i}].grantSlot = '${opt.value}'; config.shopItems.slotExpanders[${i}].color = '${opt.color}'; renderSlotExpanders();">
                            ${opt.label}
                        </button>
                    `).join('')}
                </div>
            </div>

            <div class="form-grid" style="margin-top:0.9rem; display:grid; grid-template-columns: repeat(auto-fit, minmax(120px, 1fr)); gap:10px;">
                <div class="field"><label>Max Stack</label><input type="number" min="1" value="${exp.maxStack || 10}" onchange="config.shopItems.slotExpanders[${i}].maxStack = Math.max(1, parseInt(this.value) || 1)"></div>
                <div class="field"><label>Precio Hubs (opcional)</label><input type="number" min="0" value="${exp.prices ? exp.prices.hubs : 0}" onchange="if(!config.shopItems.slotExpanders[${i}].prices) config.shopItems.slotExpanders[${i}].prices={hubs:0,ohcu:0}; config.shopItems.slotExpanders[${i}].prices.hubs = Math.max(0, parseInt(this.value) || 0)"></div>
                <div class="field"><label>Precio Ohcu (opcional)</label><input type="number" min="0" value="${exp.prices ? exp.prices.ohcu : 0}" onchange="if(!config.shopItems.slotExpanders[${i}].prices) config.shopItems.slotExpanders[${i}].prices={hubs:0,ohcu:0}; config.shopItems.slotExpanders[${i}].prices.ohcu = Math.max(0, parseInt(this.value) || 0)"></div>
            </div>

            <div style="display:flex; gap:18px; margin-top:0.85rem; padding-top:0.85rem; border-top:1px solid #333; flex-wrap:wrap;">
                <label style="display:flex; align-items:center; gap:6px; font-size:0.75rem; color:#cbd5e1; cursor:pointer;">
                    <input type="checkbox" ${exp.inShop === true ? 'checked' : ''} onchange="config.shopItems.slotExpanders[${i}].inShop = this.checked">
                    Vender en Tienda NPC
                </label>
                <label style="display:flex; align-items:center; gap:6px; font-size:0.75rem; color:#cbd5e1; cursor:pointer;">
                    <input type="checkbox" ${!exp.soulbound ? 'checked' : ''} onchange="config.shopItems.slotExpanders[${i}].soulbound = !this.checked">
                    Comerciable en Mercado / Trade
                </label>
            </div>
        `;
        grid.appendChild(card);
    });
}
window.renderSlotExpanders = renderSlotExpanders;

window.toggleSlotExpanderVisibility = function(i) {
    if (!config.shopItems.slotExpanders[i]) return;
    config.shopItems.slotExpanders[i].hidden = !config.shopItems.slotExpanders[i].hidden;
    renderSlotExpanders();
};

window.addNewSlotExpander = function() {
    if (!config.shopItems) config.shopItems = {};
    if (!Array.isArray(config.shopItems.slotExpanders)) config.shopItems.slotExpanders = [];
    const n = config.shopItems.slotExpanders.length + 1;
    config.shopItems.slotExpanders.push({
        id: 'exp_slot_custom_' + n,
        name: 'Expansor de Ranura ' + n,
        desc: 'Amplía en +1 la capacidad de ranuras de tu nave.',
        type: 'consumible',
        grantSlot: 'w',
        icon: '',
        color: '#ff4444',
        maxStack: 10,
        inShop: false,
        soulbound: false,
        prices: { hubs: 0, ohcu: 0 }
    });
    renderSlotExpanders();
};

window.removeSlotExpander = function(i) {
    if (!config.shopItems?.slotExpanders?.[i]) return;
    if (confirm(`¿Eliminar el expansor "${config.shopItems.slotExpanders[i].name}"?`)) {
        config.shopItems.slotExpanders.splice(i, 1);
        renderSlotExpanders();
    }
};

window.addNewShip = function() {
    if (!config.shipModels) config.shipModels = [];
    ensureBaseShipStructure();
    let maxId = 0;
    config.shipModels.forEach(s => {
        if (s.id > maxId) maxId = s.id;
    });

    const newShip = {
        id: maxId + 1,
        isBase: false,
        inheritsBase: true,
        name: "Nueva Skin N" + (maxId + 1),
        assetPath: "res://assets/Personajes/3D/Nave" + (maxId + 1) + "/Nave" + (maxId + 1) + ".glb",
        icon: "",
        rotX: 0,
        rotY: 0,
        rotZ: 0,
        prices: {
            hubs: 10000,
            ohcu: 100
        }
    };
    config.shipModels.push(newShip);
    _setShipCollapsed(newShip.id, false);
    renderShips();
};

window.removeNewShip = window.addNewShip;

window.removeShip = function(idx) {
    if (!config.shipModels || !config.shipModels[idx]) return;
    if (config.shipModels[idx].isBase) {
        alert("No podés eliminar la Nave Básica.");
        return;
    }
    if (confirm(`¿Estás seguro de que deseas eliminar la skin "${config.shipModels[idx].name}"?`)) {
        config.shipModels.splice(idx, 1);
        renderShips();
    }
};



window.removeEnemy = function(id) {
    if (confirm(`¿Estás seguro de que deseas eliminar el enemigo #${id} "${config.enemyModels[id]?.name || 'Enemigo ' + id}"?`)) {
        delete config.enemyModels[id];
        renderEnemies();
    }
};

window.addNewThreat = function() {
    // Calcula el siguiente ID correlativo de cada rango para mostrarlo en el modal
    let maxCommon = 0, maxBoss = 100;
    for(let id in (config.enemyModels || {})) {
        if (id.includes('-')) continue;
        const eid = parseInt(id);
        if (isNaN(eid)) continue;
        if (eid >= 101 && eid > maxBoss) maxBoss = eid;
        else if (eid < 100 && eid > maxCommon) maxCommon = eid;
    }
    document.getElementById('threat-common-id').innerText = 'ID ' + (maxCommon + 1);
    document.getElementById('threat-boss-id').innerText = 'ID ' + (maxBoss + 1);
    document.getElementById('threat-add-overlay').style.display = 'flex';
};

window.closeThreatAddModal = function() {
    document.getElementById('threat-add-overlay').style.display = 'none';
};

window.createThreatFromModal = function(kind) {
    closeThreatAddModal();
    if (kind === 'boss') addNewBoss();
    else addNewEnemy();
};

window.addNewEnemy = function() {
    if (!config.enemyModels) config.enemyModels = {};
    let maxId = 0;
    for(let id in config.enemyModels) {
        if (id.includes('-')) continue;
        const eid = parseInt(id);
        if (isNaN(eid) || eid >= 100) continue; // Solo enemigos comunes (ID < 100); los bosses se crean con addNewBoss()
        if (eid > maxId) maxId = eid;
    }
    
    const newId = (maxId + 1).toString();
    config.enemyModels[newId] = {
        id: newId,
        name: `Nuevo Enemigo ${newId}`,
        icon: "",
        assetPath: "res://assets/Enemigos/3D/Enemigo" + newId + "/Enemigo" + newId + ".glb",
        rotX: 0,
        rotY: 90,
        rotZ: 0,
        scale: 2.0,
        movementAI: 'chase',
        hp: 3000,
        shield: 1000,
        speed: 250,
        stopDist: 150,
        startDelay: 0,
        visionRange: 800,
        chaseIdleTimeout: 0,
        leashRange: 0,
        hpRegenPercent: 3,
        shieldRegenPercent: 5,
        regenDelaySec: 5,
        regenIntervalMs: 1000,
        rewardExp: 300,
        rewardHubs: 300,
        rewardOhcu: 3,
        chestDropChance: 0.1,
        rankingPoints: newId,
        aggressive: false,
        chaseUntilDeath: false,
        stopOnOutOfSight: false,
        mechanics: [{ type: "laser", bulletDamage: 10, bulletSpeed: 800, fireRange: 600, fireRate: 1000, startDelay: 0 }],
        movementPhases: [{ type: 'chase', speed: 250, stopDist: 150, startDelay: 0 }],
        defenseMechanics: [],
        lootDrops: []
    };
    renderEnemies();
    selectEnemy(newId);
};

window.addNewBoss = function() {
    if (!config.enemyModels) config.enemyModels = {};
    let maxId = 100;
    for(let id in config.enemyModels) {
        if (id.includes('-')) continue;
        const eid = parseInt(id);
        if (isNaN(eid)) continue;
        if (eid >= 101 && eid > maxId) maxId = eid;
    }
    
    const newId = (maxId + 1).toString();
    const bossNumber = maxId - 100 + 1;
    config.enemyModels[newId] = {
        id: newId,
        name: `Nuevo Boss ${newId}`,
        icon: "",
        assetPath: "res://assets/Enemigos/3D/Bosses/Boss" + bossNumber + "/Boss" + bossNumber + ".glb",
        rotX: 0,
        rotY: 90,
        rotZ: 0,
        scale: 6.0,
        isBoss: true,
        hp: 100000,
        shield: 50000,
        speed: 250,
        stopDist: 150,
        startDelay: 0,
        visionRange: 2000,
        chaseIdleTimeout: 10000,
        leashRange: 2500,
        hpRegenPercent: 25,
        shieldRegenPercent: 30,
        regenDelayMs: 20000,
        regenIntervalMs: 2000,
        rewardExp: 50000,
        rewardHubs: 100000,
        rewardOhcu: 1000,
        chestDropChance: 0.5,
        rankingPoints: parseInt(newId),
        aggressive: true,
        chaseUntilDeath: true,
        stopOnOutOfSight: false,
        mechanics: [{ type: "laser", bulletDamage: 500, bulletSpeed: 900, fireRange: 1200, fireRate: 900, startDelay: 0 }],
        movementPhases: [{ type: 'boss', speed: 250, stopDist: 150, startDelay: 0 }],
        defenseMechanics: [],
        lootDrops: [{ chance: 0.5, itemId: "las1" }, { chance: 0.5, itemId: "sh1" }]
    };
    renderEnemies();
    selectEnemy(newId);
};


// --- VISTA: MODIFICADORES DE EQUIPAMIENTO / MUNICIONES ---
function renderModifiers() {
    const grid = document.getElementById('modifiers-grid');
    if (!grid) return;
    grid.innerHTML = '';
    const f = getFilter();

    if (!config.shopItems) config.shopItems = {};
    if (!config.shopItems.modifiers) config.shopItems.modifiers = [];

    // Header con botón de añadir
    const headerDiv = document.createElement('div');
    headerDiv.style.gridColumn = '1 / -1';
    headerDiv.style.display = 'flex';
    headerDiv.style.justifyContent = 'space-between';
    headerDiv.style.alignItems = 'center';
    headerDiv.style.marginBottom = '1.5rem';
    headerDiv.innerHTML = `
        <div>
            <h3 style="color:var(--primary); margin:0; font-size:1.15rem; letter-spacing:0.05em;">🧪 MODIFICADORES BALÍSTICOS Y DE EQUIPAMIENTO</h3>
            <p style="color:#888; font-size:0.75rem; margin:4px 0 0;">Configura los módulos, cargas elementales y efectos de impacto crafteables/equipables para municiones.</p>
        </div>
        <button class="btn btn-primary" onclick="addNewModifier()" style="padding:6px 14px; font-size:0.78rem;">+ AGREGAR MODIFICADOR</button>
    `;
    grid.appendChild(headerDiv);

    if (config.shopItems.modifiers.length === 0) {
        const emptyDiv = document.createElement('div');
        emptyDiv.style.gridColumn = '1 / -1';
        emptyDiv.style.padding = '3rem';
        emptyDiv.style.textAlign = 'center';
        emptyDiv.style.color = '#777';
        emptyDiv.style.background = 'rgba(255,255,255,0.02)';
        emptyDiv.style.borderRadius = '12px';
        emptyDiv.style.border = '1px dashed rgba(255,255,255,0.1)';
        emptyDiv.innerHTML = `
            <div style="font-size:2.5rem; margin-bottom:0.5rem;">🧪</div>
            <div style="font-size:1rem; font-weight:bold; color:#aaa;">No hay modificadores creados</div>
            <p style="font-size:0.78rem; color:#666; margin:6px 0 1rem;">Crea tu primer modificador balístico para que los jugadores puedan craftearlo o comprarlo.</p>
            <button class="btn btn-primary" onclick="addNewModifier()">+ CREAR MODIFICADOR</button>
        `;
        grid.appendChild(emptyDiv);
        return;
    }

    const effectOptions = [
        { type: 'slow', label: '🐢 Ralentización' },
        { type: 'burn', label: '🔥 Quemadura (Fuego)' },
        { type: 'bleed', label: '🩸 Sangrado' },
        { type: 'stun', label: '⚡ Parálisis (Stun)' },
        { type: 'poison', label: '🤢 Veneno' },
        { type: 'heal', label: '💚 Curación' },
        { type: 'siphon', label: '🧛 Robo de Vida' },
        { type: 'speed_buff', label: '⚡ Aumento de Velocidad' },
        { type: 'silence', label: '🔇 Silencio' },
        { type: 'area', label: '💥 Daño de Área' }
    ];

    config.shopItems.modifiers.forEach((mod, idx) => {
        if (f && !mod.name.toLowerCase().includes(f) && !mod.id.toLowerCase().includes(f)) return;

        const iconWeb = resolveAssetWebUrl(mod.icon || '');
        const iconPreview = iconWeb
            ? `<img src="${iconWeb}" style="width:72px; height:72px; object-fit:contain; border-radius:8px; border:1px solid rgba(255,255,255,0.12); background:rgba(0,0,0,0.3);" onerror="this.style.display='none';">`
            : `<div style="width:72px; height:72px; border:1px dashed rgba(255,255,255,0.15); border-radius:8px; display:flex; align-items:center; justify-content:center; color:rgba(255,255,255,0.2); font-size:0.7rem; text-align:center; padding:4px;">Sin Ícono</div>`;

        const card = document.createElement('div');
        card.className = 'card';
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px;">
                <div class="card-tag" style="border-color:#a855f7; color:#a855f7;">ID: ${mod.id} · TIER ${mod.tier || 1}</div>
                <div style="display:flex; gap:8px; align-items:center;">
                    <button style="background:none; border:none; color:${mod.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold; display:flex; align-items:center; gap:4px;" onclick="toggleModifierVisibility(${idx})">
                        ${mod.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                    </button>
                    <button style="background:none; border:none; color:#ef4444; cursor:pointer; font-size:0.75rem; font-weight:bold;" onclick="removeModifier(${idx})" title="Eliminar modificador">🗑️</button>
                </div>
            </div>
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                <div style="flex-shrink:0; display:flex; flex-direction:column; align-items:center; gap:6px;">
                    ${iconPreview}
                    <button class="btn" style="padding:4px 8px; font-size:0.62rem; background:rgba(168,85,247,0.1); border:1px solid rgba(168,85,247,0.3); color:#c084fc; cursor:pointer; border-radius:4px; white-space:nowrap;" onclick="triggerAssetUpload(${idx}, 'modifier_icon')">🖼️ ICONO</button>
                    ${mod.icon ? `<button class="btn" style="padding:2px 6px; font-size:0.58rem; background:rgba(255,60,60,0.08); border:1px solid rgba(255,60,60,0.2); color:#ff6060; cursor:pointer; border-radius:4px;" onclick="config.shopItems.modifiers[${idx}].icon=''; renderModifiers();">✕ Quitar</button>` : ''}
                </div>
                <div style="flex-grow:1;">
                    <div class="field full"><label>Nombre del Modificador</label><input type="text" value="${mod.name}" onchange="config.shopItems.modifiers[${idx}].name = this.value"></div>
                    <div class="field full" style="margin-top:0.5rem;"><label>Descripción / Lore</label><input type="text" value="${mod.desc || ''}" placeholder="Ej: Carga que aplica ralentización criogénica al impacto." onchange="config.shopItems.modifiers[${idx}].desc = this.value"></div>
                </div>
            </div>

            <div class="form-grid" style="margin-top:1rem;">
                <div class="field">
                    <label>Efecto Balístico</label>
                    <select onchange="config.shopItems.modifiers[${idx}].effectType = this.value; renderModifiers();">
                        ${effectOptions.map(opt => `<option value="${opt.type}" ${(mod.effectType || 'slow') === opt.type ? 'selected' : ''}>${opt.label}</option>`).join('')}
                    </select>
                </div>
                <div class="field">
                    <label>Tier del Efecto</label>
                    <input type="number" min="1" max="10" value="${mod.tier || 1}" onchange="config.shopItems.modifiers[${idx}].tier = parseInt(this.value) || 1">
                </div>
                <div class="field">
                    <label>Duración (ms)</label>
                    <input type="number" value="${mod.duration !== undefined ? mod.duration : 2000}" onchange="config.shopItems.modifiers[${idx}].duration = parseInt(this.value) || 0">
                </div>
                <div class="field">
                    <label>Potencia / Monto (% o DPS)</label>
                    <input type="number" step="1" value="${mod.amount !== undefined ? mod.amount : 30}" onchange="config.shopItems.modifiers[${idx}].amount = parseFloat(this.value) || 0">
                </div>
                <div class="field">
                    <label>Probabilidad de Activación (%)</label>
                    <input type="number" min="1" max="100" value="${mod.chance !== undefined ? mod.chance : 100}" onchange="config.shopItems.modifiers[${idx}].chance = parseInt(this.value) || 100">
                </div>
                <div class="field">
                    <label>Radio de Área (px, si aplica)</label>
                    <input type="number" value="${mod.radius || 0}" onchange="config.shopItems.modifiers[${idx}].radius = parseInt(this.value) || 0">
                </div>
            </div>

            <div class="price-group" style="margin-top:1rem; border-top:1px solid #333; padding-top:1rem;">
                <div class="field"><label>Precio Hubs</label><input type="number" value="${mod.prices ? mod.prices.hubs : 0}" onchange="if(!config.shopItems.modifiers[${idx}].prices) config.shopItems.modifiers[${idx}].prices={}; config.shopItems.modifiers[${idx}].prices.hubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Ohcu</label><input type="number" value="${mod.prices ? mod.prices.ohcu : 0}" onchange="if(!config.shopItems.modifiers[${idx}].prices) config.shopItems.modifiers[${idx}].prices={}; config.shopItems.modifiers[${idx}].prices.ohcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>No Comerciable</label><input type="checkbox" ${mod.soulbound ? 'checked' : ''} onchange="config.shopItems.modifiers[${idx}].soulbound = this.checked"></div>
            </div>

            ${requirementsSectionHtml('req_mod_' + reqSectionIdSanitize(mod.id), `config.shopItems.modifiers[${idx}]`)}
        `;
        grid.appendChild(card);
    });
}

window.toggleModifierVisibility = function(i) {
    if (!config.shopItems.modifiers[i]) return;
    config.shopItems.modifiers[i].hidden = !config.shopItems.modifiers[i].hidden;
    renderModifiers();
};

window.addNewModifier = function() {
    if (!config.shopItems) config.shopItems = {};
    if (!config.shopItems.modifiers) config.shopItems.modifiers = [];
    const count = config.shopItems.modifiers.length + 1;
    const newMod = {
        id: 'mod_' + Math.random().toString(36).substr(2, 6),
        name: 'Nuevo Modificador ' + count,
        desc: 'Modificador balístico equipable para municiones.',
        type: 'modifier',
        effectType: 'slow',
        tier: 1,
        duration: 2000,
        amount: 30,
        chance: 100,
        radius: 0,
        icon: '',
        soulbound: false,
        hidden: false,
        prices: { hubs: 5000, ohcu: 25 },
        requirements: []
    };
    config.shopItems.modifiers.push(newMod);
    renderModifiers();
};

window.removeModifier = function(i) {
    if (!config.shopItems.modifiers[i]) return;
    if (confirm(`¿Eliminar el modificador "${config.shopItems.modifiers[i].name}"?`)) {
        config.shopItems.modifiers.splice(i, 1);
        renderModifiers();
    }
};


function addNewWing() {
    if (!config.shopItems.extras) config.shopItems.extras = [];
    const idx = config.shopItems.extras.length + 1;
    config.shopItems.extras.push({
        id: 'x_t1_custom_' + idx,
        name: 'Alas Nuevas ' + idx,
        tier: 1,
        role: 'utilidad',
        type: 'wings',
        base: 0,
        dmgMod: 0, dmgModType: 'flat',
        hpMod: 0, hpModType: 'flat',
        shieldMod: 0, shieldModType: 'flat',
        speedMod: 0, speedModType: 'flat',
        prices: { hubs: 1500, ohcu: 0 },
        inShop: true,
        rarity: 0,
        icon: '',
        assetPath: 'res://assets/Alas/T1/Alas_T1_Utilidad.glb',
        desc: ''
    });
    renderWings();
}

function toggleWingVisibility(i) {
    if (!config.shopItems.extras || !config.shopItems.extras[i]) return;
    config.shopItems.extras[i].hidden = !config.shopItems.extras[i].hidden;
    renderWings();
}

function renderWings() {
    const grid = document.getElementById('wings-grid');
    if (!grid) return;
    grid.innerHTML = '';
    const f = getFilter();
    const list = (config.shopItems && Array.isArray(config.shopItems.extras)) ? config.shopItems.extras : [];
    list.forEach((w, i) => {
        if (f && !(w.name || '').toLowerCase().includes(f) && !(w.id || '').toLowerCase().includes(f) && !JSON.stringify(w).toLowerCase().includes(f)) return;
        if (!w.prices) w.prices = { hubs: 0, ohcu: 0 };
        const accent = _equipRoleAccent(w.role);
        const card = document.createElement('div'); card.className = 'card';
        card.style.borderTop = `2px solid ${accent}`;
        card.innerHTML = `
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:12px; gap:8px;">
                <div style="display:flex; align-items:center; gap:6px; flex-wrap:wrap;">
                    <div class="card-tag">ID: ${w.id}</div>
                    ${w.inShop === false ? `<span style="font-size:0.62rem; padding:2px 6px; border-radius:4px; background:rgba(148,163,184,0.12); color:#94a3b8; border:1px solid rgba(148,163,184,0.25);">FUERA DE TIENDA</span>` : ''}
                </div>
                <button style="background:none; border:none; color:${w.hidden ? '#ff9f0a' : '#00d2ff'}; cursor:pointer; font-size:0.75rem; font-weight:bold;" onclick="toggleWingVisibility(${i})">
                    ${w.hidden ? '🙈 OCULTO' : '👁️ VISIBLE'}
                </button>
            </div>
            <div style="display:flex; gap:16px; align-items:flex-start; margin-bottom:1rem;">
                ${_buildEquipmentVisualPreview(w, i, 'wing_glb', 'wing_icon', `config.shopItems.extras[${i}].icon=''; renderWings();`)}
                <div style="flex-grow:1; min-width:0;">
                    <div class="field full"><label>Nombre de las Alas</label><input type="text" value="${w.name || ''}" onchange="config.shopItems.extras[${i}].name = this.value"></div>
                    <div style="display:flex; gap:8px;">
                        <div class="field" style="flex:1;"><label>Grado</label><input type="number" min="1" max="5" value="${w.tier || 1}" onchange="config.shopItems.extras[${i}].tier = parseInt(this.value) || 1"></div>
                        <div class="field" style="flex:2;"><label>Rol / Habilidades</label><select onchange="config.shopItems.extras[${i}].role = this.value; renderWings();"><option value="ataque" ${(w.role||'')==='ataque'?'selected':''}>⚔️ Ataque (Rojo)</option><option value="defensa" ${(w.role||'')==='defensa'?'selected':''}>🛡️ Defensa (Azul)</option><option value="curacion" ${(w.role||'')==='curacion'?'selected':''}>💚 Curación (Verde)</option><option value="utilidad" ${(w.role||'utilidad')==='utilidad'?'selected':''}>⚡ Utilidad (Amarillo)</option></select></div>
                    </div>
                    <div class="field full"><label>Modelo 3D (.glb)</label><input type="text" value="${w.assetPath || ''}" placeholder="res://assets/Alas/T1/Alas_T1_Ataque.glb" onchange="config.shopItems.extras[${i}].assetPath = this.value.trim(); renderWings();"></div>
                    <div class="field full"><label>Descripción</label><input type="text" value="${w.desc || ''}" placeholder="Descripción en español..." onchange="config.shopItems.extras[${i}].desc = this.value"></div>
                </div>
            </div>
            <div class="form-grid" style="margin-top:0.5rem;">
                <div class="field full"><label>Mod. Daño</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.dmgMod || 0}" onchange="config.shopItems.extras[${i}].dmgMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.extras[${i}].dmgModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="flat" ${(w.dmgModType||'flat')==='flat'?'selected':''}>FIJO</option><option value="percent" ${w.dmgModType==='percent'?'selected':''}>%</option></select></div></div>
                <div class="field full"><label>Mod. Vida</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.hpMod || 0}" onchange="config.shopItems.extras[${i}].hpMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.extras[${i}].hpModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="flat" ${(w.hpModType||'flat')==='flat'?'selected':''}>FIJO</option><option value="percent" ${w.hpModType==='percent'?'selected':''}>%</option></select></div></div>
                <div class="field full"><label>Mod. Escudo</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.shieldMod || 0}" onchange="config.shopItems.extras[${i}].shieldMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.extras[${i}].shieldModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="flat" ${(w.shieldModType||'flat')==='flat'?'selected':''}>FIJO</option><option value="percent" ${w.shieldModType==='percent'?'selected':''}>%</option></select></div></div>
                <div class="field full"><label>Mod. Velocidad</label><div style="display:flex;gap:6px;align-items:center;"><input type="number" value="${w.speedMod || 0}" onchange="config.shopItems.extras[${i}].speedMod = parseFloat(this.value) || 0" style="flex:1;min-width:80px;"><select onchange="config.shopItems.extras[${i}].speedModType = this.value" style="width:auto;min-width:55px;max-width:65px;font-size:0.65rem;background:#1a1a2e;color:#fff;border:1px solid rgba(255,255,255,0.15);border-radius:4px;padding:2px 4px;"><option value="flat" ${(w.speedModType||'flat')==='flat'?'selected':''}>FIJO</option><option value="percent" ${w.speedModType==='percent'?'selected':''}>%</option></select></div></div>
                <div class="field"><label>Precio Hubs</label><input type="number" value="${w.prices.hubs || 0}" onchange="config.shopItems.extras[${i}].prices.hubs = parseInt(this.value) || 0"></div>
                <div class="field"><label>Precio Ohcu</label><input type="number" value="${w.prices.ohcu || 0}" onchange="config.shopItems.extras[${i}].prices.ohcu = parseInt(this.value) || 0"></div>
                <div class="field"><label>En Tienda</label><input type="checkbox" ${w.inShop !== false ? 'checked' : ''} onchange="config.shopItems.extras[${i}].inShop = this.checked; renderWings();"></div>
                <div class="field"><label>No Comerciable</label><input type="checkbox" ${w.soulbound ? 'checked' : ''} onchange="config.shopItems.extras[${i}].soulbound = this.checked"></div>
            </div>
            ${requirementsSectionHtml('req_wing_' + i, `config.shopItems.extras[${i}]`)}
        `;
        grid.appendChild(card);
    });
}
