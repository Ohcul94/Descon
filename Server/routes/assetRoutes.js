const path = require('path');
const fs = require('fs-extra');
const Logger = require('../utils/logger');
const {
    validateAdminHttpToken,
    getClientIp,
    checkRateLimit
} = require('../utils/security');

const GODOT_ROOT = path.resolve(__dirname, '../../descon');

// Middleware de autenticación y rate-limit para endpoints HTTP administrativos
const requireAdminHttpAuth = (req, res, next) => {
    const ip = getClientIp(req);
    const rl = checkRateLimit('admin_http', ip, 60, 60 * 1000);
    if (!rl.allowed) {
        return res.status(429).json({ error: `Demasiadas solicitudes. Reintentá en ${rl.retryAfterSec}s.` });
    }
    const token = req.headers['x-admin-token'];
    const adminInfo = validateAdminHttpToken(token);
    if (!adminInfo) {
        Logger.warn('SECURITY', `Acceso HTTP admin denegado a ${req.method} ${req.path} desde ${ip}`);
        return res.status(401).json({ error: 'No autorizado. Se requiere sesión administrativa válida.' });
    }
    req.adminUser = adminInfo.username;
    next();
};

const registerAssetRoutes = (app, express) => {
    const allowCrossOriginAsset = (req, res, next) => {
        res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
        res.setHeader('Access-Control-Allow-Origin', '*');
        next();
    };

    // Assets del juego: permitir embeber desde AdminDash/file:// y el juego (COEP)
    app.use('/assets', allowCrossOriginAsset, express.static(path.join(GODOT_ROOT, 'assets')));
    app.use('/sonido', allowCrossOriginAsset, express.static(path.join(GODOT_ROOT, 'Sonido')));
    app.use('/mapas', allowCrossOriginAsset, express.static(path.join(GODOT_ROOT, 'Mapas')));

    app.post('/api/upload-asset', requireAdminHttpAuth, express.json({ limit: '20mb' }), async (req, res) => {
        try {
            const { fileName, fileData, folder } = req.body || {};
            if (typeof fileName !== 'string' || typeof fileData !== 'string' || !fileName.trim() || !fileData) {
                return res.status(400).json({ error: 'Faltan parámetros fileName o fileData válidos' });
            }

            // SEGURIDAD: Prevenir Path Traversal extrayendo solo el nombre base del archivo
            const safeFileName = path.basename(fileName).replace(/[^a-zA-Z0-9._ -]/g, '_');
            if (!safeFileName || safeFileName.startsWith('.')) {
                return res.status(400).json({ error: 'Nombre de archivo inválido' });
            }

            // SEGURIDAD: Validar extensión contra lista blanca de assets seguros (SIN .svg para evitar Stored XSS)
            const ext = path.extname(safeFileName).toLowerCase();
            const allowedExtensions = ['.glb', '.png', '.jpg', '.jpeg', '.webp', '.import', '.json', '.ogg', '.mp3', '.wav', '.flac'];
            if (!allowedExtensions.includes(ext)) {
                return res.status(400).json({ error: 'Extensión de archivo no permitida por seguridad' });
            }

            // SEGURIDAD: Whitelist de carpetas de destino permitidas
            const allowedFolders = ['Crafteo', 'Tutorial'];
            const targetFolder = allowedFolders.includes(folder) ? folder : 'Crafteo';

            const targetDir = path.resolve(GODOT_ROOT, 'assets', targetFolder);
            await fs.ensureDir(targetDir);
            const filePath = path.resolve(targetDir, safeFileName);
            if (!filePath.startsWith(targetDir + path.sep)) {
                return res.status(400).json({ error: 'Ruta de destino inválida' });
            }
            const buffer = Buffer.from(fileData, 'base64');
            await fs.writeFile(filePath, buffer);
            const godotPath = `res://assets/${targetFolder}/${safeFileName}`;
            console.log(`[ASSET UPLOAD] Admin ${req.adminUser} guardó asset en ${filePath}`);
            return res.json({ success: true, path: godotPath });
        } catch (err) {
            console.error('[ASSET UPLOAD ERROR]', err);
            return res.status(500).json({ error: 'Error interno al guardar el asset' });
        }
    });

    // v1.0: Endpoint para resolver la ruta res:// de un asset existente sin copiarlo
    app.get('/api/find-asset', requireAdminHttpAuth, async (req, res) => {
        const { fileName } = req.query || {};
        if (typeof fileName !== 'string' || !fileName.trim()) {
            return res.status(400).json({ error: 'Parámetro fileName requerido' });
        }

        // SEGURIDAD: Sanitizar nombre base
        const safeFileName = path.basename(fileName);

        const searchDirs = [
            path.join(GODOT_ROOT, 'assets'),
            path.join(GODOT_ROOT, 'Sonido'),
            path.join(GODOT_ROOT, 'Mapas'),
            path.join(GODOT_ROOT, 'VFX')
        ];

        const findFileRecursive = async (dir, name) => {
            let entries;
            try {
                entries = await fs.readdir(dir, { withFileTypes: true });
            } catch (e) {
                return null;
            }
            for (const entry of entries) {
                const fullPath = path.join(dir, entry.name);
                if (entry.isDirectory()) {
                    const found = await findFileRecursive(fullPath, name);
                    if (found) return found;
                } else if (entry.name === name) {
                    return fullPath;
                }
            }
            return null;
        };

        try {
            let found = null;
            for (const sDir of searchDirs) {
                found = await findFileRecursive(sDir, safeFileName);
                if (found) break;
            }
            if (!found) {
                return res.json({
                    success: false,
                    error: `"${safeFileName}" no encontrado en los assets del proyecto. Asegurate de que el archivo esté dentro de descon/assets, descon/Sonido, descon/Mapas o descon/VFX.`
                });
            }
            const relative = path.relative(GODOT_ROOT, found).replace(/\\/g, '/');
            const godotPath = `res://${relative}`;
            console.log(`[FIND ASSET] Resuelto: ${safeFileName} → ${godotPath}`);
            return res.json({ success: true, path: godotPath });
        } catch (err) {
            console.error('[FIND ASSET ERROR]', err);
            return res.status(500).json({ error: 'Error interno al buscar el asset' });
        }
    });
};

module.exports = {
    registerAssetRoutes,
    requireAdminHttpAuth
};
