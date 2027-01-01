// Herramientas de subida, búsqueda y selector de assets/música (extraído de renderModes.js)

window.triggerAssetUpload = function(idx, type = 'resource') {
    const input = document.createElement('input');
    input.type = 'file';

    // Tipos que NO deben copiar el archivo — solo resuelven la ruta res://
    const resolveOnlyTypes = ['resource', 'resource_glb', 'recipe', 'ship_glb', 'ship_icon', 'housing_glb', 'skill_icon', 'skill_sound', 'basic_style_icon', 'basic_finisher_icon', 'basic_style_sound', 'talent_icon', 'weapon_icon', 'weapon_glb', 'shield_icon', 'shield_glb', 'engine_icon', 'engine_glb', 'wing_icon', 'wing_glb', 'sphere_icon', 'slot_expander_icon', 'ammo_icon', 'ammo_sound', 'enemy_icon', 'enemy_glb', 'mechanic_sound', 'defense_sound', 'movement_sound', 'mechanic_instance_sound'];
    const isResolveOnly = resolveOnlyTypes.includes(type);

    if (type.endsWith('_glb')) {
        input.accept = '.glb';
    } else if (type.includes('sound')) {
        input.accept = '.ogg,.wav,.mp3,audio/*';
    } else {
        input.accept = 'image/*';
    }

    input.onchange = async (e) => {
        const file = e.target.files[0];
        if (!file) return;

        const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';

        // ── MODO RESOLVE-ONLY: Solo buscar el archivo en el proyecto, sin copiarlo ──
        if (isResolveOnly) {
            try {
                const response = await fetch(`${activeURL}/api/find-asset?fileName=${encodeURIComponent(file.name)}`, { headers: window.getAdminAuthHeaders() });
                const result = await response.json();

                if (result.success && result.path) {
                    if (type === 'resource') {
                        config.shopItems.resources[idx].icon = result.path;
                    } else if (type === 'resource_glb') {
                        if (!config.shopItems.resources[idx]) config.shopItems.resources[idx] = {};
                        config.shopItems.resources[idx].assetPath = result.path;
                    } else if (type === 'recipe') {
                        config.craftingRecipes[idx].icon = result.path;
                    } else if (type === 'ship_icon') {
                        config.shipModels[idx].icon = result.path;
                    } else if (type === 'ship_glb') {
                        config.shipModels[idx].assetPath = result.path;
                    } else if (type === 'enemy_icon') {
                        config.enemyModels[idx].icon = result.path;
                    } else if (type === 'enemy_glb') {
                        config.enemyModels[idx].assetPath = result.path;
                    } else if (type === 'housing_glb') {
                        config.housingConfig.placeableItems[idx].model = result.path;
                    } else if (type === 'skill_icon') {
                        // idx = skill name (key in skillsData)
                        if (!config.skillsData[idx]) config.skillsData[idx] = {};
                        config.skillsData[idx].icon = result.path;
                    } else if (type === 'weapon_icon') {
                        config.shopItems.weapons[idx].icon = result.path;
                    } else if (type === 'weapon_glb') {
                        config.shopItems.weapons[idx].assetPath = result.path;
                    } else if (type === 'shield_icon') {
                        config.shopItems.shields[idx].icon = result.path;
                    } else if (type === 'shield_glb') {
                        config.shopItems.shields[idx].assetPath = result.path;
                    } else if (type === 'engine_icon') {
                        config.shopItems.engines[idx].icon = result.path;
                    } else if (type === 'engine_glb') {
                        config.shopItems.engines[idx].assetPath = result.path;
                    } else if (type === 'wing_icon') {
                        if (config.shopItems.extras && config.shopItems.extras[idx]) config.shopItems.extras[idx].icon = result.path;
                    } else if (type === 'wing_glb') {
                        if (config.shopItems.extras && config.shopItems.extras[idx]) config.shopItems.extras[idx].assetPath = result.path;
                    } else if (type === 'sphere_icon') { if (config.shopItems.spheres && config.shopItems.spheres[idx]) config.shopItems.spheres[idx].icon = result.path; } else if (type === 'slot_expander_icon') { if (config.shopItems.slotExpanders && config.shopItems.slotExpanders[idx]) config.shopItems.slotExpanders[idx].icon = result.path;
                    } else if (type === 'ammo_icon') {
                        if (!config.shopItems.ammo_icons) config.shopItems.ammo_icons = {};
                        config.shopItems.ammo_icons[idx] = result.path;
                    } else if (type === 'talent_icon') {
                        config.talentsConfig.talents[idx].icon = result.path;
                    } else if (type === 'skill_sound') {
                        if (!config.skillsData[idx]) config.skillsData[idx] = {};
                        config.skillsData[idx].sound = result.path;
                    } else if (type === 'basic_style_icon') {
                        if (config.basicAttacksConfig?.styles?.[idx]) config.basicAttacksConfig.styles[idx].iconPath = result.path;
                    } else if (type === 'basic_finisher_icon') {
                        if (config.basicAttacksConfig?.styles?.[idx]) config.basicAttacksConfig.styles[idx].finisherIconPath = result.path;
                    } else if (type === 'basic_style_sound') {
                        if (config.basicAttacksConfig?.styles?.[idx]) config.basicAttacksConfig.styles[idx].sound = result.path;
                    } else if (type === 'mechanic_sound') {
                        if (config.mechanicsLib && config.mechanicsLib[idx]) config.mechanicsLib[idx].sound = result.path;
                    } else if (type === 'defense_sound') {
                        if (config.defenseLib && config.defenseLib[idx]) config.defenseLib[idx].sound = result.path;
                    } else if (type === 'movement_sound') {
                        if (config.movementLib && config.movementLib[idx]) config.movementLib[idx].sound = result.path;
                    } else if (type === 'ammo_sound') {
                        // idx format "type_idx" e.g. "laser_0"
                        const parts = idx.split('_');
                        const aType = parts[0];
                        const aIdx = parseInt(parts.slice(1).join('_')) || 0;
                        if (config.shopItems?.ammo?.[aType]?.[aIdx]) config.shopItems.ammo[aType][aIdx].sound = result.path;
                    } else if (type === 'mechanic_instance_sound') {
                        // idx format "enemyId_listName_idx" e.g. "1_mechanics_0"
                        const segs = idx.split('_');
                        const mIdx = parseInt(segs.pop());
                        const listName = segs.pop();
                        const enemyId = segs.join('_');
                        if (config.enemyModels[enemyId] && config.enemyModels[enemyId][listName] && config.enemyModels[enemyId][listName][mIdx]) {
                            config.enemyModels[enemyId][listName][mIdx].sound = result.path;
                        }
                    }
                    if (type === 'ship_icon' || type === 'ship_glb') {
                        renderShips();
                    } else if (type === 'enemy_icon' || type === 'enemy_glb') {
                        renderEnemies();
                        renderEnemyDetail();
                    } else if (type === 'housing_glb') {
                        renderHousing();
                    } else if (type === 'weapon_icon' || type === 'weapon_glb') {
                        renderWeapons();
                    } else if (type === 'shield_icon' || type === 'shield_glb') {
                        renderShields();
                    } else if (type === 'engine_icon' || type === 'engine_glb') {
                        renderEngines();
                    } else if (type === 'wing_icon' || type === 'wing_glb') {
                        if (typeof renderWings === 'function') renderWings();
                    } else if (type === 'sphere_icon') { renderSpheres(); } else if (type === 'slot_expander_icon') { if (typeof renderSlotExpanders === 'function') renderSlotExpanders();
                    } else if (type === 'ammo_icon') {
                        renderAmmo();
                    } else if (type === 'ammo_sound') {
                        renderAmmo();
                    } else if (type === 'skill_icon') {
                        renderSkills();
                    } else if (type === 'skill_sound') {
                        renderSkills();
                    } else if (type === 'basic_style_icon' || type === 'basic_finisher_icon' || type === 'basic_style_sound') {
                        renderSkills();
                    } else if (type === 'mechanic_sound' || type === 'defense_sound' || type === 'movement_sound') {
                        renderMechanicsLib();
                    } else if (type === 'mechanic_instance_sound') {
                        renderEnemyDetail();
                    } else if (type === 'talent_icon') {
                        renderTalentCreator();
                    } else if (type === 'resource' || type === 'resource_glb' || type === 'recipe') {
                        renderCrafting();
                    }
                } else {
                    alert('❌ ' + (result.error || 'No se pudo encontrar el archivo en los assets del proyecto.\n\nAsegurate de que el archivo ya esté copiado dentro de la carpeta descon/assets antes de seleccionarlo.'));
                }
            } catch (err) {
                console.error(err);
                alert('Error al conectar con el servidor local para resolver la ruta del asset.');
            }
            return; // No continuar con el flujo de upload
        }

        // ── MODO UPLOAD: Leer el archivo y copiarlo al servidor (crafteo / recursos) ──
        // v712: Normalizar la imagen a máx 1024px antes de subirla (compatibilidad AdminDash + juego)
        const normalizedFile = await normalizeImageForUpload(file, 1024);
        const reader = new FileReader();
        reader.onload = async () => {
            const base64Data = reader.result.split(',')[1];
            
            try {
                const response = await fetch(`${activeURL}/api/upload-asset`, {
                    method: 'POST',
                    headers: window.getAdminAuthHeaders({
                        'Content-Type': 'application/json'
                    }),
                    body: JSON.stringify({
                        fileName: file.name,
                        fileData: base64Data
                    })
                });
                
                const result = await response.json();
                if (result.success && result.path) {
                    if (type === 'resource') {
                        config.shopItems.resources[idx].icon = result.path;
                    } else if (type === 'recipe') {
                        config.craftingRecipes[idx].icon = result.path;
                    }
                    
                    // Solicitar la lista de assets actualizada mediante socket
                    const activeSocket = (activeEnv === 'cloud') ? socketCloud : socketLocal;
                    if (activeSocket && activeSocket.connected) {
                        activeSocket.emit('getAssetFiles');
                    }
                    
                    alert('Asset importado con éxito!');
                    renderCrafting();
                } else {
                    alert('Error al importar el asset: ' + (result.error || 'Desconocido'));
                }
            } catch (err) {
                console.error(err);
                alert('Error al conectar con el servidor para subir el archivo.');
            }
        };
        reader.readAsDataURL(normalizedFile);
    };
    input.click();
};

