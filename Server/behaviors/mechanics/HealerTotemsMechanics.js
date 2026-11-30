// Server/behaviors/mechanics/HealerTotemsMechanics.js
// v904.0: EL JUICIO DEL ORÁCULO (prueba para healers)
//
// El jefe invoca N totems de energía alrededor suyo. Uno de ellos es el
// "Verdadero" (sutilmente distinto). El healer debe curar ese totem hasta el
// umbral configurado antes de que se agote el tiempo.
//
// Resultado:
//   - Éxito: el totem verdadero alcanza su contador de curación y la party recibe
//            una recompensa (curación, escudo o buff de reducción de daño).
//   - Fallo: se agota el tiempo sin estabilizar el totem verdadero y la party
//            sufre el castigo configurado (daño, stun, veneno o ejecución).
//
// Todos los totems tienen un contador visible. Curar un totem falso NO falla:
// solo llena su contador. El éxito llega cuando el totem verdadero se llena.
//
// La curación se detecta cuando un jugador usa munición/skill de curación estando
// dentro del radio de un totem activo (pendingHeals del state). El campo
// healSourceMode decide si se aceptan skills, munición, cualquiera o ambas.

const { applyDebuff } = require('../../utils/debuffUtils');

function _uidOf(p) {
    if (!p) return '';
    return String(p.dbId || (p.dbUser && p.dbUser._id) || p.id || '');
}

function _releaseCastFreeze(ai, state) {
    if (state && state.freezeApplied) {
        ai.enemy._castFreezeCount = Math.max(0, (ai.enemy._castFreezeCount || 1) - 1);
        state.freezeApplied = false;
    }
}

function _emitCancel(ai, io, mId, reason, now, cooldown) {
    const state = ai.enemy.mechState[mId];
    if (state) {
        state.casting = false;
        state.castEndTime = 0;
        state.resolved = true;
        _releaseCastFreeze(ai, state);
        const retry = Math.min(8000, Math.max(1000, Number(cooldown) || 8000));
        state.nextShotTime = now + retry;
        state.nextReadyTime = now + retry;
    }
    const zoneStr = `zone_${ai.enemy.zone}`;
    io.to(zoneStr).emit('enemyCastCancel', { id: ai.enemy.id, mId: mId, type: 'healer_totems' });
    io.to(zoneStr).emit('serverEnemyAction', { id: ai.enemy.id, action: 'healer_totems_cancel', mId: mId, reason: reason || 'cancelled' });
}

function _emitProgress(ai, io, mId, state) {
    const zoneStr = `zone_${ai.enemy.zone}`;
    io.to(zoneStr).emit('serverEnemyAction', {
        id: ai.enemy.id,
        action: 'healer_totems_progress',
        mId: mId,
        silent: true,
        totems: state.totems.map(t => ({
            index: t.index,
            healed: Math.ceil(t.healed),
            required: Math.ceil(t.required || 0),
            sources: { skill: Math.ceil(t.sources.skill), ammo: Math.ceil(t.sources.ammo) }
        })),
        x: ai.enemy.x,
        y: ai.enemy.y
    });
}

function _applyPartyHeal(ai, io, players, amount) {
    const zoneStr = `zone_${ai.enemy.zone}`;
    for (const p of Object.values(players || {})) {
        if (!p || p.isDead || String(p.zone) !== String(ai.enemy.zone)) continue;
        const oldHp = p.hp;
        const oldSh = p.shield || 0;
        p.hp = Math.min(p.maxHp, (Number(p.hp) || 0) + amount);
        p.shield = Math.min(p.maxShield || p.maxHp, (Number(p.shield) || 0) + Math.round(amount * 0.5));
        const actual = Math.ceil((p.hp - oldHp) + (p.shield - oldSh));
        io.to(p.socketId).emit('environmentDamage', { damage: 0, source: 'healer_totems', heal: actual });
        io.to(zoneStr).emit('playerStatSync', {
            id: p.socketId,
            hp: Math.ceil(p.hp),
            shield: Math.ceil(p.shield),
            maxHp: p.maxHp,
            maxShield: p.maxShield,
            isDead: !!p.isDead,
            isInvulnerable: !!p.isInvulnerable,
            isInvisible: !!p.isInvisible
        });
    }
}

