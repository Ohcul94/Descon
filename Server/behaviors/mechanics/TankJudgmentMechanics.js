// Server/behaviors/mechanics/TankJudgmentMechanics.js
// v903.0: EL JUICIO DEL COLOSO
//
// El enemigo clava un ancla de energía y convoca al piloto con MAYOR VIDA MÁXIMA
// (autoridad: maxHp, no porcentaje de vida actual). Durante el casteo ese tanque
// debe permanecer dentro del ancla y, si requireAlone está activo, en soledad.
//
// Resultado:
//   - Éxito: el tanque paga un tributo de vida (fijo o % de su Vida Máxima) y el
//            jefe queda vulnerable (+% de daño recibido) durante un tiempo.
//   - Fallo: sentencia de daño verdadero = failDamagePercent% de la Vida Máxima
//            del tanque a toda la party (y a cualquier intruso dentro del ancla).
//
// Unidades:
//   castTimeMs / cooldown / vulnerabilityDuration -> ms
//   fireRange / zoneRadius                        -> px
//   tankDamageValue (percent) / failDamagePercent -> %
//   tankDamageValue (flat)                        -> pts
//
// Nota: el daño de fallo ignora escudo (daño verdadero), para que la sentencia
// sea creíble y no quede absorbida por un escudo residual. El cliente lo pinta
// como daño rojo normal mediante environmentDamage { trueDamage: true }.

const { getPartyIdBySocketId } = require('../../utils/partyUtils');

function _uidOf(p) {
    if (!p) return '';
    return String(p.dbId || (p.dbUser && p.dbUser._id) || p.id || '');
}

function _isEligible(p, zone) {
    return !!p
        && String(p.zone) === String(zone)
        && !p.isDead
        && !p.isInvisible
        && !p.inStrangeDimension
        && !p.isInvulnerable;
}

// Miembros online de la party del tanque que están en la misma zona.
// Si el tanque no tiene party, devuelve solo al tanque.
function _getPartyMembersInZone(tank, players, state) {
    const result = [];
    if (!tank) return result;

    let partyId = null;
    try {
        partyId = getPartyIdBySocketId(tank.socketId, state);
    } catch (_) {
        partyId = null;
    }

    if (partyId && state && state.parties && state.parties[partyId]) {
        const party = state.parties[partyId];
        const uids = new Set((party.members || []).map(String));
        for (const p of Object.values(players || {})) {
            if (!p || p.isDead) continue;
            if (String(p.zone) !== String(tank.zone)) continue;
            if (uids.has(_uidOf(p))) result.push(p);
        }
    }

    if (!result.some(p => p.socketId === tank.socketId)) result.push(tank);
    return result;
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
        state.tankId = null;
        _releaseCastFreeze(ai, state);
        const retry = Math.min(5000, Math.max(1000, Number(cooldown) || 5000));
        state.nextShotTime = now + retry;
        state.nextReadyTime = now + retry;
    }

    const zoneStr = `zone_${ai.enemy.zone}`;
    io.to(zoneStr).emit('enemyCastCancel', {
        id: ai.enemy.id,
        mId: mId,
        type: 'tank_judgment'
    });
    io.to(zoneStr).emit('serverEnemyAction', {
        id: ai.enemy.id,
        action: 'tank_judgment_cancel',
        mId: mId,
        reason: reason || 'cancelled'
    });
}

function _applyTankDamage(ai, io, tank, dmg, now, zoneStr) {
    const damage = Math.max(0, Math.round(dmg));
    if (damage <= 0) return 0;
    if (!tank || tank.isDead) return 0;
    if (tank.isInvulnerable || tank.inStrangeDimension) return 0;

    tank.lastCombatTime = now;
    tank.lastDirectCombatTime = now;

    if (tank.shield >= damage) {
        tank.shield -= damage;
    } else {
        tank.hp -= (damage - tank.shield);
        tank.shield = 0;
    }
    if (tank.hp < 0) tank.hp = 0;

    // El drop de muerte debe procesarse ANTES de sincronizar (isDead real).
    if (tank.hp <= 0 && !tank.isDead) {
        ai._killPlayer(tank, io);
    }

    io.to(tank.socketId).emit('environmentDamage', {
        damage: damage,
        source: 'tank_judgment'
    });
    io.to(zoneStr).emit('playerStatSync', {
        id: tank.socketId,
        hp: Math.ceil(tank.hp),
        shield: Math.ceil(tank.shield),
        maxHp: tank.maxHp,
        maxShield: tank.maxShield,
        isDead: !!tank.isDead,
        isInvulnerable: !!tank.isInvulnerable,
        isInvisible: !!tank.isInvisible
    });

    return damage;
}