// v712: Redimensiona una imagen a máx N px (preservando proporción) usando canvas.
// Devuelve un File normalizado (PNG si tenía transparencia, JPEG en caso contrario).
async function normalizeImageForUpload(file, maxDim) {
    if (!file || (file.type !== 'image/png' && file.type !== 'image/jpeg' && file.type !== 'image/webp')) return file;
    try {
        const url = URL.createObjectURL(file);
        const img = new Image();
        await new Promise((resolve, reject) => {
            img.onload = resolve;
            img.onerror = reject;
            img.src = url;
        });
        URL.revokeObjectURL(url);

        const w = img.naturalWidth || img.width;
        const h = img.naturalHeight || img.height;
        if (!w || !h) return file;
        if (Math.max(w, h) <= maxDim) return file;

        const scale = maxDim / Math.max(w, h);
        const nw = Math.max(1, Math.round(w * scale));
        const nh = Math.max(1, Math.round(h * scale));

        const canvas = document.createElement('canvas');
        canvas.width = nw;
        canvas.height = nh;
        const ctx = canvas.getContext('2d');
        ctx.imageSmoothingEnabled = true;
        ctx.imageSmoothingQuality = 'high';
        ctx.drawImage(img, 0, 0, nw, nh);

        const mime = (file.type === 'image/jpeg') ? 'image/jpeg' : 'image/png';
        const blob = await new Promise(resolve => canvas.toBlob(resolve, mime, 0.92));
        if (!blob) return file;
        const baseName = file.name.replace(/\.(png|jpe?g|webp)$/i, '');
        const newName = baseName + (mime === 'image/jpeg' ? '.jpg' : '.png');
        return new File([blob], newName, { type: mime });
    } catch (e) {
        console.warn('[NORMALIZE] No se pudo normalizar, se sube original:', e);
        return file;
    }
}

