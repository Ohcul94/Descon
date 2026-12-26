const crypto = require('crypto');

const getAdminUsernames = () => {
    const adminEnv = process.env.ADMIN_USERNAMES || 'caelli94';
    return adminEnv.split(',').map(name => name.trim().toLowerCase()).filter(Boolean);
};

const isAdmin = (username) => {
    if (!username || typeof username !== 'string') return false;
    return getAdminUsernames().includes(username.toLowerCase());
};

const isAdminSocket = (socket) => {
    if (!socket) return false;
    if (socket.dbUser && socket.dbUser.username) {
        return isAdmin(socket.dbUser.username);
    }
    return false;
};

// --- TOKENS HTTP DE ADMINISTRADOR (emitidos tras login admin verificado por Socket.IO) ---
const adminHttpTokens = new Map(); // token -> { username, expiresAt }
const ADMIN_TOKEN_TTL_MS = 12 * 60 * 60 * 1000; // 12 horas

const cleanupAdminTokens = () => {
    const now = Date.now();
    for (const [tok, info] of adminHttpTokens.entries()) {
        if (!info || info.expiresAt <= now) {
            adminHttpTokens.delete(tok);
        }
    }
};

const issueAdminHttpToken = (username) => {
    cleanupAdminTokens();
    const token = crypto.randomBytes(32).toString('hex');
    adminHttpTokens.set(token, {
        username: String(username || '').toLowerCase(),
        expiresAt: Date.now() + ADMIN_TOKEN_TTL_MS
    });
    return token;
};

const validateAdminHttpToken = (token) => {
    if (!token || typeof token !== 'string') return null;
    const info = adminHttpTokens.get(token);
    if (!info) return null;
    if (info.expiresAt <= Date.now()) {
        adminHttpTokens.delete(token);
        return null;
    }
    if (!isAdmin(info.username)) {
        adminHttpTokens.delete(token);
        return null;
    }
    return info;
};

const revokeAdminHttpToken = (token) => {
    if (token) adminHttpTokens.delete(token);
};

// --- EXTRACCIÓN SEGURA DE IP ---
const getClientIp = (socketOrReq) => {
    if (!socketOrReq) return '0.0.0.0';
    const trustProxy = process.env.TRUST_PROXY === 'true';
    const headers = socketOrReq.handshake?.headers || socketOrReq.headers || {};
    if (trustProxy && headers['x-forwarded-for']) {
        const first = String(headers['x-forwarded-for']).split(',')[0].trim();
        if (first) return first;
    }
    return socketOrReq.handshake?.address || socketOrReq.ip || socketOrReq.socket?.remoteAddress || '0.0.0.0';
};

// --- CONTROL DE LOGIN FALLIDOS (ANTI-FUERZA BRUTA) ---
const loginFailures = new Map(); // IP -> { count, lockUntil, lastFailAt }
const LOGIN_LOCK_MS = 15 * 60 * 1000; // 15 minutos
const LOGIN_FAILURE_TTL_MS = 30 * 60 * 1000; // 30 minutos para expirar registros inactivos

const cleanupLoginFailures = () => {
    const now = Date.now();
    for (const [ip, rec] of loginFailures.entries()) {
        if (!rec || (rec.lockUntil <= now && (now - (rec.lastFailAt || 0)) > LOGIN_FAILURE_TTL_MS)) {
            loginFailures.delete(ip);
        }
    }
};

const checkLoginLock = (ip) => {
    if (!ip) return { locked: false };
    const now = Date.now();
    const record = loginFailures.get(ip);
    if (!record) return { locked: false };
    if (record.lockUntil > now) {
        return { locked: true, remaining: Math.ceil((record.lockUntil - now) / 1000) };
    }
    // El bloqueo expiró: limpiar para que un único fallo posterior no re-bloquee de inmediato
    if (record.lockUntil > 0 && record.lockUntil <= now) {
        loginFailures.delete(ip);
    }
    return { locked: false };
};

