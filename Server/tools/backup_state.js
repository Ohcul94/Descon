#!/usr/bin/env node
/**
 * backup_state.js — Backup automático de MongoDB + config.json + bug_reports.json
 * No requiere mongodump instalado: usa Mongoose + gzip nativo de Node.
 *
 * Uso:
 *   node Server/tools/backup_state.js
 *   node Server/tools/backup_state.js --keep=14 --no-db
 *
 * Variables opcionales:
 *   BACKUP_RETENTION_COUNT (default: 14 backups)
 *   BACKUP_DIR             (default: Server/backups)
 */
const path = require('path');
const fs = require('fs-extra');
const zlib = require('zlib');
const mongoose = require('mongoose');

require('dotenv').config({ path: path.resolve(__dirname, '../.env') });

const SERVER_DIR = path.resolve(__dirname, '..');
const args = process.argv.slice(2);
const skipDb = args.includes('--no-db');
const keepArg = args.find(a => a.startsWith('--keep='));
const KEEP_COUNT = Math.max(1, parseInt(keepArg ? keepArg.split('=')[1] : (process.env.BACKUP_RETENTION_COUNT || '14'), 10) || 14);
const BACKUP_ROOT = process.env.BACKUP_DIR ? path.resolve(process.env.BACKUP_DIR) : path.join(SERVER_DIR, 'backups');

const stamp = () => {
    const d = new Date();
    const pad = (n) => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}_${pad(d.getHours())}-${pad(d.getMinutes())}-${pad(d.getSeconds())}`;
};

async function writeGzipJson(filePath, obj) {
    const jsonBuf = Buffer.from(JSON.stringify(obj), 'utf8');
    const gzBuf = zlib.gzipSync(jsonBuf, { level: 6 });
    await fs.writeFile(filePath, gzBuf);
    return { rawBytes: jsonBuf.length, gzBytes: gzBuf.length };
}

async function pruneOldBackups() {
    if (!(await fs.pathExists(BACKUP_ROOT))) return 0;
    const entries = await fs.readdir(BACKUP_ROOT, { withFileTypes: true });
    const dirs = entries
        .filter(e => e.isDirectory() && /^\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}$/.test(e.name))
        .map(e => e.name)
        .sort(); // orden cronológico ascendente

    let removed = 0;
    while (dirs.length > KEEP_COUNT) {
        const oldest = dirs.shift();
        await fs.remove(path.join(BACKUP_ROOT, oldest));
        removed++;
    }
    return removed;
}

async function runBackup() {
    const startedAt = Date.now();
    const outDir = path.join(BACKUP_ROOT, stamp());
    await fs.ensureDir(outDir);

    const manifest = {
        createdAt: new Date().toISOString(),
        files: [],
        collections: {}
    };

    // 1. Archivos críticos en disco (config.json y reportes de bugs)
    const filesToCopy = [
        { src: path.join(SERVER_DIR, 'config.json'), dest: 'config.json' },
        { src: path.join(SERVER_DIR, 'data', 'bug_reports.json'), dest: 'bug_reports.json' }
    ];
    for (const item of filesToCopy) {
        if (await fs.pathExists(item.src)) {
            const target = path.join(outDir, item.dest);
            await fs.copy(item.src, target);
            const st = await fs.stat(target);
            manifest.files.push({ name: item.dest, bytes: st.size });
            console.log(`[BACKUP] Copiado ${item.dest} (${(st.size / 1024).toFixed(1)} KB)`);
        }
    }

    // 2. Snapshot de colecciones MongoDB (comprimido .json.gz)
    if (!skipDb) {
        if (!process.env.MONGODB_URI) {
            console.warn('[BACKUP] MONGODB_URI no definido en .env — se omite backup de base de datos.');
        } else {
            await mongoose.connect(process.env.MONGODB_URI, {
                serverSelectionTimeoutMS: 8000,
                socketTimeoutMS: 45000
            });
            try {
                const db = mongoose.connection.db;
                const cols = await db.listCollections().toArray();
                const dbOutDir = path.join(outDir, 'mongodb');
                await fs.ensureDir(dbOutDir);

                for (const colInfo of cols) {
                    const name = colInfo.name;
                    if (!name || name.startsWith('system.')) continue;
                    const docs = await db.collection(name).find({}).toArray();
                    const { rawBytes, gzBytes } = await writeGzipJson(path.join(dbOutDir, `${name}.json.gz`), docs);
                    manifest.collections[name] = { count: docs.length, rawBytes, gzBytes };
                    console.log(`[BACKUP] MongoDB.${name}: ${docs.length} docs (${(gzBytes / 1024).toFixed(1)} KB gz)`);
                }
            } finally {
                await mongoose.connection.close();
            }
        }
    }

    manifest.durationMs = Date.now() - startedAt;
    await fs.writeJson(path.join(outDir, 'manifest.json'), manifest, { spaces: 2 });

    const pruned = await pruneOldBackups();
    console.log(`[BACKUP] Completado en ${manifest.durationMs}ms -> ${outDir} (rotados/eliminados: ${pruned}, retención: ${KEEP_COUNT})`);
}

runBackup().catch((err) => {
    console.error('[BACKUP] ERROR:', err);
    process.exit(1);
});