function _resolveTankJudgment(ai, mech, mId, state, now, io, players) {
    const zoneStr = `zone_${ai.enemy.zone}`;
    const tank = players[state.tankId];
    const zoneRadius = Math.max(40, Number(mech.zoneRadius) || 240);
    const requireAlone = mech.requireAlone !== false;
    const failPct = Math.max(0, Number(mech.failDamagePercent) || 0);

    // El tanque pudo morir/desconectarse entre ticks.
    if (!tank || tank.isDead || String(tank.zone) !== String(ai.enemy.zone)) {
        _emitCancel(ai, io, mId, 'tank_lost', now, mech.cooldown);
        return;
    }

    state.casting = false;
    state.castEndTime = 0;
    _releaseCastFreeze(ai, state);

    const cooldown = Math.max(1000, Number(mech.cooldown) || 30000);
    state.nextShotTime = now + cooldown;
    state.nextReadyTime = now + cooldown;

    io.to(zoneStr).emit('enemyCastEnd', {
        id: ai.enemy.id,
        mId: mId,
        type: 'tank_judgment'
    });

    const anchorX = Number(state.anchorX) || 0;
    const anchorY = Number(state.anchorY) || 0;
    const tankDist = Math.hypot((tank.x || 0) - anchorX, (tank.y || 0) - anchorY);
    const tankInside = tankDist <= zoneRadius;

    // Intrusos: cualquier otro jugador elegible dentro del ancla.
    const intruders = [];
    for (const p of Object.values(players || {})) {
        if (!p || p.socketId === tank.socketId) continue;
        if (!_isEligible(p, ai.enemy.zone)) continue;
        const d = Math.hypot((p.x || 0) - anchorX, (p.y || 0) - anchorY);
        if (d <= zoneRadius) intruders.push(p);
    }

    if (!tankInside || (requireAlone && intruders.length > 0)) {
        // --------------------------------------------------------------
        // FALLO: sentencia de daño verdadero sobre la party
        // --------------------------------------------------------------
        const reason = !tankInside ? 'tank_outside' : 'intruder';
        const failDamage = Math.max(0, Math.round((Number(tank.maxHp) || 0) * failPct / 100));

        const failTargets = _getPartyMembersInZone(tank, players, ai.state);
        for (const p of intruders) {
            if (!failTargets.some(x => x.socketId === p.socketId)) failTargets.push(p);
        }

        const failedTargets = [];
        for (const p of failTargets) {
            if (!p || p.isDead) continue;
            if (p.isInvulnerable || p.inStrangeDimension) {
                failedTargets.push({
                    id: p.socketId,
                    x: p.x,
                    y: p.y,
                    damage: 0,
                    dead: false,
                    immune: true
                });
                continue;
            }

            p.lastCombatTime = now;
            p.lastDirectCombatTime = now;

            // Daño verdadero: ignora escudo.
            if (failDamage > 0) {
                p.hp = Math.max(0, (Number(p.hp) || 0) - failDamage);
            }
            const dead = p.hp <= 0;
            // _killPlayer marca isDead y procesa el drop autoritativo.
            if (dead) ai._killPlayer(p, io);

            io.to(p.socketId).emit('environmentDamage', {
                damage: failDamage,
                source: 'tank_judgment',
                trueDamage: true,
                fatal: dead
            });
            io.to(zoneStr).emit('playerStatSync', {
                id: p.socketId,
                hp: Math.ceil(p.hp),
                shield: Math.ceil(p.shield || 0),
                maxHp: p.maxHp,
                maxShield: p.maxShield,
                isDead: !!p.isDead,
                isInvulnerable: !!p.isInvulnerable,
                isInvisible: !!p.isInvisible
            });

            failedTargets.push({
                id: p.socketId,
                name: p.user || p.username || '',
                x: p.x,
                y: p.y,
                damage: failDamage,
                dead: dead,
                immune: false
            });
        }

        io.to(zoneStr).emit('serverEnemyAction', {
            id: ai.enemy.id,
            action: 'tank_judgment_fail',
            mId: mId,
            success: false,
            reason: reason,
            x: ai.enemy.x,
            y: ai.enemy.y,
            anchorX: anchorX,
            anchorY: anchorY,
            radius: zoneRadius,
            tankId: tank.socketId,
            tankX: tank.x,
            tankY: tank.y,
            tankMaxHp: tank.maxHp,
            failDamage: failDamage,
            failedTargets: failedTargets
        });

        io.to(zoneStr).emit('gameNotification', {
            msg: `💀 El Juicio del Coloso ha fallado. La sentencia descarga ${failDamage} de daño verdadero sobre la party.`,
            type: 'error'
        });

        state.tankId = null;
        return;
    }

    // ------------------------------------------------------------------
    // ÉXITO: tributo del tanque + vulnerabilidad del Coloso
    // ------------------------------------------------------------------
    const tankDamageMode = mech.tankDamageMode === 'flat' ? 'flat' : 'percent';
    const tankDamageValue = Math.max(0, Number(mech.tankDamageValue) || 0);
    const tankDamage = Math.round(
        tankDamageMode === 'flat'
            ? tankDamageValue
            : ((Number(tank.maxHp) || 0) * tankDamageValue / 100)
    );
    const appliedTankDamage = _applyTankDamage(ai, io, tank, tankDamage, now, zoneStr);

    const vulnDuration = Math.max(0, Number(mech.vulnerabilityDuration) || 0);
    const rawVuln = Number(mech.vulnerabilityMultiplier);
    // Compatibilidad: si el valor es un multiplicador decimal legacy (1.0-5.0 con decimales),
    // se usa tal cual. Si es un entero (o >= 5), se interpreta como porcentaje (15 => +15%).
    const vulnMult = Math.max(1, (rawVuln > 0 && rawVuln < 5 && !Number.isInteger(rawVuln))
        ? rawVuln
        : (1 + (Number.isFinite(rawVuln) ? rawVuln : 0) / 100));
    let vulnerabilityApplied = false;

    if (vulnDuration > 0 && vulnMult > 1) {
        const until = now + vulnDuration;
        ai.enemy.vulnerabilityUntil = Math.max(Number(ai.enemy.vulnerabilityUntil) || 0, until);
        ai.enemy.vulnerabilityMult = Math.max(Number(ai.enemy.vulnerabilityMult) || 1, vulnMult);
        vulnerabilityApplied = true;

        // Limpieza defensiva cancelable vía BaseAI._scheduleTimeout
        const schedule = (typeof ai._scheduleTimeout === 'function') ? ai._scheduleTimeout.bind(ai) : setTimeout;
        schedule(() => {
            const e = ai.enemy;
            if (!e) return;
            if (!e.vulnerabilityUntil || Date.now() >= e.vulnerabilityUntil) {
                e.vulnerabilityUntil = 0;
                e.vulnerabilityMult = 1;
            }
        }, vulnDuration + 100);

        const pct = Math.round((vulnMult - 1) * 100);
        io.to(zoneStr).emit('gameNotification', {
            msg: `⚖️ ¡Juicio superado! El Coloso queda vulnerable: +${pct}% de daño recibido durante ${Math.round(vulnDuration / 1000)}s.`,
            type: 'success'
        });
    }

    io.to(zoneStr).emit('serverEnemyAction', {
        id: ai.enemy.id,
        action: 'tank_judgment_success',
        mId: mId,
        success: true,
        reason: 'success',
        x: ai.enemy.x,
        y: ai.enemy.y,
        anchorX: anchorX,
        anchorY: anchorY,
        radius: zoneRadius,
        tankId: tank.socketId,
        tankX: tank.x,
        tankY: tank.y,
        tankDamage: appliedTankDamage,
        vulnerabilityDuration: vulnerabilityApplied ? vulnDuration : 0,
        vulnerabilityMultiplier: vulnerabilityApplied ? vulnMult : 1
    });

    state.tankId = null;
}

