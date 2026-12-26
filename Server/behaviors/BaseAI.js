const sphereUtils = require('../systems/equipRequirements');
const { checkAndProcessDeathDrop } = require('../systems/deathDropHelper');
const { computeSplitDamage, recordPlayerDamageHit, emitDeathRecap } = require('../systems/deathRecap');
const altarDefenseManager = require('../systems/altarDefenseManager');
const { recordPlayerCombat } = require('../utils/partyUtils');

const { normalizeZone, isSafeZone } = require('../utils/zoneUtils');
const stealMechanics = require('./mechanics/BossStealMechanics');
const meteorMechanics = require('./mechanics/BossMeteorMechanics');
const offensiveMechanics = require('./mechanics/BossOffensiveMechanics');
const defenseMechanics = require('./mechanics/BossDefenseMechanics');
const puzzleMechanics = require('./mechanics/BossPuzzleMechanics');
// v901.0: Bola de Fuego Dinámica
const fireballMechanics = require('./mechanics/FireballMechanics');
// v415.0: Latigo Dominante
const whipSummonMechanics = require('./mechanics/WhipSummonMechanics');
// v900.0: Dimensión Extraña
const strangeDimensionMechanics = require('./mechanics/StrangeDimensionMechanics');
const sobrecargaMechanics = require('./mechanics/SobrecargaMechanics');
// v902.0: Enraizada (raíces que inmovilizan)
const enraizadaMechanics = require('./mechanics/EnraizadaMechanics');
// v903.0: El Juicio del Coloso (tanque con mayor Vida Máxima sostiene el ancla)
const tankJudgmentMechanics = require('./mechanics/TankJudgmentMechanics');
const healerTotemsMechanics = require('./mechanics/HealerTotemsMechanics');
// Debuffs declarativos centralizados (bleed/poison/stun/slow/root/silence)
const { applyDebuffsList } = require('../utils/debuffUtils');
const { ThreatTable } = require('../systems/ThreatTable');

const movementBehaviors = require('./movement/MovementBehaviors');
const targetingAndPhases = require('./mechanics/TargetingAndPhases');
const defensiveAuraMechanics = require('./mechanics/DefensiveAuraMechanics');
const specialAttackMechanics = require('./mechanics/SpecialAttackMechanics');

class BaseAI {
    constructor(enemy, config, state) {
        Object.defineProperty(this, 'enemy', { value: enemy, enumerable: false, writable: true, configurable: true });
        Object.defineProperty(this, 'state', { value: state, enumerable: false, writable: true, configurable: true });
        this.config = config;
        this.lastAction = 0;
        this._isDefenseSkillActive = false; // v269.195: Flag interno único para IA
        this._currentPhaseIndex = 0; // v500.0: Índice de fase dinámica activa
        this._lastMovementType = null; // v500.0: Último tipo de movimiento asignado
        this.baseConfig = { ...config }; // v500.1: Guardar copia de configuración base
        if (!this.enemy.threatTable) {
            const table = new ThreatTable(this.enemy, this.state);
            Object.defineProperty(this.enemy, 'threatTable', {
                value: table,
                enumerable: false,
                writable: true,
                configurable: true
            });
        }
        this.threatTable = this.enemy.threatTable;
        this.activeTarget = null;
        Object.defineProperty(this, '_timers', { value: new Set(), enumerable: false, writable: true, configurable: true });
    }

    _scheduleTimeout(fn, ms) {
        const t = setTimeout(() => {
            if (this._timers) this._timers.delete(t);
            try { fn(); } catch (err) { console.error('[AI-TIMER-ERR]', err.message); }
        }, ms);
        if (this._timers) this._timers.add(t);
        return t;
    }

