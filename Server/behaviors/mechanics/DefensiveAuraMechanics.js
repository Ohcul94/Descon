// Auras, ataque orbital, invulnerabilidad e invisibilidad (extraído de BaseAI.js)

module.exports = {
    _handleAuraLogic(mech, mId, now, io, grid, players) {
        if (!this.enemy.auraState) this.enemy.auraState = {};
        const state = this.enemy.auraState[mId] || { nextStartTime: now + this._getEffectiveInterval(mech), isActive: false, endTime: 0, lastTickTime: 0, activationTriggeredHPs: {} };

        // 1. Gestión de Ciclo (Activar/Desactivar) — Soporta activationMode genérico (time/hp) + legacy activationHP
        let hpMet = true;
        let activationPass = false;
        if (mech.activationMode === "time") {
            // Tiempo en combate: respeta startDelay + interval (0 = cooldown) y requiere estar en combate si está definido
            if (mech.activationMode !== undefined && !this._inCombat) {
                hpMet = false;
            } else {
                hpMet = now >= state.nextStartTime;
            }
            activationPass = hpMet;
        } else if (mech.activationMode === "hp") {
            if (!this._inCombat) {
                hpMet = false;
                activationPass = false;
            } else {
                const thresholds = this._getHPThresholds(mech);
                const currentHPPercent = (this.enemy.hp / this.enemy.maxHp) * 100;
                // Reset si sube por encima
                for (const hpVal of thresholds) {
                    if (currentHPPercent > hpVal && state.activationTriggeredHPs[hpVal]) state.activationTriggeredHPs[hpVal] = false;
                }
                if (now < state.nextStartTime) {
                    hpMet = false;
                } else {
                    hpMet = false;
                    for (const hpVal of thresholds) {
                        if (currentHPPercent <= hpVal) { hpMet = true; state.activationTriggeredHPs[hpVal]=true; break; }
                    }
                }
                activationPass = hpMet;
            }
        } else {
            const threshold = mech.activationHP !== undefined ? Number(mech.activationHP) : 100;
            const currentHPPercent = (this.enemy.hp / this.enemy.maxHp) * 100;
            hpMet = currentHPPercent <= threshold;
            activationPass = hpMet && now >= state.nextStartTime;
        }

        if (!state.isActive && activationPass) {
            state.isActive = true;
            state.endTime = now + (mech.duration || 5000);
            state.lastTickTime = 0;
            
            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAura', {
                id: this.enemy.id, mId: mId, type: mech.type, radius: mech.radius || 200, duration: mech.duration || 5000,
                intervalMs: mech.intervalMs || 1000, active: true
            });
        } else if (state.isActive && now >= state.endTime) {
            state.isActive = false;
            if (mech.activationMode === "time") {
                state.nextStartTime = now + this._getEffectiveInterval(mech);
            } else {
                state.nextStartTime = now + (mech.cooldown || 10000);
            }
            
            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAura', {
                id: this.enemy.id, mId: mId, active: false
            });
        }

        // 2. Ejecución de Efecto (Ticks para Daño/Cura, Constante para Velocidad)
        if (state.isActive) {
            if (mech.type === "aura_speed") {
                this._applyAuraEffect(mech, grid, players, io);
            } else {
                const interval = mech.intervalMs || 1000;
                if (now - state.lastTickTime >= interval) {
                    state.lastTickTime = now;
                    this._applyAuraEffect(mech, grid, players, io);
                    io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAuraTick', {
                        id: this.enemy.id, mId: mId, type: mech.type, radius: mech.radius || 200
                    });
                }
            }
        }
        this.enemy.auraState[mId] = state;
    },

    _applyAuraEffect(mech, grid, players, io) {
        const radius = mech.radius || 200;
        const { players: nearbyPlayers, enemies: nearbyEnemies } = grid.getNearbyEntities(this.enemy.x, this.enemy.y, this.enemy.zone);

        if (mech.type === "aura_damage") {
            nearbyPlayers.forEach(p => {
                if (String(p.zone) === String(this.enemy.zone) && !p.isDead) {
                    const d = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                    if (d <= radius) {
                        const dmg = (mech.damage || 100) * (this.damageMult || 1);
                        p.lastCombatTime = Date.now();
                        this._recordRecapHit(p, dmg, mech.type || 'aoe', mech.name || null);
                        if (p.shield >= dmg) p.shield -= dmg;
                        else { p.hp -= (dmg - p.shield); p.shield = 0; }
                        if (p.hp < 0) p.hp = 0;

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
                        
                        io.to(p.socketId).emit('environmentDamage', { damage: dmg, source: 'aura_damage' });
                        io.to(`zone_${p.zone}`).emit('playerStatSync', { id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield) });
                    }
                }
            });
        } else if (mech.type === "aura_heal") {
            const heal = mech.healAmount || 500;
            const affectsEnemies = !!mech.affectsEnemies;
            const affectsBosses = !!mech.affectsBosses;

            // Primero a sí mismo siempre (es el dueño)
            const oldHpOwner = this.enemy.hp;
            this.enemy.hp = Math.min(this.enemy.maxHp, this.enemy.hp + heal);
            io.to(`zone_${this.enemy.zone}`).emit('enemyHealed', { 
                id: this.enemy.id, 
                hp: this.enemy.hp, 
                amount: Math.max(0, this.enemy.hp - oldHpOwner) 
            });

            // A otros cercanos
            nearbyEnemies.forEach(e => {
                if (e.id !== this.enemy.id && String(e.zone) === String(this.enemy.zone) && e.hp > 0) {
                    const d = Math.hypot(e.x - this.enemy.x, e.y - this.enemy.y);
                    if (d <= radius) {
                        const isBoss = e.type >= 101;
                        if ((isBoss && affectsBosses) || (!isBoss && affectsEnemies)) {
                            const oldHp = e.hp;
                            e.hp = Math.min(e.maxHp, e.hp + heal);
                            io.to(`zone_${e.zone}`).emit('enemyHealed', { 
                                id: e.id, 
                                hp: e.hp, 
                                amount: Math.max(0, e.hp - oldHp) 
                            });
                        }
                    }
                }
            });
        } else if (mech.type === "aura_speed") {
            const speedBonus = mech.speedBonus || 2.0;
            const affectsEnemies = !!mech.affectsEnemies;
            const affectsBosses = !!mech.affectsBosses;

            // El dueño siempre recibe el bono
            this.enemy.auraSpeedBonus = (this.enemy.auraSpeedBonus || 0) + speedBonus;

            nearbyEnemies.forEach(e => {
                if (e.id !== this.enemy.id && String(e.zone) === String(this.enemy.zone) && e.hp > 0) {
                    const d = Math.hypot(e.x - this.enemy.x, e.y - this.enemy.y);
                    if (d <= radius) {
                        const isBoss = e.type >= 101;
                        if ((isBoss && affectsBosses) || (!isBoss && affectsEnemies)) {
                            e.auraSpeedBonus = (e.auraSpeedBonus || 0) + speedBonus;
                        }
                    }
                }
            });
        }
    },

    _handleOrbitalStrikeLogic(mech, state, mId, now, io) {
        const orbitDuration = mech.orbitDuration || 3000;
        const staticTime = mech.staticTime || 1000;
        const fireRate = mech.fireRate || 5000;
        const radius = mech.orbitRadius || 180;
        const speed = mech.orbitSpeed || 2.0;
        const count = mech.circleCount || 4;

        if (!state.isActive) {
            // FASE 1: INICIO
            state.isActive = true;
            state.isOrbiting = true;
            state.orbitStartTime = now;
            state.orbitEndTime = now + orbitDuration;
            
            const strikeId = Date.now().toString();
            state.strikeId = strikeId;

            for (let i = 0; i < count; i++) {
                const angleOffset = (i * Math.PI * 2 / count);
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyFire', {
                    enemyId: this.enemy.id, 
                    enemyType: this.enemy.type,
                    x: this.enemy.x, y: this.enemy.y, 
                    angle: angleOffset,
                    bulletSpeed: mech.bulletSpeed || 1200, 
                    bulletType: "orbital_mine",
                    strikeId: strikeId, 
                    damage: Number(mech.bulletDamage !== undefined ? mech.bulletDamage : (mech.damage || 0)) * (this.damageMult || 1), 
                    range: mech.fireRange || 1000,
                    isOrbiting: true,
                    orbitRadius: radius,
                    orbitSpeed: speed,
                    orbitAngleOffset: angleOffset
                });
            }

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id, action: "orbital_strike_start", strikeId: strikeId
            });
        } else {
            // PROCESAR FASES EXISTENTES
            if (state.isOrbiting && now > state.orbitEndTime) {
                state.isOrbiting = false;
                state.isStatic = true;
                state.staticEndTime = now + staticTime;
                
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id, action: "orbital_strike_static", duration: staticTime
                });
            } else if (state.isStatic && now > state.staticEndTime) {
                state.isStatic = false;
                state.isFiring = true;
                state.fireEndTime = now + 500; 
                state.nextShotTime = now + fireRate;

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id, action: "orbital_strike_fire"
                });
            } else if (state.isFiring && now > state.fireEndTime) {
                state.isFiring = false;
                state.isActive = false; // FIN DEL CICLO
            }
        }
    },

    // v269.180: Lógica de Invulnerabilidad (NPC/Boss)
    _handleInvulnerabilityLogic(mech, mId, now, io) {
        if (!this.enemy.defState) this.enemy.defState = {};
        const state = this.enemy.defState[mId] || { 
            nextReadyTime: now + this._getEffectiveInterval(mech), 
            isActive: false, 
            endTime: 0,
            combatStartTime: null
        };
        this.enemy.defState[mId] = state;

        const hpPercent = (this.enemy.hp / this.enemy.maxHp) * 100;

        // Resetear si salimos de combate
        if (!this._inCombat) {
            state.isActive = false;
            this._isDefenseSkillActive = false;
            this.enemy.isInvulnerable = false;
            state.combatStartTime = null;
            state.nextReadyTime = now + this._getEffectiveInterval(mech);
        } else if (!state.combatStartTime) {
            state.combatStartTime = now;
            if (mech.activationMode === "time") {
                state.nextReadyTime = now + this._getEffectiveInterval(mech);
            }
        }

        // Desactivar si expiró la duración
        if (state.isActive) {
            if (now > state.endTime) {
                state.isActive = false;
                this._isDefenseSkillActive = false;
                this.enemy.isInvulnerable = false;

                state.nextReadyTime = now + (mech.cooldown || 10000);

                io.to(`zone_${this.enemy.zone}`).emit("vfx_invulnerable", { 
                    id: this.enemy.id, 
                    active: false 
                });
            }
            return;
        }

        if (now < state.nextReadyTime) return;

        let shouldActivate = false;

        if (mech.activationMode === "time") {
            shouldActivate = true;
            state.nextReadyTime = now + this._getEffectiveInterval(mech);
        } else {
            const thresholds = (mech.activationHPs && mech.activationHPs.length > 0)
                ? mech.activationHPs
                : [mech.activationHP || 70];
            for (const hpVal of thresholds) {
                if (hpPercent <= Number(hpVal)) {
                    shouldActivate = true;
                    break;
                }
            }
        }

        if (shouldActivate) {
            state.isActive = true;
            this._isDefenseSkillActive = true;
            this.enemy.isInvulnerable = true;
            state.endTime = now + (mech.duration || 3000);

            io.to(`zone_${this.enemy.zone}`).emit("vfx_invulnerable", { 
                id: this.enemy.id, 
                active: true, 
                duration: mech.duration || 3000 
            });
        }
    },

    _handleInvisibilityLogic(mech, mId, now, io) {
        if (!this.enemy.defState) this.enemy.defState = {};
        const state = this.enemy.defState[mId] || { 
            nextReadyTime: now + this._getEffectiveInterval(mech), 
            isActive: false, 
            endTime: 0,
            triggeredHPs: {},
            combatStartTime: null
        };
        this.enemy.defState[mId] = state;

        const hpPercent = (this.enemy.hp / this.enemy.maxHp) * 100;

        // Resetear triggers y timers si salimos de combate
        if (!this._inCombat) {
            state.triggeredHPs = {};
            state.combatStartTime = null;
            state.nextReadyTime = now + this._getEffectiveInterval(mech);
            state.isActive = false;
        } else if (this._inCombat && !state.combatStartTime) {
            state.combatStartTime = now;
            if (mech.activationMode === "time") {
                state.nextReadyTime = now + this._getEffectiveInterval(mech);
            }
        }

        // 1. Terminar si ya pasó el tiempo de la invisibilidad
        if (state.isActive && now >= state.endTime) {
            state.isActive = false;
            this.enemy.isInvisible = false;
            this.enemy.isCamouflaged = false;
            this.enemy.isInvisSpeedModifierActive = false;
            
            state.nextReadyTime = now + (mech.cooldown || 10000);

            io.to(`zone_${this.enemy.zone}`).emit("serverEnemyInvis", { 
                id: this.enemy.id, 
                active: false 
            });
        }

        // 2. Activar si cumple condiciones
        let shouldActivate = false;
        if (!state.isActive && now >= state.nextReadyTime && this._inCombat) {
            if (mech.activationMode === "time") {
                shouldActivate = true;
            } else {
                // Modo HP (por defecto)
                let thresholds = [];
                if (Array.isArray(mech.activationHPs)) {
                    thresholds = mech.activationHPs.map(Number).filter(v => !isNaN(v));
                } else if (mech.activationHP !== undefined) {
                    thresholds = [Number(mech.activationHP)];
                } else {
                    thresholds = [50];
                }

                if (!state.triggeredHPs) {
                    state.triggeredHPs = {};
                }

                for (const hpVal of thresholds) {
                    if (hpPercent <= hpVal) {
                        shouldActivate = true;
                        state.triggeredHPs[hpVal] = true;
                        break;
                    }
                }
            }
        }

        if (shouldActivate) {
            state.isActive = true;
            state.endTime = now + (mech.duration || 5000);
            
            const isCamo = mech.invisType === "camouflage";
            if (isCamo) {
                this.enemy.isCamouflaged = true;
                this.enemy.isInvisible = false;
            } else {
                this.enemy.isInvisible = true;
                this.enemy.isCamouflaged = false;
            }

            if (mech.changeSpeed) {
                this.enemy.isInvisSpeedModifierActive = true;
                this.enemy.invisSpeedMultiplier = mech.invisSpeedMultiplier !== undefined ? Number(mech.invisSpeedMultiplier) : 1.0;
            } else {
                this.enemy.isInvisSpeedModifierActive = false;
            }

            this.enemy.keepAttackingWhenInvis = mech.keepAttacking !== false;

            io.to(`zone_${this.enemy.zone}`).emit("serverEnemyInvis", { 
                id: this.enemy.id, 
                active: true,
                invisType: mech.invisType || "invisibility",
                duration: mech.duration || 5000 
            });
        }
    }
};