function _applyPartyShield(ai, io, players, amount) {
    const zoneStr = `zone_${ai.enemy.zone}`;
    for (const p of Object.values(players || {})) {
        if (!p || p.isDead || String(p.zone) !== String(ai.enemy.zone)) continue;
        p.shield = Math.min(p.maxShield || p.maxHp, (Number(p.shield) || 0) + amount);
        io.to(zoneStr).emit('playerStatSync', {
            id: p.socketId,
            hp: Math.ceil(p.hp),
            shield: Math.ceil(p.shield),
            maxHp: p.maxHp,
            maxShield: p.maxShield,
            isDead: !!p.isDead,
            isInvulnerable: !!p.isInvulnerable,
            isInvisible: !!p.isInvisible
        });
    }
}

function _applyFail(ai, mech, mId, state, now, io, players) {
    const zoneStr = `zone_${ai.enemy.zone}`;
    const failMode = mech.failMode || 'damage';
    state.resolved = true;
    state.casting = false;
    state.castEndTime = 0;
    _releaseCastFreeze(ai, state);

    const cooldown = Math.max(1000, Number(mech.cooldown) || 20000);
    state.nextShotTime = now + cooldown;
    state.nextReadyTime = now + cooldown;

    io.to(zoneStr).emit('enemyCastEnd', { id: ai.enemy.id, mId: mId, type: 'healer_totems' });

    // Seleccionar a los afectados: primero quien intentó curar (si existe), luego aleatorios.
    const pool = Object.values(players || {}).filter(p => p && !p.isDead && !p.isInvulnerable && String(p.zone) === String(ai.enemy.zone));
    const requestedCount = (failMode === 'kill')
        ? Math.max(1, Math.min(5, parseInt(mech.killCount, 10) || 1))
        : Math.max(1, Math.min(5, parseInt(mech.failTargetCount, 10) || 5));
    const affected = [];
    if (state.firstHealerId) {
        const first = pool.find(p => p.socketId === state.firstHealerId);
        if (first) affected.push(first);
    }
    for (const p of pool) {
        if (affected.length >= requestedCount) break;
        if (!affected.includes(p)) affected.push(p);
    }

    const failedTargets = [];
    if (failMode === 'kill') {
        for (const victim of affected) {
            victim.hp = 0;
            // _killPlayer marca isDead y procesa el drop autoritativo. No marcarlo antes.
            ai._killPlayer(victim, io);
            failedTargets.push({ id: victim.socketId, name: victim.user || victim.username, x: victim.x, y: victim.y, damage: 9999, dead: true, killed: true });
        }
        io.to(zoneStr).emit('gameNotification', { msg: `💀 El Oráculo ha fallado. ${failedTargets.length} jugador(es) han sido ejecutados.`, type: 'error' });
    } else if (failMode === 'stun' || failMode === 'silence') {
        const stunMs = Math.max(0, Number(mech.stunDurationMs) || 3000);
        for (const p of affected) {
            applyDebuff(p, { type: 'stun', duration: stunMs }, io, 'El Oráculo');
            failedTargets.push({ id: p.socketId, name: p.user || p.username, x: p.x, y: p.y, damage: 0, dead: false, stunned: true });
        }
        io.to(zoneStr).emit('gameNotification', { msg: `⚡ El Oráculo ha fallado. ${failedTargets.length} jugador(es) quedan paralizados.`, type: 'error' });
    } else if (failMode === 'poison') {
        const dps = Math.max(0, Number(mech.poisonDps) || 20);
        const tick = Math.max(100, Number(mech.poisonTickIntervalMs) || 1000);
        const duration = Math.max(100, Number(mech.poisonDurationMs) || 6000);
        for (const p of affected) {
            applyDebuff(p, { type: 'poison', dps, tickInterval: tick, duration }, io, 'El Oráculo');
            failedTargets.push({ id: p.socketId, name: p.user || p.username, x: p.x, y: p.y, damage: 0, dead: false, poisoned: true });
        }
        io.to(zoneStr).emit('gameNotification', { msg: `🧪 El Oráculo ha fallado. ${failedTargets.length} jugador(es) han sido envenenados.`, type: 'error' });
    } else {
        // damage (default)
        const mode = mech.failDamageMode === 'flat' ? 'flat' : 'percent';
        const failPct = Math.max(0, Number(mech.failDamagePercent) || 50);
        const flat = Math.max(0, Number(mech.failDamageFlat) || 500);
        const dmg = (p) => Math.max(1, Math.round(mode === 'flat' ? flat : ((Number(p.maxHp) || 0) * failPct / 100)));
        for (const p of affected) {
            const d = dmg(p);
            p.hp = Math.max(0, (Number(p.hp) || 0) - d);
            const dead = p.hp <= 0;
            // _killPlayer marca isDead y procesa el drop autoritativo. No marcarlo antes.
            if (dead) ai._killPlayer(p, io);
            io.to(p.socketId).emit('environmentDamage', { damage: d, source: 'healer_totems', trueDamage: true, fatal: dead });
            io.to(zoneStr).emit('playerStatSync', {
                id: p.socketId, hp: Math.ceil(p.hp), shield: Math.ceil(p.shield || 0),
                maxHp: p.maxHp, maxShield: p.maxShield, isDead: !!p.isDead,
                isInvulnerable: !!p.isInvulnerable, isInvisible: !!p.isInvisible
            });
            failedTargets.push({ id: p.socketId, name: p.user || p.username, x: p.x, y: p.y, damage: d, dead: dead });
        }
        const detail = mode === 'flat' ? `${flat} pts` : `${failPct}% de su Vida Máxima`;
        io.to(zoneStr).emit('gameNotification', { msg: `💀 El Oráculo ha fallado. ${failedTargets.length} jugador(es) sufren ${detail}.`, type: 'error' });
    }

    io.to(zoneStr).emit('serverEnemyAction', {
        id: ai.enemy.id,
        action: 'healer_totems_fail',
        mId: mId,
        success: false,
        reason: state.failReason || 'timeout',
        x: ai.enemy.x,
        y: ai.enemy.y,
        totems: state.totems,
        trueTotemIndex: state.trueIndex,
        failedTargets: failedTargets
    });

    state.totems = [];
}