// ─── ASSET PICKER ───────────────────────────────────────────────────────────
window._assetPickerState = { idx: 0, type: 'resource' };

window.openAssetPicker = function(idx, type) {
    window.triggerAssetUpload(idx, type);
};

window.closeAssetPicker = function() {
    const overlay = document.getElementById('asset-picker-overlay');
    if (overlay) overlay.style.display = 'none';
};

// Seleccionar GLB para un objeto del mundo (chest, door, tower, wall) sin copiar el archivo
window.triggerMapObjAssetPick = async function(mapId, objIdx) {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.glb,.png,.jpg,.webp';
    input.onchange = async (e) => {
        const file = e.target.files[0];
        if (!file) return;
        const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';
        try {
            const response = await fetch(`${activeURL}/api/find-asset?fileName=${encodeURIComponent(file.name)}`, { headers: window.getAdminAuthHeaders() });
            const result = await response.json();
            if (result.success && result.path) {
                config.mapsConfig[mapId].objects[objIdx].assetPath = result.path;
                renderMapDetail();
            } else {
                alert('❌ ' + (result.error || 'Archivo no encontrado en los assets del proyecto.\n\nAsegurate de que el archivo ya esté dentro de la carpeta descon/assets.'));
            }
        } catch (err) {
            console.error(err);
            alert('Error al conectar con el servidor local.');
        }
    };
    input.click();
};

