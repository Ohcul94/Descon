const fs = require('fs');
const path = require('path');

// Copia la exportacion Web de Godot a Server/public y aplica los parches
// necesarios para que el juego funcione servido por HTTP (sin HTTPS).
//
// Uso:
//   node Server/tools/prepare_web.js
//   node Server/tools/prepare_web.js --dry-run
//   node Server/tools/prepare_web.js --allow-debug
//   DESCON_WEB_EXPORT_DIR="C:\ruta\a\export" node Server/tools/prepare_web.js

const SERVER_DIR = path.resolve(__dirname, '..');
const PUBLIC_DIR = path.join(SERVER_DIR, 'public');
const DEFAULT_EXPORT_DIR = path.resolve(SERVER_DIR, '../Ejecutable Web');

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const allowDebug = args.includes('--allow-debug');
const sourceArg = args.find((a) => a.startsWith('--source='));
const EXPORT_DIR = sourceArg
  ? path.resolve(sourceArg.slice('--source='.length))
  : path.resolve(process.env.DESCON_WEB_EXPORT_DIR || DEFAULT_EXPORT_DIR);

const REQUIRED = ['Descon.html', 'Descon.js', 'Descon.pck', 'Descon.wasm'];

// Archivos que nunca deben copiarse desde la exportacion.
function shouldIgnore(name) {
  const lower = name.toLowerCase();
  if (name === 'index.html') return true; // portada propia, no la genera Godot
  if (lower.endsWith('.map') || lower.endsWith('.pdb')) return true;
  if (lower.endsWith('.tmp') || lower.endsWith('.bak') || lower.endsWith('.log')) return true;
  if (!allowDebug && lower.includes('.debug.')) return true; // build debug: no va a produccion
  if (name.startsWith('.')) return true;
  return false;
}

function log(msg) {
  console.log(`[WEB] ${msg}`);
}

function warn(msg) {
  console.warn(`[WEB][AVISO] ${msg}`);
}

function fail(msg) {
  console.error(`[WEB][ERROR] ${msg}`);
  process.exit(1);
}

function copyAtomic(src, dest) {
  const tmp = `${dest}.tmp-web`;
  fs.copyFileSync(src, tmp);
  fs.rmSync(dest, { force: true });
  fs.renameSync(tmp, dest);
}

function patchAudioWorklet(jsPath) {
  if (!fs.existsSync(jsPath)) return false;

  const needle = 'GodotAudio.audioPositionWorkletPromise=ctx.audioWorklet.addModule(path);';
  const replacement = 'GodotAudio.audioPositionWorkletPromise=(ctx.audioWorklet&&ctx.audioWorklet.addModule)?ctx.audioWorklet.addModule(path).catch(function(e){console.warn(e)}):Promise.resolve();';

  let js = fs.readFileSync(jsPath, 'utf8');
  if (js.includes(replacement)) {
    log('AudioWorklet ya estaba protegido en Descon.js.');
    return true;
  }
  if (!js.includes(needle)) {
    warn('No se encontro el patron de AudioWorklet en Descon.js. Si el juego falla por "addModule", revisar el parche manualmente.');
    return false;
  }

  const count = js.split(needle).length - 1;
  js = js.split(needle).join(replacement);
  fs.writeFileSync(jsPath, js, 'utf8');
  log(`AudioWorklet protegido en Descon.js (${count} ocurrencia/s).`);
  return true;
}

function patchSecureContext(htmlPath) {
  if (!fs.existsSync(htmlPath)) return false;

  const filter = ".filter((feat) => GODOT_THREADS_ENABLED || !feat.includes('Secure Context'))";
  let html = fs.readFileSync(htmlPath, 'utf8');
  if (html.includes(filter)) {
    log('Secure Context ya estaba filtrado en Descon.html.');
    return true;
  }

  const needle = `\tconst missing = Engine.getMissingFeatures({\n\t\tthreads: GODOT_THREADS_ENABLED,\n\t});`;
  const replacement = `\tconst missing = Engine.getMissingFeatures({\n\t\tthreads: GODOT_THREADS_ENABLED,\n\t})${filter};`;

  if (html.includes(needle)) {
    html = html.replace(needle, replacement);
  } else {
    // Fallback por si Godot cambia la indentacion.
    const re = /const missing = Engine\.getMissingFeatures\(\{\s*threads: GODOT_THREADS_ENABLED,\s*\}\);/;
    if (!re.test(html)) {
      warn('No se encontro el chequeo de Secure Context en Descon.html. Se deja sin cambios.');
      return false;
    }
    html = html.replace(re, `const missing = Engine.getMissingFeatures({\n\t\tthreads: GODOT_THREADS_ENABLED,\n\t})${filter};`);
  }

  fs.writeFileSync(htmlPath, html, 'utf8');
  log('Secure Context filtrado en Descon.html (permite abrir /Descon.html por HTTP).');
  return true;
}