function _applySuccess(ai, mech, mId, state, now, io, players) {
    const zoneStr = `zone_${ai.enemy.zone}`;
    state.resolved = true;
    state.casting = false;
    state.castEndTime = 0;
    _releaseCastFreeze(ai, state);

    const cooldown = Math.max(1000, Number(mech.cooldown) || 20000);
    state.nextShotTime = now + cooldown;
    state.nextReadyTime = now + cooldown;

    io.to(zoneStr).emit('enemyCastEnd', { id: ai.enemy.id, mId: mId, type: 'healer_totems' });

    const successMode = mech.successMode || 'heal';
    const successValue = Math.max(0, Number(mech.successValue) || 30);
    if (successMode === 'heal') {
        _applyPartyHeal(ai, io, players, successValue);
    } else if (successMode === 'shield') {
        _applyPartyShield(ai, io, players, successValue);
    } else if (successMode === 'buff') {
        for (const p of Object.values(players || {})) {
            if (!p || p.isDead || String(p.zone) !== String(ai.enemy.zone)) continue;
            p.damageReduction = Math.max(p.damageReduction || 0, successValue);
            p.damageReductionUntil = now + (Number(mech.buffDurationMs) || 8000);
        }
        io.to(zoneStr).emit('gameNotification', { msg: `✨ El Oráculo bendice a la party: +${successValue}% reducción de daño.`, type: 'success' });
    }

    io.to(zoneStr).emit('gameNotification', { msg: `✨ ¡El Oráculo ha sido estabilizado! La party recibe su bendición.`, type: 'success' });

    io.to(zoneStr).emit('serverEnemyAction', {
        id: ai.enemy.id,
        action: 'healer_totems_success',
        mId: mId,
        success: true,
        x: ai.enemy.x,
        y: ai.enemy.y,
        totems: state.totems,
        trueTotemIndex: state.trueIndex
    });

    state.totems = [];
}