// Seleccionar asset (glb/imagen) para un NODO DE RECURSO de una zona
// field: 'assetPath' (modelo3D) | 'icon' (foto/miniatura)
window.triggerMapResourceAssetPick = async function(mapId, resIdx, field = 'assetPath') {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.glb,.png,.jpg,.webp';
    input.onchange = async (e) => {
        const file = e.target.files[0];
        if (!file) return;
        const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';
        try {
            const response = await fetch(`${activeURL}/api/find-asset?fileName=${encodeURIComponent(file.name)}`, { headers: window.getAdminAuthHeaders() });
            const result = await response.json();
            if (result.success && result.path) {
                const res = config.mapsConfig[mapId] && config.mapsConfig[mapId].resources
                    ? config.mapsConfig[mapId].resources[resIdx] : null;
                if (res) {
                    res[field] = result.path;
                    renderMapDetail();
                }
            } else {
                alert('❌ ' + (result.error || 'Archivo no encontrado en los assets del proyecto.\n\nAsegurate de que el archivo ya esté dentro de la carpeta descon/assets.'));
            }
        } catch (err) {
            console.error(err);
            alert('Error al conectar con el servidor local.');
        }
    };
    input.click();
};

// Seleccionar un asset y escribir su ruta en un input (usado por los modales de Cartografía)
window.pickAssetPathToInput = async function(inputId) {
    const target = document.getElementById(inputId);
    if (!target) return;
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.glb,.png,.jpg,.webp';
    input.onchange = async (e) => {
        const file = e.target.files[0];
        if (!file) return;
        const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';
        try {
            const response = await fetch(`${activeURL}/api/find-asset?fileName=${encodeURIComponent(file.name)}`, { headers: window.getAdminAuthHeaders() });
            const result = await response.json();
            if (result.success && result.path) {
                target.value = result.path;
            } else {
                alert('❌ ' + (result.error || 'Archivo no encontrado en los assets del proyecto.\n\nAsegurate de que el archivo ya esté dentro de la carpeta descon/assets.'));
            }
        } catch (err) {
            console.error(err);
            alert('Error al conectar con el servidor local.');
        }
    };
    input.click();
};