function _handleTankJudgmentLogic(mech, mId, target, dist, angle, now, io, players) {
    if (!io) return false;

    if (!this.enemy.mechState) this.enemy.mechState = {};
    let state = this.enemy.mechState[mId];
    if (!state) {
        state = {
            nextShotTime: 0,
            nextReadyTime: undefined,
            casting: false,
            castEndTime: 0,
            tankId: null,
            anchorX: 0,
            anchorY: 0,
            freezeApplied: false
        };
        this.enemy.mechState[mId] = state;
    }

    const zoneStr = `zone_${this.enemy.zone}`;
    const enemyFireRange = Number(this.config?.fireRange || this.enemy?.fireRange || 800);
    const fireRange = (mech.fireRange !== undefined && Number(mech.fireRange) > 0)
        ? Number(mech.fireRange)
        : enemyFireRange;
    const cooldown = Math.max(1000, Number(mech.cooldown) || 30000);
    const castMs = Math.max(0, Number(mech.castTimeMs) || 0);
    const zoneRadius = Math.max(40, Number(mech.zoneRadius) || 240);
    const requireParty = mech.requireParty !== false;

    // --------------------------- CASTEO EN CURSO ---------------------------
    if (state.casting) {
        // Si el jefe vuelve a su spawn o pierde el combate, se cancela sin castigar.
        if (this.enemy.returningToSpawn) {
            _emitCancel(this, io, mId, 'leash', now, cooldown);
            return false;
        }

        const tank = players[state.tankId];
        if (!tank || tank.isDead || String(tank.zone) !== String(this.enemy.zone)) {
            _emitCancel(this, io, mId, 'tank_lost', now, cooldown);
            return false;
        }

        // Interrupción por CC (opcional, igual que el resto de casteos internos).
        const interruptible = mech.castInterruptible !== false;
        const isCC = !!(this.enemy.isStunned || this.enemy.isFeared || this.enemy.isPolymorphed || this.enemy.isAsleep);
        if (interruptible && isCC) {
            _emitCancel(this, io, mId, 'interrupted', now, cooldown);
            return false;
        }

        if (now < state.castEndTime) return true;

        _resolveTankJudgment(this, mech, mId, state, now, io, players);
        return true;
    }

    // --------------------------- NUEVO CASTEO ---------------------------
    if (now < (state.nextShotTime || 0)) return false;
    if (dist > fireRange) return false;

    // Primer disparo: respetar "Tiempo en Combate para Activar" (0 = inmediato).
    if (state.nextReadyTime === undefined) {
        const actMode = mech.activationMode || 'time';
        state.nextReadyTime = now + (actMode === 'time'
            ? Math.max(0, Number(mech.activationIntervalMs) || 0)
            : 0);
    }

    const hpPercent = (this.enemy.hp / Math.max(1, this.enemy.maxHp)) * 100;
    if (!this._passesActivationGate(mech, state, now, hpPercent)) return false;

    // Autoridad del tanque: mayor maxHp entre los jugadores elegibles en rango.
    const selected = this._selectTargets(players, fireRange, 1, 'max_hp', mech);
    const tank = selected && selected.length ? selected[0] : null;
    if (!tank) {
        state.nextShotTime = now + 1000;
        return false;
    }

    if (requireParty) {
        const partyMembers = _getPartyMembersInZone(tank, players, this.state);
        const eligiblePartyMembers = partyMembers.filter(p => _isEligible(p, this.enemy.zone));
        if (eligiblePartyMembers.length < 2) {
            state.nextShotTime = now + 1000;
            return false;
        }
    }

    const anchorModeRequested = mech.anchorMode === 'tank' ? 'tank' : (mech.anchorMode === 'random' ? 'random' : 'boss');
    let anchorX = 0;
    let anchorY = 0;
    let anchorMode = anchorModeRequested;
    if (anchorMode === 'tank') {
        anchorX = Number(tank.x) || 0;
        anchorY = Number(tank.y) || 0;
    } else if (anchorMode === 'random') {
        const maxR = Math.max(40, Number(mech.randomAnchorRadius) || 300);
        const r = Math.random() * Math.PI * 2;
        const d = Math.random() * maxR;
        anchorX = (Number(tank.x) || 0) + Math.cos(r) * d;
        anchorY = (Number(tank.y) || 0) + Math.sin(r) * d;
        anchorMode = 'random';
    } else {
        anchorX = Number(this.enemy.x) || 0;
        anchorY = Number(this.enemy.y) || 0;
    }

    state.casting = true;
    state.castEndTime = now + castMs;
    state.tankId = tank.socketId;
    state.anchorX = anchorX;
    state.anchorY = anchorY;
    state.freezeApplied = true;
    this.enemy._castFreezeCount = (this.enemy._castFreezeCount || 0) + 1;
    this.enemy.isMoving = false;

    tank.lastCombatTime = now;
    tank.lastDirectCombatTime = now;

    const tankName = tank.user || tank.username || 'el Tanque';
    const partyMemberIds = _getPartyMembersInZone(tank, players, this.state)
        .filter(p => p && !p.isDead && p.socketId !== tank.socketId)
        .map(p => p.socketId);
    io.to(zoneStr).emit('serverEnemyAction', {
        id: this.enemy.id,
        action: 'tank_judgment_start',
        mId: mId,
        type: 'tank_judgment',
        castTimeMs: castMs,
        radius: zoneRadius,
        anchorMode: anchorMode,
        anchorX: state.anchorX,
        anchorY: state.anchorY,
        x: this.enemy.x,
        y: this.enemy.y,
        tankId: tank.socketId,
        tankName: tankName,
        tankX: tank.x,
        tankY: tank.y,
        requireAlone: mech.requireAlone !== false,
        partyMemberIds: partyMemberIds
    });

    io.to(zoneStr).emit('enemyCastStart', {
        id: this.enemy.id,
        mId: mId,
        type: 'tank_judgment',
        castTimeMs: castMs,
        x: this.enemy.x,
        y: this.enemy.y
    });

    io.to(zoneStr).emit('gameNotification', {
        msg: `⚖️ ¡EL JUICIO DEL COLOSO! ${tankName} debe sostener el ancla${mech.requireAlone !== false ? ' en soledad' : ''} durante ${Math.round(castMs / 1000)}s.`,
        type: 'warning'
    });

    return true;
}

module.exports = {
    _handleTankJudgmentLogic
};
