// bugReportManager.js (v1.0) - Almacenamiento y validación de reportes de bugs
// Todos los campos de texto se tratan como TEXTO PLANO: se eliminan caracteres
// de control y nunca se interpretan como código/HTML.
const fs = require('fs-extra');
const path = require('path');

const DATA_DIR = path.join(__dirname, '..', 'data');
const REPORTS_FILE = path.join(DATA_DIR, 'bugReports.json');

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MAX_DESC_CHARS = 1000;
const MAX_IMAGES = 2;
const MAX_IMAGE_BYTES = 3 * 1024 * 1024; // 3 MB por imagen
const ALLOWED_MIMES = new Set(['image/png', 'image/jpeg', 'image/webp']);
const REPORT_COOLDOWN_MS = 30000; // Anti-spam: 1 reporte por jugador cada 30 s

let reports = [];
let nextId = 1;
let loaded = false;
const lastReportByUser = new Map(); // user -> timestamp del último reporte

function isRateLimited(userKey) {
    const now = Date.now();
    const last = lastReportByUser.get(userKey) || 0;
    if (now - last < REPORT_COOLDOWN_MS) return true;
    lastReportByUser.set(userKey, now);
    return false;
}

function init() {
    if (loaded) return;
    loaded = true;
    try {
        if (fs.existsSync(REPORTS_FILE)) {
            const raw = fs.readJsonSync(REPORTS_FILE);
            if (Array.isArray(raw)) {
                reports = raw;
                nextId = reports.reduce((m, r) => Math.max(m, Number(r.id) || 0), 0) + 1;
            }
        }
    } catch (e) {
        console.error('[BUG-REPORT] Error cargando reportes:', e.message);
    }
}

let saveInFlight = false;
let saveQueued = false;

async function flushSaveAsync() {
    if (saveInFlight) {
        saveQueued = true;
        return;
    }
    saveInFlight = true;
    try {
        do {
            saveQueued = false;
            await fs.ensureDir(DATA_DIR);
            const tmpPath = `${REPORTS_FILE}.tmp.${process.pid}.${Date.now()}`;
            await fs.writeJson(tmpPath, reports, { spaces: 2 });
            await fs.move(tmpPath, REPORTS_FILE, { overwrite: true });
        } while (saveQueued);
    } catch (e) {
        console.error('[BUG-REPORT] Error guardando reportes de forma asíncrona:', e.message);
    } finally {
        saveInFlight = false;
    }
}

function save() {
    // Escritura asíncrona atómica en cola (evita congelar el Event Loop con imágenes Base64 grandes)
    flushSaveAsync();
}

function sanitizeText(raw, maxLen = 1000) {
    if (typeof raw !== 'string') return '';
    let out = '';
    for (const ch of raw) {
        const code = ch.codePointAt(0);
        if (code < 32 && code !== 10) continue; // Elimina control chars, conserva saltos de línea
        out += ch;
    }
    return out.trim().substring(0, maxLen);
}

function isValidEmail(email) {
    return typeof email === 'string' && EMAIL_RE.test(email) && email.length <= 200;
}

function validateImages(images) {
    if (images === undefined || images === null) return { ok: true, images: [] };
    if (!Array.isArray(images)) return { ok: false, error: 'REPORTE RECHAZADO: IMÁGENES INVÁLIDAS.' };
    if (images.length > MAX_IMAGES) return { ok: false, error: 'REPORTE RECHAZADO: MÁXIMO ' + MAX_IMAGES + ' IMÁGENES.' };

    const clean = [];
    for (const img of images) {
        if (!img || typeof img !== 'object') return { ok: false, error: 'REPORTE RECHAZADO: IMAGEN INVÁLIDA.' };
        const mime = typeof img.mime === 'string' ? img.mime.toLowerCase() : '';
        const data = typeof img.data === 'string' ? img.data : '';
        if (!ALLOWED_MIMES.has(mime)) return { ok: false, error: 'REPORTE RECHAZADO: FORMATO DE IMAGEN NO SOPORTADO.' };
        if (!data || data.length < 32) return { ok: false, error: 'REPORTE RECHAZADO: IMAGEN VACÍA O CORRUPTO.' };
        // Verificación de tamaño decodificado (aprox) contra el máximo permitido
        if (data.length > (MAX_IMAGE_BYTES * 4) / 3 + 64) {
            return { ok: false, error: 'REPORTE RECHAZADO: IMAGEN SUPERIOR A 3 MB.' };
        }
        const name = sanitizeText(String(img.name || 'imagen'), 80) || 'imagen';
        clean.push({ name, mime, data });
    }
    return { ok: true, images: clean };
}

function addReport({ nick, email, phone, description, images, zone, level, ip }) {
    init();
    const clamp = (v, min, max) => Math.min(max, Math.max(min, Math.round(Number(v) || 1)));
    const report = {
        id: nextId++,
        nick: sanitizeText(String(nick || 'Desconocido'), 40),
        email: sanitizeText(String(email || ''), 200),
        phone: sanitizeText(String(phone || ''), 40),
        description: sanitizeText(String(description || ''), MAX_DESC_CHARS),
        images: images || [],
        zone: clamp(zone, 1, 9999),
        level: clamp(level, 1, 999),
        ip: sanitizeText(String(ip || ''), 60),
        status: 'open',
        createdAt: new Date().toISOString(),
        replies: []
    };
    reports.unshift(report);
    save();
    return report;
}

function getAll() {
    init();
    return reports;
}

function removeReport(id) {
    init();
    const numId = Number(id);
    const before = reports.length;
    reports = reports.filter(r => Number(r.id) !== numId);
    if (reports.length !== before) save();
    return reports;
}

function setStatus(id, status) {
    init();
    const numId = Number(id);
    const report = reports.find(r => Number(r.id) === numId);
    if (!report) return false;
    
    if (status === 'resolved' || status === 'closed' || status === 'open') {
        report.status = status;
    } else {
        report.status = 'open';
    }
    save();
    return true;
}

function getById(id) {
    init();
    return reports.find(r => Number(r.id) === Number(id));
}

function addReply(id, sender, text) {
    init();
    const report = getById(id);
    if (!report) return null;
    if (!report.replies) report.replies = [];
    
    const reply = {
        sender: sender,
        text: sanitizeText(text, MAX_DESC_CHARS),
        createdAt: new Date().toISOString()
    };
    report.replies.push(reply);
    save();
    return report;
}

module.exports = { init, sanitizeText, isValidEmail, validateImages, addReport, getAll, removeReport, setStatus, isRateLimited, getById, addReply };