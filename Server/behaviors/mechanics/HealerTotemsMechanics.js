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
// Todos los totems tienen una barra de vida como la de los players, pero SOLO el
// verdadero es targeteable y curable. Su radio de curación se configura en
// AdminDash y se dibuja en escena. El éxito llega cuando ese totem alcanza el
// umbral configurado.
//
// La curación puede llegar por skill con target directo, por area de curación
// colocada dentro del radio visible o por munición usada cerca del totem.
// El campo healSourceMode decide si se aceptan skills, munición, cualquiera o ambas.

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

// El totem verdadero se registra como pseudo-entidad para que pueda ser
// targeteado por skills de curación. Se elimina en cuanto la prueba termina.
function _removeTotemTarget(ai, io, state) {
    if (!state || !state.totemTargetId) return;
    const id = state.totemTargetId;
    const zoneStr = `zone_${ai.enemy.zone}`;

    const globalState = ai.state || {};
    if (globalState.healerTotemTargets && globalState.healerTotemTargets[id]) delete globalState.healerTotemTargets[id];
    if (globalState.enemies && globalState.enemies[id]) delete globalState.enemies[id];
    if (globalState.pendingHeals) {
        globalState.pendingHeals = globalState.pendingHeals.filter(h => !h || h.totemTargetId !== id);
    }

    io.to(zoneStr).emit('serverEnemyAction', {
        id: ai.enemy.id,
        action: 'healer_totems_remove_target',
        mId: state.mId,
        targetId: id,
        silent: true
    });
    io.to(zoneStr).emit('removeEntity', { id: id });
    state.totemTargetId = null;
}

// Aplica curación al totem verdadero desde cualquier origen: skill con target,
// munición por proximidad o area de curación dentro del radio visible.
function _applyHealToTotem(ai, mech, mId, state, totem, amount, source, healerId, hx, hy, io, players) {
    if (!state || state.resolved || !totem || !totem.isTrue) return 0;
    const src = source === 'ammo' ? 'ammo' : (source === 'skill' ? 'skill' : '');
    if (!src) return 0;
    const rawMode = mech.healSourceMode || 'either';
    const mode = ['skills', 'ammo', 'either', 'both'].includes(rawMode) ? rawMode : 'either';
    if (mode === 'skills' && src !== 'skill') return 0;
    if (mode === 'ammo' && src !== 'ammo') return 0;

    const amt = Math.max(0, Number(amount) || 0);
    if (amt <= 0) return 0;

    const oldHp = Number(totem.hp) || 0;
    const maxHp = Number(totem.maxHp) || 1;
    totem.hp = Math.min(maxHp, oldHp + amt);
    const actual = totem.hp - oldHp;

    // Mantener sincronizada la pseudo-entidad curable.
    if (totem.targetId) {
        const globalState = ai.state || {};
        if (globalState.healerTotemTargets && globalState.healerTotemTargets[totem.targetId]) {
            globalState.healerTotemTargets[totem.targetId].hp = totem.hp;
            globalState.healerTotemTargets[totem.targetId].maxHp = totem.maxHp;
        }
        if (globalState.enemies && globalState.enemies[totem.targetId]) {
            globalState.enemies[totem.targetId].hp = totem.hp;
            globalState.enemies[totem.targetId].maxHp = totem.maxHp;
        }
    }

    // Las fuentes cuentan la curación aplicada aunque la barra ya esté llena,
    // para que «Ambos» siga siendo cumplible.
    if (src === 'ammo') totem.sources.ammo += amt;
    else totem.sources.skill += amt;
    if (!state.firstHealerId && healerId) state.firstHealerId = healerId;

    if (actual > 0) {
        io.to(`zone_${ai.enemy.zone}`).emit('serverEnemyAction', {
            id: ai.enemy.id,
            action: 'healer_totems_heal',
            mId: mId,
            silent: true,
            index: totem.index,
            amount: Math.ceil(actual),
            hp: Math.ceil(totem.hp),
            maxHp: Math.ceil(maxHp),
            x: totem.x,
            y: totem.y,
            healerId: healerId || null,
            hx: hx,
            hy: hy
        });
    }

    _emitProgress(ai, io, mId, state);

    const bothOk = mode !== 'both' || (totem.sources.skill > 0 && totem.sources.ammo > 0);
    if (totem.required > 0 && totem.hp >= totem.required && bothOk) {
        _applySuccess(ai, mech, mId, state, Date.now(), io, players);
    } else if (mode === 'both' && !bothOk && totem.hp >= totem.required && !totem.bothHinted) {
        totem.bothHinted = true;
        io.to(`zone_${ai.enemy.zone}`).emit('gameNotification', {
            msg: '⚠️ El totem verdadero necesita curación con SKILL y MUNICIÓN.',
            type: 'warning'
        });
    }
    return actual;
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
        _removeTotemTarget(ai, io, state);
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
            hp: Math.ceil(t.hp || 0),
            maxHp: Math.ceil(t.maxHp || 0),
            healed: Math.ceil(t.hp || 0), // compatibilidad con VFX anterior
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
            if (ai && ai._recordRecapHit) {
                ai._recordRecapHit(victim, Math.max(1, Math.round(victim.hp || 0)), 'healer_totems', 'Ejecución del Oráculo');
            }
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
            if (ai && ai._recordRecapHit) {
                ai._recordRecapHit(p, d, 'healer_totems', 'Castigo del Oráculo');
            }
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

    _removeTotemTarget(ai, io, state);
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

    _removeTotemTarget(ai, io, state);
    state.totems = [];
}

