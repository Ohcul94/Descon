// Helpers de estado y velocidad efectiva para el GameLoop (extraído de gameLoop.js)
const { getSkillSpeedBonus } = require('../statCalculator');

const isTimedEffectActive = (flag, endTime, now) => {
    const end = Number(endTime || 0);
    if (end > 0) return now < end;
    return !!flag;
};

const getStatusEffects = (ent) => {
    const now = Date.now();
    return {
        slowed: isTimedEffectActive(ent.isSlowed, ent.slowEndTime, now),
        stunned: isTimedEffectActive(ent.isStunned, ent.stunEndTime, now),
        bleeding: isTimedEffectActive(ent.isBleeding, ent.bleedEndTime, now),
        poisoned: isTimedEffectActive(ent.isPoisoned, ent.poisonEndTime, now),
        frozen: isTimedEffectActive(ent.isFrozen, ent.freezeEndTime, now),
        feared: isTimedEffectActive(ent.isFeared, ent.fearEndTime, now),
        provoked: !!(ent.forcedTarget && ent.tauntEndTime && now < ent.tauntEndTime),
        polymorphed: isTimedEffectActive(ent.isPolymorphed, ent.polyEndTime, now),
        rooted: isTimedEffectActive(ent.isRooted, ent.rootEndTime, now),
        silenced: isTimedEffectActive(ent.isSilenced, ent.silencedUntil, now)
    };
};

const getStatusTimers = (ent, now) => {
    const timers = {};
    if (ent.slowEndTime && now < ent.slowEndTime) timers.slow = ent.slowEndTime - now;
    if (ent.stunEndTime && now < ent.stunEndTime) timers.stun = ent.stunEndTime - now;
    if (ent.bleedEndTime && now < ent.bleedEndTime) timers.bleed = ent.bleedEndTime - now;
    if (ent.poisonEndTime && now < ent.poisonEndTime) timers.poison = ent.poisonEndTime - now;
    if (ent.freezeEndTime && now < ent.freezeEndTime) timers.freeze = ent.freezeEndTime - now;
    if (ent.fearEndTime && now < ent.fearEndTime) timers.fear = ent.fearEndTime - now;
    if (ent.tauntEndTime && now < ent.tauntEndTime && ent.forcedTarget) timers.provoked = ent.tauntEndTime - now;
    if (ent.polyEndTime && now < ent.polyEndTime) timers.poly = ent.polyEndTime - now;
    if (ent.rootEndTime && now < ent.rootEndTime) timers.root = ent.rootEndTime - now;
    if (ent.silencedUntil && now < ent.silencedUntil) timers.silence = ent.silencedUntil - now;
    return timers;
};

const getEnemyRealSpeedPxPerSec = (e, now) => {
    if (!e) return 0;
    const lockedByCC = !!(
        isTimedEffectActive(e.isStunned, e.stunEndTime, now) ||
        isTimedEffectActive(e.isFrozen, e.freezeEndTime, now) ||
        isTimedEffectActive(e.isAsleep, e.sleepEndTime, now) ||
        isTimedEffectActive(e.isRooted, e.rootEndTime, now) ||
        e.isHooking
    );
    if (lockedByCC) return 0;
    if (e.ai && typeof e.ai.getSpeed === 'function') {
        return Math.max(0, Math.round(e.ai.getSpeed() / 0.033));
    }
    return Math.max(0, Math.round(Number(e.speed) || 0));
};

const getPlayerRealSpeedPxPerSec = (p, now) => {
    if (!p) return 0;
    const locked = !!(
        p.isDead ||
        isTimedEffectActive(p.isStunned, p.stunEndTime, now) ||
        isTimedEffectActive(p.isFrozen, p.freezeEndTime, now) ||
        isTimedEffectActive(p.isAsleep, p.sleepEndTime, now) ||
        isTimedEffectActive(p.isRooted, p.rootEndTime, now) ||
        (isTimedEffectActive(p.isPolymorphed, p.polyEndTime, now) && p.polyCanMove === false)
    );
    if (locked) return 0;
    let spd = (Number(p.speed) || 300) + getSkillSpeedBonus(p, now);
    if (isTimedEffectActive(p.isSlowed, p.slowEndTime, now) && p.slowPoints) {
        const slowAmt = p.slowIsPercentage ? (spd * (Number(p.slowPoints) / 100)) : Number(p.slowPoints);
        spd = Math.max(10, spd - slowAmt);
    }
    return Math.max(0, Math.round(spd));
};

module.exports = {
    isTimedEffectActive,
    getStatusEffects,
    getStatusTimers,
    getEnemyRealSpeedPxPerSec,
    getPlayerRealSpeedPxPerSec
};
