// AdminDash/js/renderers/renderModes.js
function renderModes() {
    if (!config.gameModes) {
        config.gameModes = {
            hunting: { enabled: true, targets: [], rewardMult: 1.2 },
            extraction: { enabled: true, zones: [], difficulty: 1 },
            arenas: { enabled: true, maps: [], minPlayers: 2 }
        };
    }
    if (!config.gameModes.altar_defense) {
        config.gameModes.altar_defense = {
            enabled: true,
            maxPlayers: 4,
            altarHp: 10000,
            altarShield: 5000,
            maps: [],
            altarPos: { x: 5000, y: 5000 },
            spawnPoints: [],
            spawners: [],
            waves: [],
            width: 10000,
            height: 10000
        };
    }

    const content = document.getElementById('modes-content');
    if (!content) return;

    if (currentModeTab === 'hunting') {
        content.innerHTML = `
            <div class="card" style="grid-column: span 2;">
                <h3 style="color:var(--accent); margin-bottom: 0.5rem;">🔫 MODO CACERÍA</h3>
                <p style="opacity:0.7; margin-bottom:1.5rem;">Configuración de eventos de eliminación de objetivos prioritarios.</p>
                <div class="form-grid">
                    <div class="field">
                        <label>Estado del Modo</label>
                        <select onchange="config.gameModes.hunting.enabled = this.value === 'true'">
                            <option value="true" ${config.gameModes.hunting.enabled ? 'selected' : ''}>Activo</option>
                            <option value="false" ${!config.gameModes.hunting.enabled ? 'selected' : ''}>Inactivo</option>
                        </select>
                    </div>
                    <div class="field">
                        <label>Multiplicador de Recompensa</label>
                        <input type="number" step="0.1" value="${config.gameModes.hunting.rewardMult}" 
                               onchange="config.gameModes.hunting.rewardMult = parseFloat(this.value)">
                    </div>
                </div>
            </div>
            <div class="card">
                <h4 style="color:var(--primary); margin-bottom: 1rem;">🎯 OBJETIVOS PRIORITARIOS</h4>
                <p style="font-size:0.8rem; opacity:0.6;">Lista de IDs de enemigos que activan el bono de cacería.</p>
                <input type="text" placeholder="Ej: 101, 102, 103" value="${config.gameModes.hunting.targets.join(', ')}"
                       onchange="config.gameModes.hunting.targets = this.value.split(',').map(v => v.trim())"
                       style="margin-top:10px;">
            </div>
        `;
    } else if (currentModeTab === 'extraction') {
        if (!config.gameModes.extraction.minPlayers) config.gameModes.extraction.minPlayers = 2;
        if (!config.gameModes.extraction.startCountdown) config.gameModes.extraction.startCountdown = 30000;
        if (!config.gameModes.extraction.maxPlayers) config.gameModes.extraction.maxPlayers = 21;
        if (!config.gameModes.extraction.countdownTime) config.gameModes.extraction.countdownTime = 600000;
        if (!config.gameModes.extraction.extractRadius) config.gameModes.extraction.extractRadius = 150;
        if (!config.gameModes.extraction.spawnLockTime) config.gameModes.extraction.spawnLockTime = 10000;
        if (!config.gameModes.extraction.maps) config.gameModes.extraction.maps = [10];
        if (!config.gameModes.extraction.spawners) config.gameModes.extraction.spawners = [];
        if (!config.gameModes.extraction.spawnPoints) config.gameModes.extraction.spawnPoints = [];
        if (!config.gameModes.extraction.mechanics) config.gameModes.extraction.mechanics = [];
        config.gameModes.extraction.mechanics = config.gameModes.extraction.mechanics.filter(Boolean);
        if (!config.gameModes.extraction.extractPoints) {
            config.gameModes.extraction.extractPoints = [
                { x: 1500, y: 1500, label: "Punto Alfa" },
                { x: 8500, y: 1500, label: "Punto Beta" }
            ];
        }

        content.innerHTML = `
            <div style="grid-column: 1 / -1; display:flex; flex-direction:column; gap:20px; width:100%; padding-bottom:40px;">
                
                <!-- NIVEL 1: REGLAS Y MAPAS -->
                <div style="display:grid; grid-template-columns: 1fr 1fr; gap:20px;">
                    <!-- REGLAS MAESTRAS -->
                    <div class="card" style="margin:0;">
                        <h3 style="color:var(--primary); margin-bottom: 0.5rem;">📦 MODO EXTRACCIÓN (REGLAS MAESTRAS)</h3>
                        <p style="opacity:0.7; margin-bottom:1.5rem;">Configuración del emparejador y tiempos globales.</p>
                        <div class="form-grid" style="grid-template-columns: repeat(4, 1fr);">
                            <div class="field"><label>Estado</label>
                                <select onchange="config.gameModes.extraction.enabled = this.value === 'true'">
                                    <option value="true" ${config.gameModes.extraction.enabled ? 'selected' : ''}>ACTIVO</option>
                                    <option value="false" ${!config.gameModes.extraction.enabled ? 'selected' : ''}>DESACTIVADO</option>
                                </select>
                            </div>
                            <div class="field"><label>Mín. Pilotos</label><input type="number" value="${config.gameModes.extraction.minPlayers}" onchange="config.gameModes.extraction.minPlayers = parseInt(this.value)"></div>
                            <div class="field"><label>Máx. Pilotos</label><input type="number" value="${config.gameModes.extraction.maxPlayers}" onchange="config.gameModes.extraction.maxPlayers = parseInt(this.value)"></div>
                            <div class="field"><label>Inicio (ms)</label><input type="number" step="1000" value="${config.gameModes.extraction.startCountdown}" onchange="config.gameModes.extraction.startCountdown = parseInt(this.value)"></div>
                            <div class="field"><label>Extracción (ms)</label><input type="number" step="1000" value="${config.gameModes.extraction.countdownTime}" onchange="config.gameModes.extraction.countdownTime = parseInt(this.value)"></div>
                            <div class="field"><label>Bloqueo Spawn (ms)</label><input type="number" step="1000" value="${config.gameModes.extraction.spawnLockTime}" onchange="config.gameModes.extraction.spawnLockTime = parseInt(this.value)" style="color:var(--accent); font-weight:bold;"></div>
                            <div class="field"><label>Radio Ext. (px)</label><input type="number" value="${config.gameModes.extraction.extractRadius}" onchange="config.gameModes.extraction.extractRadius = parseInt(this.value)"></div>
                        </div>
                    </div>

                    <!-- MAPAS HABILITADOS -->
                    <div class="card" style="margin:0;">
                        <h3 style="color:var(--primary); margin-bottom: 0.5rem;">🗺️ MAPAS PARA EXTRACCIÓN</h3>
                        <p style="opacity:0.6; margin-bottom:1.5rem;">Selecciona los mapas donde el modo estará activo.</p>
                        <div style="display:flex; gap:10px; margin-bottom:15px;">
                            <select id="add-ext-map-select" style="font-size:0.8rem; flex:1;">
                                <option value="" disabled selected hidden>🔍 Seleccionar mapa...</option>
                                ${Object.keys(config.mapsConfig).map(id => `<option value="${id}">${config.mapsConfig[id].name}</option>`).join('')}
                            </select>
                            <button class="btn btn-primary" style="padding:4px 15px; font-size:0.7rem;" onclick="addExtractionMap()">+ AÑADIR MAPA</button>
                        </div>
                        <div style="display:flex; flex-wrap:wrap; gap:8px; max-height:100px; overflow-y:auto;">
                            ${config.gameModes.extraction.maps.map((mapId, idx) => `
                                <div style="background:rgba(255,255,255,0.05); padding:6px 12px; border-radius:20px; border:1px solid rgba(255,255,255,0.1); display:flex; align-items:center; gap:10px; font-size:0.75rem;">
                                    <span>${config.mapsConfig[mapId]?.name || 'ID '+mapId}</span>
                                    <button onclick="config.gameModes.extraction.maps.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                </div>
                            `).join('')}
                        </div>
                    </div>
                </div>

                <!-- NIVEL 2: 4 COLUMNAS -->
                <div style="display:grid; grid-template-columns: repeat(4, 1fr); gap:20px;">
                    <!-- SPAWN POINTS (PLAYERS) -->
                    <div class="card" style="margin:0; border-top: 3px solid var(--accent);">
                        <h4 style="color:var(--accent); margin-bottom:1rem;">📍 SPAWN DE JUGADORES</h4>
                        <div style="display:flex; flex-direction:column; gap:8px; max-height:300px; overflow-y:auto; padding-right:5px;">
                            ${(config.gameModes.extraction.spawnPoints || []).map((p, idx) => `
                                <div id="card-spawn-${idx}" onclick="highlightCard('spawn', ${idx})" style="background:rgba(6,182,212,0.05); border:1px solid rgba(6,182,212,0.2); border-radius:8px; padding:10px; transition: all 0.3s ease; cursor:pointer;">
                                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                                        <input type="text" value="${p.label || 'Punto #'+(idx+1)}" onchange="config.gameModes.extraction.spawnPoints[${idx}].label = this.value" style="background:none; border:none; color:var(--accent); font-weight:bold; font-size:0.7rem; width:70%;">
                                        <button onclick="config.gameModes.extraction.spawnPoints.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                    </div>
                                    <div style="display:grid; grid-template-columns: 1fr 1fr; gap:5px;">
                                        <div class="field"><label>X</label><input type="number" id="spw-x-${idx}" value="${p.x}" onchange="config.gameModes.extraction.spawnPoints[${idx}].x = parseInt(this.value)"></div>
                                        <div class="field"><label>Y</label><input type="number" id="spw-y-${idx}" value="${p.y}" onchange="config.gameModes.extraction.spawnPoints[${idx}].y = parseInt(this.value)"></div>
                                    </div>
                                    <div class="field" style="margin-top:5px;"><label>Radio Burbuja</label><input type="number" value="${p.radius}" onchange="config.gameModes.extraction.spawnPoints[${idx}].radius = parseInt(this.value)"></div>
                                </div>
                            `).join('')}
                        </div>
                    </div>

                    <!-- PUNTOS DE ESCAPE -->
                    <div class="card" style="margin:0;">
                        <h4 style="color:var(--primary); margin-bottom:1rem;">🛰️ PUNTOS DE ESCAPE</h4>
                        <div style="display:flex; flex-direction:column; gap:8px; max-height:300px; overflow-y:auto; padding-right:5px;">
                            ${config.gameModes.extraction.extractPoints.map((p, idx) => `
                                <div id="card-extract-${idx}" onclick="highlightCard('extract', ${idx})" style="background:rgba(0,210,255,0.05); border:1px solid rgba(0,210,255,0.2); border-radius:8px; padding:10px; transition: all 0.3s ease; cursor:pointer; overflow: visible;">
                                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                                        <input type="text" value="${p.label}" onchange="config.gameModes.extraction.extractPoints[${idx}].label = this.value" style="background:none; border:none; color:var(--primary); font-weight:bold; font-size:0.75rem; width:70%;">
                                        <button onclick="config.gameModes.extraction.extractPoints.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                    </div>
                                    <div style="display:grid; grid-template-columns: 1fr 1fr; gap:5px; margin-bottom:8px;">
                                        <div class="field"><label>Coord X (px)</label><input type="number" id="ep-x-${idx}" value="${p.x}" onchange="config.gameModes.extraction.extractPoints[${idx}].x = parseInt(this.value)"></div>
                                        <div class="field"><label>Coord Y (px)</label><input type="number" id="ep-y-${idx}" value="${p.y}" onchange="config.gameModes.extraction.extractPoints[${idx}].y = parseInt(this.value)"></div>
                                    </div>
                                    <div class="field" style="margin-bottom:8px; overflow: visible; width: 100%;">
                                        <label>Mapa de Destino</label>
                                        ${renderSearchableMapSelect(p.targetZone || "1", (newId) => {
                                            config.gameModes.extraction.extractPoints[idx].targetZone = newId;
                                        }, 'var(--primary)', `ext-map-${idx}`)}
                                    </div>
                                    <div class="field">
                                        <label>Radio de Proximidad (px)</label>
                                        <input type="number" value="${p.proximityRadius || 300}" onchange="config.gameModes.extraction.extractPoints[${idx}].proximityRadius = parseInt(this.value)">
                                    </div>
                                </div>
                            `).join('')}
                        </div>
                    </div>

                    <!-- AMENAZAS -->
                    <div class="card" style="margin:0;">
                        <h4 style="color:var(--danger); margin-bottom:1rem;">👾 AMENAZAS DESPLEGADAS</h4>
                        <div style="display:flex; flex-direction:column; gap:10px; max-height:300px; overflow-y:auto; padding-right:5px;">
                            ${config.gameModes.extraction.spawners.map((s, idx) => `
                                <div id="card-spawner-${idx}" onclick="highlightCard('spawner', ${idx})" style="background:rgba(255,49,49,0.05); border:1px solid rgba(255,49,49,0.2); border-radius:8px; padding:10px; overflow: visible; transition: all 0.3s ease; cursor:pointer;">
                                    <div style="display:flex; flex-direction:column; gap:8px; margin-bottom:8px; overflow: visible;">
                                        <div style="display:flex; justify-content:space-between; align-items:center;">
                                            <input type="text" value="${s.label || 'Zona '+ (idx+1)}" onchange="config.gameModes.extraction.spawners[${idx}].label = this.value; renderModes();" style="background:none; border:none; color:var(--danger); font-weight:bold; font-size:0.75rem; width:85%;">
                                            <button onclick="config.gameModes.extraction.spawners.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                        </div>
                                        <div style="overflow: visible; width: 100%;">
                                            ${renderSearchableEnemySelect(s.enemyId, (newId) => {
                                                config.gameModes.extraction.spawners[idx].enemyId = newId;
                                                renderModes();
                                            }, 'var(--danger)', `ext-spawn-${idx}`)}
                                        </div>
                                    </div>
                                    <div style="display:grid; grid-template-columns: 1fr 1fr; gap:5px;">
                                        <div class="field"><label>Cant.</label><input type="number" value="${s.count}" onchange="config.gameModes.extraction.spawners[${idx}].count = parseInt(this.value)"></div>
                                        <div class="field"><label>Radio</label><input type="number" value="${s.radius}" onchange="config.gameModes.extraction.spawners[${idx}].radius = parseInt(this.value)"></div>
                                        <div class="field"><label>Coord X</label><input type="number" id="sp-x-${idx}" value="${s.x}" onchange="config.gameModes.extraction.spawners[${idx}].x = parseInt(this.value)"></div>
                                        <div class="field"><label>Coord Y</label><input type="number" id="sp-y-${idx}" value="${s.y}" onchange="config.gameModes.extraction.spawners[${idx}].y = parseInt(this.value)"></div>
                                    </div>
                                </div>
                            `).join('')}
                        </div>
                    </div>

                    <!-- MECÁNICAS -->
                    <div class="card" style="margin:0;">
                        <h4 style="color:var(--accent); margin-bottom:1rem;">🌍 MECÁNICAS</h4>
                        <p style="opacity:0.6; font-size:0.7rem; margin-bottom:1rem;">Efectos de ambiente de tu librería.</p>
                        <div style="display:flex; gap:10px; margin-bottom:15px;">
                            <select id="add-ext-mech-select" style="font-size:0.7rem; flex:1;">
                                ${Object.keys(AMBIENCE_LIB).map(type => `<option value="${type}">${AMBIENCE_LIB[type].icon || '🌍'} ${AMBIENCE_LIB[type].label}</option>`).join('')}
                            </select>
                            <button class="btn btn-primary" style="padding:4px 10px; font-size:0.6rem;" onclick="addExtractionMechanic()">+ ACTIVAR</button>
                        </div>
                        <div style="display:flex; flex-direction:column; gap:8px;">
                            ${(config.gameModes.extraction.mechanics || []).map((m, idx) => `
                                <div style="background:rgba(6,182,212,0.1); border:1px solid var(--accent); padding:10px; border-radius:8px; display:flex; justify-content:space-between; align-items:center;">
                                    <span style="color:var(--accent); font-weight:bold; font-size:0.7rem;">${AMBIENCE_LIB[m]?.icon || ''} ${(AMBIENCE_LIB[m]?.label || m).toUpperCase()}</span>
                                    <button onclick="config.gameModes.extraction.mechanics.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                </div>
                            `).join('')}
                        </div>
                    </div>
                </div>

                <!-- NIVEL 3: RADAR GLOBAL -->
                <div class="card" style="margin:0;">
                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:1.5rem;">
                        <div style="display:flex; align-items:center; gap:20px;">
                            <h4 style="color:var(--primary); margin:0;">🛰️ RADAR DE POSICIONAMIENTO GLOBAL</h4>
                            <div style="display:flex; align-items:center; gap:10px; background:rgba(255,255,255,0.03); padding:4px 12px; border-radius:8px; border:1px solid rgba(255,255,255,0.05);">
                                <label style="font-size:0.65rem; color:var(--accent); font-weight:bold; letter-spacing:1px; margin:0;">DIMENSIONES MUNDO (PX):</label>
                                <div style="display:flex; align-items:center; gap:5px;">
                                    <span style="font-size:0.65rem; opacity:0.6;">W:</span>
                                    <input type="number" value="${config.gameModes.extraction.width || 10000}" 
                                           onchange="config.gameModes.extraction.width = parseInt(this.value); renderModes();" 
                                           style="width:70px; background:rgba(0,0,0,0.3); border:1px solid #333; color:white; font-size:0.75rem; text-align:center; padding:2px; border-radius:4px; font-weight:bold; font-family:'JetBrains Mono',monospace;">
                                </div>
                                <div style="display:flex; align-items:center; gap:5px; margin-left:10px;">
                                    <span style="font-size:0.65rem; opacity:0.6;">H:</span>
                                    <input type="number" value="${config.gameModes.extraction.height || 10000}" 
                                           onchange="config.gameModes.extraction.height = parseInt(this.value); renderModes();" 
                                           style="width:70px; background:rgba(0,0,0,0.3); border:1px solid #333; color:white; font-size:0.75rem; text-align:center; padding:2px; border-radius:4px; font-weight:bold; font-family:'JetBrains Mono',monospace;">
                                </div>
                            </div>
                        </div>
                        <div style="display:flex; gap:10px;">
                            <button id="btn-radar-spawn" class="btn ${radarMode === 'spawn' ? 'btn-primary' : 'btn-secondary'}" style="padding: 5px 20px; font-size:0.75rem;" onclick="setRadarMode('spawn')">MODO SPAWN</button>
                            <button id="btn-radar-spawner" class="btn ${radarMode === 'spawner' ? 'btn-primary' : 'btn-secondary'}" style="padding: 5px 20px; font-size:0.75rem;" onclick="setRadarMode('spawner')">MODO AMENAZA</button>
                            <button id="btn-radar-extract" class="btn ${radarMode === 'extract' ? 'btn-primary' : 'btn-secondary'}" style="padding: 5px 20px; font-size:0.75rem;" onclick="setRadarMode('extract')">MODO ESCAPE</button>
                        </div>
                    </div>
                    
                    <div style="display:flex; flex-wrap:wrap; justify-content:center; gap:30px; width:100%;">
                        <div id="radar-container" style="position:relative; width:600px; height:600px; background:#000; border:2px solid var(--primary); border-radius:10px; overflow:hidden; cursor:crosshair; box-shadow: 0 0 20px rgba(0, 210, 255, 0.15);">
                            <canvas id="radar-canvas" width="600" height="600" style="width: 100%; height: 100%; display: block;"></canvas>
                        </div>
                        
                        <div style="flex:1; min-width:350px; display:flex; flex-direction:column; gap:15px; background:rgba(255,255,255,0.02); padding:25px; border-radius:10px; overflow: visible;">
                            <label style="color:var(--accent); font-size:0.85rem; margin-bottom:15px; display:block; border-bottom:1px solid rgba(255,255,255,0.1); padding-bottom:10px; font-weight:bold; overflow: visible;">🛠️ HERRAMIENTA DE DESPLIEGUE</label>
                            <div style="display:grid; grid-template-columns: 1fr 1fr; gap:15px;">
                                <div class="field"><label>Coord X</label><input type="number" id="radar-x" value="0"></div>
                                <div class="field"><label>Coord Y</label><input type="number" id="radar-y" value="0"></div>
                            </div>
                            <div id="radar-spawn-opts" style="display:${radarMode === 'spawn' ? 'block' : 'none'}">
                                <div class="field" style="margin-top:10px;"><label>Nombre</label><input type="text" id="radar-spawn-label" value="Punto Spawn"></div>
                                <div class="field" style="margin-top:5px;"><label>Radio Burbuja</label><input type="number" id="radar-spawn-radius" value="500"></div>
                            </div>
                            <div id="radar-spawner-opts" style="display:${radarMode === 'spawner' ? 'block' : 'none'}; overflow: visible;">
                                <div class="field" style="margin-top:10px;"><label>Nombre Zona</label><input type="text" id="radar-spawner-label" value="Zona de Amenaza"></div>
                                <div class="field" style="margin-top:10px; overflow: visible;">
                                    <label>Enemigo</label>
                                    <input type="hidden" id="spawner-enemy-select" value="${config.gameModes.extraction.spawners[0]?.enemyId || '1'}">
                                    ${renderSearchableEnemySelect(config.gameModes.extraction.spawners[0]?.enemyId || '1', (newId) => {
                                        document.getElementById('spawner-enemy-select').value = newId;
                                    }, 'var(--accent)', 'radar-spawn-select')}
                                </div>
                                <div class="field" style="margin-top:10px;"><label>Cantidad</label><input type="number" id="radar-count" value="10"></div>
                                <div class="field" style="margin-top:10px;"><label>Radio</label><input type="number" id="radar-radius" value="500"></div>
                            </div>
                            <div id="radar-extract-opts" style="display:${radarMode === 'extract' ? 'block' : 'none'}">
                                <div class="field" style="margin-top:10px;"><label>Etiqueta</label><input type="text" id="radar-label" value="Punto Nuevo"></div>
                            </div>
                            <button class="btn btn-primary" style="width:100%; margin-top:20px; padding:15px; font-weight:bold;" onclick="addFromRadar()">FIJAR EN EL MAPA</button>
                        </div>
                    </div>
                </div>
            </div>
        `;
        setTimeout(initRadar, 100);
    } else if (currentModeTab === 'altar_defense') {
        const ad = config.gameModes.altar_defense;
        if (!ad.maxPlayers) ad.maxPlayers = 4;
        if (!ad.minPlayers) ad.minPlayers = 2;
        if (!ad.altarHp) ad.altarHp = 10000;
        if (!ad.altarShield) ad.altarShield = 5000;
        if (!ad.partyAcceptTimeout) ad.partyAcceptTimeout = 10000;
        if (ad.waveInterval === undefined) ad.waveInterval = 30000;
        if (ad.spawnLockTime === undefined) ad.spawnLockTime = 10000;
        if (ad.matchDuration === undefined) ad.matchDuration = 600000;
        if (ad.loseLootOnDeath === undefined) ad.loseLootOnDeath = true;
        if (!ad.maps) ad.maps = [];
        // v770.4: altarPos y exitPortals ahora se manejan exclusivamente desde el Editor 3D (mapsConfig.objects), no desde AdminDash
        if (!ad.spawnPoints) ad.spawnPoints = [];
        if (!ad.spawners) ad.spawners = [];
        if (!ad.waves) ad.waves = [];

        content.innerHTML = `
            <div style="grid-column: 1 / -1; display:flex; flex-direction:column; gap:20px; width:100%; padding-bottom:40px;">
                
                <!-- NIVEL 1: REGLAS Y MAPAS -->
                <div style="display:grid; grid-template-columns: 1.2fr 0.8fr; gap:20px;">
                    <!-- REGLAS MAESTRAS -->
                    <div class="card" style="margin:0;">
                        <h3 style="color:var(--primary); margin-bottom: 0.5rem;">🛡️ DEFENSA DEL ALTAR (REGLAS MAESTRAS)</h3>
                        <p style="opacity:0.7; margin-bottom:1.5rem;">Configura las reglas básicas y temporizadores del modo de juego.</p>
                        <div class="form-grid" style="grid-template-columns: repeat(5, 1fr); gap: 15px;">
                            <div class="field"><label>Estado</label>
                                <select onchange="config.gameModes.altar_defense.enabled = this.value === 'true'">
                                    <option value="true" ${ad.enabled ? 'selected' : ''}>ACTIVO</option>
                                    <option value="false" ${!ad.enabled ? 'selected' : ''}>DESACTIVADO</option>
                                </select>
                            </div>
                            <div class="field"><label>Mín. Pilotos Party</label><input type="number" value="${ad.minPlayers}" onchange="config.gameModes.altar_defense.minPlayers = parseInt(this.value)"></div>
                            <div class="field"><label>Máx. Pilotos Party</label><input type="number" value="${ad.maxPlayers}" onchange="config.gameModes.altar_defense.maxPlayers = parseInt(this.value)"></div>
                            <div class="field"><label>Vida del Altar</label><input type="number" value="${ad.altarHp}" onchange="config.gameModes.altar_defense.altarHp = parseInt(this.value)"></div>
                            <div class="field"><label>Escudo del Altar</label><input type="number" value="${ad.altarShield}" onchange="config.gameModes.altar_defense.altarShield = parseInt(this.value)"></div>
                            
                            <div class="field"><label>Tiempo Aceptar (ms)</label><input type="number" step="1000" value="${ad.partyAcceptTimeout}" onchange="config.gameModes.altar_defense.partyAcceptTimeout = parseInt(this.value)"></div>
                            <div class="field"><label>Intervalo Oleadas (ms)</label><input type="number" step="1000" value="${ad.waveInterval}" onchange="config.gameModes.altar_defense.waveInterval = parseInt(this.value)"></div>
                            <div class="field"><label>Bloqueo de Spawn (ms)</label><input type="number" step="1000" value="${ad.spawnLockTime}" onchange="config.gameModes.altar_defense.spawnLockTime = parseInt(this.value)"></div>
                            <div class="field"><label>Duración Partida (ms)</label><input type="number" step="5000" value="${ad.matchDuration}" onchange="config.gameModes.altar_defense.matchDuration = parseInt(this.value)"></div>
                            <div></div> <!-- Celda vacía para completar la fila de 5 -->
                            
                            <div class="field" style="grid-column: span 5; display: flex; align-items: center; gap: 15px; background: rgba(255,255,255,0.02); padding: 10px 15px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.05); margin-top: 5px;">
                                <label style="margin: 0; cursor: pointer; display: flex; align-items: center; gap: 10px; font-weight: bold; color: var(--text);">
                                    <input type="checkbox" ${ad.loseLootOnDeath ? 'checked' : ''} onchange="config.gameModes.altar_defense.loseLootOnDeath = this.checked" style="width: 18px; height: 18px; cursor: pointer;">
                                    💀 Perder Loot al morir (Modo Hardcore)
                                </label>
                                <span style="font-size: 0.75rem; opacity: 0.6; flex: 1;">Si está desactivado, los jugadores mantendrán su loot temporal al morir o fallar (ideal para aprender las mecánicas).</span>
                            </div>
                        </div>
                    </div>

                    <!-- MAPAS HABILITADOS -->
                    <div class="card" style="margin:0;">
                        <h3 style="color:var(--primary); margin-bottom: 0.5rem;">🗺️ MAPAS PARA DEFENSA DEL ALTAR</h3>
                        <p style="opacity:0.6; margin-bottom:1.5rem;">Selecciona los mapas donde se habilitará esta mecánica.</p>
                        <div style="display:flex; gap:10px; margin-bottom:15px;">
                            <select id="add-ad-map-select" style="font-size:0.8rem; flex:1;">
                                <option value="" disabled selected hidden>🔍 Seleccionar mapa...</option>
                                ${Object.keys(config.mapsConfig).map(id => `<option value="${id}">${config.mapsConfig[id].name}</option>`).join('')}
                            </select>
                            <button class="btn btn-primary" style="padding:4px 15px; font-size:0.7rem;" onclick="addAltarDefenseMap()">+ AÑADIR MAPA</button>
                        </div>
                        <div style="display:flex; flex-wrap:wrap; gap:8px; max-height:140px; overflow-y:auto;">
                            ${ad.maps.map((mapId, idx) => `
                                <div style="background:rgba(255,255,255,0.05); padding:6px 12px; border-radius:20px; border:1px solid rgba(255,255,255,0.1); display:flex; align-items:center; gap:10px; font-size:0.75rem;">
                                    <span>${config.mapsConfig[mapId]?.name || 'ID '+mapId}</span>
                                    <button onclick="config.gameModes.altar_defense.maps.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                </div>
                            `).join('')}
                        </div>
                    </div>
                </div>

                <!-- NIVEL 2: CONFIGURACIÓN DE POSICIONAMIENTOS -->
                <!-- v770.4: ALTAR y PUERTAS ahora se editan solo en Editor 3D (mapsConfig.objects), no aquí -->
                <div style="display:grid; grid-template-columns: repeat(2, 1fr); gap:20px;">
                    <!-- SPAWN POINTS (PLAYERS) -->
                    <div class="card" style="margin:0; border-top: 3px solid var(--accent);">
                        <h4 style="color:var(--accent); margin-bottom:1rem;">📍 SPAWN DE JUGADORES</h4>
                        <p style="opacity:0.5; font-size:0.7rem; margin-bottom:10px;">Editables aquí. Para Altar/Puertas usa el Editor 3D.</p>
                        <div style="display:flex; flex-direction:column; gap:8px; max-height:280px; overflow-y:auto; padding-right:5px;">
                            ${(ad.spawnPoints || []).map((p, idx) => `
                                <div id="card-ad-spawn-${idx}" onclick="highlightCard('ad-spawn', ${idx})" style="background:rgba(6,182,212,0.05); border:1px solid rgba(6,182,212,0.2); border-radius:8px; padding:10px; transition: all 0.3s ease; cursor:pointer;">
                                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                                        <input type="text" value="${p.label || 'Punto #'+(idx+1)}" onchange="config.gameModes.altar_defense.spawnPoints[${idx}].label = this.value" style="background:none; border:none; color:var(--accent); font-weight:bold; font-size:0.7rem; width:70%;">
                                        <button onclick="config.gameModes.altar_defense.spawnPoints.splice(${idx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer;">✕</button>
                                    </div>
                                    <div style="display:grid; grid-template-columns: 1fr 1fr; gap:5px;">
                                        <div class="field"><label>X</label><input type="number" id="ad-spw-x-${idx}" value="${p.x}" onchange="config.gameModes.altar_defense.spawnPoints[${idx}].x = parseInt(this.value)"></div>
                                        <div class="field"><label>Y</label><input type="number" id="ad-spw-y-${idx}" value="${p.y}" onchange="config.gameModes.altar_defense.spawnPoints[${idx}].y = parseInt(this.value)"></div>
                                    </div>
                                    <div class="field" style="margin-top:5px;"><label>Radio Burbuja</label><input type="number" value="${p.radius || 200}" onchange="config.gameModes.altar_defense.spawnPoints[${idx}].radius = parseInt(this.value)"></div>
                                </div>
                            `).join('')}
                        </div>
                    </div>

                    <!-- AMENAZAS / ENEMIGOS - v770.12: Gestionado exclusivamente via Editor 3D Puerta3 -->
                    <div class="card" style="margin:0; border-top: 3px solid var(--danger); opacity:0.95;">
                        <h4 style="color:var(--danger); margin-bottom:0.5rem;">👾 SPAWNERS DE ENEMIGOS (PUERTA3)</h4>
                        <p style="font-size:0.7rem; opacity:0.7; margin-bottom:10px; line-height:1.4;">Gestionado <b>exclusivamente</b> desde <code>res://Mapas/editor_3d/MapEditor3D_Evento_2_Defensa_Altar.tscn</code> → objetos tipo <b>spawner</b> con <code>res://assets/Puertas/3D/Puerta3/3D/Puerta3.glb</code><br>Coloca puertas <b>Puerta3</b> donde quieras que aparezcan enemigos, edita <code>enemyId / count / radius</code> en el inspector y pulsa <b>Save to Server</b>.</p>
                        <div style="background:rgba(255,49,49,0.08); border:1px solid rgba(255,49,49,0.2); border-radius:8px; padding:10px; font-size:0.7rem;">
                            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:6px;">
                                <span>Spawners detectados (gameModes): <b>${(ad.spawners||[]).length}</b></span>
                                <span style="opacity:0.6; font-size:0.65rem;">(sincronizado desde Editor 3D)</span>
                            </div>
                            ${(ad.spawners||[]).length === 0 ? `<div style="opacity:0.5; font-style:italic;">Sin spawners. Abre el Editor 3D, añade objetos tipo spawner y guarda.</div>` : (ad.spawners||[]).map((s, idx) => `
                                <div style="display:flex; justify-content:space-between; align-items:center; padding:4px 0; border-bottom:1px solid rgba(255,255,255,0.05);">
                                    <span style="max-width:140px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap;">[${idx}] ${s.label || 'Spawner'} — ${s.enemyId || '1'} x${s.count||0}</span>
                                    <span style="opacity:0.7;">(${s.x},${s.y}) r:${s.radius}</span>
                                </div>
                            `).join('')}
                        </div>
                        <div style="margin-top:8px; font-size:0.65rem; opacity:0.5;">Edición deshabilitada aquí. Usa el Editor 3D para mover/editar.</div>
                    </div>
                </div>

                <!-- NIVEL 3: CONFIGURACIÓN DE OLEADAS (WAVES) -->
                <div class="card" style="margin:0; border-top: 3px solid var(--accent);">
                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:1.5rem;">
                        <h4 style="color:var(--accent); margin:0;">🌊 CONFIGURACIÓN DE OLEADAS (WAVES)</h4>
                        <button class="btn btn-primary" style="padding: 5px 20px; font-size:0.75rem;" onclick="addAltarDefenseWave()">+ AÑADIR OLEADA</button>
                    </div>
                    <div style="display:flex; flex-direction:column; gap:20px; max-height:500px; overflow-y:auto; padding-right:5px;">
                        ${ad.waves.map((w, idx) => {
                            const isCollapsed = window.collapsedWaves && window.collapsedWaves[idx];
                            return `
                            <div class="card" style="background:rgba(255,255,255,0.02); border:1px solid rgba(255,255,255,0.05); border-radius:10px; padding:15px; margin:0; position:relative; overflow: visible;">
                                <div style="display:flex; justify-content:space-between; align-items:center; cursor:pointer;" onclick="toggleWaveCollapse(${idx})">
                                    <div style="display:flex; align-items:center; gap:10px; width:80%;">
                                        <span style="font-size:0.8rem; color:var(--text-dim);">${isCollapsed ? '▶' : '▼'}</span>
                                        <input type="text" value="${w.name || 'Oleada ' + (idx + 1)}" onchange="config.gameModes.altar_defense.waves[${idx}].name = this.value; event.stopPropagation();" onclick="event.stopPropagation();" style="background:none; border:none; color:var(--primary); font-weight:bold; font-size:0.95rem; width:80%;">
                                    </div>
                                    <div style="display:flex; align-items:center; gap:10px;">
                                        <button onclick="config.gameModes.altar_defense.waves.splice(${idx},1); renderModes(); event.stopPropagation();" style="background:none; border:none; color:var(--danger); cursor:pointer; font-size:1.1rem;">✕</button>
                                    </div>
                                </div>
                                
                                <div style="display: ${isCollapsed ? 'none' : 'flex'}; flex-direction:column; gap:15px; margin-top:15px; overflow: visible;">
                                    <div style="display:grid; grid-template-columns: 1fr; gap:10px;">
                                        <div class="field">
                                            <label>Delay de Inicio de Oleada (ms)</label>
                                            <input type="number" step="1000" value="${w.delayMs || 5000}" onchange="config.gameModes.altar_defense.waves[${idx}].delayMs = parseInt(this.value)">
                                        </div>
                                    </div>
                                    
                                    <!-- FASES DENTRO DE LA OLEADA -->
                                    <div style="border-top: 1px solid rgba(255,255,255,0.05); padding-top:10px;">
                                        <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:10px;">
                                            <h5 style="color:var(--text); margin:0; font-size:0.85rem;">Fases de la Oleada</h5>
                                            <button class="btn btn-secondary" style="padding: 2px 10px; font-size:0.65rem;" onclick="addAltarDefensePhase(${idx})">+ AÑADIR FASE</button>
                                        </div>
                                        <div style="display:flex; flex-direction:column; gap:12px;">
                                            ${(w.phases || []).map((ph, phIdx) => {
                                                if (!ph.spawnerDistribution) {
                                                    ph.spawnerDistribution = {};
                                                }
                                                // Calcular cantidad total sumando la distribución
                                                let totalCount = 0;
                                                for (let key in ph.spawnerDistribution) {
                                                    totalCount += ph.spawnerDistribution[key] || 0;
                                                }
                                                ph.count = totalCount;

                                                return `
                                                <div style="background:rgba(255,255,255,0.01); border:1px solid rgba(255,255,255,0.03); border-radius:8px; padding:12px; position:relative; overflow: visible;">
                                                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                                                        <input type="text" value="${ph.name || 'Fase ' + (phIdx + 1)}" onchange="config.gameModes.altar_defense.waves[${idx}].phases[${phIdx}].name = this.value" style="background:none; border:none; color:var(--accent); font-weight:bold; font-size:0.8rem; width:70%;">
                                                        <button onclick="config.gameModes.altar_defense.waves[${idx}].phases.splice(${phIdx},1); renderModes();" style="background:none; border:none; color:var(--danger); cursor:pointer; font-size:0.9rem;">✕</button>
                                                    </div>
                                                    
                                                    <div style="display:flex; flex-direction:column; gap:10px; overflow: visible;">
                                                        <div style="overflow: visible; width: 100%;">
                                                            <label style="font-size:0.7rem; color:var(--text-dim); display:block; margin-bottom:4px;">Enemigo a Spawnear</label>
                                                            ${renderSearchableEnemySelect(ph.enemyId || '', (newId) => {
                                                                config.gameModes.altar_defense.waves[idx].phases[phIdx].enemyId = newId;
                                                            }, 'var(--accent)', `ad-wave-${idx}-phase-${phIdx}`)}
                                                        </div>
                                                        
                                                        <div style="display:grid; grid-template-columns: ${ph.spawnType === 'staggered' ? '1fr 1fr 1fr' : '1fr 1fr'}; gap:10px;">
                                                            <div class="field">
                                                                <label>Tipo Spawn</label>
                                                                <select onchange="config.gameModes.altar_defense.waves[${idx}].phases[${phIdx}].spawnType = this.value; renderModes();">
                                                                    <option value="together" ${ph.spawnType === 'together' ? 'selected' : ''}>Todos juntos</option>
                                                                    <option value="staggered" ${ph.spawnType === 'staggered' ? 'selected' : ''}>Escalonados</option>
                                                                </select>
                                                            </div>
                                                            <div class="field">
                                                                <label>Delay Inicio Fase (ms)</label>
                                                                <input type="number" step="100" value="${ph.startDelayMs || 0}" onchange="config.gameModes.altar_defense.waves[${idx}].phases[${phIdx}].startDelayMs = parseInt(this.value)">
                                                            </div>
                                                            ${ph.spawnType === 'staggered' ? `
                                                            <div class="field">
                                                                <label>Delay Escalonamiento (ms)</label>
                                                                <input type="number" step="100" value="${ph.staggerDelayMs || 500}" onchange="config.gameModes.altar_defense.waves[${idx}].phases[${phIdx}].staggerDelayMs = parseInt(this.value)">
                                                            </div>
                                                            ` : ''}
                                                        </div>

                                                        <!-- DISTRIBUCIÓN DE SPAWNERS -->
                                                        <div style="background:rgba(0,0,0,0.2); padding:8px; border-radius:6px; border:1px solid rgba(255,255,255,0.03);">
                                                            <label style="font-size:0.7rem; color:var(--accent); font-weight:bold; display:block; margin-bottom:6px;">Distribución de Enemigos por Spawner</label>
                                                            <div style="display:flex; flex-direction:column; gap:6px;">
                                                                <!-- Random Pool -->
                                                                <div style="display:flex; justify-content:space-between; align-items:center;">
                                                                    <span style="font-size:0.7rem; opacity:0.8;">Random (Cualquier zona)</span>
                                                                    <input type="number" min="0" value="${ph.spawnerDistribution.random || 0}" 
                                                                           oninput="config.gameModes.altar_defense.waves[${idx}].phases[${phIdx}].spawnerDistribution.random = parseInt(this.value) || 0; updateAdPhaseTotal(${idx}, ${phIdx});"
                                                                           style="width:60px; text-align:center; font-size:0.75rem; background:rgba(0,0,0,0.5); border:1px solid #333; color:white; border-radius:4px; padding:2px;">
                                                                </div>
                                                                <!-- Spawners específicos -->
                                                                ${ad.spawners.map((sp, spIdx) => {
                                                                    const val = ph.spawnerDistribution[spIdx] || 0;
                                                                    return `
                                                                    <div style="display:flex; justify-content:space-between; align-items:center;">
                                                                        <span style="font-size:0.7rem; opacity:0.8; max-width:180px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap;">[${spIdx}] ${sp.label || 'Zona ' + (spIdx + 1)}</span>
                                                                        <input type="number" min="0" value="${val}" 
                                                                               oninput="config.gameModes.altar_defense.waves[${idx}].phases[${phIdx}].spawnerDistribution[${spIdx}] = parseInt(this.value) || 0; updateAdPhaseTotal(${idx}, ${phIdx});"
                                                                               style="width:60px; text-align:center; font-size:0.75rem; background:rgba(0,0,0,0.5); border:1px solid #333; color:white; border-radius:4px; padding:2px;">
                                                                    </div>
                                                                    `;
                                                                }).join('')}
                                                            </div>
                                                            <div style="margin-top:8px; border-top:1px solid rgba(255,255,255,0.05); padding-top:4px; display:flex; justify-content:space-between; align-items:center;">
                                                                <span style="font-size:0.7rem; font-weight:bold; color:var(--text);">Total Enemigos en Fase:</span>
                                                                <span id="ad-phase-total-${idx}-${phIdx}" style="font-size:0.75rem; font-weight:bold; color:var(--success);">${totalCount}</span>
                                                            </div>
                                                        </div>

                                                    </div>
                                                </div>
                                                `;
                                            }).join('')}
                                        </div>
                                    </div>
                                </div>
                            </div>
                            `;
                        }).join('')}
                    </div>
                </div>

                <!-- NIVEL 4: RADAR GLOBAL -->
                <div class="card" style="margin:0;">
                    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:1.5rem;">
                        <div style="display:flex; align-items:center; gap:20px;">
                            <h4 style="color:var(--primary); margin:0;">🛰️ RADAR DE POSICIONAMIENTO GLOBAL (ALTAR)</h4>
                            <div style="display:flex; align-items:center; gap:10px; background:rgba(255,255,255,0.03); padding:4px 12px; border-radius:8px; border:1px solid rgba(255,255,255,0.05);">
                                <label style="font-size:0.65rem; color:var(--accent); font-weight:bold; letter-spacing:1px; margin:0;">DIMENSIONES MUNDO (PX):</label>
                                <div style="display:flex; align-items:center; gap:5px;">
                                    <span style="font-size:0.65rem; opacity:0.6;">W:</span>
                                    <input type="number" value="${ad.width || 10000}" 
                                           onchange="config.gameModes.altar_defense.width = parseInt(this.value); renderModes();" 
                                           style="width:70px; background:rgba(0,0,0,0.3); border:1px solid #333; color:white; font-size:0.75rem; text-align:center; padding:2px; border-radius:4px; font-weight:bold; font-family:'JetBrains Mono',monospace;">
                                </div>
                                <div style="display:flex; align-items:center; gap:5px; margin-left:10px;">
                                    <span style="font-size:0.65rem; opacity:0.6;">H:</span>
                                    <input type="number" value="${ad.height || 10000}" 
                                           onchange="config.gameModes.altar_defense.height = parseInt(this.value); renderModes();" 
                                           style="width:70px; background:rgba(0,0,0,0.3); border:1px solid #333; color:white; font-size:0.75rem; text-align:center; padding:2px; border-radius:4px; font-weight:bold; font-family:'JetBrains Mono',monospace;">
                                </div>
                            </div>
                        </div>
                        <div style="display:flex; gap:10px; align-items:center;">
                            <button id="btn-radar-ad-spawn" class="btn ${radarMode === 'ad-spawn' ? 'btn-primary' : 'btn-secondary'}" style="padding: 5px 20px; font-size:0.75rem;" onclick="setRadarMode('ad-spawn')">MODO SPAWN</button>
                            <span style="font-size:0.65rem; opacity:0.5; background:rgba(255,49,49,0.08); border:1px solid rgba(255,49,49,0.2); padding:4px 8px; border-radius:4px;">👾 AMENAZA → Editor 3D (Puerta3)</span>
                        </div>
                    </div>
                    
                    <div style="display:flex; flex-wrap:wrap; justify-content:center; gap:30px; width:100%;">
                        <div id="radar-container" style="position:relative; width:600px; height:600px; background:#000; border:2px solid var(--primary); border-radius:10px; overflow:hidden; cursor:crosshair; box-shadow: 0 0 20px rgba(0, 210, 255, 0.15);">
                            <canvas id="radar-canvas" width="600" height="600" style="width: 100%; height: 100%; display: block;"></canvas>
                        </div>
                        
                        <div style="flex:1; min-width:350px; display:flex; flex-direction:column; gap:15px; background:rgba(255,255,255,0.02); padding:25px; border-radius:10px; overflow: visible;">
                            <label style="color:var(--accent); font-size:0.85rem; margin-bottom:15px; display:block; border-bottom:1px solid rgba(255,255,255,0.1); padding-bottom:10px; font-weight:bold; overflow: visible;">🛠️ HERRAMIENTA DE DESPLIEGUE</label>
                            <div style="display:grid; grid-template-columns: 1fr 1fr; gap:15px;">
                                <div class="field"><label>Coord X</label><input type="number" id="radar-x" value="0"></div>
                                <div class="field"><label>Coord Y</label><input type="number" id="radar-y" value="0"></div>
                            </div>
                            <div id="radar-ad-spawn-opts" style="display:${radarMode === 'ad-spawn' ? 'block' : 'none'}">
                                <div class="field" style="margin-top:10px;"><label>Nombre</label><input type="text" id="radar-ad-spawn-label" value="Punto Spawn"></div>
                                <div class="field" style="margin-top:5px;"><label>Radio Burbuja</label><input type="number" id="radar-ad-spawn-radius" value="200"></div>
                            </div>
                            <div id="radar-ad-spawner-opts" style="display:${radarMode === 'ad-spawner' ? 'block' : 'none'}; overflow: visible;">
                                <div class="field" style="margin-top:10px;"><label>Nombre Zona</label><input type="text" id="radar-ad-spawner-label" value="Zona de Invasión"></div>
                                <div class="field" style="margin-top:10px; overflow: visible;">
                                    <label>Enemigo</label>
                                    <input type="hidden" id="ad-spawner-enemy-select" value="${ad.spawners[0]?.enemyId || '1'}">
                                    ${renderSearchableEnemySelect(ad.spawners[0]?.enemyId || '1', (newId) => {
                                        document.getElementById('ad-spawner-enemy-select').value = newId;
                                    }, 'var(--accent)', 'radar-ad-spawn-select')}
                                </div>
                                <div class="field" style="margin-top:10px;"><label>Cantidad</label><input type="number" id="radar-ad-count" value="10"></div>
                                <div class="field" style="margin-top:10px;"><label>Radio</label><input type="number" id="radar-ad-radius" value="500"></div>
                            </div>

                            <button class="btn btn-primary" style="width:100%; margin-top:20px; padding:15px; font-weight:bold;" onclick="addFromRadar()">FIJAR EN EL MAPA</button>
                        </div>
                    </div>
                </div>
            </div>
        `;
        setTimeout(initRadar, 100);
    } else if (currentModeTab === 'arenas') {
        if (!config.gameModes.arenas) {
            config.gameModes.arenas = { enabled: true, maps: [], minPlayers: 2 };
        }
        if (!config.gameModes.arenas.maps) config.gameModes.arenas.maps = [];
        if (!config.gameModes.arenas.mapConfigs) config.gameModes.arenas.mapConfigs = {};

        // Sincronizar mapa activo si no está fijado
        if (!activeArenaMapId && config.gameModes.arenas.maps.length > 0) {
            activeArenaMapId = config.gameModes.arenas.maps[0];
        }
        const mapCfg = activeArenaMapId ? config.gameModes.arenas.mapConfigs[activeArenaMapId] : null;

        let leftColPillarsHtml = '';
        let pillarDetailHtml = '';
        let leftColSpawnsHtml = '';
        let spawnDetailHtml = '';

        if (mapCfg) {
            if (!mapCfg.pillars) mapCfg.pillars = [];
            if (!mapCfg.spawns) mapCfg.spawns = [];
            
            leftColPillarsHtml = mapCfg.pillars.map((p, idx) => `
                <div onclick="selectArenaPillar(${idx})" style="background:${activeArenaPillarIndex === idx ? 'rgba(6,182,212,0.15)' : 'rgba(255,255,255,0.02)'}; border:1px solid ${activeArenaPillarIndex === idx ? 'var(--accent)' : 'rgba(255,255,255,0.06)'}; border-radius:8px; padding:10px; cursor:pointer; margin-bottom:8px; transition:all 0.2s;">
                    <div style="display:flex; justify-content:space-between; align-items:center;">
                        <span style="color:${p.team === 'red' ? '#ff3131' : '#31b6ff'}; font-weight:bold; font-size:0.8rem;">${p.name}</span>
                        <button onclick="event.stopPropagation(); removeArenaPillar(${idx});" style="background:none; border:none; color:var(--danger); cursor:pointer; font-size:0.9rem;">✕</button>
                    </div>
                    <div style="font-size:0.7rem; opacity:0.6; margin-top:4px;">
                        Pos: (${p.x}, ${p.y}) | Rango: ${p.range}
                    </div>
                </div>
            `).join('');

            leftColSpawnsHtml = mapCfg.spawns.map((s, idx) => `
                <div onclick="selectArenaSpawn(${idx})" style="background:${activeArenaSpawnIndex === idx ? 'rgba(236,72,153,0.15)' : 'rgba(255,255,255,0.02)'}; border:1px solid ${activeArenaSpawnIndex === idx ? 'var(--pink)' : 'rgba(255,255,255,0.06)'}; border-radius:8px; padding:10px; cursor:pointer; margin-bottom:8px; transition:all 0.2s;">
                    <div style="display:flex; justify-content:space-between; align-items:center;">
                        <span style="color:${s.team === 'red' ? '#ff3131' : '#31b6ff'}; font-weight:bold; font-size:0.8rem;">${s.name || 'Spawn ' + (idx + 1)}</span>
                        <button onclick="event.stopPropagation(); removeArenaSpawn(${idx});" style="background:none; border:none; color:var(--danger); cursor:pointer; font-size:0.9rem;">✕</button>
                    </div>
                    <div style="font-size:0.7rem; opacity:0.6; margin-top:4px;">
                        Pos: (${s.x}, ${s.y}) | Radio: ${s.radius}px
                    </div>
                </div>
            `).join('');

            if (activeArenaPillarIndex !== null && mapCfg.pillars[activeArenaPillarIndex]) {
                const pil = mapCfg.pillars[activeArenaPillarIndex];
                pillarDetailHtml = `
                    <div class="card" style="margin:0; border-top:3px solid var(--accent);">
                        <h4 style="color:var(--accent); margin-bottom:1rem;">🗼 DETALLES DEL PILAR</h4>
                        <div class="form-grid" style="grid-template-columns:1fr; gap:10px;">
                            <div class="field"><label>Nombre del Pilar</label>
                                <input type="text" value="${pil.name}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].name = this.value; renderModes();">
                            </div>
                            <div class="field"><label>Equipo Propietario</label>
                                <select onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].team = this.value; renderModes();">
                                    <option value="red" ${pil.team === 'red' ? 'selected' : ''}>Rojo (Red)</option>
                                    <option value="blue" ${pil.team === 'blue' ? 'selected' : ''}>Azul (Blue)</option>
                                </select>
                            </div>
                            <div style="display:grid; grid-template-columns:1fr 1fr; gap:10px;">
                                <div class="field"><label>Coord X</label><input type="number" id="pillar-x" value="${pil.x}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].x = parseInt(this.value); renderModes();"></div>
                                <div class="field"><label>Coord Y</label><input type="number" id="pillar-y" value="${pil.y}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].y = parseInt(this.value); renderModes();"></div>
                            </div>
                            <div style="display:grid; grid-template-columns:1fr 1fr; gap:10px;">
                                <div class="field"><label>Daño por Disparo</label><input type="number" value="${pil.damage}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].damage = parseInt(this.value); renderModes();"></div>
                                <div class="field"><label>Rango de Ataque</label><input type="number" value="${pil.range}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].range = parseInt(this.value); renderModes();"></div>
                            </div>
                            <div class="field"><label>Tipo de Munición</label>
                                <select onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].ammoType = this.value; renderModes();">
                                    <option value="laser" ${pil.ammoType === 'laser' ? 'selected' : ''}>🔦 Láser</option>
                                    <option value="missile" ${pil.ammoType === 'missile' ? 'selected' : ''}>🚀 Misil</option>
                                    <option value="mine" ${pil.ammoType === 'mine' ? 'selected' : ''}>💣 Mina</option>
                                </select>
                            </div>
                            <div class="field"><label>Tipo de Ataque</label>
                                <select onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillars[activeArenaPillarIndex].attackType = this.value; renderModes();">
                                    <option value="fast" ${pil.attackType === 'fast' ? 'selected' : ''}>⚡ Rápido (1s CD)</option>
                                    <option value="heavy" ${pil.attackType === 'heavy' ? 'selected' : ''}>💥 Pesado (2s CD)</option>
                                    <option value="area" ${pil.attackType === 'area' ? 'selected' : ''}>🌀 Área (1.5s CD)</option>
                                </select>
                            </div>
                        </div>
                    </div>
                `;
            } else {
                pillarDetailHtml = `
                    <div class="card" style="margin:0; opacity:0.6; display:flex; align-items:center; justify-content:center; height:100%; border:1px dashed rgba(255,255,255,0.1);">
                        <p style="text-align:center; font-style:italic; font-size:0.85rem;">Selecciona un pilar de la lista o el Canvas para editar sus propiedades.</p>
                    </div>
                `;
            }

            if (activeArenaSpawnIndex !== null && mapCfg.spawns[activeArenaSpawnIndex]) {
                const sp = mapCfg.spawns[activeArenaSpawnIndex];
                spawnDetailHtml = `
                    <div class="card" style="margin:0; border-top:3px solid var(--pink);">
                        <h4 style="color:var(--pink); margin-bottom:1rem;">📍 DETALLES DEL SPAWN</h4>
                        <div class="form-grid" style="grid-template-columns:1fr; gap:10px;">
                            <div class="field"><label>Nombre del Spawn</label>
                                <input type="text" value="${sp.name || ''}" placeholder="Ej: Spawn Rojo 1" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].spawns[activeArenaSpawnIndex].name = this.value; renderModes();">
                            </div>
                            <div class="field"><label>Equipo Destinatario</label>
                                <select onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].spawns[activeArenaSpawnIndex].team = this.value; renderModes();">
                                    <option value="red" ${sp.team === 'red' ? 'selected' : ''}>Rojo (Red)</option>
                                    <option value="blue" ${sp.team === 'blue' ? 'selected' : ''}>Azul (Blue)</option>
                                </select>
                            </div>
                            <div style="display:grid; grid-template-columns:1fr 1fr; gap:10px;">
                                <div class="field"><label>Coord X</label><input type="number" id="spawn-x" value="${sp.x}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].spawns[activeArenaSpawnIndex].x = parseInt(this.value); renderModes();"></div>
                                <div class="field"><label>Coord Y</label><input type="number" id="spawn-y" value="${sp.y}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].spawns[activeArenaSpawnIndex].y = parseInt(this.value); renderModes();"></div>
                            </div>
                            <div class="field">
                                <label>Radio en Píxeles (Burbuja)</label>
                                <input type="number" value="${sp.radius || 200}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].spawns[activeArenaSpawnIndex].radius = parseInt(this.value); renderModes();">
                            </div>
                        </div>
                    </div>
                `;
            } else {
                spawnDetailHtml = `
                    <div class="card" style="margin:0; opacity:0.6; display:flex; align-items:center; justify-content:center; height:100%; border:1px dashed rgba(255,255,255,0.1);">
                        <p style="text-align:center; font-style:italic; font-size:0.85rem;">Selecciona un spawn de la lista o el Canvas para editar sus propiedades.</p>
                    </div>
                `;
            }

            content.innerHTML = `
            <!-- PARTE 1: REGLAS Y MAPAS -->
            <div style="grid-column: 1 / -1; display:grid; grid-template-columns: 1.2fr 0.8fr; gap:20px;">
                <div class="card" style="margin:0;">
                    <h3 style="color:#ff3131; margin-bottom: 0.5rem;">⚔️ MODO ARENAS (PVP)</h3>
                    <p style="opacity:0.7; margin-bottom:1.5rem;">Configura el emparejamiento básico y tiempos del modo arenas.</p>
                    <div class="form-grid" style="grid-template-columns: repeat(4, 1fr); gap:10px;">
                        <div class="field">
                            <label>Estado del Modo</label>
                            <select onchange="config.gameModes.arenas.enabled = this.value === 'true'">
                                <option value="true" ${config.gameModes.arenas.enabled ? 'selected' : ''}>Activo</option>
                                <option value="false" ${!config.gameModes.arenas.enabled ? 'selected' : ''}>Inactivo</option>
                            </select>
                        </div>
                        <div class="field">
                            <label>Pilotos Mínimos</label>
                            <input type="number" value="${config.gameModes.arenas.minPlayers || 2}" onchange="config.gameModes.arenas.minPlayers = parseInt(this.value)">
                        </div>
                        <div class="field">
                            <label>Pilotos Máximos</label>
                            <input type="number" value="${config.gameModes.arenas.maxPlayers || 6}" onchange="config.gameModes.arenas.maxPlayers = parseInt(this.value)">
                        </div>
                        <div class="field">
                            <label>Selección Respawn</label>
                            <select onchange="config.gameModes.arenas.spawnMode = this.value">
                                <option value="random" ${config.gameModes.arenas.spawnMode === 'random' ? 'selected' : ''}>🎲 Aleatorio (Random)</option>
                                <option value="closest" ${config.gameModes.arenas.spawnMode === 'closest' ? 'selected' : ''}>📍 Más Cercano (Closest)</option>
                                <option value="first" ${config.gameModes.arenas.spawnMode === 'first' ? 'selected' : ''}>1️⃣ Primer Spawn (First)</option>
                            </select>
                        </div>
                        <div class="field">
                            <label>Duración Partida (ms)</label>
                            <input type="number" step="1000" value="${config.gameModes.arenas.matchDuration || 600000}" onchange="config.gameModes.arenas.matchDuration = parseInt(this.value)">
                        </div>
                        <div class="field">
                            <label>Bloqueo Spawn (ms)</label>
                            <input type="number" step="1000" value="${config.gameModes.arenas.spawnLockTime || 10000}" onchange="config.gameModes.arenas.spawnLockTime = parseInt(this.value)">
                        </div>
                        <div class="field">
                            <label>Invul. al Revivir (ms)</label>
                            <input type="number" step="500" value="${config.gameModes.arenas.respawnInvulnerabilityMs || 3000}" onchange="config.gameModes.arenas.respawnInvulnerabilityMs = parseInt(this.value)">
                        </div>
                    </div>
                </div>

                <div class="card" style="margin:0;">
                    <h3 style="color:var(--primary); margin-bottom: 0.5rem;">🏟️ MAPAS DE ARENAS</h3>
                    <p style="opacity:0.6; margin-bottom:1.5rem;">Selecciona y añade mapas PvP competitivos.</p>
                    <div style="display:flex; gap:10px; margin-bottom:15px;">
                        <select id="arena-map-select-add" style="font-size:0.8rem; flex:1;">
                            <option value="" disabled selected hidden>🔍 Seleccionar mapa...</option>
                            ${Object.keys(config.mapsConfig).map(id => `<option value="${id}">${config.mapsConfig[id].name} (ID ${id})</option>`).join('')}
                        </select>
                        <button class="btn btn-primary" style="padding:4px 15px; font-size:0.7rem;" onclick="addArenaMap(document.getElementById('arena-map-select-add').value)">+ AÑADIR MAPA</button>
                    </div>
                    
                    <div style="display:flex; gap:10px; align-items:center;">
                        <label style="font-weight:bold; font-size:0.8rem;">Mapa Activo para Configurar:</label>
                        <select onchange="selectArenaMap(this.value)" style="font-size:0.8rem; flex:1; max-width:200px;">
                            <option value="">Ninguno</option>
                            ${config.gameModes.arenas.maps.map(id => `<option value="${id}" ${activeArenaMapId === id ? 'selected' : ''}>${config.mapsConfig[id]?.name || 'ID '+id}</option>`).join('')}
                        </select>
                    </div>
                </div>
            </div>

            <!-- PARTE 2: CONFIGURACIÓN ESPECÍFICA DEL MAPA -->
            ${mapCfg ? `
                <div style="grid-column: 1 / -1; display:grid; grid-template-columns: 1fr 1.2fr; gap:20px; margin-top:10px;">
                    <div class="card" style="margin:0; max-height: 520px; overflow-y: auto;">
                        <h4 style="color:#ff3131; margin-bottom:1rem;">📐 DIMENSIONES (MAPA ${activeArenaMapId})</h4>
                        <div class="form-grid" style="grid-template-columns:1fr 1fr; gap:10px; margin-bottom:15px;">
                            <div class="field"><label>Ancho (W px)</label><input type="number" value="${mapCfg.width || 10000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].width = parseInt(this.value); renderModes();"></div>
                            <div class="field"><label>Alto (H px)</label><input type="number" value="${mapCfg.height || 10000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].height = parseInt(this.value); renderModes();"></div>
                        </div>

                        <!-- NEXO ROJO -->
                        <h5 style="color:#ff3131; border-bottom:1px solid rgba(255,49,49,0.2); padding-bottom:4px; margin-bottom:10px;">🔴 NEXO ROJO (RED)</h5>
                        <div class="form-grid" style="grid-template-columns:1fr 1fr; gap:10px; margin-bottom:15px;">
                            <div class="field"><label>Vida Máx</label><input type="number" value="${mapCfg.nexusRed?.hp || 10000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusRed.hp = parseInt(this.value)"></div>
                            <div class="field"><label>Escudo Máx</label><input type="number" value="${mapCfg.nexusRed?.shield || 5000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusRed.shield = parseInt(this.value)"></div>
                            <div class="field"><label>Posición X</label><input type="number" id="nexus-red-x" value="${mapCfg.nexusRed?.x || 2000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusRed.x = parseInt(this.value); renderModes();"></div>
                            <div class="field"><label>Posición Y</label><input type="number" id="nexus-red-y" value="${mapCfg.nexusRed?.y || 5000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusRed.y = parseInt(this.value); renderModes();"></div>
                        </div>

                        <!-- NEXO AZUL -->
                        <h5 style="color:#31b6ff; border-bottom:1px solid rgba(49,182,255,0.2); padding-bottom:4px; margin-bottom:10px; margin-top:10px;">🔵 NEXO AZUL (BLUE)</h5>
                        <div class="form-grid" style="grid-template-columns:1fr 1fr; gap:10px; margin-bottom:15px;">
                            <div class="field"><label>Vida Máx</label><input type="number" value="${mapCfg.nexusBlue?.hp || 10000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusBlue.hp = parseInt(this.value)"></div>
                            <div class="field"><label>Escudo Máx</label><input type="number" value="${mapCfg.nexusBlue?.shield || 5000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusBlue.shield = parseInt(this.value)"></div>
                            <div class="field"><label>Posición X</label><input type="number" id="nexus-blue-x" value="${mapCfg.nexusBlue?.x || 8000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusBlue.x = parseInt(this.value); renderModes();"></div>
                            <div class="field"><label>Posición Y</label><input type="number" id="nexus-blue-y" value="${mapCfg.nexusBlue?.y || 5000}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusBlue.y = parseInt(this.value); renderModes();"></div>
                        </div>

                        <!-- CONFIGURACIÓN DE RECURSOS 3D -->
                        <h5 style="color:var(--accent); border-bottom:1px solid rgba(6,182,212,0.2); padding-bottom:4px; margin-bottom:10px; margin-top:15px;">📦 ASSETS 3D AUTORITATIVOS</h5>
                        <div class="form-grid" style="grid-template-columns:1fr; gap:10px;">
                            <div class="field"><label>Ruta Asset Nexos (.glb)</label>
                                <input type="text" value="${mapCfg.nexusAsset || 'E:\\\\Descon\\\\descon\\\\assets\\\\Arenas PVP\\\\3D\\\\Nexos\\\\Nexo1\\\\Nexo1.glb'}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].nexusAsset = this.value">
                            </div>
                            <div class="field"><label>Ruta Asset Pilares/Torres (.glb)</label>
                                <input type="text" value="${mapCfg.pillarAsset || 'E:\\\\Descon\\\\descon\\\\assets\\\\Arenas PVP\\\\3D\\\\Torres\\\\Torre1\\\\Torre1.glb'}" onchange="config.gameModes.arenas.mapConfigs[activeArenaMapId].pillarAsset = this.value">
                            </div>
                        </div>
                    </div>

                    <div class="card" style="margin:0; display:flex; flex-direction:column; justify-content:center; align-items:center;">
                        <h4 style="color:var(--primary); margin-bottom:1rem; align-self:flex-start;">🗺️ RADAR INTERACTIVO DE LA ARENA</h4>
                        <div id="arena-radar-container" style="position:relative; width:100%; max-width:480px; height:330px; background:#000; border:2px solid var(--primary); border-radius:10px; overflow:hidden; cursor:crosshair; box-shadow: 0 0 20px rgba(0, 210, 255, 0.15);">
                            <canvas id="arena-radar-canvas" style="width: 100%; height: 100%; display: block;"></canvas>
                        </div>
                        <div style="display:flex; gap:15px; margin-top:10px; font-size:0.75rem;">
                            <span>🔴 Nexo Rojo</span>
                            <span>🔵 Nexo Azul</span>
                            <span>⚪ Torres</span>
                            <span>🛡️ Spawns</span>
                        </div>
                    </div>
                </div>

                <!-- SECCIÓN DE CONFIGURACIÓN DE PILARES DE DEFENSA -->
                <div style="grid-column: 1 / -1; display:grid; grid-template-columns: 1fr 1.2fr 1fr; gap:20px; margin-top:20px; border-top:1px solid rgba(255,255,255,0.05); padding-top:20px;">
                    <!-- LISTADO DE PILARES -->
                    <div class="card" style="margin:0;">
                        <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:1rem;">
                            <h4 style="color:var(--primary); margin:0;">🗼 PILARES DE DEFENSA</h4>
                            <button class="btn btn-primary" style="padding:4px 10px; font-size:0.65rem;" onclick="addArenaPillar()">+ AÑADIR PILAR</button>
                        </div>
                        <div style="max-height:300px; overflow-y:auto; padding-right:5px;">
                            ${leftColPillarsHtml || '<p style="font-style:italic; font-size:0.8rem; opacity:0.6;">No hay pilares creados aún.</p>'}
                        </div>
                    </div>

                    <!-- EXPLICACIÓN RADAR -->
                    <div class="card" style="margin:0; display:flex; flex-direction:column; justify-content:center; align-items:center;">
                        <div style="font-size:0.8rem; text-align:center; padding:10px;">
                            <p style="font-weight:bold; color:var(--accent); font-size:0.95rem; margin-bottom:10px;">💡 CÓMO USAR EL RADAR DE ARENAS</p>
                            <p style="opacity:0.8; margin-bottom:5px;">1. **Arrastra** los Nexos Rojo y Azul para ubicarlos en el plano 2D.</p>
                            <p style="opacity:0.8; margin-bottom:5px;">2. **Añade** pilares y spawns, y **arrástralos** a su posición ideal en el Canvas.</p>
                            <p style="opacity:0.8; margin-bottom:5px;">3. Selecciona cualquier pilar o spawn para editar sus propiedades avanzadas.</p>
                        </div>
                    </div>

                    <!-- EDICIÓN DE PILAR DETALLE -->
                    <div style="display:flex; flex-direction:column;">
                        ${pillarDetailHtml}
                    </div>
                </div>

                <!-- SECCIÓN DE CONFIGURACIÓN DE PUNTOS DE RESPAWN -->
                <div style="grid-column: 1 / -1; display:grid; grid-template-columns: 1fr 1.2fr 1fr; gap:20px; margin-top:20px; border-top:1px solid rgba(255,255,255,0.05); padding-top:20px;">
                    <!-- LISTADO DE SPAWNS -->
                    <div class="card" style="margin:0;">
                        <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:1rem;">
                            <h4 style="color:var(--pink); margin:0;">📍 PUNTOS DE RESPAWN</h4>
                            <button class="btn btn-primary" style="padding:4px 10px; font-size:0.65rem; background:var(--pink); border-color:var(--pink);" onclick="addArenaSpawn()">+ AÑADIR SPAWN</button>
                        </div>
                        <div style="max-height:300px; overflow-y:auto; padding-right:5px;">
                            ${leftColSpawnsHtml || '<p style="font-style:italic; font-size:0.8rem; opacity:0.6;">No hay spawns creados aún.</p>'}
                        </div>
                    </div>

                    <div class="card" style="margin:0; opacity:0.4; display:flex; align-items:center; justify-content:center; height:100%; border:1px dashed rgba(255,255,255,0.1);">
                        <p style="text-align:center; font-style:italic; font-size:0.85rem;">Puedes crear múltiples zonas de reaparición para cada facción.</p>
                    </div>

                    <!-- EDICIÓN DE SPAWN DETALLE -->
                    <div style="display:flex; flex-direction:column;">
                        ${spawnDetailHtml}
                    </div>
                </div>
            ` : `
                <div class="card" style="grid-column: span 2; margin-top:10px; text-align:center; padding:40px; border:1px dashed rgba(255,255,255,0.1);">
                    <p style="font-style:italic; opacity:0.7;">Por favor, añade o selecciona un mapa de arena de la lista superior para comenzar a configurar.</p>
                </div>
            `}
        `;

        if (mapCfg) {
            setTimeout(initArenaRadar, 100);
        }
    }
}
}