function _handleHealerTotemsLogic(mech, mId, target, dist, angle, now, io, players) {
    if (!io) return false;
    if (!this.enemy.mechState) this.enemy.mechState = {};
    let state = this.enemy.mechState[mId];
    if (!state) {
        state = {
            mId: mId,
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
    // Vida máxima de la barra de cada totem, configurada en AdminDash.
    const totemMaxHp = Math.max(1, Number(mech.totemMaxHp) || 500);
    // Radio visible de curación del totem verdadero, en píxeles del mapa.
    const totemHealRadius = Math.max(40, Number(mech.totemHealRadius) || 120);
    const healMode = mech.healRequiredMode === 'flat' ? 'flat' : 'percent';
    const healRequiredValue = Math.max(1, Number(mech.healRequiredValue) || 200);
    // Umbral para estabilizar. Nunca puede superar la barra del totem.
    const requiredHp = healMode === 'flat'
        ? Math.min(totemMaxHp, Math.max(1, Math.round(healRequiredValue)))
        : Math.max(1, Math.min(totemMaxHp, Math.round(totemMaxHp * healRequiredValue / 100)));
    const rawSourceMode = mech.healSourceMode || 'either';
    const healSourceMode = ['skills', 'ammo', 'either', 'both'].includes(rawSourceMode) ? rawSourceMode : 'either';
    const requireParty = mech.requireParty !== false;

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
            const isTrue = (i === trueIndex);
            // El totem verdadero empieza vacio (0 HP). Los falsos tienen valores aleatorios
            // entre 35% y 75% para confundir y obligar a identificar el real por los VFX.
            const fakeHp = isTrue ? 0 : Math.round(totemMaxHp * (0.35 + Math.random() * 0.40));
            totems.push({
                index: i,
                x: (this.enemy.x || 0) + Math.cos(a) * radius,
                y: (this.enemy.y || 0) + Math.sin(a) * radius,
                isTrue: isTrue,
                hp: fakeHp,
                maxHp: totemMaxHp,
                required: requiredHp,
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

        // El totem verdadero se registra como pseudo-entidad curable. Los totems
        // falsos siguen siendo solo VFX: NO se pueden targetear.
        const trueTotem = totems[trueIndex];
        const targetId = `healer_totem_${this.enemy.id}_${mId}`;
        if (!this.state.healerTotemTargets) this.state.healerTotemTargets = {};
        if (!this.state.enemies) this.state.enemies = {};
        const totemTarget = {
            id: targetId,
            type: 201,
            zone: this.enemy.zone,
            name: '🕯️ Espantapájaros del Oráculo',
            x: trueTotem.x,
            y: trueTotem.y,
            hp: trueTotem.hp,
            maxHp: trueTotem.maxHp,
            shield: 0,
            maxShield: 0,
            rotation: 0,
            isInvulnerable: true,
            isBoss: false,
            isHealerTotem: true,
            healerTotemIndex: trueIndex,
            healRadius: totemHealRadius,
            enemyId: this.enemy.id,
            mId: mId,
            applyHeal: (amount, source, healerId, hx, hy) =>
                _applyHealToTotem(this, mech, mId, state, trueTotem, amount, source, healerId, hx, hy, io, players)
        };
        trueTotem.targetId = targetId;
        this.state.healerTotemTargets[targetId] = totemTarget;
        this.state.enemies[targetId] = totemTarget;
        state.totemTargetId = targetId;

        io.to(zoneStr).emit('enemySpawn', {
            id: targetId,
            type: 201,
            zone: this.enemy.zone,
            name: '🕯️ Espantapájaros del Oráculo',
            x: trueTotem.x,
            y: trueTotem.y,
            hp: trueTotem.hp,
            maxHp: trueTotem.maxHp,
            shield: 0,
            maxShield: 0,
            rotation: 0,
            isInvulnerable: true,
            isBoss: false,
            isHealerTotem: true,
            healerTotemIndex: trueIndex,
            healRadius: totemHealRadius
        });
        io.to(zoneStr).emit('serverEnemyAction', {
            id: this.enemy.id,
            action: 'healer_totems_target',
            mId: mId,
            targetId: targetId,
            index: trueIndex,
            healRadius: totemHealRadius,
            x: trueTotem.x,
            y: trueTotem.y,
            silent: true
        });

        io.to(zoneStr).emit('serverEnemyAction', {
            id: this.enemy.id,
            action: 'healer_totems_start',
            mId: mId,
            type: 'healer_totems',
            totems: totems.map(t => ({
                index: t.index,
                x: t.x,
                y: t.y,
                hp: Math.ceil(t.hp || 0),
                maxHp: t.maxHp,
                healed: Math.ceil(t.hp || 0), // compatibilidad con VFX anterior
                required: t.required,
                sources: t.sources
            })),
            totemMaxHp: totemMaxHp,
            totemHealRadius: totemHealRadius,
            targetId: targetId,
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

        // Procesar curaciones por proximidad (principalmente munición). Las curaciones
        // con target directo y las areas ya llaman a _applyHealToTotem por su cuenta.
        if (this.state && Array.isArray(this.state.pendingHeals)) {
            const pending = this.state.pendingHeals;
            const consumed = [];
            const trueTotem = state.totems.find(t => t.isTrue);
            for (let i = 0; i < pending.length; i++) {
                const h = pending[i];
                if (!h || h.zone !== this.enemy.zone) continue;
                if (h.area || h.totemTargetId || h.handledByTotem) continue;
                if (h.time < state.startTime) continue;
                const age = now - h.time;
                if (age > 2000) { consumed.push(i); continue; }

                const src = h.source === 'ammo' ? 'ammo' : (h.source === 'skill' ? 'skill' : '');
                if (src !== 'skill' && src !== 'ammo') { consumed.push(i); continue; }

                if (trueTotem && Math.hypot(h.x - trueTotem.x, h.y - trueTotem.y) <= totemHealRadius) {
                    h.handledByTotem = true;
                    _applyHealToTotem(this, mech, mId, state, trueTotem, h.amount, src, h.socketId, h.x, h.y, io, players);
                }
                consumed.push(i);
                if (state.resolved) break;
            }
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
