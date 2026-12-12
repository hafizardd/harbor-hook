import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT_DIR = path.resolve(__dirname, '..');

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.css': 'text/css; charset=utf-8'
};

function findBrowser() {
  const candidates = [
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe'
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) return p;
  }
  throw new Error('Could not find Chrome or Edge executable on this machine.');
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => {
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}'));
      } catch (e) {
        reject(e);
      }
    });
    req.on('error', reject);
  });
}

async function main() {
  const savedFiles = [];
  let resolveDone;
  let rejectDone;
  const donePromise = new Promise((res, rej) => {
    resolveDone = res;
    rejectDone = rej;
  });

  const server = http.createServer(async (req, res) => {
    try {
      const urlPath = (req.url || '/').split('?')[0];

      if (req.method === 'POST' && urlPath === '/save') {
        const body = await readJsonBody(req);
        const rel = String(body.path || '').replace(/\\/g, '/').replace(/^\/+/, '');
        if (!rel.startsWith('assets/') || rel.includes('..')) {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'Invalid target path: ' + rel }));
          return;
        }
        const target = path.resolve(ROOT_DIR, rel);
        if (!target.startsWith(path.resolve(ROOT_DIR, 'assets'))) {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'Path escaped assets/' }));
          return;
        }
        fs.mkdirSync(path.dirname(target), { recursive: true });
        if (typeof body.base64 === 'string') {
          fs.writeFileSync(target, Buffer.from(body.base64, 'base64'));
        } else if (typeof body.text === 'string') {
          fs.writeFileSync(target, body.text, 'utf8');
        } else {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'Missing base64 or text payload' }));
          return;
        }
        savedFiles.push(rel);
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ ok: true }));
        return;
      }

      if (req.method === 'POST' && urlPath === '/done') {
        const body = await readJsonBody(req);
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ ok: true }));
        resolveDone(body);
        return;
      }

      if (req.method === 'POST' && urlPath === '/error') {
        const body = await readJsonBody(req);
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ ok: true }));
        rejectDone(new Error(body.message || 'Browser export failed'));
        return;
      }

      const relReq = urlPath === '/' ? 'tools/asset-studio/export.html' : urlPath.replace(/^\/+/, '');
      const full = path.resolve(ROOT_DIR, relReq);
      if (!full.startsWith(ROOT_DIR) || !fs.existsSync(full) || fs.statSync(full).isDirectory()) {
        res.writeHead(404);
        res.end('Not found');
        return;
      }
      const ext = path.extname(full).toLowerCase();
      res.writeHead(200, { 'Content-Type': MIME[ext] || 'application/octet-stream' });
      fs.createReadStream(full).pipe(res);
    } catch (err) {
      res.writeHead(500);
      res.end(String(err));
    }
  });

  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address();
  const baseUrl = `http://127.0.0.1:${addr.port}/tools/asset-studio/export.html`;
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'hh-export-'));
  const browserPath = findBrowser();

  console.log(`Serving ${ROOT_DIR} on ${baseUrl}`);
  console.log(`Launching headless browser: ${browserPath}`);

  const proc = spawn(browserPath, [
    '--headless=new',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-extensions',
    `--user-data-dir=${userDataDir}`,
    baseUrl
  ], { stdio: ['ignore', 'pipe', 'pipe'] });

  let stderrBuf = '';
  proc.stderr.on('data', (d) => { stderrBuf += d.toString(); });

  const timer = setTimeout(() => {
    rejectDone(new Error('Export timed out after 45s. Browser stderr:\n' + stderrBuf));
  }, 45000);

  try {
    const donePayload = await donePromise;
    clearTimeout(timer);
    console.log(`Exported ${savedFiles.length} files cleanly (reported ${donePayload.count}):`);
    const groups = {};
    for (const f of savedFiles) {
      const folder = path.dirname(f);
      groups[folder] = (groups[folder] || 0) + 1;
    }
    for (const [folder, count] of Object.entries(groups)) {
      console.log(`  - ${folder}: ${count} file(s)`);
    }
  } finally {
    clearTimeout(timer);
    try { proc.kill('SIGKILL'); } catch (_) {}
    server.close();
    setTimeout(() => {
      try { fs.rmSync(userDataDir, { recursive: true, force: true }); } catch (_) {}
    }, 300);
  }
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
