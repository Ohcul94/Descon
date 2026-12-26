// Server/utils/chatUtils.js
// Configuración dinámica de longitud y reglas Anti-Spam por canal (normal vs global)

function clampInt(val, def, min, max) {
    const n = parseInt(val, 10);
    if (isNaN(n)) return def;
    return Math.max(min, Math.min(max, n));
}

function getChatConfig(serverConfig) {
    const raw = serverConfig?.chatConfig || {};
    const spamRaw = raw.antiSpam || {};
    const normalRaw = spamRaw.normal || {};
    const globalRaw = spamRaw.global || {};

    return {
        globalChatEnabled: raw.globalChatEnabled !== undefined ? !!raw.globalChatEnabled : true,
        maxMessageLength: clampInt(raw.maxMessageLength, 70, 10, 500),
        antiSpam: {
            enabled: spamRaw.enabled !== undefined ? !!spamRaw.enabled : true,
            exemptAdmins: !!spamRaw.exemptAdmins,
            normal: {
                maxMessages: clampInt(normalRaw.maxMessages, 5, 1, 100),
                windowSeconds: clampInt(normalRaw.windowSeconds, 10, 1, 3600),
                cooldownSeconds: clampInt(normalRaw.cooldownSeconds, 5, 0, 3600)
            },
            global: {
                maxMessages: clampInt(globalRaw.maxMessages, 2, 1, 100),
                windowSeconds: clampInt(globalRaw.windowSeconds, 15, 1, 3600),
                cooldownSeconds: clampInt(globalRaw.cooldownSeconds, 15, 0, 3600)
            }
        }
    };
}

/**
 * Evalúa el Anti-Spam para un jugador solo en canales públicos ('global' y 'region'/Local).
 * Los canales privados ('team' y 'clan') quedan exentos de anti-spam.
 * Mantiene el historial en `player._chatSpamState`.
 */
function checkChatAntiSpam(player, channel, isAdminUser, serverConfig, now = Date.now()) {
    const cfg = getChatConfig(serverConfig);
    if (!cfg.antiSpam.enabled) return { allowed: true };
    if (cfg.antiSpam.exemptAdmins && isAdminUser) return { allowed: true };
    if (!player) return { allowed: true };

    const ch = String(channel || 'global');

    // Canales privados ('team', 'clan'): exentos de cooldown estricto pero protegidos contra flood masivo (DoS)
    if (ch === 'team' || ch === 'clan') {
        if (!player._chatPrivateSpam) player._chatPrivateSpam = [];
        player._chatPrivateSpam = player._chatPrivateSpam.filter(t => (now - t) < 5000);
        if (player._chatPrivateSpam.length >= 15) {
            return {
                allowed: false,
                reason: 'rate',
                retryAfterSec: 3,
                msg: '🚫 Anti-Spam: demasiados mensajes seguidos. Espera unos segundos.'
            };
        }
        player._chatPrivateSpam.push(now);
        return { allowed: true };
    }

    const isGlobal = ch === 'global';
    const bucketKey = isGlobal ? 'global' : 'normal';
    const channelLabel = isGlobal ? 'Global' : (ch === 'whisper' ? 'Susurro' : 'Local');
    const rule = cfg.antiSpam[bucketKey];

    if (!player._chatSpamState) {
        player._chatSpamState = {
            global: { times: [], blockedUntil: 0 },
            normal: { times: [], blockedUntil: 0 }
        };
    }
    const bucket = player._chatSpamState[bucketKey];

    if (bucket.blockedUntil && now < bucket.blockedUntil) {
        const retryAfterSec = Math.max(1, Math.ceil((bucket.blockedUntil - now) / 1000));
        return {
            allowed: false,
            reason: 'cooldown',
            retryAfterSec,
            msg: `⏳ Anti-Spam (${channelLabel}): espera ${retryAfterSec}s para volver a escribir.`
        };
    }

    const windowMs = rule.windowSeconds * 1000;
    bucket.times = bucket.times.filter(t => (now - t) < windowMs);

    if (bucket.times.length >= rule.maxMessages) {
        let retryAfterSec = 1;
        if (rule.cooldownSeconds > 0) {
            bucket.blockedUntil = now + (rule.cooldownSeconds * 1000);
            retryAfterSec = rule.cooldownSeconds;
        } else {
            const oldest = bucket.times[0] || now;
            retryAfterSec = Math.max(1, Math.ceil((oldest + windowMs - now) / 1000));
        }
        return {
            allowed: false,
            reason: 'rate',
            retryAfterSec,
            msg: `🚫 Anti-Spam (${channelLabel}): máximo ${rule.maxMessages} mensajes cada ${rule.windowSeconds}s. Espera ${retryAfterSec}s.`
        };
    }

    bucket.times.push(now);
    return { allowed: true };
}

module.exports = {
    getChatConfig,
    checkChatAntiSpam
};