function isDebugExport(html, js) {
  if (html.includes('libterrain.web.debug.wasm32.wasm')) return true;
  if (html.includes('.debug.wasm')) return true;
  // Una build release de Godot tiene muy pocos "assert(" en el JS minificado.
  const assertCount = (js.match(/assert\(/g) || []).length;
  return assertCount > 100;
}

function main() {
  log(`Origen: ${EXPORT_DIR}`);
  log(`Destino: ${PUBLIC_DIR}`);

  // Asegurar que los archivos destino sean escribibles (pueden estar
  // en solo-lectura por git u otras operaciones del sistema).
  try { fs.chmodSync(PUBLIC_DIR, 0o755); } catch(e) {}
  try { fs.chmodSync(path.join(PUBLIC_DIR, 'Descon.js'), 0o666); } catch(e) {}
  try { fs.chmodSync(path.join(PUBLIC_DIR, 'Descon.html'), 0o666); } catch(e) {}

  if (!fs.existsSync(EXPORT_DIR)) {
    fail(`No existe la carpeta de exportacion Web: ${EXPORT_DIR}`);
  }

  for (const name of REQUIRED) {
    const p = path.join(EXPORT_DIR, name);
    if (!fs.existsSync(p)) {
      fail(`Falta ${name} en ${EXPORT_DIR}. Exporta la version Web desde Godot antes de desplegar.`);
    }
  }

  const htmlSource = fs.readFileSync(path.join(EXPORT_DIR, 'Descon.html'), 'utf8');
  const jsSource = fs.readFileSync(path.join(EXPORT_DIR, 'Descon.js'), 'utf8');

  if (isDebugExport(htmlSource, jsSource) && !allowDebug) {
    warn('La exportacion Web parece ser DEBUG (referencia wasm de debug o Descon.js contiene asserts de depuracion).');
    warn('Se omite la copia para no subir una build debug a produccion.');
    warn('En Godot: Project > Export > Web > Export Project..., y desmarca "Export With Debug".');
    warn('O usa: godot --headless --path descon --export-release "Web" "../Ejecutable Web/Descon.html"');
    return;
  }

  const files = fs.readdirSync(EXPORT_DIR, { withFileTypes: true })
    .filter((entry) => entry.isFile() && !shouldIgnore(entry.name))
    .map((entry) => entry.name)
    .sort();

  if (files.length === 0) {
    fail('La carpeta de exportacion no tiene archivos para copiar.');
  }

  fs.mkdirSync(PUBLIC_DIR, { recursive: true });

  let copied = 0;
  let skipped = 0;

  for (const name of files) {
    const src = path.join(EXPORT_DIR, name);
    const dest = path.join(PUBLIC_DIR, name);
    const srcStat = fs.statSync(src);

    let upToDate = false;
    if (fs.existsSync(dest)) {
      const destStat = fs.statSync(dest);
      upToDate = destStat.size === srcStat.size && destStat.mtimeMs >= srcStat.mtimeMs;
    }

    if (upToDate) {
      skipped++;
      continue;
    }

    if (dryRun) {
      log(`[dry-run] Copiaria ${name} (${(srcStat.size / (1024 * 1024)).toFixed(1)} MB)`);
      copied++;
      continue;
    }

    copyAtomic(src, dest);
    copied++;
    log(`Copiado ${name} (${(srcStat.size / (1024 * 1024)).toFixed(1)} MB)`);
  }

  log(`Archivos copiados: ${copied}. Sin cambios: ${skipped}.`);

  if (!dryRun) {
    patchAudioWorklet(path.join(EXPORT_DIR, 'Descon.js'));
    patchSecureContext(path.join(EXPORT_DIR, 'Descon.html'));
    patchAudioWorklet(path.join(PUBLIC_DIR, 'Descon.js'));
    patchSecureContext(path.join(PUBLIC_DIR, 'Descon.html'));
  } else {
    log('[dry-run] No se modifican Descon.js ni Descon.html.');
  }
}

try {
  main();
} catch (err) {
  fail(err && err.message ? err.message : String(err));
}