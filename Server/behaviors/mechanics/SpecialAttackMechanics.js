// Mecánicas especiales de combate: Gusanos Bumerán, Aluvión de Viento y Zambullida Telúrica
// Extraído de BaseAI._executeMechanic para mejorar legibilidad y mantenimiento.
const { applyDebuffsList } = require('../../utils/debuffUtils');
const altarDefenseManager = require('../../systems/altarDefenseManager');

module.exports = {
    handleWormBoomerang(mech, mId, state, target, dist, angle, now, io, players, enemyFireRange) {
        const cooldown = mech.cooldown || mech.fireRate || 8000;
        const count = mech.projectileCount || 3;
        const spreadRad = ((mech.spreadAngle || 60) * Math.PI) / 180;
        const speed = mech.bulletSpeed || 600;
        const range = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
        const parkTimeMs = mech.parkTimeMs !== undefined ? mech.parkTimeMs : 1000;
        const outDmg = Number(mech.bulletDamage !== undefined ? mech.bulletDamage : (mech.damage || 0)) * (this.damageMult || 1);
        const returnDmg = Number(mech.returnDamage !== undefined ? mech.returnDamage : 0) * (this.damageMult || 1);
        const hitRadius = 35;
        const zonePlayers = () => Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);

        if (!state.activeWorms) state.activeWorms = [];

        const applyWormDamage = (p, dmg) => {
            if (p.isInvulnerable || p.inStrangeDimension) return;
            p.lastCombatTime = Date.now();
            this._recordRecapHit(p, dmg, 'worm', 'Gusano Subterráneo');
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
        };

        const applyWormDebuffs = (p) => {
            if (!p || p.isInvulnerable || p.inStrangeDimension) return;
            applyDebuffsList(p, mech.debuffsList, io, 'El gusano');
        };

        // FASE 1: LANZAMIENTO DEL ABANICO
        // Se dispara si no hay gusanos activos, no está activa y ya transcurrió nextShotTime
        if (state.activeWorms.length === 0 && !state.isActive && now > state.nextShotTime) {
            state.isActive = true;
            state.activeWorms = [];
            state.nextShotTime = Infinity; // Bloquear nuevo disparo mientras vuelan
            
            const centerAngle = (target && typeof target.x === 'number' && typeof target.y === 'number')
                ? Math.atan2(target.y - this.enemy.y, target.x - this.enemy.x)
                : (angle !== undefined ? angle : (this.enemy.rotation ? this.enemy.rotation - Math.PI / 2 : 0));
                
            const step = count > 1 ? spreadRad / (count - 1) : 0;
            const clientWorms = [];

            for (let i = 0; i < count; i++) {
                const offset = (i - (count - 1) / 2) * step;
                const wormAngle = centerAngle + offset;
                const worm = {
                    id: Date.now() + "_" + i,
                    startX: this.enemy.x,
                    startY: this.enemy.y,
                    x: this.enemy.x,
                    y: this.enemy.y,
                    angle: wormAngle,
                    speed: speed,
                    range: range,
                    phase: "out",
                    dist: 0,
                    parkEndTime: 0,
                    outHit: new Set(),
                    retHit: new Set(),
                    lastSim: now,
                    createdAt: now
                };
                state.activeWorms.push(worm);
                clientWorms.push({
                    id: worm.id,
                    startX: worm.startX,
                    startY: worm.startY,
                    angle: wormAngle,
                    speed: speed,
                    range: range,
                    parkTimeMs: parkTimeMs,
                    damage: outDmg,
                    returnDamage: returnDmg
                });
            }

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "worm_volley",
                mId: mId,
                worms: clientWorms
            });

            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 2: SIMULACIÓN POR TICK (tiempo real + homing + colisión por barrido)
        if (state.activeWorms.length > 0) {
            for (let i = state.activeWorms.length - 1; i >= 0; i--) {
                const w = state.activeWorms[i];
                // v372.2: Delta REAL entre ticks (evita que el daño llegue tarde si el tick se atrasa)
                let dt = (now - (w.lastSim || now)) / 1000;
                if (dt <= 0) dt = 0.033;
                if (dt > 0.1) dt = 0.1;
                w.lastSim = now;

                // Timeout de seguridad: Limpiar si por alguna anomalía supera la vida máxima estimada
                const maxLifetimeMs = ((w.range / Math.max(50, w.speed)) * 2 * 1000) + parkTimeMs + 5000;
                if (now - (w.createdAt || w.lastSim) > maxLifetimeMs) {
                    state.activeWorms.splice(i, 1);
                    continue;
                }

                const prevX = w.x;
                const prevY = w.y;
                const hitPhase = w.phase;
                let stationary = false;

                if (w.phase === "out") {
                    w.dist += w.speed * dt;
                    if (w.dist >= w.range) {
                        w.dist = w.range;
                        w.phase = "park";
                        w.parkEndTime = now + parkTimeMs;
                    }
                    w.x = w.startX + Math.cos(w.angle) * w.dist;
                    w.y = w.startY + Math.sin(w.angle) * w.dist;
                } else if (w.phase === "park") {
                    if (now >= w.parkEndTime) w.phase = "return";
                    stationary = true;
                } else if (w.phase === "return") {
                    // v372.2: Homing hacia la posición ACTUAL del enemigo (no al origen del disparo)
                    const dx = this.enemy.x - w.x;
                    const dy = this.enemy.y - w.y;
                    const dd = Math.hypot(dx, dy);
                    const step = w.speed * dt;
                    if (isNaN(dd) || dd <= Math.max(step, hitRadius)) {
                        state.activeWorms.splice(i, 1);
                        continue;
                    }
                    w.x += (dx / dd) * step;
                    w.y += (dy / dd) * step;
                }

                zonePlayers().forEach(p => {
                    const d = stationary
                        ? Math.hypot(p.x - w.x, p.y - w.y)
                        : this._distPointToSegment(p.x, p.y, prevX, prevY, w.x, w.y);
                    if (d > hitRadius) return;

                    if (hitPhase === "out" && !w.outHit.has(p.socketId)) {
                        w.outHit.add(p.socketId);
                        applyWormDamage(p, outDmg);
                    } else if (hitPhase === "return" && !w.retHit.has(p.socketId)) {
                        w.retHit.add(p.socketId);
                        applyWormDamage(p, returnDmg);
                        applyWormDebuffs(p);
                    }
                });
            }

            // FASE 3: FIN DE LA RÁFAGA
            if (state.activeWorms.length === 0) {
                state.isActive = false;
                state.nextShotTime = now + cooldown;
            }
            this.enemy.mechState[mId] = state;
            return state.activeWorms.length > 0;
        }

        // Fallback: si por interrupción o limpieza quedó isActive sin gusanos
        if (state.isActive && state.activeWorms.length === 0) {
            state.isActive = false;
            state.nextShotTime = now + cooldown;
        }

        this.enemy.mechState[mId] = state;
        return false;
    },

    handleWindWall(mech, mId, state, target, dist, angle, now, io, players, enemyFireRange) {
        const cooldown = mech.cooldown || 8000;
        const castTimeMs = mech.castTimeMs !== undefined ? mech.castTimeMs : 2000;
        const speed = mech.bulletSpeed || 500;
        const range = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
        const width = mech.wallWidth || 140;
        const dmg = Number(mech.bulletDamage !== undefined ? mech.bulletDamage : (mech.damage || 0)) * (this.damageMult || 1);
        const pushDist = (mech.pushForce !== undefined ? Number(mech.pushForce) : 250);
        const startOffset = (mech.wallStartOffset !== undefined ? Number(mech.wallStartOffset) : 50);
        const zonePlayers = () => Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);

        const applyWindDebuffs = (p) => {
            if (p.isInvulnerable || p.inStrangeDimension) return;
            applyDebuffsList(p, mech.debuffsList, io, 'El viento cortante');
        };

        const hitPlayer = (p, ww) => {
            p.lastCombatTime = Date.now();
            this._recordRecapHit(p, dmg, 'whip', 'Torbellino');
            if (p.shield >= dmg) {
                p.shield -= dmg;
            } else {
                p.hp -= (dmg - p.shield);
                p.shield = 0;
            }
            if (p.hp < 0) p.hp = 0;
            if (p.hp <= 0) this._killPlayer(p, io);

            // v400.30: Reflejo autoritativo
            if (p.reflectActive && !p.isInvulnerable) {
                const reflectedDmg = Math.round(dmg * 0.8);
                if (reflectedDmg > 0) {
                    if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                    else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                    if (this.enemy.hp < 0) this.enemy.hp = 0;
                    io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', { id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield });
                }
            }

            io.to(p.socketId).emit('environmentDamage', { damage: dmg });

            // Expulsión hacia afuera (dirección de vuelo de la pared)
            const dx = Math.cos(ww.angle);
            const dy = Math.sin(ww.angle);
            p.x += dx * ww.pushDist;
            p.y += dy * ww.pushDist;

            io.to(`zone_${p.zone}`).emit('windPush', {
                victimId: p.socketId,
                dirX: dx,
                dirY: dy,
                distance: ww.pushDist
            });

            applyWindDebuffs(p);

            io.to(`zone_${p.zone}`).emit('playerStatSync', {
                id: p.socketId,
                hp: Math.ceil(p.hp),
                shield: Math.ceil(p.shield),
                isDead: p.isDead,
                isInvulnerable: p.isInvulnerable,
                isInvisible: p.isInvisible,
                spheres: p.spheres || []
            });
        };

        // FASE 1: CARGA EN PANTALLA
        if (!state.isCharging && !state.activeWindWall && now > state.nextShotTime && target && dist <= fireRange) {
            state.isCharging = true;
            state.chargeAngle = angle;
            state.chargeEndTime = now + castTimeMs;
            state.activeWindWall = null;

            if (castTimeMs > 0) {
                this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
                io.to(`zone_${this.enemy.zone}`).emit('enemyCastStart', {
                    id: this.enemy.id,
                    mId: mId,
                    type: mech.type,
                    castTimeMs: castTimeMs,
                    x: this.enemy.x,
                    y: this.enemy.y
                });
            }

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "wind_charging",
                type: "wind_wall",
                wallId: mId,
                duration: castTimeMs,
                angle: angle,
                range: range,
                width: width,
                launchOffset: startOffset,
                targetId: target?.id || target?.socketId || ""
            });
        } else if (state.isCharging && now > state.chargeEndTime) {
            // FASE 2: DISPARO DE LA PARED (ligeramente adelantada del enemigo)
            state.isCharging = false;
            state.isActive = true;

            if (castTimeMs > 0) {
                this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount || 1) - 1);
                io.to(`zone_${this.enemy.zone}`).emit('enemyCastEnd', {
                    id: this.enemy.id,
                    mId: mId,
                    type: mech.type
                });
            }
            const fireAngle = state.chargeAngle !== undefined ? state.chargeAngle : angle;
            const sx = this.enemy.x + Math.cos(fireAngle) * startOffset;
            const sy = this.enemy.y + Math.sin(fireAngle) * startOffset;
            state.activeWindWall = {
                startX: sx,
                startY: sy,
                x: sx,
                y: sy,
                angle: fireAngle,
                speed: speed,
                range: range,
                width: width,
                pushDist: pushDist,
                dist: 0,
                lastSim: now,
                hit: new Set()
            };
            this.enemy.rotation = fireAngle + Math.PI / 2;

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "wind_fire",
                type: "wind_wall",
                wallId: mId,
                x: sx,
                y: sy,
                angle: fireAngle,
                speed: speed,
                range: range,
                width: width,
                launchOffset: startOffset
            });
            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 3: SIMULACIÓN DE LA PARED EN MOVIMIENTO
        if (state.activeWindWall) {
            const ww = state.activeWindWall;
            let dt = (now - (ww.lastSim || now)) / 1000;
            if (dt <= 0) dt = 0.033;
            if (dt > 0.1) dt = 0.1;
            ww.lastSim = now;

            const prevX = ww.x;
            const prevY = ww.y;
            ww.dist += ww.speed * dt;
            if (ww.dist >= ww.range) ww.dist = ww.range;
            ww.x = ww.startX + Math.cos(ww.angle) * ww.dist;
            ww.y = ww.startY + Math.sin(ww.angle) * ww.dist;

            if (!ww.hit) ww.hit = new Set();

            zonePlayers().forEach(p => {
                if (ww.hit.has(p.socketId)) return;
                const d = this._distPointToSegment(p.x, p.y, prevX, prevY, ww.x, ww.y);
                if (d > (ww.width / 2)) return;
                ww.hit.add(p.socketId);
                hitPlayer(p, ww);
            });

            if (ww.dist >= ww.range) {
                state.activeWindWall = null;
                state.isActive = false;
                state.nextShotTime = now + cooldown;
                this.enemy.mechState[mId] = state;
                return false;
            }
            this.enemy.mechState[mId] = state;
            return true;
        }

        this.enemy.mechState[mId] = state;
        return false;
    },

    // 🪓 Mecánica Melee - Hachazo Corto Alcance (melee_slash) — 7 = C (arco frontal o giro 360° configurable)
    // Pega directo en el área (no carga un área): solo anticipación visual y golpe instantáneo.
    // Stun/Parálisis se gestiona vía debuffsList (no hay campo stunDuration separado).
    handleMeleeSlash(mech, mId, state, target, dist, angle, now, io, players, enemyFireRange) {
        const cooldown = mech.cooldown !== undefined ? Number(mech.cooldown) : 2500;
        const startDelay = mech.startDelay !== undefined ? Number(mech.startDelay) : 600;
        const castTimeMs = mech.castTimeMs !== undefined ? Number(mech.castTimeMs) : 350;
        const fireRange = mech.fireRange !== undefined ? Number(mech.fireRange) : 140;
        const arcAngle = mech.arcAngle !== undefined ? Number(mech.arcAngle) : 120;
        const fullCircle = !!mech.fullCircle;
        const bulletDamage = Number(mech.bulletDamage !== undefined ? mech.bulletDamage : (mech.damage || 0)) * (this.damageMult || 1);
        const pushForce = mech.pushForce !== undefined ? Number(mech.pushForce) : 0;
        // Compat: si queda arcRadius viejo en config, ignorarlo y usar fireRange como radio de impacto
        const impactRadius = fireRange;

        if (state.nextShotTime === undefined || state.nextShotTime === 0) {
            state.nextShotTime = now + startDelay;
        }

        // FASE 1: Iniciar anticipación si hay target en alcance
        if (!state.isCharging && now >= state.nextShotTime && target && dist <= fireRange) {
            state.isCharging = true;
            state.chargeEndTime = now + castTimeMs;
            state.chargeAngle = angle;

            if (castTimeMs > 0) {
                this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
                io.to(`zone_${this.enemy.zone}`).emit('enemyCastStart', {
                    id: this.enemy.id,
                    mId: mId,
                    type: mech.type,
                    castTimeMs: castTimeMs,
                    x: this.enemy.x,
                    y: this.enemy.y
                });
            }

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "melee_charging",
                type: "melee_slash",
                mId: mId,
                castTimeMs: castTimeMs,
                arcAngle: fullCircle ? 360 : arcAngle,
                arcRadius: impactRadius,
                fireRange: fireRange,
                fullCircle: fullCircle,
                x: this.enemy.x,
                y: this.enemy.y,
                angle: angle,
                targetId: target.socketId || target.id || ""
            });
            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 2: Anticipación terminada → golpe instantáneo en el área
        if (state.isCharging && now >= state.chargeEndTime) {
            state.isCharging = false;

            if (castTimeMs > 0) {
                this.enemy._castFreezeCount = Math.max(0, (this.enemy._castFreezeCount || 1) - 1);
                io.to(`zone_${this.enemy.zone}`).emit('enemyCastEnd', {
                    id: this.enemy.id,
                    mId: mId,
                    type: mech.type
                });
            }
            const slashAngle = state.chargeAngle !== undefined ? state.chargeAngle : angle;
            const halfAngleRad = fullCircle ? Math.PI : ((arcAngle * Math.PI / 180) / 2);

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "melee_slash",
                type: "melee_slash",
                mId: mId,
                arcAngle: fullCircle ? 360 : arcAngle,
                arcRadius: impactRadius,
                fireRange: fireRange,
                fullCircle: fullCircle,
                x: this.enemy.x,
                y: this.enemy.y,
                angle: slashAngle,
                damage: bulletDamage
            });

            // Daño instantáneo a jugadores dentro del arco/círculo
            const zonePlayers = Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);
            zonePlayers.forEach(p => {
                if (p.isInvulnerable || p.inStrangeDimension) return;
                const d = Math.hypot(p.x - this.enemy.x, p.y - this.enemy.y);
                if (d > impactRadius) return;
                if (!fullCircle) {
                    let diff = Math.atan2(p.y - this.enemy.y, p.x - this.enemy.x) - slashAngle;
                    while (diff < -Math.PI) diff += Math.PI * 2;
                    while (diff > Math.PI) diff -= Math.PI * 2;
                    if (Math.abs(diff) > halfAngleRad) return;
                }
                if (p.isInvulnerable) return;
                p.lastCombatTime = Date.now();
                this._recordRecapHit(p, bulletDamage, 'ice_storm', 'Tormenta Helada');
                if (p.shield >= bulletDamage) {
                    p.shield -= bulletDamage;
                } else {
                    p.hp -= (bulletDamage - p.shield);
                    p.shield = 0;
                }
                if (p.hp < 0) p.hp = 0;
                if (p.hp <= 0) this._killPlayer(p, io);
                if (p.reflectActive && !p.isInvulnerable) {
                    const reflectedDmg = Math.round(bulletDamage * 0.8);
                    if (reflectedDmg > 0) {
                        if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                        else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                        if (this.enemy.hp < 0) this.enemy.hp = 0;
                        io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', { id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield });
                    }
                }
                if (pushForce > 0 && !p.isDead) {
                    const pushAngle = Math.atan2(p.y - this.enemy.y, p.x - this.enemy.x);
                    p.x += Math.cos(pushAngle) * pushForce;
                    p.y += Math.sin(pushAngle) * pushForce;
                    io.to(`zone_${p.zone}`).emit('windPush', { victimId: p.socketId, dirX: Math.cos(pushAngle), dirY: Math.sin(pushAngle), distance: pushForce });
                }
                // Stun/Parálisis ahora solo vía debuffsList (abajo)
                applyDebuffsList(p, mech.debuffsList, io, 'El hachazo');
                io.to(p.socketId).emit('environmentDamage', { damage: bulletDamage });
                io.to(`zone_${p.zone}`).emit('playerStatSync', { id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield), isDead: p.isDead });
            });

            // Daño al Altar si está dentro del alcance del golpe
            const altarState = this.state.altarState;
            if (altarState && altarState.hp > 0 && String(altarState.zone) === String(this.enemy.zone)) {
                const altarX = Number(altarState.x) || 5000;
                const altarY = Number(altarState.y) || 5000;
                const dAltar = Math.hypot(altarX - this.enemy.x, altarY - this.enemy.y);
                if (dAltar <= impactRadius) {
                    let inArc = true;
                    if (!fullCircle) {
                        let diff = Math.atan2(altarY - this.enemy.y, altarX - this.enemy.x) - slashAngle;
                        while (diff < -Math.PI) diff += Math.PI * 2;
                        while (diff > Math.PI) diff -= Math.PI * 2;
                        if (Math.abs(diff) > halfAngleRad) inArc = false;
                    }
                    if (inArc) {
                        altarDefenseManager.applyDamageToAltar(bulletDamage, this.enemy.zone);
                    }
                }
            }

            state.nextShotTime = now + cooldown;
            this.enemy.mechState[mId] = state;
            return true;
        }

        if (state.isCharging) {
            this.enemy.rotation = (state.chargeAngle !== undefined ? state.chargeAngle : angle) + Math.PI / 2;
            this.enemy.mechState[mId] = state;
            return true;
        }

        this.enemy.mechState[mId] = state;
        return false;
    },

    handleBurrow(mech, mId, state, target, dist, angle, now, io, players, enemyFireRange) {
        const cooldown = mech.cooldown || 9000;
        const diveTimeMs = mech.castTimeMs !== undefined ? Number(mech.castTimeMs) : 1500;
        const travelSpeed = mech.burrowSpeed !== undefined ? Number(mech.burrowSpeed) : 600;
        const targetRange = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
        const radius = mech.radius !== undefined ? Number(mech.radius) : 250;
        const dmg = Number(mech.bulletDamage !== undefined ? mech.bulletDamage : (mech.damage || 0)) * (this.damageMult || 1);
        const burstMode = mech.burstMode || "burst";
        const zoneDamage = (mech.zoneDamage !== undefined ? Number(mech.zoneDamage) : 25) * (this.damageMult || 1);
        const zoneDuration = mech.zoneDuration !== undefined ? Number(mech.zoneDuration) : 4000;
        const zoneTickMs = mech.zoneTickMs !== undefined ? Number(mech.zoneTickMs) : 1000;
        const warnTimeMs = mech.warnTimeMs !== undefined ? Number(mech.warnTimeMs) : 1200;
        const undergroundMs = mech.undergroundMs !== undefined ? Number(mech.undergroundMs) : 2500;
        const targetMode = mech.targetMode || "highest_threat";
        const zonePlayers = () => Object.values(players || {}).filter(p => String(p.zone) === String(this.enemy.zone) && !p.isDead && !p.isInvisible && !p.isInvulnerable && !p.inStrangeDimension);

        const applyBurrowDebuffs = (p) => {
            if (p.isInvulnerable || p.inStrangeDimension) return;
            applyDebuffsList(p, mech.debuffsList, io, 'Las grietas del suelo');
        };

        const applyCircleDamage = (cx, cy, hitSet, dmgVal = dmg) => {
            zonePlayers().forEach(p => {
                if (hitSet && hitSet.has(p.socketId)) return;
                const d = Math.hypot(p.x - cx, p.y - cy);
                if (d > radius) return;
                if (hitSet) hitSet.add(p.socketId);
                p.lastCombatTime = Date.now();
                const applied = dmgVal;
                this._recordRecapHit(p, applied, 'mega_laser', 'Mega Láser');
                if (p.shield >= applied) {
                    p.shield -= applied;
                } else {
                    p.hp -= (applied - p.shield);
                    p.shield = 0;
                }
                if (p.hp < 0) p.hp = 0;
                if (p.hp <= 0) this._killPlayer(p, io);

                // v400.30: Reflejo autoritativo
                if (p.reflectActive && !p.isInvulnerable) {
                    const reflectedDmg = Math.round(applied * 0.8);
                    if (reflectedDmg > 0) {
                        if (this.enemy.shield >= reflectedDmg) this.enemy.shield -= reflectedDmg;
                        else { this.enemy.hp -= (reflectedDmg - this.enemy.shield); this.enemy.shield = 0; }
                        if (this.enemy.hp < 0) this.enemy.hp = 0;
                        io.to(`zone_${this.enemy.zone}`).emit('enemyDamaged', { id: this.enemy.id, hp: Math.max(0, this.enemy.hp), shield: this.enemy.shield });
                    }
                }

                io.to(p.socketId).emit('environmentDamage', { damage: applied });
                applyBurrowDebuffs(p);
                io.to(`zone_${p.zone}`).emit('playerStatSync', {
                    id: p.socketId,
                    hp: Math.ceil(p.hp),
                    shield: Math.ceil(p.shield),
                    isDead: p.isDead,
                    isInvulnerable: p.isInvulnerable,
                    isInvisible: p.isInvisible,
                    spheres: p.spheres || []
                });
            });

            // Daño al Altar si cae dentro del radio del impacto telúrico
            const altarState = this.state.altarState;
            if (altarState && altarState.hp > 0 && String(altarState.zone) === String(this.enemy.zone)) {
                const altarX = Number(altarState.x) || 5000;
                const altarY = Number(altarState.y) || 5000;
                const dAltar = Math.hypot(altarX - cx, altarY - cy);
                if (dAltar <= radius) {
                    altarDefenseManager.applyDamageToAltar(dmgVal, this.enemy.zone);
                }
            }
        };

        // v410.6: Selección unificada de objetivos (proximidad, aleatorio, vida,
        // daño, curación, MÁS ESFERAS o color de esfera)
        const selectBurrowTarget = () => {
            const sel = this._selectTargets(players, targetRange, 1, targetMode, mech);
            return sel.length > 0 ? sel[0] : null;
        };

        // FASE 0: INICIO DE LA ZAMBILLIDA (elegir target y hundirse)
        if (!state.isDiving && !state.isTraveling && !state.isActive && now > state.nextShotTime) {
            const chosen = selectBurrowTarget();
            if (!chosen) {
                this.enemy.mechState[mId] = state;
                return false;
            }
            state.isDiving = true;
            state.isActive = true;
            state.diveEndTime = now + diveTimeMs;
            state.targetId = chosen.socketId;
            state.targetX = chosen.x;
            state.targetY = chosen.y;
            state.hitPlayers = new Set();

            // v400.600: Al comenzar el hundimiento el enemigo bloquea el resto de mecánicas
            // ofensivas y cancela en el instante las canalizaciones en curso.
            // OJO: usamos _lockActions (no isBurrowed) para no interrumpir la
            // animación visual de hundirse: el AOI/egameLoop siguen con isBurrowed=false
            // hasta que el viaje comienza, y recién ahí el cliente oculta el modelo.
            this.enemy._lockActions = true;
            this._interruptActiveMechanics(now, io, mId);

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "burrow_dive",
                type: "burrow",
                duration: diveTimeMs,
                targetX: state.targetX,
                targetY: state.targetY,
                radius: radius,
                targetMode: targetMode,
                targetId: state.targetId
            });
            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 1: TERMINÓ DE HUNDIRSE -> COMIENZA EL VIAJE SUBTERRÁNEO
        if (state.isDiving && now >= state.diveEndTime) {
            state.isDiving = false;
            state.isTraveling = true;
            state.startX = this.enemy.x;
            state.startY = this.enemy.y;
            state.lastSim = now;

            // v400.600: El viaje comienza bajo tierra: aquí sí marcamos isBurrowed para
            // que el cliente oculte el modelo (el hundimiento ya terminó).
            this.enemy.isBurrowed = true;

            io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                id: this.enemy.id,
                action: "burrow_travel",
                type: "burrow",
                startX: state.startX,
                startY: state.startY,
                targetX: state.targetX,
                targetY: state.targetY,
                speed: travelSpeed
            });
            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 2: VIAJE SUBTERRÁNEO (simulación con delta real)
        if (state.isTraveling) {
            let dt = (now - (state.lastSim || now)) / 1000;
            if (dt <= 0) dt = 0.033;
            if (dt > 0.1) dt = 0.1;
            state.lastSim = now;

            // v400.500: Re-localización en vivo del objetivo mientras viaja.
            // La mecánica siempre persigue al jugador seleccionado: si sigue vivo y en rango,
            // se actualiza el destino a su posición actual (nunca aparece "en cualquier lado").
            // Si el objetivo ya no es válido o se alejó demasiado, se cancela la emboscada.
            let targetP = state.targetId ? (players[state.targetId] || null) : null;
            const targetValid = targetP && !targetP.isDead && !targetP.isInvisible && String(targetP.zone) === String(this.enemy.zone)
                && Math.hypot(targetP.x - this.enemy.x, targetP.y - this.enemy.y) <= targetRange * 1.75
                && Math.hypot(targetP.x - state.startX, targetP.y - state.startY) <= targetRange * 2.5;
            if (!targetValid) {
                state.isTraveling = false;
                state.isActive = false;
                state.nextShotTime = now + cooldown * 0.5;
                this.enemy.isBurrowed = false;
                this.enemy._lockActions = false;
                this.enemy.mechState[mId] = state;
                return false;
            }
            state.targetX = targetP.x;
            state.targetY = targetP.y;

            const dx = state.targetX - this.enemy.x;
            const dy = state.targetY - this.enemy.y;
            const dd = Math.hypot(dx, dy);
            const step = travelSpeed * dt;
            if (dd <= Math.max(step, 1)) {
                this.enemy.x = state.targetX;
                this.enemy.y = state.targetY;
                this.enemy.rotation = Math.atan2(dy, dx) + Math.PI / 2;
                state.isTraveling = false;
                state.isWarning = true;
                // Tiempo total bajo tierra en el destino; el círculo de aviso aparece
                // en el último tramo antes de salir (warnTimeMs)
                state.warnEndTime = now + undergroundMs;
                state.warnStartTime = now + Math.max(0, undergroundMs - warnTimeMs);
                state.warnSent = false;
            } else {
                this.enemy.x += (dx / dd) * step;
                this.enemy.y += (dy / dd) * step;
                this.enemy.rotation = Math.atan2(dy, dx) + Math.PI / 2;
            }
            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 3: WARNING (primer llega el enemigo oculto; al acercarse el momento de salir
        // se dibuja el círculo de peligro y en warnEndTime emerge rompiendo el suelo)
        if (state.isWarning) {
            if (!state.warnSent && now >= state.warnStartTime) {
                state.warnSent = true;
                // El enemigo sigue Oculto bajo tierra; solo se dibuja el círculo de peligro en el piso
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "burrow_warn",
                    type: "burrow",
                    x: this.enemy.x,
                    y: this.enemy.y,
                    radius: radius,
                    warns: state.warnEndTime - now
                });
            }
            if (now >= state.warnEndTime) {
                state.isWarning = false;
                state.isEmerging = true;
                state.emergeEndTime = now + 600;
                state.zoneEndTime = now + zoneDuration;
                state.lastTick = now;
                this.enemy.isBurrowed = false;
                this.enemy._lockActions = false;

                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "burrow_emerge",
                    type: "burrow",
                    x: this.enemy.x,
                    y: this.enemy.y,
                    radius: radius,
                    damage: dmg,
                    burstMode: burstMode,
                    zoneDamage: zoneDamage,
                    zoneDuration: zoneDuration,
                    zoneTickMs: zoneTickMs
                });

                // Daño de SALIDA: siempre se aplica al emerger (otrá cantidad para burst/zone)
                applyCircleDamage(this.enemy.x, this.enemy.y, state.hitPlayers, dmg);
            }
            this.enemy.mechState[mId] = state;
            return true;
        }

        // FASE 4: ZONA PERSISTENTE (tick de daño con zoneDamage mientras dure)
        if (state.isEmerging) {
            if (burstMode === "burst") {
                // Burst ya se aplicó al emerger: la mecánica termina aquí
                state.isEmerging = false;
                state.isActive = false;
                state.nextShotTime = now + cooldown;
                this.enemy.mechState[mId] = state;
                return false;
            }
            if (now < state.zoneEndTime) {
                if (now - state.lastTick >= zoneTickMs) {
                    state.lastTick = now;
                    // En zona, cada tick vuelve a afectar a quien entra (sin hitSet permanente), con zoneDamage
                    applyCircleDamage(this.enemy.x, this.enemy.y, null, zoneDamage);
                }
            } else if (now >= state.zoneEndTime) {
                io.to(`zone_${this.enemy.zone}`).emit('serverEnemyAction', {
                    id: this.enemy.id,
                    action: "burrow_zone_end",
                    type: "burrow",
                    x: this.enemy.x,
                    y: this.enemy.y
                });
                state.isEmerging = false;
                state.isActive = false;
                state.nextShotTime = now + cooldown;
                this.enemy.mechState[mId] = state;
                return false;
            }
            this.enemy.mechState[mId] = state;
            return true;
        }

        this.enemy.mechState[mId] = state;
        return false;
    }
};