function _handleHealerTotemsLogic(mech, mId, target, dist, angle, now, io, players) {
    if (!io) return false;
    if (!this.enemy.mechState) this.enemy.mechState = {};
    let state = this.enemy.mechState[mId];
    if (!state) {
        state = {
            nextShotTime: 0,
            nextReadyTime: undefined,
            casting: false,
            castEndTime: 0,
            resolved: false,
            totems: [],
            trueIndex: 0,
            firstHealerId: null,
            freezeApplied: false
        };
        this.enemy.mechState[mId] = state;
    }

    const zoneStr = `zone_${this.enemy.zone}`;
    const enemyFireRange = Number(this.config?.fireRange || this.enemy?.fireRange || 800);
    const fireRange = (mech.fireRange !== undefined && Number(mech.fireRange) > 0) ? Number(mech.fireRange) : enemyFireRange;
    const cooldown = Math.max(1000, Number(mech.cooldown) || 20000);
    const castMs = Math.max(0, Number(mech.castTimeMs) || 0);
    const timeLimitMs = Math.max(1000, Number(mech.timeLimitMs) || 10000);
    const totemCount = Math.max(2, Math.min(8, parseInt(mech.totemCount, 10) || 4));
    const healMode = mech.healRequiredMode === 'flat' ? 'flat' : 'percent';
    const healRequiredValue = Math.max(1, Number(mech.healRequiredValue) || 200);
    const flatRequired = healMode === 'flat'
        ? healRequiredValue
        : 0; // En percent se calcula con la Vida Máxima del healer que cura primero.
    const healPct = healMode === 'percent' ? healRequiredValue : 0;
    const rawSourceMode = mech.healSourceMode || 'either';
    const healSourceMode = ['skills', 'ammo', 'either', 'both'].includes(rawSourceMode) ? rawSourceMode : 'either';
    const requireParty = mech.requireParty !== false;

    const _requiredForHealer = (socketId) => {
        if (healMode === 'flat') return flatRequired;
        const healer = players && players[socketId];
        const maxHp = Number(healer && healer.maxHp) || 500;
        return Math.max(1, Math.round(maxHp * healPct / 100));
    };

    // --------------------------- CASTEO EN CURSO ---------------------------
    if (state.casting) {
        if (this.enemy.returningToSpawn) {
            _emitCancel(this, io, mId, 'leash', now, cooldown);
            return false;
        }
        if (now < state.castEndTime) return true;

        // Iniciar la prueba: generar totems.
        state.casting = false;
        state.castEndTime = 0;
        _releaseCastFreeze(this, state);

        io.to(zoneStr).emit('enemyCastEnd', { id: this.enemy.id, mId: mId, type: 'healer_totems' });

        // Posicionar totems en círculo alrededor del boss.
        const totems = [];
        const trueIndex = Math.floor(Math.random() * totemCount);
        const radius = Math.max(80, Number(mech.totemRadius) || 200);
        for (let i = 0; i < totemCount; i++) {
            const a = (i / totemCount) * Math.PI * 2;
            totems.push({
                index: i,
                x: (this.enemy.x || 0) + Math.cos(a) * radius,
                y: (this.enemy.y || 0) + Math.sin(a) * radius,
                isTrue: i === trueIndex,
                healed: 0,
                required: flatRequired,
                sources: { skill: 0, ammo: 0 },
                bothHinted: false
            });
        }
        state.totems = totems;
        state.trueIndex = trueIndex;
        state.resolved = false;
        state.startTime = now;
        state.timeLimit = timeLimitMs;
        state.firstHealerId = null;

        io.to(zoneStr).emit('serverEnemyAction', {
            id: this.enemy.id,
            action: 'healer_totems_start',
            mId: mId,
            type: 'healer_totems',
            totems: totems.map(t => ({
                index: t.index,
                x: t.x,
                y: t.y,
                healed: 0,
                required: t.required,
                sources: t.sources
            })),
            healRequiredMode: healMode,
            healRequiredValue: healRequiredValue,
            healSourceMode: healSourceMode,
            timeLimitMs: timeLimitMs,
            trueTotemIndex: trueIndex,
            x: this.enemy.x,
            y: this.enemy.y
        });

        io.to(zoneStr).emit('gameNotification', {
            msg: `🕯️ ¡EL ORÁCULO INVOCADO! El healer debe estabilizar el totem verdadero en ${Math.round(timeLimitMs / 1000)}s.`,
            type: 'warning'
        });

        return true;
    }

    // --------------------------- PRUEBA EN CURSO ---------------------------
    if (state.totems && state.totems.length > 0 && !state.resolved) {
        // Tiempo agotado → fallo.
        if (now - state.startTime >= state.timeLimit) {
            state.failReason = 'timeout';
            _applyFail(this, mech, mId, state, now, io, players);
            return true;
        }

        // Procesar curaciones pendientes en esta zona.
        if (this.state && Array.isArray(this.state.pendingHeals)) {
            const pending = this.state.pendingHeals;
            const consumed = [];
            for (let i = 0; i < pending.length; i++) {
                const h = pending[i];
                if (!h || h.zone !== this.enemy.zone) continue;
                if (h.time < state.startTime) continue;
                const age = now - h.time;
                if (age > 2000) { consumed.push(i); continue; }

                // Filtrar por método de curación configurado. Solo cuenta curación
                // identificada como skill o munición; ignora orígenes desconocidos.
                const rawSrc = h.source;
                const src = rawSrc === 'ammo' ? 'ammo' : (rawSrc === 'skill' ? 'skill' : '');
                if (src !== 'skill' && src !== 'ammo') { consumed.push(i); continue; }
                if (healSourceMode === 'skills' && src !== 'skill') { consumed.push(i); continue; }
                if (healSourceMode === 'ammo' && src !== 'ammo') { consumed.push(i); continue; }

                // Encontrar el totem más cercano al jugador que curó.
                let nearest = null;
                let nearestDist = Infinity;
                for (const t of state.totems) {
                    const d = Math.hypot(h.x - t.x, h.y - t.y);
                    if (d < nearestDist) { nearestDist = d; nearest = t; }
                }
                const totemRadius = Math.max(40, Number(mech.totemHealRadius) || 120);
                if (nearest && nearestDist <= totemRadius) {
                    const amount = Math.max(0, Number(h.amount) || 0);
                    if (amount <= 0) { consumed.push(i); continue; }

                    // El contador se calcula con la Vida Máxima del healer en modo porcentual.
                    if (!nearest.required) nearest.required = _requiredForHealer(h.socketId);
                    nearest.healed += amount;
                    if (src === 'ammo') nearest.sources.ammo += amount;
                    else if (src === 'skill') nearest.sources.skill += amount;
                    else { nearest.sources.ammo += amount; nearest.sources.skill += amount; }
                    if (!state.firstHealerId) state.firstHealerId = h.socketId;

                    // Curar un totem falso solo llena SU contador: no hay castigo.
                    _emitProgress(this, io, mId, state);

                    if (nearest.isTrue) {
                        const bothOk = healSourceMode !== 'both' || (nearest.sources.skill > 0 && nearest.sources.ammo > 0);
                        if (nearest.required > 0 && nearest.healed >= nearest.required && bothOk) {
                            _applySuccess(this, mech, mId, state, now, io, players);
                            consumed.push(i);
                            break;
                        }
                        if (healSourceMode === 'both' && !bothOk && nearest.healed >= nearest.required && !nearest.bothHinted) {
                            nearest.bothHinted = true;
                            io.to(zoneStr).emit('gameNotification', {
                                msg: '⚠️ El totem verdadero necesita curación con SKILL y MUNICIÓN.',
                                type: 'warning'
                            });
                        }
                    }
                }
                consumed.push(i);
            }
            // Limpiar pendientes consumidos.
            for (let i = consumed.length - 1; i >= 0; i--) {
                pending.splice(consumed[i], 1);
            }
        }
        return true;
    }

    // --------------------------- NUEVO CASTEO ---------------------------
    if (state.resolved) {
        if (now < (state.nextShotTime || 0)) return false;
        state.resolved = false;
        state.totems = [];
    }
    if (now < (state.nextShotTime || 0)) return false;
    if (dist > fireRange) return false;

    if (state.nextReadyTime === undefined) {
        const actMode = mech.activationMode || 'time';
        state.nextReadyTime = now + (actMode === 'time'
            ? Math.max(0, Number(mech.activationIntervalMs) || 0)
            : 0);
    }

    const hpPercent = (this.enemy.hp / Math.max(1, this.enemy.maxHp)) * 100;
    if (!this._passesActivationGate(mech, state, now, hpPercent)) return false;

    if (requireParty) {
        // Requiere al menos un healer en la party (jugador con skill de curación o munición heal).
        // Simplificación: requiere party de 2+.
        const partyMembers = [];
        // No tenemos helper de party aquí; usamos players en zona.
        for (const p of Object.values(players || {})) {
            if (p && !p.isDead && String(p.zone) === String(this.enemy.zone)) partyMembers.push(p);
        }
        if (partyMembers.length < 2) {
            state.nextShotTime = now + 1000;
            return false;
        }
    }

    state.casting = true;
    state.castEndTime = now + (castMs > 0 ? castMs : 1);
    state.freezeApplied = true;
    this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
    this.enemy.isMoving = false;

    io.to(zoneStr).emit('serverEnemyAction', {
        id: this.enemy.id,
        action: 'healer_totems_cast',
        mId: mId,
        type: 'healer_totems',
        castTimeMs: castMs > 0 ? castMs : 0,
        x: this.enemy.x,
        y: this.enemy.y
    });
    if (castMs > 0) {
        io.to(zoneStr).emit('enemyCastStart', {
            id: this.enemy.id,
            mId: mId,
            type: 'healer_totems',
            castTimeMs: castMs,
            x: this.enemy.x,
            y: this.enemy.y
        });
    }

    return true;
}

module.exports = { _handleHealerTotemsLogic };
