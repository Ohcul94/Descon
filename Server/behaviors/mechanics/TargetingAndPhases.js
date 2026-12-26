// Selección de objetivos, detección de jugadores y evaluación de fases (extraído de BaseAI.js)
const { normalizeZone } = require('../../utils/zoneUtils');
const sphereUtils = require('../../systems/equipRequirements');
const meteorMechanics = require('./BossMeteorMechanics');

module.exports = {
    getNearestPlayer(grid, players) {
        // v303.0: Retornar al jugador provocador si el taunt sigue activo
        if (this.enemy.forcedTarget && players[this.enemy.forcedTarget] && Date.now() < this.enemy.tauntEndTime) {
            const tauntPlayer = players[this.enemy.forcedTarget];
            if (!tauntPlayer.isDead && !tauntPlayer.isInvisible) {
                return tauntPlayer;
            }
        }

        let closest = null;
        // v3.0: Rango de visión dinámico configurable desde el Panel de Admin
        const configVision = this.config ? Number(this.config.visionRange) : 0;
        const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy.isHorde ? 10000 : 800));
        let minDist = visionRange; 
        
        const maps = (this.state && this.state.SERVER_CONFIG) ? (this.state.SERVER_CONFIG.mapsConfig || this.state.SERVER_CONFIG.maps || this.state.SERVER_CONFIG.mapData || {}) : {};

        // v2.5: Optimización de Visión usando el GridManager local para rangos razonables (<= 2000px)
        if (visionRange <= 2000 && grid && typeof grid.cellSize === 'number') {
            const cx = Math.floor(this.enemy.x / grid.cellSize);
            const cy = Math.floor(this.enemy.y / grid.cellSize);
            const cellRange = Math.ceil(visionRange / grid.cellSize);
            const currentZone = this.enemy.zone;
            const scannedSockets = new Set();

            for (let dx = -cellRange; dx <= cellRange; dx++) {
                for (let dy = -cellRange; dy <= cellRange; dy++) {
                    const key = `${currentZone}_${cx + dx},${cy + dy}`;
                    const cell = grid.grid.get(key);
                    if (cell && cell.players) {
                        cell.players.forEach(p => {
                            if (p.isDead || p.isInvisible || scannedSockets.has(p.socketId)) return;
                            scannedSockets.add(p.socketId);

                            if (!this.enemy.isAggressive && !this._inCombat) return;

                            const d = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                            if (d < minDist) {
                                minDist = d;
                                closest = p;
                            }
                        });
                    }
                }
            }
        } else {
            // Fallback: Búsqueda lineal global para rangos extremos (Hordas, Mapas de Evento o Visión Extrema)
            const targetList = Object.values(players || {});
            
            for (const p of targetList) {
                // v269.71: Ignorar jugadores si no soy agresivo (considerando ambiente extremo) y no estoy en combate
                if (!this.enemy.isAggressive && !this._inCombat) continue;
                
                // v266.999: Búsqueda Global (Si el jugador está en una zona extrema, el bicho lo detecta)
                let pZone = parseInt(p.zone);
                if (isNaN(pZone)) {
                    if (typeof p.zone === 'string' && p.zone.startsWith('extract_')) {
                        pZone = parseInt(p.zone.split('_')[1]) || 10;
                    } else if (typeof p.zone === 'string' && p.zone.startsWith('dungeon')) {
                        pZone = 99;
                    } else {
                        pZone = 0;
                    }
                }

                let eZone = parseInt(this.enemy.zone);
                if (isNaN(eZone)) {
                    if (typeof this.enemy.zone === 'string' && this.enemy.zone.startsWith('extract_')) {
                        eZone = parseInt(this.enemy.zone.split('_')[1]) || 10;
                    } else if (typeof this.enemy.zone === 'string' && this.enemy.zone.startsWith('dungeon')) {
                        eZone = 99;
                    } else {
                        eZone = 0;
                    }
                }
                
                // Verificamos si la zona del JUGADOR es extrema
                const pMapCfg = maps[pZone] || maps[pZone.toString()];
                const pIsExtreme = (pMapCfg && pMapCfg.ambience && pMapCfg.ambience.some(a => a.type === 'extreme_aggression'));

                if (!p || p.isDead || p.isInvisible) continue;
                
                // SEGURIDAD/LÓGICA: Jamás targetear jugadores de otra zona distinta (evita ataques cross-zone)
                const isSameZone = (normalizeZone(p.zone) === normalizeZone(this.enemy.zone));
                if (!isSameZone) continue;

                const d = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                if (d < minDist) {
                    minDist = d;
                    closest = p;
                }
            }
        }
        return closest;
    },

    _selectTargets(players, fireRange, count, mode, mech) {
        const mechCfg = mech || {};
        // v416.0: Por defecto la autoridad de mecánicas apunta al player con Más Agro ("highest_threat")
        const selMode = mode || "highest_threat";
        const selCount = Math.max(1, parseInt(count, 10) || 1);
        const enemyFireRange = Number(this.config?.fireRange || this.enemy?.fireRange || 800);
        const effFireRange = (fireRange !== undefined && Number(fireRange) > 0) ? Number(fireRange) : enemyFireRange;

        let pool = Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.inStrangeDimension && !p.isInvulnerable);
        pool = pool.filter(p => Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y) <= effFireRange);
        if (pool.length === 0) return [];

        // Helper autoritativo para consultar el nivel de agro/amenaza del jugador frente a este enemigo
        const getThreat = (p) => {
            if (!p || !p.socketId) return 0;
            const tt = this.threatTable || (this.enemy && this.enemy.threatTable);
            if (!tt) return 0;
            // Si el jugador provocó con Taunt activo, su prioridad de agro es máxima absoluta
            if (tt.tauntTargetId && p.socketId === tt.tauntTargetId && Date.now() < (tt.tauntEndTime || 0)) {
                return Infinity;
            }
            if (typeof tt.getThreat === 'function') {
                return tt.getThreat(p.socketId);
            }
            const entry = tt.entries && tt.entries.get(p.socketId);
            return (entry && typeof entry.threat === 'number') ? entry.threat : 0;
        };

        // v410.6: Modo "Por Color de Esfera": solo jugadores con esferas del color elegido,
        // priorizando al que tenga MÁS esferas de ese color (ej: el que más esferas verdes tiene)
        if (selMode === "sphere_color") {
            const sphereColor = sphereUtils.normalizeSphereColor(mechCfg.targetSphereColor);
            if (sphereColor) {
                pool = pool.filter(p => this._playerSphereColorCount(p, sphereColor) > 0);
                if (pool.length === 0) return [];
                pool.sort((a, b) => this._playerSphereColorCount(b, sphereColor) - this._playerSphereColorCount(a, sphereColor));
                return pool.slice(0, Math.min(selCount, pool.length));
            }
            // Sin color configurado -> cae a Más Agro (fallback)
        }

        if (selMode === "highest_threat" || selMode === "more_aggro") {
            // Más Agro: mayor amenaza acumulada; desempate por proximidad
            pool.sort((a, b) => {
                const diff = getThreat(b) - getThreat(a);
                if (diff !== 0) return diff;
                return Math.hypot(a.x - this.enemy.x, a.y - this.enemy.y) - Math.hypot(b.x - this.enemy.x, b.y - this.enemy.y);
            });
        } else if (selMode === "lowest_threat" || selMode === "less_aggro") {
            // Menos Agro: menor amenaza acumulada; desempate por proximidad
            pool.sort((a, b) => {
                const diff = getThreat(a) - getThreat(b);
                if (diff !== 0) return diff;
                return Math.hypot(a.x - this.enemy.x, a.y - this.enemy.y) - Math.hypot(b.x - this.enemy.x, b.y - this.enemy.y);
            });
        } else if (selMode === "proximity" || selMode === "nearest") {
            pool.sort((a, b) => Math.hypot(a.x - this.enemy.x, a.y - this.enemy.y) - Math.hypot(b.x - this.enemy.x, b.y - this.enemy.y));
        } else if (selMode === "random") {
            for (let i = pool.length - 1; i > 0; i--) {
                const j = Math.floor(Math.random() * (i + 1));
                [pool[i], pool[j]] = [pool[j], pool[i]];
            }
        } else if (selMode === "farthest") {
            pool.sort((a, b) => Math.hypot(b.x - this.enemy.x, b.y - this.enemy.y) - Math.hypot(a.x - this.enemy.x, a.y - this.enemy.y));
        } else if (selMode === "lowest_hp") {
            pool.sort((a, b) => (a.hp / Math.max(1, a.maxHp)) - (b.hp / Math.max(1, b.maxHp)));
        } else if (selMode === "highest_hp") {
            pool.sort((a, b) => (b.hp / Math.max(1, b.maxHp)) - (a.hp / Math.max(1, a.maxHp)));
        } else if (selMode === "max_hp") {
            pool.sort((a, b) => (b.maxHp || 0) - (a.maxHp || 0));
        } else if (selMode === "missing_hp") {
            pool.sort((a, b) => ((b.maxHp || 0) - (b.hp || 0)) - ((a.maxHp || 0) - (a.hp || 0)));
        } else if (selMode === "highest_damage") {
            const dmgMap = this.enemy.playerDamage || {};
            pool.sort((a, b) => (dmgMap[b.socketId] || 0) - (dmgMap[a.socketId] || 0));
        } else if (selMode === "highest_heal") {
            pool.sort((a, b) => (b.healingDoneTotal || 0) - (a.healingDoneTotal || 0));
        } else if (selMode === "highest_shield") {
            pool.sort((a, b) => (b.shield || 0) - (a.shield || 0));
        } else { 
            // Fallback por defecto: Si nunca se configuró nada, SIEMPRE al player con Más Agro
            pool.sort((a, b) => {
                const diff = getThreat(b) - getThreat(a);
                if (diff !== 0) return diff;
                return Math.hypot(a.x - this.enemy.x, a.y - this.enemy.y) - Math.hypot(b.x - this.enemy.x, b.y - this.enemy.y);
            });
        }
        return pool.slice(0, Math.min(selCount, pool.length));
    },

    // Cantidad de esferas de UN color específico que tiene el jugador
    _playerSphereColorCount(p, color) {
        if (!p || !Array.isArray(p.spheres)) return 0;
        let count = 0;
        for (const s of p.spheres) {
            if (!s || typeof s !== 'object') continue;
            const c = sphereUtils.getSphereColor(s);
            if (c && c === color) count++;
        }
        return count;
    },

    // ¿El jugador tiene al menos una esfera del color indicado (roja/azul/verde/amarilla)?
    _playerHasSphereColor(p, color) {
        return this._playerSphereColorCount(p, color) > 0;
    },

    // Selecciona N objetivos para la lluvia de meteoritos según el criterio configurado
    _selectMeteorTargets(players, fireRange, count, mode, mech) {
        const configVision = this.config ? Number(this.config.visionRange) : 0;
        const enemyVisionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy?.isHorde ? 10000 : (this.enemy?.visionRange ? Number(this.enemy.visionRange) : 800)));
        const effRange = (fireRange !== undefined && Number(fireRange) > 0) ? Number(fireRange) : enemyVisionRange;
        return this._selectTargets(players, effRange, count, mode, mech || {});
    },

    // Aplica debuffs configurables (Modularizado en mechanics/BossMeteorMechanics.js)
    _applyMeteorDebuffs(p, mech, io) {
        return meteorMechanics._applyMeteorDebuffs.call(this, p, mech, io);
    },

    // v500.0: Evaluador de Condiciones de Fases Dinámicas
    // Determina qué fase del movementPhases[] debería estar activa según condiciones.
    // Retorna el índice de la primera fase cuyas condiciones se cumplen, priorizando las condicionales sobre las de por defecto.
    _evaluatePhaseConditions(phases, now, hpPercent, shieldPercent) {
        let fallbackIndex = 0;
        // Encontrar la primera fase sin condiciones como fallback (por defecto la 0)
        for (let i = 0; i < phases.length; i++) {
            if (!phases[i].conditions) {
                fallbackIndex = i;
                break;
            }
        }

        // Buscar primero alguna fase con condiciones que se cumpla
        for (let i = 0; i < phases.length; i++) {
            const p = phases[i];
            if (!p.conditions) continue; // Evaluar primero las que tienen condiciones

            const c = p.conditions;
            let matches = true;

            // engagement check: idle / combat / returning (evaluado contra combate con jugadores)
            if (c.engagement) {
                if (c.engagement === 'idle' && this._inPlayerCombat) matches = false;
                if (c.engagement === 'combat' && !this._inPlayerCombat) matches = false;
                if (c.engagement === 'returning' && !this.enemy.returningToSpawn) matches = false;
            }
            if (!matches) continue;

            // HP check
            if (c.hpPercentBelow !== undefined && c.hpPercentBelow !== null) {
                if (hpPercent > c.hpPercentBelow) continue;
            }

            // Shield check
            if (c.shieldPercentBelow !== undefined && c.shieldPercentBelow !== null) {
                if (shieldPercent > c.shieldPercentBelow) continue;
            }

            // Tiempo en combate check
            if (c.timeInCombatMs !== undefined && c.timeInCombatMs !== null) {
                const combatTime = now - (this.enemy.chaseStartTime || now);
                if (combatTime < c.timeInCombatMs) continue;
            }

            // Tiempo desde spawn check
            if (c.timeSinceSpawnMs !== undefined && c.timeSinceSpawnMs !== null) {
                const spawnElapsed = now - (this.enemy.spawnTime || now);
                if (spawnElapsed < c.timeSinceSpawnMs) continue;
            }

            return i; // La primera fase con condiciones que se cumpla gana
        }
        return fallbackIndex; // Fallback si no se cumple ninguna con condiciones
    }
};