    cleanUp(io) {
        if (this._cleanedUp) return;
        this._cleanedUp = true;

        // 1. Cancelar todos los timers registrados por esta IA o sus mecánicas
        if (this._timers) {
            for (const t of this._timers) {
                try { clearTimeout(t); } catch {}
            }
            this._timers.clear();
        }
        if (this.enemy && this.enemy._hookSafetyTimeout) {
            try { clearTimeout(this.enemy._hookSafetyTimeout); } catch {}
            this.enemy._hookSafetyTimeout = null;
        }

        const players = (this.state && this.state.players) ? this.state.players : {};
        const zoneRoom = this.enemy ? `zone_${this.enemy.zone}` : null;

        // 2. Liberar jugadores atrapados en Dimensión Extraña (evita God Mode permanente)
        if (this.enemy && this.enemy.strangeDimensionState) {
            for (const mId of Object.keys(this.enemy.strangeDimensionState)) {
                const st = this.enemy.strangeDimensionState[mId];
                if (!st) continue;
                if (Array.isArray(st.capturedTargets)) {
                    for (const tId of st.capturedTargets) {
                        const pObj = players[tId];
                        if (pObj) {
                            pObj.inStrangeDimension = false;
                            pObj.isInvulnerable = false;
                            if (io) {
                                io.to(`zone_${pObj.zone}`).emit('playerStatSync', {
                                    id: tId,
                                    inStrangeDimension: false,
                                    isInvulnerable: false
                                });
                            }
                        }
                    }
                    st.capturedTargets = [];
                }
                if (st.isActive && io && zoneRoom) {
                    io.to(zoneRoom).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        mId,
                        action: 'strange_dimension_expire',
                        type: 'strange_dimension',
                        silent: true
                    });
                }
                st.isActive = false;
                st.isCharging = false;
            }
        }

        // 3. Limpiar Healer Totems huérfanos en state.healerTotemTargets y state.enemies
        if (this.enemy && this.enemy.healerTotemsState) {
            for (const mId of Object.keys(this.enemy.healerTotemsState)) {
                const st = this.enemy.healerTotemsState[mId];
                if (st && st.totemTargetId) {
                    const tid = st.totemTargetId;
                    if (this.state && this.state.healerTotemTargets) delete this.state.healerTotemTargets[tid];
                    if (this.state && this.state.enemies) delete this.state.enemies[tid];
                    if (io && zoneRoom) {
                        io.to(zoneRoom).emit('serverEnemyAction', {
                            id: this.enemy.id,
                            action: 'healer_totems_remove_target',
                            mId,
                            targetId: tid,
                            silent: true
                        });
                        io.to(zoneRoom).emit('removeEntity', { id: tid });
                    }
                    st.totemTargetId = null;
                }
            }
        }
    }

    toJSON() {
        return undefined; // Previene serialización accidental y referencias circulares
    }

    // v_fix_dead: Helper centralizado para matar jugadores desde IA de bosses
    // Garantiza que checkAndProcessDeathDrop se llame siempre (drop de items en mapas full_drop/partial_drop/inferno)
    _killPlayer(p, io) {
        if (p.isDead) return; // Ya estaba muerto, no re-procesar
        p.isDead = true;
        checkAndProcessDeathDrop(p, io, this.state);
        emitDeathRecap(p, io, this.state, {
            attackerName: this.config?.name || this.enemy?.name || 'Enemigo',
            attackerKind: 'enemy',
            sourceName: 'Ataque Mortal',
            sourceCategory: 'mechanic',
            damage: 0
        });
    }

    _recordRecapHit(p, dmg, sourceId, sourceName = null) {
        if (!p || !dmg || dmg <= 0) return;
        const split = computeSplitDamage(p, dmg);
        recordPlayerDamageHit(p, {
            attackerId: this.enemy?.id || 'enemy',
            attackerName: this.config?.name || this.enemy?.name || null,
            attackerKind: 'enemy',
            sourceId: sourceId || 'mechanic',
            sourceName: sourceName || null,
            sourceCategory: 'mechanic',
            shieldDmg: split.shieldDmg,
            hpDmg: split.hpDmg
        }, this.state);
    }

    // v900.2: Helper autoritativo para ubicar el Altar del mapa
    _getAltarTarget() {
        if (this.state && this.state.altarState && this.state.altarState.x !== undefined && this.state.altarState.y !== undefined) {
            const hp = Number(this.state.altarState.hp);
            if (isNaN(hp) || hp > 0) {
                return {
                    id: "altar",
                    x: Number(this.state.altarState.x),
                    y: Number(this.state.altarState.y),
                    colWidth: Number(this.state.altarState.colWidth) || 380,
                    colHeight: Number(this.state.altarState.colHeight) || 270,
                    radius: Number(this.state.altarState.radius) || 380,
                    hp: !isNaN(hp) && hp > 0 ? hp : 10000,
                    isDead: false,
                    isInvisible: false
                };
            }
        }

        const maps = (this.state && this.state.SERVER_CONFIG) ? (this.state.SERVER_CONFIG.mapsConfig || this.state.SERVER_CONFIG.maps || {}) : {};
        const mapCfg = maps[this.enemy.zone] || (this.enemy.zone !== undefined ? maps[this.enemy.zone.toString()] : null);
        const altarObj = (mapCfg && Array.isArray(mapCfg.objects)) ? mapCfg.objects.find(o => o.type === 'altar') : null;
        if (altarObj && altarObj.x !== undefined && altarObj.y !== undefined) {
            return {
                id: "altar",
                x: Number(altarObj.x),
                y: Number(altarObj.y),
                radius: 160,
                hp: 10000,
                isDead: false,
                isInvisible: false
            };
        }

        const altarDefenseConfig = this.state && this.state.SERVER_CONFIG && this.state.SERVER_CONFIG.gameModes && this.state.SERVER_CONFIG.gameModes.altar_defense;
        if (altarDefenseConfig && altarDefenseConfig.altarPos && altarDefenseConfig.altarPos.x !== undefined) {
            return {
                id: "altar",
                x: Number(altarDefenseConfig.altarPos.x),
                y: Number(altarDefenseConfig.altarPos.y),
                radius: 160,
                hp: Number(altarDefenseConfig.altarHp) || 10000,
                isDead: false,
                isInvisible: false
            };
        }

        if (Number(this.enemy.zone) === 11) {
            return {
                id: "altar",
                x: 4793.18,
                y: 3943.4,
                radius: 160,
                hp: 10000,
                isDead: false,
                isInvisible: false
            };
        }

        return null;
    }

    // v900.1: Helpers unificados de activación (genérico por CD o HP, soporta interval 0 = startDelay+cooldown)
    _getRawInterval(mech) {
        if (mech.activationIntervalMs === undefined || mech.activationIntervalMs === null || mech.activationIntervalMs === '') return 0;
        const v = Number(mech.activationIntervalMs);
        return isNaN(v) ? 0 : v;
    }
    _getEffectiveInterval(mech) {
        const raw = this._getRawInterval(mech);
        if (raw > 0) return raw;
        const cd = Number(mech.cooldown !== undefined ? mech.cooldown : (mech.fireRate !== undefined ? mech.fireRate : 5000));
        if (isNaN(cd) || cd < 0) return 0;
        return cd;
    }
    _getHPThresholds(mech) {
        if (Array.isArray(mech.activationHPs) && mech.activationHPs.length > 0) {
            return mech.activationHPs.map(Number).filter(v => !isNaN(v));
        }
        if (mech.activationHP !== undefined && mech.activationHP !== null && mech.activationHP !== '') {
            const v = Number(mech.activationHP);
            if (!isNaN(v)) return [v];
        }
        // Compat legacy single HP field or default
        return [50];
    }
    // Gate genérico para cualquier mecánica (respeta hp fix: permite re-disparo tras cooldown aunque hp siga por debajo)
    _passesActivationGate(mech, state, now, hpPercent) {
        // Si la mecánica no declara activationMode (configs viejas) => siempre activa (compat)
        if (!mech || mech.activationMode === undefined) {
            // Compat: si tiene legacy activationHP singular y sin mode, tratar como hp
            if (mech.activationHP !== undefined) {
                const thresholds = this._getHPThresholds(mech);
                if (!state.triggeredHPs) state.triggeredHPs = {};
                // Reset si sube por encima
                for (const hpVal of thresholds) {
                    if (hpPercent > hpVal && state.triggeredHPs[hpVal]) state.triggeredHPs[hpVal] = false;
                }
                if (now < (state.nextReadyTime || 0)) return false;
                for (const hpVal of thresholds) {
                    if (hpPercent <= hpVal) {
                        state.triggeredHPs[hpVal] = true;
                        return true;
                    }
                }
                return false;
            }
            return true;
        }
        const mode = mech.activationMode;
        if (mode === 'time') {
            if (now < (state.nextReadyTime || 0)) return false;
            // En modo tiempo, no hay check de HP, solo timer (startDelay+interval/cooldown manejado fuera)
            return true;
        } else {
            // Modo HP (preserva fix 22/08: re-armable tras cooldown)
            const thresholds = this._getHPThresholds(mech);
            if (!state.triggeredHPs) state.triggeredHPs = {};
            for (const hpVal of thresholds) {
                if (hpPercent > hpVal && state.triggeredHPs[hpVal]) state.triggeredHPs[hpVal] = false;
            }
            if (now < (state.nextReadyTime || 0)) return false;
            for (const hpVal of thresholds) {
                if (hpPercent <= hpVal) {
                    state.triggeredHPs[hpVal] = true;
                    return true;
                }
            }
            return false;
        }
    }

    update(grid, players, now, io) {
        const cfg = this.config;
        if (!cfg) return;

        // v3.0: Soporte de Leash Range (Rango de Retorno al Spawn) e Interrupción de Retorno
        if (this.enemy.startX === undefined) this.enemy.startX = this.enemy.x;
        if (this.enemy.startY === undefined) this.enemy.startY = this.enemy.y;

        const leashRange = Number(cfg.leashRange) || 0;

        // v266.999: Detección de Agresividad Extrema Ambiental (Búsqueda Ultra-Robusta)
        let zoneId = this.enemy.zone;
        if (typeof zoneId === 'string' && zoneId.startsWith('extract_')) {
            zoneId = parseInt(zoneId.split('_')[1]) || 10;
        } else if (typeof zoneId === 'string' && zoneId.startsWith('dungeon')) {
            zoneId = 99;
        }
        const currentConfig = (this.state && this.state.SERVER_CONFIG) ? this.state.SERVER_CONFIG : {};
        const maps = currentConfig.mapsConfig || currentConfig.maps || currentConfig.mapData || {};
        
        // Intentar encontrar el mapa por ID (2), String ("2") o Nombre ("Mapa 2")
        let mapCfg = maps[zoneId] || (zoneId !== undefined ? maps[zoneId.toString()] : null);
        if (!mapCfg && zoneId !== undefined) {
            mapCfg = Object.values(maps).find(m => m.name === zoneId || m.name === `Mapa ${zoneId}` || m.name === zoneId.toString());
        }

        const extremeAggro = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'extreme_aggression') : null;
        const multiplicadorMech = (mapCfg && Array.isArray(mapCfg.ambience)) ? mapCfg.ambience.find(a => a.type === 'multiplicador') : null;
        const multiplicadorMult = multiplicadorMech ? (parseFloat(multiplicadorMech.multiplier) || 1) : 1;
        
        this.ambienceBoost = extremeAggro || null;
        this.multiplicadorMult = multiplicadorMult;
        this.damageMult = (extremeAggro ? (parseFloat(extremeAggro.damageMult) || 1) : 1) * multiplicadorMult;
        
        // v266.999: Si hay ambiente extremo, el bicho ES agresivo por definición
        const isAggressive = (this.ambienceBoost) ? true : (cfg.aggressive === true);
        this.enemy.isAggressive = isAggressive; // Restaurar propiedad para otros sistemas

        // Inyectar velocidad ambiental dinámicamente según fase modular
        if (!this._baseSpeed) this._baseSpeed = (cfg.movementPhases && cfg.movementPhases[0]) ? (Number(cfg.movementPhases[0].speed) * 0.033) : 0;
        const speedMult = (this.ambienceBoost ? (parseFloat(this.ambienceBoost.speedMult) || 1) : 1) * multiplicadorMult;
        cfg.speed = this._baseSpeed * speedMult;
        
        // v266.580: Inicialización de seguridad para nuevos enemigos
        if (this.enemy.lastSuccessHit === undefined) this.enemy.lastSuccessHit = 0;
        if (this.enemy.lastHit === undefined) this.enemy.lastHit = 0;

        // v500.4: Determinar estado de combate real contra jugadores (recibió/hizo daño o provocación activa)
        const combatTimeout = cfg.chaseIdleTimeout !== undefined ? Number(cfg.chaseIdleTimeout) : 5000;
        const playerCombatActive = ((now - (this.enemy.lastHit || 0)) < combatTimeout) ||
                                   ((now - (this.enemy.lastSuccessHit || 0)) < combatTimeout) ||
                                   (this.enemy.forcedTarget && players[this.enemy.forcedTarget] && now < this.enemy.tauntEndTime);

        // v500.5: Si hay combate activo contra jugador y el enemigo tiene mecánica de Altar o estaba en retorno, cancelar returningToSpawn
        const phasesListEarly = cfg.movementPhases || [];
        const hasAltarEarly = Boolean(
            (this.state.SERVER_CONFIG && this.state.SERVER_CONFIG.gameModes && this.state.SERVER_CONFIG.gameModes.altar_defense && this.state.SERVER_CONFIG.gameModes.altar_defense.maps && this.state.SERVER_CONFIG.gameModes.altar_defense.maps.map(Number).includes(Number(this.enemy.zone))) ||
            phasesListEarly.some(p => p.type === 'altar_rush') ||
            cfg.movementAI === 'altar_rush' ||
            this.enemy.focusTarget === 'altar' ||
            this.enemy.focusTarget === 'altar_aggro'
        );
        if (playerCombatActive && (hasAltarEarly || this.enemy.returningToSpawn)) {
            this.enemy.returningToSpawn = false;
        }

        this._inPlayerCombat = (!this.enemy.returningToSpawn) && Boolean(playerCombatActive);

        // v500.4: Evaluar Fases Dinámicas de Movimiento al inicio del ciclo de IA
        const phases = cfg.movementPhases || [];
        if (phases.length > 0) {
            const hpPercent = (this.enemy.hp / this.enemy.maxHp) * 100;
            const shieldPercent = this.enemy.maxShield > 0 ? (this.enemy.shield / this.enemy.maxShield) * 100 : 100;
            const newPhaseIndex = this._evaluatePhaseConditions(phases, now, hpPercent, shieldPercent);

            if (newPhaseIndex !== (this.enemy._currentPhaseIndex !== undefined ? this.enemy._currentPhaseIndex : -1)) {
                this.enemy._currentPhaseIndex = newPhaseIndex;
                this._currentPhaseIndex = newPhaseIndex;
                const newPhase = phases[newPhaseIndex];

                this.config = { ...this.baseConfig };

                if (newPhase) {
                    const phaseKeys = ['speed', 'stopDist', 'idealDist', 'orbitRadius',
                        'chargeCooldown', 'amplitude', 'frequency', 'patrolRange',
                        'changeTrigger', 'changeInterval', 'changeType', 'duration',
                        'explosionDamage', 'activationHP', 'explodeOnDeath', 'radius',
                        'speedBonus', 'intervalMs', 'affectsEnemies', 'affectsBosses',
                        'visionRange', 'targetPriority'];
                    phaseKeys.forEach(k => {
                        if (newPhase[k] !== undefined) {
                            if (k === 'speed') {
                                this.config[k] = newPhase[k] * 0.033;
                                this._baseSpeed = this.config[k];
                            } else {
                                this.config[k] = newPhase[k];
                            }
                        }
                    });

                    const newType = newPhase.type;
                    if (newType && newType !== this._lastMovementType) {
                        this._lastMovementType = newType;
                        this.enemy.movementType = newType;
                    }

                    if (io) {
                        io.to(`zone_${this.enemy.zone}`).emit('enemyPhaseChange', {
                            id: this.enemy.id,
                            phaseIndex: newPhaseIndex,
                            phaseType: newPhase.type,
                            totalPhases: phases.length
                        });
                    }
                }
            }
        }

        // Búsqueda de objetivo potencial (Visión Pasiva)
        let potentialTarget = this.getNearestPlayer(grid, players);
        
        // Lógica de AGRO (Quién tiene la atención del bicho)
        let activeTarget = null;
        let isRevenge = false;

        const phasesList = cfg.movementPhases || [];
        const hasAltarPhase = phasesList.some(p => p.type === 'altar_rush');
        const altarDefenseConfig = this.state.SERVER_CONFIG && this.state.SERVER_CONFIG.gameModes && this.state.SERVER_CONFIG.gameModes.altar_defense;
        const isAltarZone = altarDefenseConfig && altarDefenseConfig.maps && altarDefenseConfig.maps.map(Number).includes(Number(this.enemy.zone));
        const focusTarget = this.enemy.focusTarget || 'players'; // 'players' o 'altar'

        // Detectar tipo de fase de movimiento activa
        const currentActivePhase = phasesList[this.enemy._currentPhaseIndex || 0];
        const activeMovType = currentActivePhase ? currentActivePhase.type : (cfg.movementAI || 'chase');
        const isAltarRush = activeMovType === 'altar_rush' || cfg.movementAI === 'altar_rush';
        const hasAltarMechanic = Boolean(isAltarZone || isAltarRush || hasAltarPhase || cfg.movementAI === 'altar_rush' || focusTarget === 'altar' || focusTarget === 'altar_aggro');

        // 1. EVALUAR AMENAZA AUTORITATIVA (Sistema de Agro AAA)
        // Consulta la tabla de amenaza (Daño, Curación, Tanqueo/Mitigación, Taunt e Histéresis de Peel)
        if (this.threatTable) {
            const threatTopPlayer = this.threatTable.getTopThreatTarget(players);
            if (threatTopPlayer) {
                activeTarget = threatTopPlayer;
                isRevenge = true;
            }
        }

        // 1.1 REGLA PRIORITARIA: Provocación (Taunt)
        if (!activeTarget && this.enemy.forcedTarget && players[this.enemy.forcedTarget] && now < this.enemy.tauntEndTime) {
            const tauntPlayer = players[this.enemy.forcedTarget];
            if (!tauntPlayer.isDead && !tauntPlayer.isInvisible) {
                activeTarget = tauntPlayer;
            }
        }

        // 1.5. PRIORIDAD EN COMBATE ACTIVO CONTRA JUGADOR:
        // Si el enemigo está en combate con jugador (daño recibido/realizado reciente), enfocar al agresor
        // o al jugador más cercano dentro del rango de visión, incluso si el objetivo pasivo fuera el Altar.
        if (!activeTarget && this._inPlayerCombat) {
            if (this.enemy.lastHitter && players[this.enemy.lastHitter]) {
                const p = players[this.enemy.lastHitter];
                if (!p.isDead && !p.isInvisible) {
                    activeTarget = p;
                    isRevenge = true;
                }
            }
            if (!activeTarget && potentialTarget && !potentialTarget.isDead && !potentialTarget.isInvisible) {
                const configVision = cfg ? Number(cfg.visionRange) : 0;
                const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy.isHorde ? 10000 : 800));
                const distToP = Math.hypot(potentialTarget.x - this.enemy.x, potentialTarget.y - this.enemy.y);
                if (distToP <= visionRange) {
                    activeTarget = potentialTarget;
                }
            }
        }

        // 2. Si NO está en combate con jugador y la fase activa es 'altar_rush' o el foco de la oleada es 'altar', ir al Altar
        if (!activeTarget && (isAltarRush || focusTarget === 'altar')) {
            const altarTarget = this._getAltarTarget();
            if (altarTarget) {
                activeTarget = altarTarget;
            }
        }

        // 2.5. Si la fase es 'nearest_target', buscar el objetivo más cercano dentro del radio en px configurado
        if (!activeTarget && activeMovType === 'nearest_target') {
            const configuredVision = this.config.visionRange !== undefined ? Number(this.config.visionRange) : (cfg.visionRange ? Number(cfg.visionRange) : 800);
            const searchRadius = this.ambienceBoost ? 50000 : (configuredVision > 0 ? configuredVision : 800);
            const priority = this.config.targetPriority || 'all'; // 'all', 'players_only', 'altar_only'
            
            let bestTarget = null;
            let bestDist = searchRadius;

            // Revisar jugadores
            if (priority !== 'altar_only' && potentialTarget && !potentialTarget.isDead && !potentialTarget.isInvisible) {
                const distP = Math.hypot(potentialTarget.x - this.enemy.x, potentialTarget.y - this.enemy.y);
                if (distP <= bestDist) {
                    bestDist = distP;
                    bestTarget = potentialTarget;
                }
            }

            // Revisar venganza si hay agresor
            if (priority !== 'altar_only' && this.enemy.lastHitter && players[this.enemy.lastHitter]) {
                const p = players[this.enemy.lastHitter];
                if (!p.isDead && !p.isInvisible) {
                    const distHitter = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                    if (distHitter <= searchRadius) {
                        bestTarget = p;
                        isRevenge = true;
                    }
                }
            }

            // Revisar altar
            if (priority !== 'players_only') {
                const altarTarget = this._getAltarTarget();
                if (altarTarget) {
                    const distAltar = Math.hypot(altarTarget.x - this.enemy.x, altarTarget.y - this.enemy.y);
                    if (distAltar <= bestDist) {
                        bestDist = distAltar;
                        bestTarget = altarTarget;
                    }
                }
            }

            if (bestTarget) {
                activeTarget = bestTarget;
            }
        }

        // 2.7. Si el foco es Altar con Aggro (prioriza jugadores, y solo va al altar si tiene movimiento altar_rush o foco)
        if (!activeTarget && focusTarget === 'altar_aggro') {
            let playerTarget = null;
            
            // A. Primero revisar si hay un agresor por venganza activa
            if (this.enemy.lastHitter && players[this.enemy.lastHitter]) {
                const idleTime = now - (this.enemy.lastHit || 0);
                const idleLimit = (this.ambienceBoost) ? 30000 : (cfg.chaseIdleTimeout || 10000); 
                if (idleTime < idleLimit) {
                    const p = players[this.enemy.lastHitter];
                    if (!p.isDead && !p.isInvisible) {
                        playerTarget = p;
                        isRevenge = true;
                    }
                }
            }
            
            // B. Si no hay venganza, buscar el jugador más cercano en el rango de visión
            if (!playerTarget && potentialTarget) {
                const distToPlayer = Math.hypot(potentialTarget.x - this.enemy.x, potentialTarget.y - this.enemy.y);
                const configVision = cfg ? Number(cfg.visionRange) : 0;
                const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy.isHorde ? 10000 : 800));
                if (distToPlayer <= visionRange && !potentialTarget.isDead && !potentialTarget.isInvisible) {
                    playerTarget = potentialTarget;
                }
            }
            
            if (playerTarget) {
                activeTarget = playerTarget;
            } else if (isAltarRush) {
                // Solo si el enemigo tiene configurado avanzar al altar irá hacia el altar
                const altarTarget = this._getAltarTarget();
                if (altarTarget) {
                    activeTarget = altarTarget;
                }
            }
        }

        // 3. Si el foco es Players (o si el altar ya fue destruido), aplicar agro de represalia y proximidad
        if (!activeTarget) {
            // REPRESALIA: Prioridad al que me pegó (Si el idleLimit no expiró)
            if (this.enemy.lastHitter && players[this.enemy.lastHitter]) {
                const p = players[this.enemy.lastHitter];
                const idleTime = now - (this.enemy.lastHit || 0);
                // Si chaseIdleTimeout es 0 o no está definido para Bosses, desactivar timeout de abandono (0)
                // de lo contrario, minions normales tienen fallback de 10000ms.
                const isBoss = !!cfg.isBoss;
                const idleLimit = cfg.chaseIdleTimeout !== undefined ? Number(cfg.chaseIdleTimeout) : (isBoss ? 0 : 10000);
                
                const distToP = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                const configVision = cfg ? Number(cfg.visionRange) : 0;
                const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy.isHorde ? 10000 : 800));

                const outOfSight = cfg.stopOnOutOfSight && distToP > visionRange;
                const idleExpired = !cfg.chaseUntilDeath && idleLimit > 0 && idleTime >= idleLimit;

                if (!outOfSight && !idleExpired) {
                    activeTarget = p;
                    isRevenge = true;
                } else {
                    this.enemy.lastHitter = null; 
                }
            }

            // PROXIMIDAD: Si soy agresivo y no tengo venganza pendiente, busco al más cercano
            if (!activeTarget && isAggressive && potentialTarget) {
                activeTarget = potentialTarget;
                if (this.threatTable) {
                    this.threatTable.addPullThreat(potentialTarget.socketId, potentialTarget);
                }
            }
        }

        // 4. Si el enemigo tiene movimiento 'altar_rush' configurado y aún no tiene target, apuntar al altar
        if (!activeTarget && isAltarRush) {
            const altarTarget = this._getAltarTarget();
            if (altarTarget) {
                activeTarget = altarTarget;
            }
        }

        // Guardar referencia autoritativa de target activo para BossAI y mecánicas secundarias
        this.activeTarget = activeTarget;
        this.enemy.currentTarget = activeTarget;

        // Manejar el inicio de persecución (chaseStartTime) si hay un target de JUGADOR activo válido
        // v500.4: NO actualizar chaseStartTime si el target es el Altar (para que no active combate contra jugadores)
        const isPlayerTarget = activeTarget && activeTarget.id !== "altar" && !activeTarget.isDead && !activeTarget.isInvisible;
        if (isPlayerTarget) {
            this.enemy.chaseStartTime = now;
        }
        // Al perder el target NO se toca chaseStartTime — queda con el último valor
        // para que el timer de regenDelayMs empiece a contar desde ese momento.

        // v3.0: EVALUAR INTERRUPCIÓN DEL REGRESO AL SPAWN (Soft Leash)
        if (this.enemy.returningToSpawn) {
            // v500.5: Invasores del Altar o enemigos que entran en combate contra jugadores cancelan regreso al spawn inmediatamente
            if (hasAltarMechanic || this._inPlayerCombat || (activeTarget && activeTarget.id === 'altar')) {
                this.enemy.returningToSpawn = false;
            } else if (activeTarget) {
                const targetDistFromSpawn = Math.hypot(activeTarget.x - this.enemy.startX, activeTarget.y - this.enemy.startY);
                const targetDistToEnemy = Math.hypot(activeTarget.x - this.enemy.x, activeTarget.y - this.enemy.y);
                const configVision = cfg ? Number(cfg.visionRange) : 0;
                const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy.isHorde ? 10000 : 800));

                // Si el target está dentro del rango territorial de spawn y está al alcance de visión o le acaba de pegar
                if (targetDistFromSpawn <= leashRange && (targetDistToEnemy < visionRange || isRevenge || activeTarget.id === 'altar')) {
                    this.enemy.returningToSpawn = false; // Interrumpir el regreso
                }
            }
        }

        // v3.0: EVALUAR EXCESO DE RANGO (Leash Range Check)
        // v500.5: Si tiene mecánica de Altar (altar_rush/isAltarZone/etc.), NO evaluar leash respecto a su spawner original
        if (leashRange > 0 && !hasAltarMechanic && !this.enemy.returningToSpawn && !this._isDefenseSkillActive && (!activeTarget || activeTarget.id !== "altar")) {
            const distFromSpawn = Math.hypot(this.enemy.x - this.enemy.startX, this.enemy.y - this.enemy.startY);
            
            // También verificar si el target actual se paró fuera del leashRange del bicho (kiteo)
            let isTargetOutOfLeash = false;
            if (activeTarget) {
                const targetDistFromSpawn = Math.hypot(activeTarget.x - this.enemy.startX, activeTarget.y - this.enemy.startY);
                if (targetDistFromSpawn > leashRange) {
                    isTargetOutOfLeash = true;
                }
            }

            if (distFromSpawn > leashRange || isTargetOutOfLeash) {
                this.enemy.returningToSpawn = true;
                this._interruptActiveMechanics(now, io);
                this.enemy.lastHitter = null; // Olvidar agresor para forzar retorno
                this.enemy.lastHit = 0;
                this.enemy.lastSuccessHit = 0;
                this.enemy.chaseStartTime = 0;
                this.enemy.currentTarget = null;
                this._inCombat = false;
                this._inPlayerCombat = false;
                if (this.threatTable) this.threatTable.reset();
                activeTarget = null;
                this.activeTarget = null;
            }
        }

        // v3.9: Determinar si el bicho está en combate activo
        const lastCombatTime = Math.max(
            this.enemy.lastHit || 0, 
            this.enemy.lastSuccessHit || 0, 
            this.enemy.chaseStartTime || 0
        );
        const delayMs = cfg.regenDelayMs !== undefined ? Number(cfg.regenDelayMs) : (cfg.regenDelaySec !== undefined ? Number(cfg.regenDelaySec) * 1000 : 0);
        
        let inTime = (now - lastCombatTime) < delayMs;

        // Si "stopOnOutOfSight" está activo y no hay ningún target de jugador activo a la vista, o si el agresor está fuera de visión, se anula el tiempo de combate activo inmediatamente
        // v900.2: altar_rush y objetivo Altar NUNCA se anulan por stopOnOutOfSight
        if (cfg.stopOnOutOfSight && !isAltarRush && (!activeTarget || activeTarget.id !== "altar")) {
            const hasVisualTarget = activeTarget && !activeTarget.isDead && !activeTarget.isInvisible;
            if (!hasVisualTarget) {
                inTime = false;
            } else if (this.enemy.lastHitter && players[this.enemy.lastHitter]) {
                const p = players[this.enemy.lastHitter];
                const dist = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                const configVision = cfg ? Number(cfg.visionRange) : 0;
                const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : 800);
                if (dist > visionRange) {
                    inTime = false;
                }
            }
        }

        // En combate estrictamente si ha recibido/hecho daño dentro del delay configurado (o atacando al altar o avanzando al altar)
        const isTargetingAltar = activeTarget && activeTarget.id === "altar";
        this._inCombat = (!this.enemy.returningToSpawn) && (inTime || isTargetingAltar || isAltarRush);

        // Si salimos de combate por expirar el delay de inactividad de daño:
        // - Si el enemigo es agresivo al ver (isAggressive) y el target sigue a la vista en rango, no debe huir; regenerará pero seguirá atacando.
        // - Si no es agresivo o no hay target visual en rango de visión, forzar el retorno al spawn (Evasión).
        if (!this._inCombat && !this.enemy.returningToSpawn) {
            const hasVisualTarget = activeTarget && activeTarget.id !== "altar" && !activeTarget.isDead && !activeTarget.isInvisible;
            let targetInVision = false;
            
            if (hasVisualTarget) {
                const distToTarget = Math.hypot(activeTarget.x - this.enemy.x, activeTarget.y - this.enemy.y);
                const configVision = cfg ? Number(cfg.visionRange) : 0;
                const visionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : 800);
                if (distToTarget <= visionRange) {
                    targetInVision = true;
                }
            }

            const isAltarTarget = activeTarget && activeTarget.id === "altar";
            const shouldEvade = !isAltarTarget && !isAltarRush && !hasAltarMechanic && (!isAggressive || !hasVisualTarget || !targetInVision);

            if (shouldEvade && (this.enemy.lastHitter || activeTarget)) {
                this.enemy.returningToSpawn = true;
                this._interruptActiveMechanics(now, io);
                this.enemy.lastHitter = null;
                this.enemy.lastHit = 0;
                this.enemy.lastSuccessHit = 0;
                this.enemy.chaseStartTime = 0;
                this.enemy.currentTarget = null;
                this._inCombat = false;
                this._inPlayerCombat = false;
                if (this.threatTable) this.threatTable.reset();
                activeTarget = null;
                this.activeTarget = null;
            }
        }

        // v3.9.2: Si no está en combate, no tiene target, no tiene lastHitter, no es prowler/altar_rush/nearest_target y está lejos de su spawn, regresar al spawn de forma segura
        // v500.0: isProwler considera la fase activa actual (no solo phase[0])
        const earlyPhase = (cfg.movementPhases || [])[this.enemy._currentPhaseIndex || 0];
        let isProwler = (cfg.movementAI === 'prowler') || (earlyPhase && earlyPhase.type === 'prowler');
        let isSelfControlledMovement = isProwler || isAltarRush || hasAltarMechanic || (earlyPhase && (earlyPhase.type === 'altar_rush' || earlyPhase.type === 'nearest_target'));
        const distFromSpawn = Math.hypot(this.enemy.x - this.enemy.startX, this.enemy.y - this.enemy.startY);
        if (!this._inCombat && !activeTarget && !this.enemy.lastHitter && !this.enemy.returningToSpawn && !isSelfControlledMovement && !isAltarZone && !hasAltarMechanic && distFromSpawn > 50) {
            this.enemy.returningToSpawn = true;
            this._interruptActiveMechanics(now, io);
        }

        // Lógica de Regeneración Autoritaria (Fuera de Combate / Ocioso) - Cero hardcodeo: solo si está configurada
        const hpRegen = cfg.hpRegenPercent !== undefined ? Number(cfg.hpRegenPercent) : 0;
        const shieldRegen = cfg.shieldRegenPercent !== undefined ? Number(cfg.shieldRegenPercent) : 0;

        if (!this._inCombat && !this._isDefenseSkillActive && (hpRegen > 0 || shieldRegen > 0)) {
            if (this.enemy.lastRegenTime === undefined) this.enemy.lastRegenTime = now;
            const regenInterval = cfg.regenIntervalMs !== undefined ? Number(cfg.regenIntervalMs) : 1000;
            const elapsedMs = now - this.enemy.lastRegenTime;

            if (elapsedMs >= regenInterval) {
                const ticks = Math.floor(elapsedMs / regenInterval);
                this.enemy.lastRegenTime = now - (elapsedMs % regenInterval); // Mantener el remanente de ms
                
                const oldHp = this.enemy.hp;
                const oldShield = this.enemy.shield;
                let changed = false;

                if (hpRegen > 0 && this.enemy.hp < this.enemy.maxHp) {
                    this.enemy.hp = Math.min(this.enemy.maxHp, this.enemy.hp + (this.enemy.maxHp * (hpRegen / 100) * ticks));
                    if (this.enemy.hp !== oldHp) changed = true;
                }
                if (shieldRegen > 0 && this.enemy.shield < this.enemy.maxShield) {
                    this.enemy.shield = Math.min(this.enemy.maxShield, this.enemy.shield + (this.enemy.maxShield * (shieldRegen / 100) * ticks));
                    if (this.enemy.shield !== oldShield) changed = true;
                }

                if (changed) {
                    io.to(`zone_${this.enemy.zone}`).emit('enemyHealed', { 
                        id: this.enemy.id, 
                        hp: this.enemy.hp, 
                        shield: this.enemy.shield, 
                        amount: Math.max(0, this.enemy.hp - oldHp) 
                    });
                }
            }
        } else {
            // Si está en combate o no regenera, actualizar lastRegenTime para evitar acumulaciones masivas
            this.enemy.lastRegenTime = now;
        }

        // v269.195: PROCESAR DEFENSAS (Solo si está en combate activo)
        if (this._inCombat) {
            const defMechanics = cfg.defenseMechanics || [];
            defMechanics.forEach((mech, idx) => {
                const mId = `def_${idx}`;
                // Generic cast for defense (solo para tipos que no manejan su propio casteo interno)
                if (this._isGenericCastType(mech.type) && mech.castTimeMs !== undefined && Number(mech.castTimeMs) > 0) {
                    const castMs = Math.max(0, Number(mech.castTimeMs||0));
                    if (!this.enemy.genericCastState) this.enemy.genericCastState={};
                    let g=this.enemy.genericCastState[mId]; if(!g) g=this.enemy.genericCastState[mId]={isCasting:false};
                    const interruptible = mech.castInterruptible!==false;
                    const isCC = !!(this.enemy.isStunned||this.enemy.isFeared||this.enemy.isPolymorphed||this.enemy.isAsleep);
                    
                    if(g.isCasting){
                        if(isCC && interruptible){ g.isCasting=false; this.enemy._castFreezeCount=Math.max(0,(this.enemy._castFreezeCount||1)-1); io.to(`zone_${this.enemy.zone}`).emit(`enemyCastCancel`,{id:this.enemy.id,mId,type:mech.type}); /* allow */ }
                        else if(now < g.castEndTime){ return; }
                        else { g.isCasting=false; this.enemy._castFreezeCount=Math.max(0,(this.enemy._castFreezeCount||1)-1); io.to(`zone_${this.enemy.zone}`).emit(`enemyCastEnd`,{id:this.enemy.id,mId,type:mech.type}); }
                    } else {
                        // Validaciones previas para evitar casteo si no cumple condiciones de activación (cooldown, HP, etc)
                        if (!this.enemy.defState) this.enemy.defState = {};
                        let state = this.enemy.defState[mId];
                        const interval = this._getEffectiveInterval(mech);
                        const startDelay = Number(mech.startDelay || 0);
                        const initialWait = interval > 0 ? (interval + startDelay) : startDelay;
                        if (!state) {
                            state = { nextReadyTime: (mech.activationMode === "hp") ? 0 : (now + initialWait), isActive: false, endTime: 0, triggeredHPs: {}, combatStartTime: now, type: mech.type };
                            this.enemy.defState[mId] = state;
                        }
                        if (state.isActive) return;
                        if (now < state.nextReadyTime) return;
                        
                        const hpPercent = (this.enemy.hp / this.enemy.maxHp) * 100;
                        let passesActivation = false;
                        if (mech.activationMode === "time" || !mech.activationMode) {
                            passesActivation = true;
                        } else if (mech.activationMode === "hp") {
                            let thresholds = [];
                            if (Array.isArray(mech.activationHPs)) {
                                thresholds = mech.activationHPs.map(Number).filter(v => !isNaN(v));
                            } else if (mech.activationHP !== undefined) {
                                thresholds = [Number(mech.activationHP)];
                            } else {
                                thresholds = [50];
                            }
                            for (const hpVal of thresholds) {
                                if (hpPercent <= hpVal && !state.triggeredHPs[hpVal]) {
                                    passesActivation = true;
                                    state.triggeredHPs[hpVal] = true;
                                    break;
                                }
                            }
                        }
                        if (!passesActivation) return;
                        
                        // start casting, block this tick
                        g.isCasting=true; g.castEndTime=now+castMs; g.startTime=now; this.enemy._castFreezeCount=(this.enemy._castFreezeCount||0)+1; io.to(`zone_${this.enemy.zone}`).emit(`enemyCastStart`,{id:this.enemy.id,mId,type:mech.type,castTimeMs:castMs,x:this.enemy.x,y:this.enemy.y}); return;
                    }
                }
                if (mech.type === "invulnerability") {
                    this._handleInvulnerabilityLogic(mech, mId, now, io);
                } else if (mech.type === "boss_pillars") {
                    this._handleBossPillarsLogic(mech, mId, now, io);
                } else if (mech.type === "boss_colors") {
                    this._handleBossColorsLogic(mech, mId, now, io, players);
                } else if (mech.type === "boss_water_orbs") {
                    this._handleBossWaterOrbsLogic(mech, mId, now, io, grid, players);
                } else if (mech.type === "invisibility") {
                    this._handleInvisibilityLogic(mech, mId, now, io);
                } else if (mech.type === "duplicado") {
                    this._handleDuplicadoLogic(mech, mId, now, io);
                } else if (mech.type === "wall_dome") {
                    this._handleWallDomeLogic(mech, mId, now, io);
                } else if (mech.type === "reflect") {
                    this._handleReflectLogic(mech, mId, now, io);
                } else if (mech.type === "shield_steal") {
                    this._handleShieldStealLogic(mech, mId, now, io, players);
                } else if (mech.type === "life_steal") {
                    this._handleLifeStealLogic(mech, mId, now, io, players);
                } else if (mech.type === "strange_dimension") {
                    this._handleStrangeDimensionLogic(mech, mId, now, io, players);
                } else if (mech.type === "sobrecarga") {
                    this._handleSobrecargaLogic(mech, mId, now, io, grid, players);
                } else if (mech.type && mech.type.startsWith("aura_")) {
                    this._handleAuraLogic(mech, mId, now, io, grid, players);
                }
            });
        } else {
            // v3.9.1: Si sale de combate, asegurar desactivar cualquier aura visual activa
            const defMechanics = cfg.defenseMechanics || [];
            defMechanics.forEach((mech, idx) => {
                const mId = `def_${idx}`;
                if (this.enemy.auraState && this.enemy.auraState[mId] && this.enemy.auraState[mId].isActive) {
                    this.enemy.auraState[mId].isActive = false;
                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAura', {
                        id: this.enemy.id, mId: mId, active: false
                    });
                }
                if (mech.type === "wall_dome" && this.enemy.defState && this.enemy.defState[mId] && this.enemy.defState[mId].isActive) {
                    this.enemy.defState[mId].isActive = false;
                    io.to(`zone_${this.enemy.zone}`).emit("serverEnemyAction", { 
                        id: this.enemy.id, 
                        action: "wall_dome_end",
                        mId: mId
                    });
                }
                if (mech.type === "reflect" && this.enemy.defState && this.enemy.defState[mId] && this.enemy.defState[mId].isActive) {
                    this.enemy.defState[mId].isActive = false;
                    this.enemy.reflectActive = false;
                    io.to(`zone_${this.enemy.zone}`).emit("serverEnemyAction", { 
                        id: this.enemy.id, 
                        action: "reflect_end",
                        mId: mId
                    });
                }
                if (mech.type === "strange_dimension" && this.enemy.strangeDimensionState && this.enemy.strangeDimensionState[mId]) {
                    const st = this.enemy.strangeDimensionState[mId];
                    if (st.isActive) {
                        st.isActive = false;
                        // Liberar jugadores capturados para no dejarlos en God Mode permanente al perder agro
                        if (Array.isArray(st.capturedTargets)) {
                            const allPlayers = (this.state && this.state.players) ? this.state.players : {};
                            st.capturedTargets.forEach(tId => {
                                const pObj = allPlayers[tId];
                                if (pObj) {
                                    pObj.inStrangeDimension = false;
                                    pObj.isInvulnerable = false;
                                    io.to(`zone_${pObj.zone}`).emit('playerStatSync', {
                                        id: tId,
                                        inStrangeDimension: false,
                                        isInvulnerable: false
                                    });
                                }
                            });
                        }
                        io.to(`zone_${this.enemy.zone}`).emit("serverEnemyAction", {
                            id: this.enemy.id,
                            mId: mId,
                            action: "strange_dimension_expire",
                            type: "strange_dimension",
                            targetIds: st.capturedTargets || [],
                            silent: false
                        });
                        st.capturedTargets = [];
                    }
                    if (st.isCharging) {
                        st.isCharging = false;
                        io.to(`zone_${this.enemy.zone}`).emit("enemyCastCancel", {
                            id: this.enemy.id,
                            mId: mId,
                            type: "strange_dimension"
                        });
                    }
                    st.combatStartTime = null;
                    st.nextShotTime = 0;
                    st.triggeredHPs = {};
                    st.pendingHpTrigger = false;
                }
                if (mech.type === "sobrecarga" && this.enemy.mechState && this.enemy.mechState[mId]) {
                    const st = this.enemy.mechState[mId];
                    if (st.isCharging) {
                        st.isCharging = false;
                        io.to(`zone_${this.enemy.zone}`).emit("enemyCastCancel", {
                            id: this.enemy.id,
                            mId: mId,
                            type: "sobrecarga"
                        });
                        io.to(`zone_${this.enemy.zone}`).emit("serverEnemyAction", {
                            id: this.enemy.id,
                            mId: mId,
                            action: "sobrecarga_cancel",
                            type: "sobrecarga",
                            silent: true
                        });
                    }
                    st.chargeEndTime = 0;
                    st.combatStartTime = null;
                    st.nextReadyTime = 0;
                    st.triggeredHPs = {};
                }
            });
            // Resetear defState genéricos para que startDelay se renueve al volver a entrar en combate
            if (this.enemy.defState) {
                for (const dId in this.enemy.defState) {
                    const dst = this.enemy.defState[dId];
                    if (dst) {
                        dst.combatStartTime = null;
                        dst.nextReadyTime = 0;
                        dst.triggeredHPs = {};
                    }
                }
            }
        }

        // v3.0: PROCESAR REGRESO AL SPAWN
        if (this.enemy.returningToSpawn) {
            this._interruptActiveMechanics(now, io);
            const distToSpawn = Math.hypot(this.enemy.startX - this.enemy.x, this.enemy.startY - this.enemy.y);
            if (distToSpawn < 50) {
                this.enemy.returningToSpawn = false;
                this.enemy.isMoving = false;
                if (!this.enemy.lastHitter && !activeTarget) {
                    this.enemy.lastHit = 0;
                    this.enemy.lastSuccessHit = 0;
                    this.enemy.chaseStartTime = 0;
                    this.enemy.currentTarget = null;
                    this.activeTarget = null;
                    this._inCombat = false;
                    this._inPlayerCombat = false;
                }
            } else {
                this.enemy.isMoving = true;
                const angleToSpawn = Math.atan2(this.enemy.startY - this.enemy.y, this.enemy.startX - this.enemy.x);
                const speed = this.getSpeed();
                this.enemy.x += Math.cos(angleToSpawn) * speed;
                this.enemy.y += Math.sin(angleToSpawn) * speed;
                this.enemy.rotation = angleToSpawn + Math.PI / 2;
                
                // Regeneración masiva en el regreso (estilo MMO Evasión Fuera de Combate)
                if (this.enemy.lastRegenTime === undefined) this.enemy.lastRegenTime = 0;
                const regenInterval = cfg.regenIntervalMs !== undefined ? Number(cfg.regenIntervalMs) : 1000;
                
                if (now - this.enemy.lastRegenTime >= regenInterval) {
                    this.enemy.lastRegenTime = now;
                    const hpRegen = cfg.hpRegenPercent !== undefined ? Number(cfg.hpRegenPercent) : 0;
                    const shieldRegen = cfg.shieldRegenPercent !== undefined ? Number(cfg.shieldRegenPercent) : 0;
                    
                    const oldHp = this.enemy.hp;
                    const oldShield = this.enemy.shield;
                    let changed = false;

                    if (hpRegen > 0 && this.enemy.hp < this.enemy.maxHp) {
                        this.enemy.hp = Math.min(this.enemy.maxHp, this.enemy.hp + (this.enemy.maxHp * (hpRegen / 100)));
                        if (this.enemy.hp !== oldHp) changed = true;
                    }
                    if (shieldRegen > 0 && this.enemy.shield < this.enemy.maxShield) {
                        this.enemy.shield = Math.min(this.enemy.maxShield, this.enemy.shield + (this.enemy.maxShield * (shieldRegen / 100)));
                        if (this.enemy.shield !== oldShield) changed = true;
                    }

                    if (changed) {
                        io.to(`zone_${this.enemy.zone}`).emit('enemyHealed', { 
                            id: this.enemy.id, 
                            hp: this.enemy.hp, 
                            shield: this.enemy.shield,
                            amount: Math.max(0, this.enemy.hp - oldHp) 
                        });
                    }
                }
                return; // Omitir el resto del procesamiento de ataque
            }
        }

        // Lógica Kamikaze (preservada, integrada al sistema de fases)
        const hpPercent = (this.enemy.hp / this.enemy.maxHp) * 100;
        const kamikazePhase = phases.find(p => p.type === 'kamikaze');

        if (kamikazePhase && hpPercent <= (kamikazePhase.activationHP || 30)) {
            if (!this.enemy.isKamikazeActive) {
                this.enemy.isKamikazeActive = true;
                this.enemy.kamikazeStartTime = now;
                this.enemy.isRamming = true;
                
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id, action: "kamikaze_start", duration: kamikazePhase.duration || 5000
                });
            }
        }

        // v266.999: Si hay mecánicas activas O es Agresividad Extrema, NO PODEMOS soltar el flujo
        const hasActiveMech = this.enemy.mechState && Object.values(this.enemy.mechState).some(m => m.isActive || m.isCharging || m.isLocked || m.isFiring || m.casting)
            || (this.enemy._ascendingUntil && now < this.enemy._ascendingUntil);
        const isExtreme = !!this.ambienceBoost;
        
        // v500.0: isProwler ahora considera la fase activa actual (no solo phase[0])
        const activePhase = phases[this.enemy._currentPhaseIndex || 0];
        const activePhaseType = activePhase ? activePhase.type : null;
        isProwler = (cfg.movementAI === 'prowler') || (activePhaseType === 'prowler');
        const isCurrentAltarRush = (cfg.movementAI === 'altar_rush') || (activePhaseType === 'altar_rush');
        if ((!activeTarget || activeTarget.isDead || activeTarget.isInvisible) && !hasActiveMech && !isExtreme && !isProwler && !isCurrentAltarRush) {
            this.enemy.isMoving = false;
            return;
        }
        
        this.enemy.isMoving = true;

        // v266.999: Valores seguros si el target desapareció pero el ataque sigue
        const dist = activeTarget ? Math.hypot(activeTarget.x - this.enemy.x, activeTarget.y - this.enemy.y) : 99999;
        let targetAngle = activeTarget ? Math.atan2(activeTarget.y - this.enemy.y, activeTarget.x - this.enemy.x) : this.enemy.rotation;
        
        // v313.5: Lógica de miedo (Fear) - Invertir el ángulo de dirección
        const isFeared = this.enemy.isFeared && now < (this.enemy.fearEndTime || 0);
        if (isFeared) {
            targetAngle = targetAngle + Math.PI;
        } else if (this.enemy.isFeared) {
            this.enemy.isFeared = false;
        }

        // Lógica de Persistencia (Basada en Dashboard)
        const isAltarTarget = activeTarget && activeTarget.id === "altar";
        const configVision = cfg ? Number(cfg.visionRange) : 0;
        const visionRange = configVision > 0 ? configVision : 800;
        const canSee = activeTarget && (isAltarTarget || isCurrentAltarRush || dist <= visionRange);
        if (!isAltarTarget && !isCurrentAltarRush && !isExtreme && !cfg.chaseUntilDeath && cfg.stopOnOutOfSight && !canSee && !hasActiveMech && !isProwler) {
            this.enemy.isMoving = false;
            return;
        }

        // v266.975: Ejecución del Estado Kamikaze (Prioridad sobre combate normal)
        if (this.enemy.isKamikazeActive) {
            if (this.enemy.isHooking) return;
            const kP = (cfg.movementPhases || []).find(p => p.type === 'kamikaze') || {};
            let speed = (kP.speed !== undefined) ? (kP.speed * 0.033) : (cfg.speed || 3.5) * 1.5;
            const duration = kP.duration || 5000;

            if (now - this.enemy.kamikazeStartTime > duration || (activeTarget && dist < 60)) {
                this.enemy.hp = 0;
                this.enemy.forceExplosion = true;
                return;
            }

            this.enemy.x += Math.cos(targetAngle) * speed;
            this.enemy.y += Math.sin(targetAngle) * speed;
            this.enemy.rotation = targetAngle + Math.PI / 2;
            return; 
        }
        
        // v266.999: Rotación de Cuerpo - Mirar SIEMPRE al objetivo (v266.999) (Ignorar si está canalizando, disparando o en retraso de re-apuntado)
        // v414.5: Durante el casteo de Ascensión Telúrica el enemigo NO se congela: el
        // giro normal lo mantiene apuntando al jugador activo (la mecánica no escribe
        // rotación propia, nunca hace snap hacia un target de cast estático).
        const hasCastingMech = this.enemy.mechState && Object.values(this.enemy.mechState).some(m => !m.ascensionCast && (m.isCharging || m.isLocked || m.isFiring || (m.aimReadyTime && now < m.aimReadyTime)));
        if (!hasCastingMech) {
            const desiredRotation = targetAngle + Math.PI / 2;
            if (this.enemy.rotation === undefined) this.enemy.rotation = desiredRotation;
            const turnSpeed = 5.0; // Velocidad de giro del cuerpo
            const delta = 0.1; 
            let diff = desiredRotation - this.enemy.rotation;
            // v414.5: Durante el vuelo de Ascensión Telúrica el enemigo planea ARRIBA del
            // target (distancia 2D casi nula): atan2 es degenerado ahí y haría girar el
            // asset sin control para cualquier lado. Mantener la rotación fija si está a
            // menos de 40px del objetivo; si el jugador huye, sí lo persigue con la mirada.
            const isAscendingNow = this.enemy._ascendingUntil && now < this.enemy._ascendingUntil;
            if (!(isAscendingNow && dist < 40)) {
                while (diff < -Math.PI) diff += Math.PI * 2;
                while (diff > Math.PI) diff -= Math.PI * 2;
                
                const step = turnSpeed * delta;
                if (Math.abs(diff) < step) {
                    this.enemy.rotation = desiredRotation;
                } else {
                    this.enemy.rotation += Math.sign(diff) * step;
                }
            }
        }

        // v269.120: BLOQUEO TOTAL DURANTE EL GANCHO (Inmovilidad y Silencio de Armas)
        if (this.enemy.isHooking) {
            this.enemy.rotation = targetAngle + Math.PI / 2;
            this.enemy.isMoving = false;
            return;
        }

        // v268.810: Procesar combate y movimiento
        this.applyCombatLogic(activeTarget, dist, targetAngle, now, io, grid, players);
        
        // Generic cast freeze (si cualquier mecanica esta casteando; respetar también mecánicas externas como StrangeDimension y HealerTotems)
        const anyGenericCasting = this.enemy.genericCastState && Object.values(this.enemy.genericCastState).some(g => g && g.isCasting);
        const anyExternalFreeze =
            (this.enemy.strangeDimensionState && Object.values(this.enemy.strangeDimensionState).some(s => s && s.isCharging)) ||
            (this.enemy.healerTotemsState && Object.values(this.enemy.healerTotemsState).some(s => s && s.freezeApplied));
        if (!anyGenericCasting && !anyExternalFreeze && (this.enemy._castFreezeCount || 0) > 0) {
            this.enemy._castFreezeCount = 0;
        }
        const hasGenericCast = anyGenericCasting || (this.enemy._castFreezeCount && this.enemy._castFreezeCount > 0);
        // Bloquear movimiento físico en todas las IAs si está cargando/canalizando un ataque o viajando bajo tierra (burrow)
        // v414.2: También durante el vuelo de Ascensión Telúrica (el enemigo vuela al destino, no camina)
        const isChargingAttack = (this.enemy.mechState && Object.values(this.enemy.mechState).some(m => m.isCharging || m.isSlashing)) || hasGenericCast;
        const isAscendingFlight = this.enemy._ascendingUntil && now < this.enemy._ascendingUntil;
        const isRooted = !!(this.enemy.isRooted && (!this.enemy.rootEndTime || now < this.enemy.rootEndTime));
        const isStunned = !!(this.enemy.stunEndTime ? now < this.enemy.stunEndTime : this.enemy.isStunned);
        const isFrozen = !!(this.enemy.freezeEndTime ? now < this.enemy.freezeEndTime : this.enemy.isFrozen);
        const isAsleep = !!(this.enemy.sleepEndTime ? now < this.enemy.sleepEndTime : this.enemy.isAsleep);
        if (this.enemy.isStunned && this.enemy.stunEndTime && now >= this.enemy.stunEndTime) {
            this.enemy.isStunned = false;
            this.enemy.stunEndTime = 0;
        }
        if (this.enemy.isFrozen && this.enemy.freezeEndTime && now >= this.enemy.freezeEndTime) {
            this.enemy.isFrozen = false;
            this.enemy.freezeEndTime = 0;
        }
        if (this.enemy.isAsleep && this.enemy.sleepEndTime && now >= this.enemy.sleepEndTime) {
            this.enemy.isAsleep = false;
            this.enemy.sleepEndTime = 0;
        }
        if (isChargingAttack || this.enemy.isBurrowed || isAscendingFlight || this.enemy._lockActions || isRooted || isStunned || isFrozen || isAsleep) {
            this.enemy.isMoving = false;
        } else if (activeTarget) {
            this.enemy.isMoving = true;
            this.executeActiveMovementLogic(activeTarget, dist, targetAngle, now, io);
        } else if (earlyPhase && earlyPhase.type === 'altar_rush') {
            this.enemy.isMoving = true;
            this.executeActiveMovementLogic(null, 0, 0, now, io);
        } else if (isProwler) {
            this.enemy.isMoving = true;
            this.executeActiveMovementLogic(null, 0, 0, now, io);
        }


        // v3.6: Forzar rotación fija si hay una mecánica activa que restrinja el apuntado (por aimDelayMs, lock o fire)
        let forcedRotation = null;
        if (this.enemy.mechState) {
            for (const mId in this.enemy.mechState) {
                const m = this.enemy.mechState[mId];
                if (m.isLocked || m.isFiring || (m.aimReadyTime && now < m.aimReadyTime)) {
                    if (m.lockedAngle !== undefined) {
                        forcedRotation = m.lockedAngle + Math.PI / 2;
                    }
                }
            }
        }
        if (forcedRotation !== null) {
            this.enemy.rotation = forcedRotation;
        }

    }



    applyCombatLogic(target, dist, angle, now, io, grid, players) {
        if ((this.enemy.isInvisible || this.enemy.isCamouflaged) && this.enemy.keepAttackingWhenInvis === false) {
            return false;
        }
        // v266.220: Sistema de Rotación de Mecánicas Modulares
        if (!this.enemy.spawnTime) this.enemy.spawnTime = now;
        if (!this.enemy.mechState) this.enemy.mechState = {};

        const mechanics = this.config.mechanics || [];
        let isBusy = false;
        
        // Si no hay mecánicas nuevas, usar el fallback del config raíz (compatibilidad)
        if (mechanics.length === 0) {
            return this._executeMechanic(this.config, "default", target, dist, angle, now, io, players);
        }

        mechanics.forEach((mech, idx) => {
            const mId = `mech_${idx}`;
            const timeSinceSpawn = now - this.enemy.spawnTime;
            if (timeSinceSpawn < (mech.startDelay || 0)) return;

            // v400.600: Mientras el enemigo está bajo tierra (burrow), silenciar el resto de
            // mecánicas ofensivas. _lockActions cubre desde el inicio del hundimiento;
            // isBurrowed cubre viaje/espera. Las auras/efectos persistentes siguen su ciclo.
            const burrowLock = this.enemy.isBurrowed || this.enemy._lockActions;
            if (burrowLock && mech.type !== "burrow" && !(mech.type && mech.type.startsWith("aura_"))) return;

            if (mech.type && mech.type.startsWith("aura_")) {
                this._handleAuraLogic(mech, mId, now, io, grid, players);
            } else if (this._executeMechanic(mech, mId, target, dist, angle, now, io, players)) {
                isBusy = true;
            }
        });

        // v268.800: Procesar mecánicas de Movimiento (Auras)
        const movPhases = this.config.movementPhases || [];
        movPhases.forEach((mech, idx) => {
            const mId = `mov_${idx}`;
            if (mech.type && mech.type.startsWith("aura_")) {
                this._handleAuraLogic(mech, mId, now, io, grid, players);
            }
        });

        return isBusy;
    }

    // v400.600: Interrupción AAA al iniciar la Zambullida.
    // Cancela las canalizaciones/casticos en curso del resto de mecánicas (descarta daño/efecto),
    // resetea sus flags a reposo y avisa al cliente para limpiar los indicadores de carga.
    // Los cooldowns (nextShotTime) NO se tocan: siguen corriendo mientras el enemigo está oculto.
    // Las auras y efectos persistentes ya activos (wall_dome, reflect, invulnerability, auras)
    // se dejan intactos para que sigan su ciclo (decisión AAA).
    _interruptActiveMechanics(now, io, skipMId) {
        // Clear generic casts as well
        if (this.enemy.genericCastState) {
            for (const gId in this.enemy.genericCastState) {
                if (gId === skipMId) continue;
                const gs = this.enemy.genericCastState[gId];
                if (gs && gs.isCasting) {
                    gs.isCasting=false;
                    this.enemy._castFreezeCount = Math.max(0,(this.enemy._castFreezeCount||1)-1);
                    io.to(`zone_${this.enemy.zone}`).emit(`enemyCastCancel`,{id:this.enemy.id,mId:gId});
                }
            }
        }
        if (!this.enemy.mechState) return;
        const zoneStr = `zone_${this.enemy.zone}`;
        for (const mId in this.enemy.mechState) {
            if (mId === skipMId) continue;
            const st = this.enemy.mechState[mId];
            if (!st) continue;
            const isBusy = st.isCharging || st.isLocked || st.isFiring || st.isActive
                || st.isStriking
                || (st.activeBombsList && st.activeBombsList.length > 0)
                || (st.activeWorms && st.activeWorms.length > 0)
                || st.activeWindWall;
            if (!isBusy) continue;

            const wasCasting = st.isCharging || st.isLocked || st.isStriking;
            st.isCharging = false;
            st.isLocked = false;
            st.isFiring = false;
            st.isActive = false;
            st.isStriking = false;
            if (st.activeBombsList) st.activeBombsList = [];
            if (st.activeWorms) st.activeWorms = [];
            if (st.activeWindWall) { st.activeWindWall = null; }
            if (st.isFiringBurst !== undefined) st.isFiringBurst = false;
            if (st.isCasting !== undefined) st.isCasting = false;
            if (mId.startsWith('mech_')) {
                // No tocar `mechState[mech_<i>]` para burrow (se maneja sola); resto a visual limpio
            }

            if (wasCasting) {
                io.to(zoneStr).emit('enemyCastCancel', {
                    id: this.enemy.id,
                    mId: mId
                });
            }

            io.to(zoneStr).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "mech_interrupt",
                type: "burrow",
                mId: mId
            });
        }

        // Si el enemigo estaba en lanzamiento de gancho, liberarlo
        if (this.enemy.isHooking) {
            if (this.enemy._hookSafetyTimeout) clearTimeout(this.enemy._hookSafetyTimeout);
            this.enemy.isHooking = false;
        }

        // Si el enemigo estaba en Dimensión Extraña activa o cargando
        if (this.enemy.strangeDimensionState) {
            for (const sId in this.enemy.strangeDimensionState) {
                if (sId === skipMId) continue;
                const s = this.enemy.strangeDimensionState[sId];
                if (s && (s.isCharging || s.isActive)) {
                    if (s.isCharging) {
                        this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount || 1) - 1);
                        io.to(`zone_${this.enemy.zone}`).emit('enemyCastCancel', { id: this.enemy.id, mId: sId, type: 'strange_dimension' });
                    }
                    s.isCharging = false;
                    s.isActive = false;
                    s.combatStartTime = null;
                    s.nextShotTime = 0;
                    if (s.capturedTargets && s.capturedTargets.length > 0) {
                        s.capturedTargets.forEach(tId => {
                            const pObj = (this.state?.players || {})[tId];
                            if (pObj) {
                                pObj.inStrangeDimension = false;
                                pObj.isInvulnerable = false;
                                io.to(`zone_${pObj.zone}`).emit('playerStatSync', { id: tId, inStrangeDimension: false, isInvulnerable: false });
                            }
                        });
                        io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                            id: this.enemy.id,
                            mId: sId,
                            action: 'strange_dimension_expire',
                            type: 'strange_dimension',
                            targetIds: s.capturedTargets,
                            silent: false
                        });
                    }
                }
            }
        }
    }


    // v372.2: Distancia de un punto a un segmento (colisión por barrido para gusanos rápidos)
    _distPointToSegment(px, py, ax, ay, bx, by) {
        const abx = bx - ax;
        const aby = by - ay;
        const apx = px - ax;
        const apy = py - ay;
        const lenSq = abx * abx + aby * aby;
        let t = lenSq > 0 ? (apx * abx + apy * aby) / lenSq : 0;
        t = Math.max(0, Math.min(1, t));
        const cx = ax + abx * t;
        const cy = ay + aby * t;
        return Math.hypot(px - cx, py - cy);
    }

    _isGenericCastType(type) {
        // Tipos con máquinas de estado de carga/casteo internas propias
        const internal = ["cone_cast","circle_cast","survival_dome","ice_storm","wind_wall","burrow","execution","ascension","melee_slash","choque_devastador","fireball","whip_summon","strange_dimension","mega_laser","sobrecarga","enraizada","tank_judgment","healer_totems"];
        return !internal.includes(type);
    }
    _handleGenericCast(mech, mId, now, io) {
        const castMs = Math.max(0, Number(mech.castTimeMs || 0));
        if (castMs <= 0) return false; // sin casteo, no bloquea
        if (!this.enemy.genericCastState) this.enemy.genericCastState = {};
        let gState = this.enemy.genericCastState[mId];
        if (!gState) {
            gState = {isCasting:false, castEndTime:0, startTime:0};
            this.enemy.genericCastState[mId] = gState;
        }
        const castInterruptible = mech.castInterruptible !== false; // default true
        const isCC = !!(this.enemy.isStunned || this.enemy.isFeared || this.enemy.isPolymorphed || this.enemy.isAsleep);
        if (gState.isCasting) {
            if (isCC && castInterruptible) {
                // cancelado por CC
                gState.isCasting = false;
                this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount||1)-1);
                io.to(`zone_${this.enemy.zone}`).emit(`enemyCastCancel`, {id: this.enemy.id, mId, type: mech.type});
                const cooldown = mech.cooldown || mech.fireRate || 4000;
                const state = this.enemy.mechState && this.enemy.mechState[mId];
                if (state) state.nextShotTime = now + Math.min(2000, cooldown);
                return true; // interrumpido, no disparar
            }
            if (now < gState.castEndTime) {
                // aún casteando: bloquea la ejecución del disparo
                return true;
            } else {
                // casteo finalizado exitosamente
                gState.isCasting = false;
                this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount||1)-1);
                io.to(`zone_${this.enemy.zone}`).emit(`enemyCastEnd`, {id: this.enemy.id, mId, type: mech.type});
                return false; // listo para disparar
            }
        } else {
            // Iniciar casteo bloqueante
            gState.isCasting = true;
            gState.castEndTime = now + castMs;
            gState.startTime = now;
            this.enemy._castFreezeCount = (this.enemy._castFreezeCount||0)+1;
            io.to(`zone_${this.enemy.zone}`).emit(`enemyCastStart`, {id: this.enemy.id, mId, type: mech.type, castTimeMs: castMs, x: this.enemy.x, y: this.enemy.y});
            return true; // ocupado casteando, disparará al concluir el tiempo
        }
    }
    _executeMechanic(mech, mId, target, dist, angle, now, io, players) {
        if (!io) return;
        const state = this.enemy.mechState[mId] || { nextShotTime: 0, shotsInBurst: 0, isCharging: false, isActive: false };
        this.enemy.mechState[mId] = state;
        const hasActiveBombs = !!(state.activeBombsList && state.activeBombsList.length > 0);
        const hasActiveWorms = !!(state.activeWorms && state.activeWorms.length > 0);
        const hasActiveMeteors = !!((state.meteorList && state.meteorList.length > 0) || (state.activeZones && state.activeZones.length > 0));
        const hasActiveBurrow = !!(state.isDiving || state.isTraveling || state.isWarning || state.isEmerging || this.enemy.isBurrowed);
        const hasActiveWindWall = !!state.activeWindWall;
        const isOngoing = state.isCharging || state.isLocked || state.isFiring || state.isActive || state.isAscending || state.isLanding || state.isDashing || state.isSlashing || state.casting || hasActiveBombs || hasActiveWorms || hasActiveMeteors || hasActiveBurrow || hasActiveWindWall;

        if (!target && mech.type !== "polymorph" && !isOngoing) return;
        
        const enemyFireRange = Number(this.config?.fireRange || this.enemy?.fireRange || 0);
        const configVision = this.config ? Number(this.config.visionRange) : 0;
        const enemyVisionRange = this.ambienceBoost ? 50000 : (configVision > 0 ? configVision : (this.enemy?.isHorde ? 10000 : (this.enemy?.visionRange ? Number(this.enemy.visionRange) : 800)));
        const fireRange = (mech.type === "meteor")
            ? enemyVisionRange
            : ((mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange);
        // Validaciones previas para evitar iniciar casteo de ataque si la habilidad no está lista (cooldown, rango, etc)
        const hpPercent = (this.enemy.hp / this.enemy.maxHp) * 100;
        const isCastingNow = this.enemy.genericCastState && this.enemy.genericCastState[mId] && this.enemy.genericCastState[mId].isCasting;
        
        if (!isCastingNow && !isOngoing) {
            if (now < (state.nextShotTime || 0)) return false;
            if (dist > fireRange && mech.type !== "polymorph") return false;
            if (!this._passesActivationGate(mech, state, now, hpPercent)) return false;
        }

        // Generic cast gate (per mechanic, default 0 = instant) - SÓLO para tipos genéricos
        // Si la habilidad ya está en ejecución activa (isOngoing) y no está en casteo, NO debe iniciar un nuevo casteo
        if ((isCastingNow || !isOngoing) && mech.castTimeMs !== undefined && Number(mech.castTimeMs) > 0 && this._isGenericCastType(mech.type)) {
            const isBusy = this._handleGenericCast(mech, mId, now, io);
            if (isBusy) {
                return true;
            }
        }

        // v266.998: PRIORIDAD ATÓMICA - Si ya empezó, TERMINA
        if (state.isActive && mech.type === "orbital_strike") {
            this._handleOrbitalStrikeLogic(mech, state, mId, now, io);
            this.enemy.mechState[mId] = state;
            return true;
        }

        if (mech.type === "summoning") {
            this._handleSummoningLogic(mech, mId, now, io);
            return false;
        }
        
        if (mech.type === "survival_dome") {
            return this._handleSurvivalDomeLogic(mech, mId, target, dist, angle, now, io, players);
        }
        if (mech.type === "execution") {
            return this._handleExecutionLogic(mech, mId, now, io, players);
        }
        if (mech.type === "ascension") {
            return this._handleAscensionLogic(mech, mId, target, dist, angle, now, io, players);
        }

        if (mech.type === "choque_devastador") {
            return offensiveMechanics._handleChoqueDevastadorLogic.call(this, mech, mId, target, dist, angle, now, io, players);
        }

        if (mech.type === "meteor") {
            return this._handleMeteorLogic(mech, mId, target, dist, angle, now, io, players);
        }

        // v901.0: Bola de Fuego Dinámica - esfera solar que deambula por un área
        if (mech.type === "fireball") {
            return fireballMechanics._handleFireballLogic.call(this, mech, mId, target, dist, now, io, players);
        }

        // v415.0: Latigo Dominante
        if (mech.type === "whip_summon") {
            return whipSummonMechanics._handleWhipSummonLogic.call(this, mech, mId, target, dist, angle, now, io, players);
        }

        // v900.0: Dimensión Extraña
        if (mech.type === "strange_dimension") {
            return strangeDimensionMechanics._handleStrangeDimensionLogic.call(this, mech, mId, target, dist, now, io, players);
        }

        // v902.0: Enraizada - raíces que inmovilizan al objetivo
        if (mech.type === "enraizada") {
            return enraizadaMechanics._handleEnraizadaLogic.call(this, mech, mId, target, dist, angle, now, io, players);
        }

        // v903.0: El Juicio del Coloso - el tanque con mayor Vida Máxima debe sostener el ancla
        if (mech.type === "tank_judgment") {
            return tankJudgmentMechanics._handleTankJudgmentLogic.call(this, mech, mId, target, dist, angle, now, io, players);
        }

        // v904.0: El Juicio del Oráculo - prueba para healers con totems
        if (mech.type === "healer_totems") {
            return healerTotemsMechanics._handleHealerTotemsLogic.call(this, mech, mId, target, dist, angle, now, io, players);
        }

        if (dist > fireRange && !state.isCharging && !state.isActive && mech.type !== "polymorph") return false;

        // Mecánica de Sueño Inducido (Sleep)
        if (mech.type === "sleep") {
            const cooldown = mech.cooldown || 10000;
            if (now > state.nextShotTime) {
                const range = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
                const targetCount = mech.targetCount || 1;
                const targetMode = mech.targetMode || "highest_threat";
                const sleepDuration = mech.duration || 5000;
                const slowPct = mech.slowPercentage !== undefined ? mech.slowPercentage : 60;
                const slowDur = mech.slowDuration !== undefined ? mech.slowDuration : 1500;
                const dmgPerSecond = mech.damagePerSecond || 0;
                const nightmareMult = mech.nightmareMultiplier !== undefined ? mech.nightmareMultiplier : 2.0;
                const wakeOnDmg = mech.wakeOnDamage !== false;

                // v410.6: Selección unificada de objetivos (incluye más esferas / color de esfera)
                const selectedTargets = this._selectTargets(players, range, targetCount, targetMode, mech);

                if (selectedTargets.length > 0) {
                    selectedTargets.forEach(p => {
                        p.isAsleep = true;
                        p.sleepEndTime = now + sleepDuration;
                        p.sleepNextTickDmgTime = now + 1000;
                        p.sleepDmgPerSecond = dmgPerSecond;
                        p.nightmareMultiplier = nightmareMult;
                        p.sleepWakeOnDamage = wakeOnDmg;

                        // Aplicar somnolencia progresiva
                        if (slowPct > 0 && slowDur > 0) {
                            p.isSlowed = true;
                            p.slowPoints = slowPct;
                            p.lastSlowTime = now;
                            p.slowEndTime = now + slowDur;
                            io.to(p.socketId).emit('slowState', { active: true, amount: slowPct, isSleep: true });
                            io.to(p.socketId).emit('gameNotification', { msg: `💤 ¡Te sentís somnoliento! Ralentizado ${slowPct}% por ${slowDur}ms...`, type: "warning" });
                        }

                        this._scheduleTimeout(() => {
                            if (p && p.isAsleep && !p.isDead && normalizeZone(p.zone) === normalizeZone(this.enemy.zone) && p.sleepEndTime > Date.now()) {
                                p.isStunned = true;
                                p.stunEndTime = p.sleepEndTime;
                                io.to(p.socketId).emit('stunState', { active: true, duration: p.sleepEndTime - Date.now(), isSleep: true });
                                io.to(p.socketId).emit('gameNotification', { msg: "💤 ¡Te quedaste dormido! 💤", type: "error" });
                            }
                        }, slowDur);
                    });

                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        action: "sleep_cast",
                        type: "sleep",
                        range: range,
                        ex: this.enemy.x, ey: this.enemy.y,
                        targets: selectedTargets.map(p => p.socketId)
                    });

                    state.nextShotTime = now + cooldown;
                }
            }
            this.enemy.mechState[mId] = state;
            return false;
        }

        if (mech.type === "orbital_strike") {
            if (now > state.nextShotTime) {
                this._handleOrbitalStrikeLogic(mech, state, mId, now, io);
                this.enemy.mechState[mId] = state;
                return true;
            }
        }

        // v266.600: Lógica de Precarga para Mega Láser
        if (mech.type === "mega_laser") {
            const chargeTime = Number((mech.castTimeMs !== undefined && Number(mech.castTimeMs) > 0) ? mech.castTimeMs : ((mech.chargeTimeMs !== undefined) ? mech.chargeTimeMs : 2000));
            const lockTime = (mech.lockTimeMs !== undefined) ? Number(mech.lockTimeMs) : 500;
            const lifetime = (mech.lifetimeMs !== undefined) ? Number(mech.lifetimeMs) : 1000;
            const totalCastTime = chargeTime + lockTime;

            if (!state.isCharging && !state.isLocked && !state.isFiring && now > state.nextShotTime) {
                // FASE 1: CARGA (Te sigue apuntando y moviéndose)
                state.isCharging = true;
                state.chargeEndTime = now + chargeTime;
                
                io.to(`zone_${this.enemy.zone}`).emit('enemyCastStart', {
                    id: this.enemy.id,
                    mId: mId,
                    type: "mega_laser",
                    castTimeMs: totalCastTime,
                    x: this.enemy.x,
                    y: this.enemy.y
                });

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "charging",
                    type: "mega_laser",
                    duration: totalCastTime, 
                    angle: angle,
                    range: (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange,
                    targetId: target?.socketId || target?.id || "" // v266.730: Tracking en tiempo real
                });
            } else if (state.isCharging && now > state.chargeEndTime) {
                // FASE 2: BLOQUEO (Se detiene el apuntado, ventana de esquiva)
                state.isCharging = false;
                state.isLocked = true;
                state.lockedAngle = angle; // Fijamos la mira AQUÍ
                state.lockEndTime = now + lockTime; 

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "locked",
                    type: "mega_laser",
                    duration: lockTime, 
                    angle: state.lockedAngle,
                    range: (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange,
                    targetId: target?.socketId || target?.id || ""
                });
            } else if (state.isLocked && now > state.lockEndTime) {
                // FASE 3: DISPARO (Sale el rayo)
                state.isLocked = false;
                state.isFiring = true;
                state.fireEndTime = now + lifetime;

                io.to(`zone_${this.enemy.zone}`).emit('enemyCastEnd', {
                    id: this.enemy.id,
                    mId: mId,
                    type: "mega_laser"
                });

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyFire', {
                    enemyId: this.enemy.id,
                    targetId: target?.socketId || target?.id || "",
                    enemyType: this.enemy.type,
                    x: this.enemy.x, y: this.enemy.y, 
                    angle: state.lockedAngle,
                    bulletSpeed: mech.bulletSpeed || 2000, 
                    bulletType: "mega_laser",
                    damage: (Number(mech.bulletDamage !== undefined ? mech.bulletDamage : (mech.damage || 0))) * (this.damageMult || 1),
                    lifetimeMs: lifetime,
                    range: (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange, // v266.715: Sincronía de Rango para el Proyectil
                    beamWidth: mech.beamWidth || 40 // Ancho del rayo en píxeles
                });
            } else if (state.isFiring && now > state.fireEndTime) {
                state.isFiring = false;
                state.nextShotTime = now + (mech.fireRate || 5000);
            }
            
            this.enemy.mechState[mId] = state;

            // v266.930: Seguimiento de rotación DURANTE la carga
            if (state.isCharging) {
                this.enemy.rotation = angle + Math.PI / 2;
            }

            // v266.695: Inmovilidad durante BLOQUEO y DISPARO
            if (state.isLocked || state.isFiring) {
                this.enemy.rotation = (state.lockedAngle || angle) + Math.PI / 2;
                return true; 
            }
            return false; 
        }

        // Mecánica de Lanzamiento de Bombas (Bomba de Área)
        if (mech.type === "bomb") {
            const fireRange = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
        // Generic cast gate (per mechanic, default 0 = instant)
        if (mech.castTimeMs !== undefined && Number(mech.castTimeMs) > 0 && this._isGenericCastType(mech.type)) {
            const isBusy = this._handleGenericCast(mech, mId, now, io);
            if (isBusy) {
                return true;
            }
        }
            const bombCount = mech.bombCount || 3;
            const bombDelay = mech.bombDelayMs || 500;
            const fuseTime = (mech.fuseTimeMs !== undefined && Number(mech.fuseTimeMs) >= 0) ? Number(mech.fuseTimeMs) : 1000;
            const bulletSpeed = mech.bulletSpeed || 600;
            const bulletDamage = Math.max(0, (mech.bulletDamage !== undefined ? Number(mech.bulletDamage) : (mech.damage !== undefined ? Number(mech.damage) : 0)) * (this.damageMult || 1));
            const explosionRadius = mech.radius || 150;
            const cooldown = mech.cooldown || 5000;

            if (!state.activeBombsList) state.activeBombsList = [];

            // 1. Procesar bombas activas (vuelo, aterrizaje, detonación)
            for (let i = state.activeBombsList.length - 1; i >= 0; i--) {
                const b = state.activeBombsList[i];
                if (now >= b.explodeTime) {
                    // DETONACIÓN EN EL SERVIDOR
                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        action: "bomb_explode",
                        x: b.targetX,
                        y: b.targetY,
                        radius: explosionRadius,
                        damage: bulletDamage,
                        mId: mId + "_" + b.id
                    });

                    // Calcular daño a jugadores dentro del radio (excluyendo Zonas Seguras)
                    const zonePlayers = Object.values(players || {}).filter(p => 
                        String(p.zone) === String(this.enemy.zone) && 
                        !isSafeZone(p.zone, this.state?.SERVER_CONFIG) &&
                        !p.isDead && 
                        !p.isInvisible && 
                        !p.isInvulnerable &&
                        !p.inStrangeDimension
                    );
                    zonePlayers.forEach(p => {
                        if (p.isInvulnerable || p.inStrangeDimension) return;
                        const d = Math.hypot(p.x - b.targetX, p.y - b.targetY);
                        if (d <= explosionRadius) {
                            p.lastCombatTime = Date.now();
                            this._recordRecapHit(p, bulletDamage, 'bomb', 'Bomba de Plasma');
                            if (p.shield >= bulletDamage) {
                                p.shield -= bulletDamage;
                            } else {
                                p.hp -= (bulletDamage - p.shield);
                                p.shield = 0;
                            }
                            if (p.hp < 0) p.hp = 0;
                            if (p.hp <= 0) this._killPlayer(p, io);

                            // v400.30: Reflejo autoritativo de habilidades directas en servidor
                            if (p.reflectActive && !p.isInvulnerable) {
                                const reflectMult = 0.8;
                                const reflectedDmg = Math.round(bulletDamage * reflectMult);
                                if (reflectedDmg > 0) {
                                    if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                                    else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                                    if (this.enemy.hp < 0) this.enemy.hp = 0;
                                    io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', {
                                        id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield
                                    });
                                }
                            }

                            // v415: Ralentización configurada de la bomba (slowAmount / slowDuration)
                            if (mech.slowAmount > 0 && mech.slowDuration > 0 && !p.isInvulnerable) {
                                const slowAmt = Number(mech.slowAmount);
                                const slowDur = Number(mech.slowDuration);
                                p.isSlowed = true;
                                p.slowEndTime = Date.now() + slowDur;
                                p.slowPoints = slowAmt;
                                p.slowIsPercentage = true;
                                p.lastSlowTime = Date.now();
                                io.to(p.socketId).emit('slowState', { active: true, amount: slowAmt, isPercentage: true, duration: slowDur });
                            }

                            io.to(p.socketId).emit('environmentDamage', { damage: bulletDamage, source: 'bomb_explode' });
                            io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                id: p.socketId,
                                hp: Math.ceil(p.hp),
                                shield: Math.ceil(p.shield),
                                isDead: p.isDead
                            });
                        }
                    });

                    // Daño al Altar si cae dentro del radio de la bomba
                    const altarState = this.state.altarState;
                    if (altarState && altarState.hp > 0 && String(altarState.zone) === String(this.enemy.zone)) {
                        const altarX = Number(altarState.x) || 5000;
                        const altarY = Number(altarState.y) || 5000;
                        const dAltar = Math.hypot(altarX - b.targetX, altarY - b.targetY);
                        if (dAltar <= explosionRadius) {
                            altarDefenseManager.applyDamageToAltar(bulletDamage, this.enemy.zone);
                        }
                    }

                    state.activeBombsList.splice(i, 1);
                }
            }

            // 2. Iniciar y lanzar ráfagas
            if (target && !target.isDead && dist <= fireRange) {
                if (!state.isFiringBurst && now > state.nextShotTime) {
                    state.isFiringBurst = true;
                    state.bombsFired = 0;
                    state.nextBombTime = now;
                }

                if (state.isFiringBurst && now >= state.nextBombTime) {
                    const travelTime = (dist / bulletSpeed) * 1000;
                    const landTime = now + travelTime;
                    const explodeTime = landTime + fuseTime;

                    const newBomb = {
                        id: Date.now() + "_" + Math.floor(Math.random() * 1000),
                        startX: this.enemy.x,
                        startY: this.enemy.y,
                        targetX: target.x,
                        targetY: target.y,
                        landTime: landTime,
                        explodeTime: explodeTime
                    };

                    state.activeBombsList.push(newBomb);

                    // Notificar al cliente del lanzamiento de la bomba
                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        action: "throw_bomb",
                        startX: newBomb.startX,
                        startY: newBomb.startY,
                        targetX: newBomb.targetX,
                        targetY: newBomb.targetY,
                        travelTimeMs: travelTime,
                        fuseTimeMs: fuseTime,
                        radius: explosionRadius,
                        damage: bulletDamage,
                        mId: mId + "_" + newBomb.id
                    });

                    state.bombsFired++;
                    if (state.bombsFired >= bombCount) {
                        state.isFiringBurst = false;
                        state.nextShotTime = now + cooldown;
                    } else {
                        state.nextBombTime = now + bombDelay;
                    }
                }
            }

            this.enemy.mechState[mId] = state;
            return state.isFiringBurst || state.activeBombsList.length > 0;
        }

        // v3.6: Mecánica de Cono Casteable (Autoritativo del Servidor)
        if (mech.type === "cone_cast") {
            const actualDuration = (mech.castTimeMs !== undefined) ? Number(mech.castTimeMs) : 2000;
            const cooldown = (mech.cooldown !== undefined) ? mech.cooldown : 5000;

            if (!state.isCharging && now > state.nextShotTime) {
                // FASE 1: INICIO DE CARGA
                if (!target) return false; // Se necesita un objetivo inicial
                
                state.isCharging = true;
                state.chargeEndTime = now + actualDuration;
                state.lockedAngle = angle; // Ángulo inicial
                
                if (actualDuration > 0) {
                    this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
                    io.to(`zone_${this.enemy.zone}`).emit('enemyCastStart', {
                        id: this.enemy.id,
                        mId: mId,
                        type: mech.type,
                        castTimeMs: actualDuration,
                        x: this.enemy.x,
                        y: this.enemy.y
                    });
                }

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "cone_charging",
                    type: "cone_cast",
                    mId: mId,
                    duration: actualDuration,
                    range: (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange,
                    coneAngle: mech.coneAngle || 60,
                    damage: (mech.damage || 100) * (this.damageMult || 1),
                    stunDuration: mech.stunDuration || 0,
                    coneFollow: !!mech.coneFollow,
                    lockTimeMs: mech.lockTimeMs || 0
                });
            } else if (state.isCharging && now > state.chargeEndTime) {
                // FASE 2: DETONACIÓN (DAÑO Y STUN EN EL SERVIDOR)
                state.isCharging = false;
                state.nextShotTime = now + cooldown;
                state.aimReadyTime = now + (mech.aimDelayMs !== undefined ? mech.aimDelayMs : 1000);

                if (actualDuration > 0) {
                    this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount || 1) - 1);
                    io.to(`zone_${this.enemy.zone}`).emit('enemyCastEnd', {
                        id: this.enemy.id,
                        mId: mId,
                        type: mech.type
                    });
                }

                const faceAngle = state.lockedAngle !== undefined ? state.lockedAngle : (this.enemy.rotation - Math.PI / 2);
                const halfAngleRad = ((mech.coneAngle || 60) * Math.PI / 180) / 2;
                const radius = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
                const dmg = (mech.damage || 100) * (this.damageMult || 1);
                const stunDur = mech.stunDuration || 0;

                // Avisar al cliente para reproducir animación de explosión en cono
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "cone_fire",
                    type: "cone_cast",
                    mId: mId,
                    angle: faceAngle,
                    range: radius,
                    coneAngle: mech.coneAngle || 60,
                    damage: dmg,
                    stunDuration: stunDur
                });

                // Calcular jugadores golpeados
                const zonePlayers = Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);
                zonePlayers.forEach(p => {
                    if (p.isInvulnerable || p.inStrangeDimension) return;
                    const d = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                    if (d <= radius) {
                        let diff = Math.atan2(p.y - this.enemy.y, p.x - this.enemy.x) - faceAngle;
                        while (diff < -Math.PI) diff += Math.PI * 2;
                        while (diff > Math.PI) diff -= Math.PI * 2;

                        if (Math.abs(diff) <= halfAngleRad) {
                            // Aplicar daño
                            p.lastCombatTime = Date.now();
                            this._recordRecapHit(p, dmg, 'cone_cast', 'Cono de Energía');
                            if (p.shield >= dmg) {
                                p.shield -= dmg;
                            } else {
                                p.hp -= (dmg - p.shield);
                                p.shield = 0;
                            }
                            if (p.hp < 0) p.hp = 0;
                            if (p.hp <= 0) this._killPlayer(p, io);

                            // v400.30: Reflejo autoritativo de habilidades directas en servidor
                            if (p.reflectActive && !p.isInvulnerable) {
                                const reflectMult = 0.8;
                                const reflectedDmg = Math.round(dmg * reflectMult);
                                if (reflectedDmg > 0) {
                                    if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                                    else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                                    if (this.enemy.hp < 0) this.enemy.hp = 0;
                                    io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', {
                                        id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield
                                    });
                                }
                            }

                            // Aplicar stun si stunDur > 0
                            if (stunDur > 0 && !p.isInvulnerable) {
                                p.isStunned = true;
                                p.stunEndTime = Date.now() + stunDur;
                                io.to(p.socketId).emit('stunState', { active: true, duration: stunDur });
                            }

                            // Sincronizar stats del jugador golpeado
                            io.to(p.socketId).emit('environmentDamage', { damage: dmg, source: 'cone_cast', stunDuration: stunDur });
                            io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                id: p.socketId,
                                hp: Math.ceil(p.hp),
                                shield: Math.ceil(p.shield),
                                isDead: p.isDead,
                                isInvulnerable: p.isInvulnerable,
                                isInvisible: p.isInvisible,
                                spheres: p.spheres || []
                            });
                        }
                    }
                });

                // Daño al Altar si cae dentro del cono
                const altarState = this.state.altarState;
                if (altarState && altarState.hp > 0 && String(altarState.zone) === String(this.enemy.zone)) {
                    const altarX = Number(altarState.x) || 5000;
                    const altarY = Number(altarState.y) || 5000;
                    const dAltar = Math.hypot(altarX - this.enemy.x, altarY - this.enemy.y);
                    if (dAltar <= radius) {
                        let diff = Math.atan2(altarY - this.enemy.y, altarX - this.enemy.x) - faceAngle;
                        while (diff < -Math.PI) diff += Math.PI * 2;
                        while (diff > Math.PI) diff -= Math.PI * 2;
                        if (Math.abs(diff) <= halfAngleRad) {
                            altarDefenseManager.applyDamageToAltar(dmg, this.enemy.zone);
                        }
                    }
                }
            }

            this.enemy.mechState[mId] = state;

            // Durante la carga, actualizar rotación
            if (state.isCharging) {
                const timeLeft = state.chargeEndTime - now;
                const shouldTrack = !!mech.coneFollow && timeLeft > (mech.lockTimeMs || 0) && target;
                
                if (shouldTrack) {
                    state.lockedAngle = angle;
                }
                
                this.enemy.rotation = (state.lockedAngle !== undefined ? state.lockedAngle : angle) + Math.PI / 2;
                return true; // Retorna true para indicar que el enemigo está ocupado ejecutando la mecánica
            }

            return false;
        }

        // Mecánica de Explosión Circular (circle_cast)
        if (mech.type === "circle_cast") {
            const chargeTime = (mech.castTimeMs !== undefined) ? mech.castTimeMs : 2000;
            const cooldown = (mech.cooldown !== undefined) ? mech.cooldown : 5000;
            const radius = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : (Number(mech.radius) || enemyFireRange);
            const lockTimeMs = mech.lockTimeMs !== undefined ? mech.lockTimeMs : 800;

            if (!this._inCombat && mech.activationMode === "time") {
                state.nextReadyTime = now + this._getEffectiveInterval(mech);
            }

            if (!state.isCharging && now > state.nextShotTime) {
                // FASE 1: INICIO DE CARGA
                state.isCharging = true;
                state.chargeEndTime = now + chargeTime;
                state.lockedX = this.enemy.x;
                state.lockedY = this.enemy.y;
                state.isPositionLocked = false;
                
                if (chargeTime > 0) {
                    this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
                    io.to(`zone_${this.enemy.zone}`).emit('enemyCastStart', {
                        id: this.enemy.id,
                        mId: mId,
                        type: mech.type,
                        castTimeMs: chargeTime,
                        x: this.enemy.x,
                        y: this.enemy.y
                    });
                }

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "circle_charging",
                    type: "circle_cast",
                    duration: chargeTime,
                    range: radius,
                    damage: (mech.damage || 500) * (this.damageMult || 1),
                    lockTimeMs: lockTimeMs,
                    x: this.enemy.x,
                    y: this.enemy.y
                });
            } else if (state.isCharging) {
                const timeLeft = state.chargeEndTime - now;
                if (timeLeft <= 0) {
                    // FASE 3: DETONACIÓN
                    state.isCharging = false;
                    state.nextShotTime = now + cooldown;
                    if (mech.activationMode === "time") {
                        state.nextReadyTime = now + cooldown;
                    }

                    if (chargeTime > 0) {
                        this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount || 1) - 1);
                        io.to(`zone_${this.enemy.zone}`).emit('enemyCastEnd', {
                            id: this.enemy.id,
                            mId: mId,
                            type: mech.type
                        });
                    }

                    // Si no se había bloqueado antes, bloquear ahora en el punto de detonación
                    if (!state.isPositionLocked) {
                        state.lockedX = this.enemy.x;
                        state.lockedY = this.enemy.y;
                        state.isPositionLocked = true;
                    }

                    const dmg = (mech.damage || 500) * (this.damageMult || 1);

                    // Avisar al cliente para reproducir animación de explosión circular
                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        action: "circle_fire",
                        type: "circle_cast",
                        x: state.lockedX,
                        y: state.lockedY,
                        range: radius
                    });

                    // Calcular jugadores golpeados alrededor del punto de fijación
                    const zonePlayers = Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);
                    zonePlayers.forEach(p => {
                        if (p.isInvulnerable || p.inStrangeDimension) return;
                        const d = Math.hypot(p.x - state.lockedX, p.y - state.lockedY);
                        if (d <= radius) {
                            p.lastCombatTime = Date.now();
                            this._recordRecapHit(p, dmg, 'circle_cast', 'Explosión Radial');
                            if (p.shield >= dmg) {
                                p.shield -= dmg;
                            } else {
                                p.hp -= (dmg - p.shield);
                                p.shield = 0;
                            }
                            if (p.hp < 0) p.hp = 0;
                            if (p.hp <= 0) this._killPlayer(p, io);

                            // v400.30: Reflejo autoritativo de habilidades directas en servidor
                            if (p.reflectActive && !p.isInvulnerable) {
                                const reflectMult = 0.8;
                                const reflectedDmg = Math.round(dmg * reflectMult);
                                if (reflectedDmg > 0) {
                                    if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                                    else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                                    if (this.enemy.hp < 0) this.enemy.hp = 0;
                                    io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', {
                                        id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield
                                    });
                                }
                            }

                            // Sincronizar stats del jugador golpeado
                            io.to(p.socketId).emit('environmentDamage', { damage: dmg });
                            io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                id: p.socketId,
                                hp: Math.ceil(p.hp),
                                shield: Math.ceil(p.shield),
                                isDead: p.isDead,
                                isInvulnerable: p.isInvulnerable,
                                isInvisible: p.isInvisible,
                                spheres: p.spheres || []
                            });
                        }
                    });

                    // Daño al Altar si cae dentro del radio de circle_cast
                    const altarState = this.state.altarState;
                    if (altarState && altarState.hp > 0 && String(altarState.zone) === String(this.enemy.zone)) {
                        const altarX = Number(altarState.x) || 5000;
                        const altarY = Number(altarState.y) || 5000;
                        const dAltar = Math.hypot(altarX - state.lockedX, altarY - state.lockedY);
                        if (dAltar <= radius) {
                            altarDefenseManager.applyDamageToAltar(dmg, this.enemy.zone);
                        }
                    }
                } else {
                    // FASE 2: RASTREO / FIJACIÓN
                    if (timeLeft > lockTimeMs) {
                        // Sigue la posición del jefe
                        state.lockedX = this.enemy.x;
                        state.lockedY = this.enemy.y;
                    } else if (!state.isPositionLocked) {
                        // Se acaba de congelar la posición
                        state.lockedX = this.enemy.x;
                        state.lockedY = this.enemy.y;
                        state.isPositionLocked = true;
                    }
                }
            }

            this.enemy.mechState[mId] = state;
            return state.isCharging;
        }

        // Mecánica de Tormenta de Hielo (ice_storm)
        if (mech.type === "ice_storm") {
            const chargeTime = (mech.castTimeMs !== undefined) ? mech.castTimeMs : 1500;
            const cooldown = (mech.cooldown !== undefined) ? mech.cooldown : 10000;
            const stormRadius = mech.radius || 300;
            const fireRange = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
            const lockTimeMs = mech.lockTimeMs !== undefined ? mech.lockTimeMs : 500;
            const duration = (mech.duration !== undefined) ? mech.duration : 5000;
            const tickInterval = (mech.tick_interval !== undefined) ? mech.tick_interval : 1000;
            const dmgPerTick = (mech.damage_per_tick !== undefined) ? mech.damage_per_tick : 50;
            const slowAmount = (mech.slow_amount !== undefined) ? Number(mech.slow_amount) : ((mech.slowAmount !== undefined) ? Number(mech.slowAmount) : 0);
            const slowDuration = (mech.slowDuration !== undefined) ? Number(mech.slowDuration) : ((mech.slow_duration !== undefined) ? Number(mech.slow_duration) : 2000);
            const isPct = !!(mech.slowIsPercentage || mech.slow_is_percentage);

            if (!state.isActive && !state.isCharging && now > state.nextShotTime) {
                // FASE 1: INICIO DE CARGA — elegir un jugador objetivo dentro del alcance
                const zonePlayers = Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);
                let target = null;
                let minDist = fireRange;
                zonePlayers.forEach(p => {
                    const d = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                    if (d <= minDist) {
                        minDist = d;
                        target = p;
                    }
                });
                if (!target) {
                    this.enemy.mechState[mId] = state;
                    return false;
                }

                state.isCharging = true;
                state.chargeEndTime = now + chargeTime;
                state.lockedX = target.x;
                state.lockedY = target.y;
                state.targetId = target.socketId;
                state.isPositionLocked = false;

                if (chargeTime > 0) {
                    this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
                    io.to(`zone_${this.enemy.zone}`).emit('enemyCastStart', {
                        id: this.enemy.id,
                        mId: mId,
                        type: mech.type,
                        castTimeMs: chargeTime,
                        x: this.enemy.x,
                        y: this.enemy.y
                    });
                }

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "ice_storm_charging",
                    type: "ice_storm",
                    duration: chargeTime,
                    range: stormRadius,
                    damagePerTick: dmgPerTick * (this.damageMult || 1),
                    slowAmount: slowAmount,
                    slowDuration: slowDuration,
                    tickInterval: tickInterval,
                    stormDuration: duration,
                    targetX: target.x,
                    targetY: target.y,
                    x: this.enemy.x,
                    y: this.enemy.y
                });
            } else if (state.isCharging) {
                const timeLeft = state.chargeEndTime - now;
                if (timeLeft <= 0) {
                    // FASE 3: TORMENTA DESPLEGADA (Exactamente en la posición telegrafiada)
                    state.isCharging = false;
                    state.isActive = true;
                    state.activeEndTime = now + duration;
                    state.lastTickTime = now;

                    if (chargeTime > 0) {
                        this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount || 1) - 1);
                        io.to(`zone_${this.enemy.zone}`).emit('enemyCastEnd', {
                            id: this.enemy.id,
                            mId: mId,
                            type: mech.type
                        });
                    }

                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        action: "ice_storm_deploy",
                        type: "ice_storm",
                        x: state.lockedX,
                        y: state.lockedY,
                        range: stormRadius,
                        duration: duration
                    });
                }
            } else if (state.isActive) {
                if (now >= state.activeEndTime) {
                    // FASE 4: EXPIRACIÓN
                    state.isActive = false;
                    state.nextShotTime = now + cooldown;

                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                        id: this.enemy.id,
                        action: "ice_storm_expire",
                        type: "ice_storm",
                        x: state.lockedX,
                        y: state.lockedY
                    });
                } else {
                    // Tick de daño + slow periódico
                    if (now - state.lastTickTime >= tickInterval) {
                        state.lastTickTime = now;

                        const dmg = dmgPerTick * (this.damageMult || 1);
                        const zonePlayers = Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);
                        zonePlayers.forEach(p => {
                            if (p.isInvulnerable || p.inStrangeDimension) return;
                            const d = Math.hypot(p.x - state.lockedX, p.y - state.lockedY);
                            if (d <= stormRadius) {
                                // Aplicar slow (solo si slow_amount > 0)
                                if (slowAmount > 0) {
                                    const dur = slowDuration > 0 ? slowDuration : 2000;
                                    p.isSlowed = true;
                                    p.lastSlowTime = now;
                                    p.slowEndTime = Math.max(p.slowEndTime || 0, now + dur);
                                    p.slowPoints = slowAmount;
                                    p.slowIsPercentage = isPct;
                                    io.to(p.socketId).emit('slowState', {
                                        active: true,
                                        amount: slowAmount,
                                        isPercentage: isPct,
                                        duration: dur
                                    });
                                }

                                // Aplicar daño
                                recordPlayerCombat(p, this.state, now);
                                this._recordRecapHit(p, dmg, 'aura', 'Aura Hostil');
                                if (p.shield >= dmg) {
                                    p.shield -= dmg;
                                } else {
                                    p.hp -= (dmg - p.shield);
                                    p.shield = 0;
                                }
                                if (p.hp < 0) p.hp = 0;
                                if (p.hp <= 0) this._killPlayer(p, io);

                                // Reflejo autoritativo
                                if (p.reflectActive && !p.isInvulnerable) {
                                    const reflectMult = 0.8;
                                    const reflectedDmg = Math.round(dmg * reflectMult);
                                    if (reflectedDmg > 0) {
                                        if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                                        else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                                        if (this.enemy.hp < 0) this.enemy.hp = 0;
                                        io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', {
                                            id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield
                                        });
                                    }
                                }

                                // Sincronizar stats
                                io.to(p.socketId).emit('environmentDamage', { damage: dmg });
                                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                                    id: p.socketId,
                                    hp: Math.ceil(p.hp),
                                    shield: Math.ceil(p.shield),
                                    isDead: p.isDead,
                                    isInvulnerable: p.isInvulnerable,
                                    isInvisible: p.isInvisible,
                                    });
                            }
                        });

                        // Daño al Altar por tick de Tormenta de Hielo si está dentro del radio
                        const altarState = this.state?.altarState;
                        if (altarState && altarState.hp > 0 && String(altarState.zone) === String(this.enemy.zone)) {
                            const altarX = Number(altarState.x) || 5000;
                            const altarY = Number(altarState.y) || 5000;
                            const dAltar = Math.hypot(altarX - state.lockedX, altarY - state.lockedY);
                            if (dAltar <= stormRadius) {
                                altarDefenseManager.applyDamageToAltar(dmg, this.enemy.zone);
                            }
                        }
                    }
                }
            }

            this.enemy.mechState[mId] = state;
            return state.isCharging || state.isActive;
        }

        // Mecánica de Reflect (Reflejo de Daño)
        if (mech.type === "reflect") {
            const cooldown = mech.cooldown || mech.fireRate || 10000;
            const duration = mech.duration || 3000;
            const reflectMult = mech.reflect_mult !== undefined ? mech.reflect_mult : 0.8;

            if (!state.isActive && now > state.nextShotTime) {
                state.isActive = true;
                state.endTime = now + duration;
                this.enemy.reflectActive = true;
                this.enemy.reflectMult = reflectMult;

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "reflect_start",
                    duration: duration,
                    reflect_mult: reflectMult
                });
            } else if (state.isActive && now > state.endTime) {
                state.isActive = false;
                this.enemy.reflectActive = false;
                state.nextShotTime = now + cooldown;

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "reflect_end"
                });
            }

            this.enemy.mechState[mId] = state;
            return state.isActive;
        }

        // Mecánica de Lillia Q (spin_ring)
        if (mech.type === "spin_ring") {
            const cooldown = mech.cooldown !== undefined ? mech.cooldown : 5000;
            const radius = mech.radius !== undefined ? mech.radius : 250;
            const damage = (mech.damage !== undefined ? mech.damage : 100) * (this.damageMult || 1);
            const spinSpeed = mech.spinSpeed !== undefined ? mech.spinSpeed : 4.0;
            
            // La duración del giro completo es 2*PI / velocidad de giro
            const duration = (2 * Math.PI / spinSpeed) * 1000;

            if (!state.isActive && now > state.nextShotTime) {
                state.isActive = true;
                state.startTime = now;
                state.endTime = now + duration;
                state.nextShotTime = Infinity; // Bloquear casteo durante el giro
                
                // Compensar offset de rotación según la IA para que el orbe empiece en el frente visual exacto de la nave
                const hasRotationOffset = (this.config.movementAI === 'chase' || this.config.movementAI === 'sniper' || this.enemy.type === 1 || this.enemy.type === 9 || this.enemy.type === 13 || this.enemy.type === 4 || this.enemy.type === 5 || this.enemy.type === 2 || this.enemy.type === 12);
                const rotOffset = hasRotationOffset ? (Math.PI / 2) : 0;
                state.startAngle = (angle !== undefined ? angle : (this.enemy.rotation || 0)) + rotOffset;

                // Notificar al cliente para que cree la visual del spin_ring y ejecute la física local
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyFire', {
                    enemyId: this.enemy.id,
                    targetId: target?.socketId || target?.id || "",
                    enemyType: this.enemy.type,
                    x: this.enemy.x, y: this.enemy.y,
                    angle: state.startAngle,
                    bulletSpeed: 0, // velocidad de traslación es 0 porque orbita
                    bulletType: "spin_ring",
                    lifetimeMs: duration,
                    damage: damage,
                    range: radius,
                    isOrbiting: true,
                    orbitRadius: radius,
                    orbitSpeed: spinSpeed,
                    orbitAngleOffset: state.startAngle
                });
            }

            if (state.isActive) {
                if (now > state.endTime) {
                    state.isActive = false;
                    state.nextShotTime = now + cooldown; // Cooldown empieza al terminar el giro
                }
            }

            this.enemy.mechState[mId] = state;
            return false;
        }

        // Mecánicas especiales delegadas a mechanics/SpecialAttackMechanics.js
        if (mech.type === "worm_boomerang") {
            return specialAttackMechanics.handleWormBoomerang.call(this, mech, mId, state, target, dist, angle, now, io, players, enemyFireRange);
        }
        if (mech.type === "wind_wall") {
            return specialAttackMechanics.handleWindWall.call(this, mech, mId, state, target, dist, angle, now, io, players, enemyFireRange);
        }
        if (mech.type === "melee_slash") {
            return specialAttackMechanics.handleMeleeSlash.call(this, mech, mId, state, target, dist, angle, now, io, players, enemyFireRange);
        }
        if (mech.type === "burrow") {
            return specialAttackMechanics.handleBurrow.call(this, mech, mId, state, target, dist, angle, now, io, players, enemyFireRange);
        }

        // Polymorph: resetear triggeredHPs si HP sube por encima de umbrales, y manejar startDelay
        if (mech.type === "polymorph") {
            if (!state.triggeredHPs) state.triggeredHPs = {};
            const hpPercent = this.enemy.maxHp > 0 ? (this.enemy.hp / this.enemy.maxHp) * 100 : 100;
            const thresholds = Array.isArray(mech.activationHPs) && mech.activationHPs.length > 0
                ? mech.activationHPs.map(Number).filter(v => !isNaN(v))
                : [70];
            // Resetear triggers si HP sube por encima
            for (const hpVal of thresholds) {
                if (hpPercent > hpVal && state.triggeredHPs[hpVal]) {
                    state.triggeredHPs[hpVal] = false;
                }
            }
            // startDelay: inicializar nextShotTime si es la primera vez
            if (state.nextShotTime === undefined || state.nextShotTime === 0) {
                state.nextShotTime = now + (mech.startDelay || 0);
            }
        }

        // v900.1: Gate genérico de activación para TODAS las mecánicas de ataque con activador (time 0 = startDelay+cooldown, hp preserva fix)
        if (mech.activationMode !== undefined && !["polymorph","meteor","execution","ascension","summoning"].includes(mech.type)) {
            if (state.activationNextTime === undefined) state.activationNextTime = now + (Number(mech.startDelay) || 0);
            const hpPercentGen = this.enemy.maxHp > 0 ? (this.enemy.hp / this.enemy.maxHp) * 100 : 100;
            const thresholdsGen = this._getHPThresholds(mech);
            if (!state.activationTriggeredHPs) state.activationTriggeredHPs = {};
            for (const hpVal of thresholdsGen) {
                if (hpPercentGen > hpVal && state.activationTriggeredHPs[hpVal]) state.activationTriggeredHPs[hpVal] = false;
            }
            let actPass = false;
            // Respetar estado de combate para ambos modos (Por Tiempo en Combate / Por HP en Combate)
            if (!this._inCombat) {
                actPass = false;
                // Mantener timer deslizante con startDelay mientras está fuera de combate (estética prolija)
                state.activationNextTime = now + (Number(mech.startDelay) || 0);
            } else if (mech.activationMode === "time") {
                if (now >= state.activationNextTime) actPass = true;
            } else {
                if (now >= state.activationNextTime) {
                    for (const hpVal of thresholdsGen) {
                        if (hpPercentGen <= hpVal) { actPass = true; state.activationTriggeredHPs[hpVal]=true; break; }
                    }
                }
            }
            if (!actPass) {
                this.enemy.mechState[mId] = state;
                return false;
            }
            // Marcar re-armado del timer de activación según modo (se re-arme tras el disparo)
            state._pendingActivationRearm = true;
        }

        if (now > state.nextShotTime) {
            // Polymorph: soporte para activationMode (time/hp) y activationHPs
            if (mech.type === "polymorph" && mech.activationMode !== "time") {
                const hpPercent = this.enemy.maxHp > 0 ? (this.enemy.hp / this.enemy.maxHp) * 100 : 100;
                const thresholds = Array.isArray(mech.activationHPs) && mech.activationHPs.length > 0
                    ? mech.activationHPs.map(Number).filter(v => !isNaN(v))
                    : [70];
                
                // Inicializar triggeredHPs si no existe
                if (!state.triggeredHPs) state.triggeredHPs = {};
                
                let shouldActivate = false;
                for (const hpVal of thresholds) {
                    if (hpPercent <= hpVal) {
                        shouldActivate = true;
                        state.triggeredHPs[hpVal] = true;
                        break;
                    }
                }
                if (!shouldActivate) {
                    this.enemy.mechState[mId] = state;
                    return false;
                }
            }
            
            // v410.5: Nº de proyectiles por ráfaga configurable (burstShots). Default: 1.
            // Polymorph usa bulletCount en lugar de burstShots
            let burstLimit = 1;
            if (mech.type === "polymorph" && mech.bulletCount !== undefined) {
                burstLimit = Math.max(1, parseInt(mech.bulletCount, 10) || 1);
            } else if (mech.burstShots !== undefined && mech.burstShots !== null && mech.burstShots !== '') {
                burstLimit = Math.max(1, parseInt(mech.burstShots, 10) || 1);
            }

            // v410.6: Polymorph - Selección de objetivos configurable
            // (targetMode: proximidad/aleatorio/más esferas/color de esfera... + targetCount)
            let polyTargets = null;
            if (mech.type === "polymorph") {
                polyTargets = this._selectTargets(players, (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange, mech.targetCount || 1, mech.targetMode || "highest_threat", mech);
                if (!polyTargets || polyTargets.length === 0) {
                    state.shotsInBurst = 0;
                    state.nextShotTime = now + (this._getRawInterval(mech) > 0 ? this._getRawInterval(mech) : (mech.cooldown || 20000));
                    this.enemy.mechState[mId] = state;
                    return false;
                }
            }

            if (state.shotsInBurst < burstLimit) {
                // El disparo de la ráfaga apunta al objetivo seleccionado (rota entre los targets)
                let aimTarget = target;
                if (polyTargets && polyTargets.length > 0) {
                    aimTarget = polyTargets[state.shotsInBurst % polyTargets.length];
                }
                if (!aimTarget) {
                    this.enemy.mechState[mId] = state;
                    return false;
                }
                const currentAngle = Math.atan2(aimTarget.y - this.enemy.y, aimTarget.x - this.enemy.x);
                
                // Daño autoritativo extraído exclusivamente de la mecánica dinámica
                const rawBaseDmg = Number(mech.bulletDamage !== undefined && mech.bulletDamage !== null ? mech.bulletDamage : (mech.damage !== undefined ? mech.damage : 0));

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyFire', {
                    enemyId: this.enemy.id,
                    targetId: aimTarget?.socketId || aimTarget?.id || "",
                    enemyType: this.enemy.type,
                    x: this.enemy.x, y: this.enemy.y, angle: currentAngle,
                    bulletSpeed: mech.bulletSpeed || 800, 
                    bulletType: mech.type || "laser",
                    mechType: mech.type || "laser",
                    mId: mId,
                    baseDamage: rawBaseDmg,
                    damage: rawBaseDmg * (this.damageMult || 1),
                    // v266.220: Pasar datos extra de la mecánica (Slow, Combustible, Giro)
                    slowAmount: mech.slowAmount || 0,
                    slowDuration: mech.slowDuration || 0,
                    lifetimeMs: mech.lifetimeMs || 0,
                    turnSpeed: mech.turnSpeed || 2.5,
                    isHoming: mech.type === "polymorph" ? !!mech.isPointAndClick : !!mech.isHoming,
                    stunDuration: mech.stunDuration || 0,
                    range: (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange,
                    // Campos específicos para minas (deceleration, explosionRadius)
                    deceleration: mech.deceleration !== undefined ? mech.deceleration : (mech.type === "mine" ? 2.0 : 3.5),
                    explosionRadius: mech.explosionRadius || 150,
                    radius: mech.explosionRadius || mech.radius || 150,
                    // Polymorph fields
                    polyDuration: mech.polyDuration || 0,
                    canMove: mech.canMove !== undefined ? mech.canMove : false,
                    canUseSkills: mech.canUseSkills !== undefined ? mech.canUseSkills : false
                });

                // v269.110: Inmovilidad al Lanzar Gancho
                if (mech.type === "hook") {
                    this.enemy.isHooking = true;
                    // Seguridad: Si falla, recuperar movimiento según config (def 2000ms)
                    const missWait = mech.hookMissWaitMs || 2000;
                    if (this.enemy._hookSafetyTimeout) clearTimeout(this.enemy._hookSafetyTimeout);
                    this.enemy._hookSafetyTimeout = setTimeout(() => {
                        this.enemy.isHooking = false;
                    }, missWait);
                }

                state.shotsInBurst++;
                state.nextShotTime = now + 150;
            } else {
                state.shotsInBurst = 0;
                if (mech.type === "polymorph") {
                    if (mech.activationMode === "time") {
                        state.nextShotTime = now + (this._getRawInterval(mech) > 0 ? this._getRawInterval(mech) : (mech.cooldown || 20000));
                    } else {
                        state.nextShotTime = now + (mech.cooldown || 20000);
                    }
                } else {
                    state.nextShotTime = now + (mech.fireRate || 2000);
                    if (state._pendingActivationRearm) {
                        if (mech.activationMode === "time") {
                            state.activationNextTime = now + (mech.cooldown || mech.fireRate || 5000);
                        } else {
                            state.activationNextTime = now + (mech.cooldown || mech.fireRate || 5000);
                        }
                        state._pendingActivationRearm = false;
                    }
                }
            }
        }
        this.enemy.mechState[mId] = state;
    }

    // v411: METEORITO (Modularizado en mechanics/BossMeteorMechanics.js)
    _handleMeteorLogic(mech, mId, target, dist, angle, now, io, players) {
        return meteorMechanics._handleMeteorLogic.call(this, mech, mId, target, dist, angle, now, io, players);
    }

    // v413: EJECUCIÓN DIRECTA (Modularizado en mechanics/BossOffensiveMechanics.js)
    _handleExecutionLogic(mech, mId, now, io, players) {
        return offensiveMechanics._handleExecutionLogic.call(this, mech, mId, now, io, players);
    }

    // v414: ASCENSIÓN TELÚRICA (Modularizado en mechanics/BossOffensiveMechanics.js)
    _handleAscensionLogic(mech, mId, target, dist, angle, now, io, players) {
        return offensiveMechanics._handleAscensionLogic.call(this, mech, mId, target, dist, angle, now, io, players);
    }


    getSpeed() {
        const speedMult = this.ambienceBoost ? (this.ambienceBoost.speedMult || 1) : 1;
        const multiplicadorMult = this.multiplicadorMult || 1;
        const baseSpeed = (this.config.speed || 0) * speedMult * multiplicadorMult;
        const slowExpired = !!(this.enemy.slowEndTime && Date.now() >= this.enemy.slowEndTime);
        const slowMult = slowExpired ? 1.0 : (this.enemy.slowMultiplier || 1.0);
        
        // v268.830: El bono viene en px/s del panel, convertir a px/tick (* 0.033)
        const auraBonus = (this.enemy.auraSpeedBonus || 0) * 0.033;
        
        let spinSpeedBuff = 0;
        if (this.enemy.spinSpeedBuffEndTime && Date.now() < this.enemy.spinSpeedBuffEndTime) {
            spinSpeedBuff = (this.enemy.spinSpeedBuffAmount || 0) * 0.033;
        }
        
        let finalSpeed = (baseSpeed + auraBonus + spinSpeedBuff) * slowMult;
        if (this.enemy.isInvisSpeedModifierActive && this.enemy.invisSpeedMultiplier !== undefined) {
            finalSpeed *= this.enemy.invisSpeedMultiplier;
        }
        return finalSpeed;
    }

    applyMovementLogic(target, dist, angle, now) {
        if (this.enemy.isHooking) return;

        // v3.6: No moverse si estamos cargando/canalizando un ataque (ej: cone_cast o mega_laser)
        const hasCastingMech = this.enemy.mechState && Object.values(this.enemy.mechState).some(m => m.isCharging);
        if (hasCastingMech) {
            this.enemy.isMoving = false;
            return;
        }

        const speed = this.getSpeed();
        const stopDist = 120; 
        
        if (dist > stopDist) {
            this.enemy.x += Math.cos(angle) * speed;
            this.enemy.y += Math.sin(angle) * speed;
        } else if (dist < stopDist - 20) {
            this.enemy.x -= Math.cos(angle) * (speed * 0.5);
            this.enemy.y -= Math.sin(angle) * (speed * 0.5);
        }
        
        this.enemy.rotation = angle + Math.PI / 2;
    }

    // v415.0: LATIGO DOMINANTE (Modularizado en mechanics/WhipSummonMechanics.js)
    _handleWhipSummonLogic(mech, mId, now, io, players) {
        return whipSummonMechanics._handleWhipSummonLogic.call(this, mech, mId, now, io, players);
    }

    // MECÁNICAS DE PUZZLE Y SUB-INVOCACIONES (Modularizado en mechanics/BossPuzzleMechanics.js)
    _handleBossPillarsLogic(mech, mId, now, io) {
        return puzzleMechanics._handleBossPillarsLogic.call(this, mech, mId, now, io);
    }
    _handleBossColorsLogic(mech, mId, now, io, players) {
        return puzzleMechanics._handleBossColorsLogic.call(this, mech, mId, now, io, players);
    }
    _handleBossWaterOrbsLogic(mech, mId, now, io, grid, players) {
        return puzzleMechanics._handleBossWaterOrbsLogic.call(this, mech, mId, now, io, grid, players);
    }
    _handleDuplicadoLogic(mech, mId, now, io) {
        return puzzleMechanics._handleDuplicadoLogic.call(this, mech, mId, now, io);
    }
    _handleSummoningLogic(mech, mId, now, io) {
        return puzzleMechanics._handleSummoningLogic.call(this, mech, mId, now, io);
    }

    // MECÁNICAS DEFENSIVAS (Modularizado en mechanics/BossDefenseMechanics.js)
    _handleSurvivalDomeLogic(mech, mId, target, dist, angle, now, io, players) {
        return defenseMechanics._handleSurvivalDomeLogic.call(this, mech, mId, target, dist, angle, now, io, players);
    }
    _handleWallDomeLogic(mech, mId, now, io) {
        return defenseMechanics._handleWallDomeLogic.call(this, mech, mId, now, io);
    }
    _handleReflectLogic(mech, mId, now, io) {
        return defenseMechanics._handleReflectLogic.call(this, mech, mId, now, io);
    }

    // v410: ROBADOR DE ESCUDO Y VIDA (Modularizado en mechanics/BossStealMechanics.js)
    _handleShieldStealLogic(mech, mId, now, io, players) {
        return stealMechanics._handleShieldStealLogic.call(this, mech, mId, now, io, players);
    }
    _onEnemyShieldStealHit(targetId, mech, mId, now, io) {
        return stealMechanics._onEnemyShieldStealHit.call(this, targetId, mech, mId, now, io);
    }
    findShieldStealMech() {
        return stealMechanics.findShieldStealMech.call(this);
    }
    _handleLifeStealLogic(mech, mId, now, io, players) {
        return stealMechanics._handleLifeStealLogic.call(this, mech, mId, now, io, players);
    }
    _handleStrangeDimensionLogic(mech, mId, now, io, players) {
        const target = this.activeTarget || (this.enemy.lastHitter && players[this.enemy.lastHitter]);
        const dist = target ? Math.hypot(target.x - this.enemy.x, target.y - this.enemy.y) : 0;
        return strangeDimensionMechanics._handleStrangeDimensionLogic.call(this, mech, mId, target, dist, now, io, players);
    }
    // v904: SOBRECARGA (Modularizado en mechanics/SobrecargaMechanics.js)
    _handleSobrecargaLogic(mech, mId, now, io, grid, players) {
        return sobrecargaMechanics._handleSobrecargaLogic.call(this, mech, mId, now, io, grid, players);
    }
    _onEnemyLifeStealHit(targetId, mech, mId, now, io) {
        return stealMechanics._onEnemyLifeStealHit.call(this, targetId, mech, mId, now, io);
    }
    findLifeStealMech() {
        return stealMechanics.findLifeStealMech.call(this);
    }

};

// Componer prototipo con submódulos extraídos (preserva herencia y super() en subclases como CloneAI)
Object.assign(
    BaseAI.prototype,
    movementBehaviors,
    targetingAndPhases,
    defensiveAuraMechanics
);

module.exports = BaseAI;