// ─── MÚSICA DE LA ZONA (Cartografía) ──────────────────────────────────────────
// Seleccionar el archivo de audio de un mapa (debe existir dentro de descon/assets)
window.pickMapMusic = function(mapId) {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.wav,.ogg,.mp3,.flac,audio/*';
    input.onchange = async (e) => {
        const file = e.target.files[0];
        if (!file) return;
        const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';
        try {
            const response = await fetch(`${activeURL}/api/find-asset?fileName=${encodeURIComponent(file.name)}`, { headers: window.getAdminAuthHeaders() });
            const result = await response.json();
            if (result.success && result.path) {
                const m = config.mapsConfig[mapId];
                if (!m.music) m.music = { enabled: false, path: '', volumePercent: 60 };
                m.music.path = result.path;
                renderMapDetail();
            } else {
                alert('❌ ' + (result.error || 'Archivo no encontrado en los assets del proyecto.\n\nAsegurate de que el archivo esté dentro de descon/Sonido/ (ej: descon/Sonido/musica/).'));
            }
        } catch (err) {
            console.error(err);
            alert('Error al conectar con el servidor local.');
        }
    };
    input.click();
};

window.removeMapMusic = function(mapId) {
    const m = config.mapsConfig[mapId];
    if (!m) return;
    if (m.music) m.music.path = '';
    renderMapDetail();
};

window.toggleMapMusic = function(mapId, enabled) {
    const m = config.mapsConfig[mapId];
    if (!m) return;
    if (!m.music) m.music = { enabled: false, path: '', volumePercent: 60 };
    m.music.enabled = enabled;
    renderMapDetail();
};

window.setMapMusicVolume = function(mapId, value) {
    const m = config.mapsConfig[mapId];
    if (!m) return;
    if (!m.music) m.music = { enabled: false, path: '', volumePercent: 60 };
    let v = Math.max(0, Math.min(100, parseInt(value) || 0));
    m.music.volumePercent = v;
    const label = document.getElementById('map-music-vol-label');
    if (label) label.innerText = v + '%';
    const inp = document.getElementById('map-music-vol-input-' + mapId);
    if (inp) inp.value = v;
    const slider = document.getElementById('map-music-vol-slider-' + mapId);
    if (slider) slider.value = v;
};

// Confirm selection from asset picker
window.confirmAssetPicker = function() {
    const select = document.getElementById('asset-picker-select');
    if (!select) return;
    const chosen = select.value;
    if (chosen) {
        selectAssetFromPicker(chosen);
    }
};

window.filterAssetPicker = function() {
    const activeURL = SERVER_URLS[activeEnv] || 'http://127.0.0.1:3333';
    const select = document.getElementById('asset-picker-select');
    const countEl = document.getElementById('asset-picker-count');
    if (!select) return;

    const query = (document.getElementById('asset-picker-search')?.value || '').toLowerCase();
    const folderFilter = (document.getElementById('asset-picker-folder')?.value || '').toLowerCase();
    const allFiles = window.allAssetFiles || [];

    const filtered = allFiles.filter(p => {
        const lower = p.toLowerCase();
        const folderMatch = !folderFilter || lower.includes('/' + folderFilter + '/');
        const searchMatch = !query || lower.includes(query);
        return folderMatch && searchMatch;
    });

    if (countEl) countEl.textContent = `${filtered.length} asset${filtered.length !== 1 ? 's' : ''}`;

    // Clear previous options
    select.innerHTML = '';
    if (filtered.length === 0) {
        const opt = document.createElement('option');
        opt.textContent = 'No se encontraron assets';
        opt.disabled = true;
        select.appendChild(opt);
        return;
    }

    filtered.forEach(p => {
        const opt = document.createElement('option');
        opt.value = p;
        const filename = p.split('/').pop();
        opt.textContent = filename;
        select.appendChild(opt);
    });

};

window.selectAssetFromPicker = function(path) {
    const { idx, type } = window._assetPickerState;
    if (type === 'resource') {
        config.shopItems.resources[idx].icon = path;
    } else if (type === 'recipe') {
        config.craftingRecipes[idx].icon = path;
    }
    closeAssetPicker();
    renderCrafting();
};

// ─── CATÁLOGO MAESTRO DE ÍTEMS (para el buscador de recompensas) ─────────────