const registerLoginFailure = (ip) => {
    if (!ip) return;
    const now = Date.now();
    if (loginFailures.size > 500) cleanupLoginFailures();

    let record = loginFailures.get(ip);
    if (!record || (record.lockUntil > 0 && record.lockUntil <= now) || (now - (record.lastFailAt || 0)) > LOGIN_FAILURE_TTL_MS) {
        record = { count: 0, lockUntil: 0, lastFailAt: now };
    }
    record.count++;
    record.lastFailAt = now;
    if (record.count >= 5) {
        record.lockUntil = now + LOGIN_LOCK_MS;
    }
    loginFailures.set(ip, record);
};

const registerLoginSuccess = (ip) => {
    if (!ip) return;
    loginFailures.delete(ip);
};

// --- RATE LIMITER GENÉRICO EN MEMORIA ---
const rateLimitBuckets = new Map(); // namespace:key -> { hits: number[], lastSeen }

const checkRateLimit = (namespace, key, maxHits, windowMs) => {
    if (!key) return { allowed: true };
    const now = Date.now();
    const fullKey = `${namespace}:${key}`;
    if (rateLimitBuckets.size > 2000) {
        for (const [k, b] of rateLimitBuckets.entries()) {
            if (!b || (now - b.lastSeen) > 10 * 60 * 1000) rateLimitBuckets.delete(k);
        }
    }
    let bucket = rateLimitBuckets.get(fullKey);
    if (!bucket) {
        bucket = { hits: [], lastSeen: now };
        rateLimitBuckets.set(fullKey, bucket);
    }
    bucket.hits = bucket.hits.filter(t => (now - t) < windowMs);
    bucket.lastSeen = now;
    if (bucket.hits.length >= maxHits) {
        const oldest = bucket.hits[0] || now;
        const retryAfterSec = Math.max(1, Math.ceil((oldest + windowMs - now) / 1000));
        return { allowed: false, retryAfterSec };
    }
    bucket.hits.push(now);
    return { allowed: true };
};

// --- VALIDACIÓN Y SANITIZACIÓN DE CLAVES Y USERNAMES ---
const FORBIDDEN_KEYS = new Set(['__proto__', 'constructor', 'prototype', 'toString', 'valueOf']);

const sanitizeSafeKey = (key, maxLen = 64) => {
    if (typeof key !== 'string') return null;
    const trimmed = key.trim();
    if (!trimmed || trimmed.length > maxLen) return null;
    if (FORBIDDEN_KEYS.has(trimmed)) return null;
    // Bloquear puntos, operadores MongoDB ($) y caracteres de control
    if (!/^[a-zA-Z0-9_-]+$/.test(trimmed)) return null;
    return trimmed;
};

const isValidUsername = (username) => {
    if (typeof username !== 'string') return false;
    return /^[a-zA-Z0-9_-]{3,20}$/.test(username);
};

const isPlainObjectWithinLimit = (val, maxBytes = 65536) => {
    if (!val || typeof val !== 'object' || Array.isArray(val)) return false;
    try {
        const str = JSON.stringify(val);
        if (!str || Buffer.byteLength(str, 'utf8') > maxBytes) return false;
        // Evitar claves peligrosas (__proto__, constructor, prototype, operadores $)
        if (/\"(__proto__|constructor|prototype|\$[^"]*)\"\s*:/.test(str)) return false;
        return true;
    } catch {
        return false;
    }
};

module.exports = {
    getAdminUsernames,
    isAdmin,
    isAdminSocket,
    issueAdminHttpToken,
    validateAdminHttpToken,
    revokeAdminHttpToken,
    getClientIp,
    checkLoginLock,
    registerLoginFailure,
    registerLoginSuccess,
    checkRateLimit,
    sanitizeSafeKey,
    isValidUsername,
    isPlainObjectWithinLimit
};