function initArenaRadar() {
    const canvas = document.getElementById('arena-radar-canvas');
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    const container = document.getElementById('arena-radar-container');
    
    if (!activeArenaMapId) return;
    const mapCfg = config.gameModes.arenas.mapConfigs[activeArenaMapId];
    if (!mapCfg) return;

    const worldW = mapCfg.width || 10000;
    const worldH = mapCfg.height || 10000;

    let isDragging = false;
    let dragItem = null; // { type: 'nexus_red' | 'nexus_blue' | 'pillar' | 'spawn', index: idx }

    const updateCanvasSize = () => {
        const w = container.clientWidth;
        const h = container.clientHeight;
        if (w > 0 && h > 0) {
            canvas.width = w;
            canvas.height = h;
        }
    };
    updateCanvasSize();

    const worldToCanvas = (wx, wy) => ({
        x: (wx / worldW) * canvas.width,
        y: (wy / worldH) * canvas.height
    });

    const canvasToWorld = (cx, cy) => ({
        wx: (cx / canvas.width) * worldW,
        wy: (cy / canvas.height) * worldH
    });

    const draw = () => {
        ctx.fillStyle = '#05070a';
        ctx.fillRect(0, 0, canvas.width, canvas.height);

        // Draw grid
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.05)';
        ctx.lineWidth = 1;
        const gridCount = 10;
        for (let i = 1; i < gridCount; i++) {
            // vertical
            const x = (i / gridCount) * canvas.width;
            ctx.beginPath();
            ctx.moveTo(x, 0);
            ctx.lineTo(x, canvas.height);
            ctx.stroke();

            // horizontal
            const y = (i / gridCount) * canvas.height;
            ctx.beginPath();
            ctx.moveTo(0, y);
            ctx.lineTo(canvas.width, y);
            ctx.stroke();
        }

        // Draw Spawns
        if (mapCfg.spawns) {
            mapCfg.spawns.forEach((s, idx) => {
                const pos = worldToCanvas(s.x, s.y);
                const isSelected = activeArenaSpawnIndex === idx;
                const rad = ((s.radius || 200) / worldW) * canvas.width;
                
                ctx.fillStyle = s.team === 'red' ? 'rgba(255, 49, 49, 0.05)' : 'rgba(49, 182, 255, 0.05)';
                ctx.strokeStyle = isSelected ? '#ffffff' : (s.team === 'red' ? 'rgba(255, 49, 49, 0.4)' : 'rgba(49, 182, 255, 0.4)');
                ctx.lineWidth = isSelected ? 2 : 1;
                ctx.setLineDash([2, 5]);
                ctx.beginPath();
                ctx.arc(pos.x, pos.y, rad, 0, Math.PI * 2);
                ctx.fill();
                ctx.stroke();
                ctx.setLineDash([]);

                ctx.fillStyle = s.team === 'red' ? '#ff3131' : '#31b6ff';
                ctx.beginPath();
                ctx.arc(pos.x, pos.y, 4, 0, Math.PI * 2);
                ctx.fill();

                ctx.fillStyle = '#ffffff';
                ctx.font = '8px sans-serif';
                ctx.textAlign = 'center';
                ctx.fillText(s.name || `Spawn ${idx + 1}`, pos.x, pos.y - 8);
            });
        }

        // Draw Red Nexus
        if (mapCfg.nexusRed) {
            const pos = worldToCanvas(mapCfg.nexusRed.x, mapCfg.nexusRed.y);
            ctx.fillStyle = 'rgba(255, 49, 49, 0.2)';
            ctx.strokeStyle = '#ff3131';
            ctx.lineWidth = 2;
            ctx.beginPath();
            ctx.arc(pos.x, pos.y, 15, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
            
            ctx.fillStyle = '#ff3131';
            ctx.font = 'bold 9px sans-serif';
            ctx.textAlign = 'center';
            ctx.fillText('NEXO ROJO', pos.x, pos.y - 20);
        }

        // Draw Blue Nexus
        if (mapCfg.nexusBlue) {
            const pos = worldToCanvas(mapCfg.nexusBlue.x, mapCfg.nexusBlue.y);
            ctx.fillStyle = 'rgba(49, 182, 255, 0.2)';
            ctx.strokeStyle = '#31b6ff';
            ctx.lineWidth = 2;
            ctx.beginPath();
            ctx.arc(pos.x, pos.y, 15, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
            
            ctx.fillStyle = '#31b6ff';
            ctx.font = 'bold 9px sans-serif';
            ctx.textAlign = 'center';
            ctx.fillText('NEXO AZUL', pos.x, pos.y - 20);
        }

        // Draw Pillars
        if (mapCfg.pillars) {
            mapCfg.pillars.forEach((p, idx) => {
                const pos = worldToCanvas(p.x, p.y);
                const isSelected = activeArenaPillarIndex === idx;
                
                ctx.strokeStyle = p.team === 'red' ? 'rgba(255, 49, 49, 0.25)' : 'rgba(49, 182, 255, 0.25)';
                ctx.lineWidth = isSelected ? 2 : 1;
                if (isSelected) {
                    ctx.setLineDash([4, 4]);
                } else {
                    ctx.setLineDash([]);
                }
                ctx.beginPath();
                const canvasRange = (p.range / worldW) * canvas.width;
                ctx.arc(pos.x, pos.y, canvasRange, 0, Math.PI * 2);
                ctx.stroke();
                ctx.setLineDash([]);

                if (isSelected) {
                    ctx.fillStyle = p.team === 'red' ? 'rgba(255, 49, 49, 0.03)' : 'rgba(49, 182, 255, 0.03)';
                    ctx.beginPath();
                    ctx.arc(pos.x, pos.y, canvasRange, 0, Math.PI * 2);
                    ctx.fill();
                }

                ctx.fillStyle = p.team === 'red' ? 'rgba(255, 49, 49, 0.4)' : 'rgba(49, 182, 255, 0.4)';
                ctx.strokeStyle = isSelected ? '#ffffff' : (p.team === 'red' ? '#ff3131' : '#31b6ff');
                ctx.lineWidth = isSelected ? 3 : 1.5;
                ctx.beginPath();
                ctx.arc(pos.x, pos.y, 8, 0, Math.PI * 2);
                ctx.fill();
                ctx.stroke();

                ctx.fillStyle = '#ffffff';
                ctx.font = '8px monospace';
                ctx.textAlign = 'center';
                ctx.fillText(p.name, pos.x, pos.y - 12);
            });
        }
    };

    draw();

    canvas.onmousedown = (e) => {
        const rect = canvas.getBoundingClientRect();
        const mouseX = e.clientX - rect.left;
        const mouseY = e.clientY - rect.top;

        // Check if clicked Red Nexus
        if (mapCfg.nexusRed) {
            const pos = worldToCanvas(mapCfg.nexusRed.x, mapCfg.nexusRed.y);
            if (Math.hypot(pos.x - mouseX, pos.y - mouseY) < 15) {
                isDragging = true;
                dragItem = { type: 'nexus_red' };
                canvas.style.cursor = 'grabbing';
                return;
            }
        }

        // Check if clicked Blue Nexus
        if (mapCfg.nexusBlue) {
            const pos = worldToCanvas(mapCfg.nexusBlue.x, mapCfg.nexusBlue.y);
            if (Math.hypot(pos.x - mouseX, pos.y - mouseY) < 15) {
                isDragging = true;
                dragItem = { type: 'nexus_blue' };
                canvas.style.cursor = 'grabbing';
                return;
            }
        }

        // Check if clicked a Pillar
        if (mapCfg.pillars) {
            for (let i = 0; i < mapCfg.pillars.length; i++) {
                const p = mapCfg.pillars[i];
                const pos = worldToCanvas(p.x, p.y);
                if (Math.hypot(pos.x - mouseX, pos.y - mouseY) < 12) {
                    isDragging = true;
                    dragItem = { type: 'pillar', index: i };
                    activeArenaPillarIndex = i;
                    activeArenaSpawnIndex = null;
                    canvas.style.cursor = 'grabbing';
                    draw();
                    return;
                }
            }
        }

        // Check if clicked a Spawn
        if (mapCfg.spawns) {
            for (let i = 0; i < mapCfg.spawns.length; i++) {
                const s = mapCfg.spawns[i];
                const pos = worldToCanvas(s.x, s.y);
                if (Math.hypot(pos.x - mouseX, pos.y - mouseY) < 12) {
                    isDragging = true;
                    dragItem = { type: 'spawn', index: i };
                    activeArenaSpawnIndex = i;
                    activeArenaPillarIndex = null;
                    canvas.style.cursor = 'grabbing';
                    draw();
                    return;
                }
            }
        }
    };

    canvas.onmousemove = (e) => {
        if (!isDragging || !dragItem) return;
        const rect = canvas.getBoundingClientRect();
        const mouseX = Math.max(0, Math.min(canvas.width, e.clientX - rect.left));
        const mouseY = Math.max(0, Math.min(canvas.height, e.clientY - rect.top));
        const world = canvasToWorld(mouseX, mouseY);

        if (dragItem.type === 'nexus_red') {
            mapCfg.nexusRed.x = Math.round(world.wx);
            mapCfg.nexusRed.y = Math.round(world.wy);
            const ix = document.getElementById('nexus-red-x');
            const iy = document.getElementById('nexus-red-y');
            if (ix) ix.value = mapCfg.nexusRed.x;
            if (iy) iy.value = mapCfg.nexusRed.y;
        } 
        else if (dragItem.type === 'nexus_blue') {
            mapCfg.nexusBlue.x = Math.round(world.wx);
            mapCfg.nexusBlue.y = Math.round(world.wy);
            const ix = document.getElementById('nexus-blue-x');
            const iy = document.getElementById('nexus-blue-y');
            if (ix) ix.value = mapCfg.nexusBlue.x;
            if (iy) iy.value = mapCfg.nexusBlue.y;
        } 
        else if (dragItem.type === 'pillar') {
            const p = mapCfg.pillars[dragItem.index];
            if (p) {
                p.x = Math.round(world.wx);
                p.y = Math.round(world.wy);
                const ix = document.getElementById('pillar-x');
                const iy = document.getElementById('pillar-y');
                if (ix) ix.value = p.x;
                if (iy) iy.value = p.y;
            }
        }
        else if (dragItem.type === 'spawn') {
            const s = mapCfg.spawns[dragItem.index];
            if (s) {
                s.x = Math.round(world.wx);
                s.y = Math.round(world.wy);
                const ix = document.getElementById('spawn-x');
                const iy = document.getElementById('spawn-y');
                if (ix) ix.value = s.x;
                if (iy) iy.value = s.y;
            }
        }
        draw();
    };

    const stopDrag = () => {
        if (isDragging) {
            isDragging = false;
            dragItem = null;
            canvas.style.cursor = 'crosshair';
            renderModes();
        }
    };

    canvas.onmouseup = stopDrag;
    canvas.onmouseleave = stopDrag;
}
window.initArenaRadar = initArenaRadar;

window.showLootTabForEnemy = function(enemyId) {
    window.selectedLootEnemyId = enemyId;
    showTab('enemy-loot');
};

window.renderLootTableComponent = function(enemyId, containerId) {
    const container = document.getElementById(containerId);
    if (!container) return;

    const en = config.enemyModels[enemyId];
    if (!en) return;
    if (!en.lootDrops) en.lootDrops = [];

    const allItems = [
        ...(config.shopItems?.weapons || []),
        ...(config.shopItems?.shields || []),
        ...(config.shopItems?.engines || []),
        ...(config.shopItems?.extra || []),
        ...(config.shopItems?.resources || []).map(r => ({ ...r, type: 'resource' })),
        ...(config.craftingRecipes || []).map(rc => ({ ...rc, type: 'recipe' }))
    ];

    container.innerHTML = `
        <div style="display: grid; grid-template-columns: 1fr; gap: 10px;">
            ${en.lootDrops.length === 0 ? `
                <div style="color: var(--text-dim); font-size: 0.8rem; padding: 1.5rem; text-align: center; background: rgba(255,255,255,0.01); border-radius: 6px; border: 1px dashed rgba(255,255,255,0.08);">
                    ⚠️ No hay drops configurados para este enemigo. Agregá ítems con el botón.
                </div>
            ` : en.lootDrops.map((ld, idx) => {
                const selectedItem = allItems.find(it => it.id === ld.itemId);
                const chancePercent = Math.round((ld.chance || 0.1) * 100);
                const barColor = chancePercent >= 50 ? 'var(--success)' : (chancePercent >= 20 ? 'var(--primary)' : 'var(--accent)');
                return `
                <div style="background: rgba(255,255,255,0.02); padding: 1rem 1.2rem; border-radius: 10px; border: 1px solid rgba(255,255,255,0.05); display: grid; grid-template-columns: 2fr 1fr 1fr 40px; gap: 15px; align-items: center; transition: all 0.2s;" onmouseenter="this.style.borderColor='rgba(6,182,212,0.3)'; this.style.background='rgba(6,182,212,0.03)'" onmouseleave="this.style.borderColor='rgba(255,255,255,0.05)'; this.style.background='rgba(255,255,255,0.02)'">
                    <div style="display: flex; flex-direction: column; gap: 4px;">
                        <label style="font-size: 0.6rem; color: var(--text-dim); text-transform: uppercase; letter-spacing: 1px;">ÍTEM DE RECOMPENSA</label>
                        <input type="text" placeholder="🔍 Buscar por nombre o ID..." style="background: #0a0e1a; border: 1px solid rgba(255,255,255,0.08); color: white; border-radius: 6px; padding: 6px 10px; font-size: 0.75rem; margin-bottom: 4px;" oninput="
                            const query = this.value.toLowerCase().trim();
                            const select = this.nextElementSibling;
                            for (let opt of select.options) {
                                if (opt.value === '') continue;
                                const text = opt.textContent.toLowerCase();
                                const val = opt.value.toLowerCase();
                                const isMatch = text.includes(query) || val.includes(query);
                                opt.style.display = isMatch ? '' : 'none';
                            }
                        ">
                        <select style="background: #0a0e1a; border: 1px solid rgba(255,255,255,0.08); color: white; font-weight: bold; cursor: pointer; width: 100%; border-radius: 6px; padding: 8px 10px; font-size: 0.85rem;" onchange="updateLootDropItemFromComponent('${enemyId}', ${idx}, this.value, '${containerId}')">
                            <option value="">-- Seleccionar Item --</option>
                            ${allItems.map(it => `<option value="${it.id}" ${ld.itemId === it.id ? 'selected' : ''}>[${(it.type || 'MOD').toUpperCase()}] ${it.name} (${it.id})</option>`).join('')}
                        </select>
                        ${selectedItem ? `<span style="font-size: 0.65rem; color: var(--text-dim);">Tipo: ${(selectedItem.type || 'módulo').toUpperCase()} | Rareza: ${selectedItem.rarity || 0}</span>` : ''}
                    </div>
                    <div style="display: flex; flex-direction: column; gap: 4px;">
                        <label style="font-size: 0.65rem; color: var(--text-dim); text-transform: uppercase; letter-spacing: 1px;">PROBABILIDAD</label>
                        <div style="display: flex; align-items: center; gap: 8px;">
                            <input type="number" min="0" max="100" step="1" value="${chancePercent}" style="background: #0a0e1a; border: 1px solid rgba(255,255,255,0.08); color: white; border-radius: 6px; padding: 8px 10px; width: 80px; font-size: 0.9rem; font-weight: bold;" onchange="updateLootDropChanceFromComponent('${enemyId}', ${idx}, this.value, '${containerId}')">
                            <span style="font-size: 0.85rem; color: var(--text-dim);">%</span>
                        </div>
                        <div style="height: 4px; background: rgba(255,255,255,0.05); border-radius: 2px; overflow: hidden; margin-top: 4px;">
                            <div style="height: 100%; width: ${chancePercent}%; background: ${barColor}; border-radius: 2px; transition: width 0.3s;"></div>
                        </div>
                    </div>
                    <div style="display: flex; flex-direction: column; gap: 4px;">
                        <label style="font-size: 0.65rem; color: var(--text-dim); text-transform: uppercase; letter-spacing: 1px;">CANTIDAD</label>
                        <div style="display: flex; align-items: center; gap: 8px;">
                            <input type="number" min="1" step="1" value="${ld.amount || 1}" style="background: #0a0e1a; border: 1px solid rgba(255,255,255,0.08); color: white; border-radius: 6px; padding: 8px 10px; width: 80px; font-size: 0.9rem; font-weight: bold;" onchange="updateLootDropAmountFromComponent('${enemyId}', ${idx}, this.value, '${containerId}')">
                        </div>
                    </div>
                    <div style="display: flex; flex-direction: column; align-items: center; gap: 2px;">
                        <button style="background:none; border:none; color:#ff4444; cursor:pointer; font-size: 1.2rem; font-weight: bold; margin-top: 15px;" onclick="removeLootDropFromComponent('${enemyId}', ${idx}, '${containerId}')">✕</button>
                    </div>
                </div>
                `;
            }).join('')}
        </div>
    `;
};

window.addLootDropFromComponent = function(enemyId, containerId) {
    const en = config.enemyModels[enemyId];
    if (!en) return;
    if (!en.lootDrops) en.lootDrops = [];
    en.lootDrops.push({ itemId: '', chance: 0.1, amount: 1 });
    if (containerId === 'enemy-loot-detail-container') {
        renderEnemyLootDetail();
    } else {
        renderEnemyDetail();
    }
};

window.updateLootDropItemFromComponent = function(enemyId, idx, value, containerId) {
    const en = config.enemyModels[enemyId];
    if (!en || !en.lootDrops[idx]) return;
    en.lootDrops[idx].itemId = value;
    if (containerId === 'enemy-loot-detail-container') {
        renderEnemyLootDetail();
    } else {
        renderEnemyDetail();
    }
};

window.updateLootDropChanceFromComponent = function(enemyId, idx, value, containerId) {
    const en = config.enemyModels[enemyId];
    if (!en || !en.lootDrops[idx]) return;
    en.lootDrops[idx].chance = (parseFloat(value) || 0) / 100;
    if (containerId === 'enemy-loot-detail-container') {
        renderEnemyLootDetail();
    } else {
        renderEnemyDetail();
    }
};

window.updateLootDropAmountFromComponent = function(enemyId, idx, value, containerId) {
    const en = config.enemyModels[enemyId];
    if (!en || !en.lootDrops[idx]) return;
    en.lootDrops[idx].amount = Math.max(1, parseInt(value) || 1);
    if (containerId === 'enemy-loot-detail-container') {
        renderEnemyLootDetail();
    } else {
        renderEnemyDetail();
    }
};
window.removeLootDropFromComponent = function(enemyId, idx, containerId) {
    const en = config.enemyModels[enemyId];
    if (!en || !en.lootDrops) return;
    en.lootDrops.splice(idx, 1);
    if (containerId === 'enemy-loot-detail-container') {
        renderEnemyLootDetail();
    } else {
        renderEnemyDetail();
    }
};

// ─── TOGLE ACTIVAR ───
window.toggleTimeRestrictions = function(mapId, enabled) {
    if (!config || !config.mapsConfig || !config.mapsConfig[mapId]) return;
    config.mapsConfig[mapId].timeRestrictionsEnabled = enabled;
    if (enabled && !config.mapsConfig[mapId].allowedHours) {
        config.mapsConfig[mapId].allowedHours = [];
    }
    saveConfig();
    renderMapDetail();
};

// ─── HELPERS DE DÍAS ───
window._toggleNewAllDays = function() {
    const allCb = document.getElementById('new-day-all');
    const isChecked = allCb.checked;
    [0,1,2,3,4,5,6].forEach(i => {
        const cb = document.getElementById('new-day-' + i);
        if (cb) cb.checked = isChecked;
    });
};

window._updateGroupDays = function(gIdx) {
    const dayCbs = [0,1,2,3,4,5,6].map(i => document.querySelector(`.edit-grp-day-${gIdx}[value="${i}"]`));
    const allCb = document.querySelector(`.edit-grp-all-${gIdx}`);
    const allChecked = dayCbs.every(cb => cb && cb.checked);
    if (allCb) allCb.checked = allChecked;
};

window._toggleGroupAllDays = function(gIdx) {
    const allCb = document.querySelector(`.edit-grp-all-${gIdx}`);
    const isChecked = allCb.checked;
    [0,1,2,3,4,5,6].forEach(i => {
        const cb = document.querySelector(`.edit-grp-day-${gIdx}[value="${i}"]`);
        if (cb) cb.checked = isChecked;
    });
};

window._getNewGroupDays = function() {
    const dayCbs = [0,1,2,3,4,5,6].map(i => document.getElementById('new-day-' + i));
    const allCb = document.getElementById('new-day-all');
    if (!dayCbs.every(Boolean)) return [0,1,2,3,4,5,6];
    const checked = dayCbs.filter(cb => cb.checked).map(cb => parseInt(cb.value));
    if (checked.length === 7 || (allCb && allCb.checked)) return [0,1,2,3,4,5,6];
    return checked;
};

window._getEditGroupDays = function(gIdx) {
    const dayCbs = [0,1,2,3,4,5,6].map(i => document.querySelector(`.edit-grp-day-${gIdx}[value="${i}"]`));
    if (!dayCbs.every(Boolean)) return [0,1,2,3,4,5,6];
    const checked = dayCbs.filter(cb => cb.checked).map(cb => parseInt(cb.value));
    const allCb = document.querySelector(`.edit-grp-all-${gIdx}`);
    if (checked.length === 7 || (allCb && allCb.checked)) return [0,1,2,3,4,5,6];
    return checked;
};

// ─── AÑADIR GRUPO NUEVO ───
window.addScheduleGroup = function(mapId) {
    if (!config || !config.mapsConfig || !config.mapsConfig[mapId]) return;
    const start = document.getElementById('new-range-start').value;
    const end = document.getElementById('new-range-end').value;
    if (!start || !end) {
        showToast("ERROR: Completá Inicio y Fin del horario.");
        return;
    }
    const days = window._getNewGroupDays();
    if (days.length === 0) {
        showToast("ERROR: Seleccioná al menos un día.");
        return;
    }
    if (!config.mapsConfig[mapId].allowedHours) {
        config.mapsConfig[mapId].allowedHours = [];
    }
    config.mapsConfig[mapId].allowedHours.push({ days, hours: [{ start, end }] });
    saveConfig();
    renderMapDetail();
};

// ─── EDITAR GRUPO ───
window.editScheduleGroup = function(mapId, gIdx) {
    window._editingGroupIndex = gIdx;
    renderMapDetail();
};

window.cancelScheduleGroupEdit = function() {
    window._editingGroupIndex = -1;
    renderMapDetail();
};

window.saveScheduleGroup = function(mapId, gIdx) {
    if (!config || !config.mapsConfig || !config.mapsConfig[mapId] || !config.mapsConfig[mapId].allowedHours) return;
    
    const days = window._getEditGroupDays(gIdx);
    if (days.length === 0) {
        showToast("ERROR: Seleccioná al menos un día.");
        return;
    }
    
    const group = config.mapsConfig[mapId].allowedHours[gIdx];
    const hours = (group.hours || [{ start: "00:00", end: "00:00" }]).map((hr, hIdx) => {
        const startEl = document.getElementById(`edit-hr-start-${gIdx}-${hIdx}`);
        const endEl = document.getElementById(`edit-hr-end-${gIdx}-${hIdx}`);
        if (startEl && endEl) {
            return { start: startEl.value, end: endEl.value };
        }
        return hr;
    });
    
    config.mapsConfig[mapId].allowedHours[gIdx] = { days, hours };
    window._editingGroupIndex = -1;
    saveConfig();
    renderMapDetail();
};

// ─── AÑADIR HORARIO A GRUPO EN EDICIÓN ───
window.addHourToGroup = function(mapId, gIdx) {
    if (!config || !config.mapsConfig || !config.mapsConfig[mapId] || !config.mapsConfig[mapId].allowedHours) return;
    const startEl = document.getElementById(`edit-new-hr-start-${gIdx}`);
    const endEl = document.getElementById(`edit-new-hr-end-${gIdx}`);
    if (!startEl || !endEl) return;
    const start = startEl.value;
    const end = endEl.value;
    if (!start || !end) {
        showToast("ERROR: Completá Inicio y Fin del nuevo horario.");
        return;
    }
    if (!config.mapsConfig[mapId].allowedHours[gIdx].hours) {
        config.mapsConfig[mapId].allowedHours[gIdx].hours = [];
    }
    config.mapsConfig[mapId].allowedHours[gIdx].hours.push({ start, end });
    // Limpiar campos después de añadir
    startEl.value = '';
    endEl.value = '';
    saveConfig();
    renderMapDetail();
};

// ─── ELIMINAR HORARIO DE GRUPO ───
window.removeGroupHour = function(mapId, gIdx, hIdx) {
    if (!config || !config.mapsConfig || !config.mapsConfig[mapId] || !config.mapsConfig[mapId].allowedHours) return;
    const group = config.mapsConfig[mapId].allowedHours[gIdx];
    if (!group || !group.hours) return;
    group.hours.splice(hIdx, 1);
    if (group.hours.length === 0) {
        group.hours = [{ start: "00:00", end: "00:00" }];
    }
    saveConfig();
    renderMapDetail();
};

// ─── ELIMINAR GRUPO COMPLETO ───
window.removeScheduleGroup = function(mapId, gIdx) {
    if (!config || !config.mapsConfig || !config.mapsConfig[mapId] || !config.mapsConfig[mapId].allowedHours) return;
    config.mapsConfig[mapId].allowedHours.splice(gIdx, 1);
    saveConfig();
    renderMapDetail();
};

// ═══════════════════════════════════════════════════════════════════════════════
// SISTEMA DE CLASIFICACIÓN / RANKING
// ═══════════════════════════════════════════════════════════════════════════════

