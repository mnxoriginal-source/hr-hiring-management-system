// Serves the Flutter web build and forwards /api and /health to the backend, so the website and the
// API share one address (needed for the public tunnel link). Listens on 127.0.0.1 only.
//
//   node tools/serve.js <build/web folder> [port=8080] [api=http://127.0.0.1:5188]
const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.resolve(process.argv[2] || 'flutter_application_3/flutter_application_3/build/web');
const port = Number(process.argv[3] || 8080);
const api = new URL(process.argv[4] || 'http://127.0.0.1:5188');

const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.png': 'image/png', '.svg': 'image/svg+xml', '.wasm': 'application/wasm', '.otf': 'font/otf', '.ttf': 'font/ttf',
  '.css': 'text/css', '.ico': 'image/x-icon', '.webmanifest': 'application/manifest+json',
};

function proxy(req, res) {
  const headers = { ...req.headers, host: api.host };
  // Cloudflare's tunnel sets cf-connecting-ip to the visitor's address. Replace (never append to) X-Forwarded-For
  // so a visitor cannot spoof it; the API trusts this header only from loopback.
  headers['x-forwarded-for'] = req.headers['cf-connecting-ip'] || req.socket.remoteAddress || '';
  headers['x-forwarded-proto'] = req.headers['x-forwarded-proto'] === 'https' ? 'https' : 'http';
  const upstream = http.request({ hostname: api.hostname, port: api.port, path: req.url, method: req.method, headers }, (r) => {
    res.writeHead(r.statusCode, r.headers);
    r.pipe(res);
  });
  upstream.on('error', () => {
    if (!res.headersSent) res.writeHead(502, { 'Content-Type': 'application/problem+json' });
    res.end(JSON.stringify({ title: 'The server is not reachable. Make sure the API window is running.', status: 502, code: 'api_unreachable' }));
  });
  req.pipe(upstream);
}

http.createServer((req, res) => {
  const pathname = new URL(req.url, 'http://x').pathname;
  if (pathname.startsWith('/api/') || pathname === '/api' || pathname === '/health') return proxy(req, res);

  // The Android app, so a phone can download it straight from the public link.
  if (pathname === '/HR-Hiring.apk') {
    const apk = path.join(__dirname, '..', 'release', 'HR-Hiring.apk');
    return fs.stat(apk, (e, st) => {
      if (e) { res.writeHead(404, { 'Content-Type': 'text/plain' }); return res.end('The Android app has not been built yet.'); }
      res.writeHead(200, {
        'Content-Type': 'application/vnd.android.package-archive',
        'Content-Length': st.size,
        'Content-Disposition': 'attachment; filename="HR-Hiring.apk"',
        'Cache-Control': 'no-cache',
        'X-Content-Type-Options': 'nosniff',
      });
      fs.createReadStream(apk).pipe(res);
    });
  }

  let file;
  try { file = path.join(root, decodeURIComponent(pathname)); } catch { res.writeHead(400); return res.end(); }
  if (!file.startsWith(root)) { res.writeHead(403); return res.end(); }
  fs.stat(file, (err, st) => {
    if (err) file = path.join(root, 'index.html'); // SPA fallback
    else if (st.isDirectory()) file = path.join(file, 'index.html');
    fs.stat(file, (se, fst) => {
      if (se) { res.writeHead(404); return res.end('not found'); }
      // Flutter web file names carry no version, so the browser must check every file on each load.
      // The ETag lets it reuse its copy (304) until a rebuild changes the file.
      const etag = `"${fst.size.toString(16)}-${Math.floor(fst.mtimeMs).toString(16)}"`;
      const ext = path.extname(file);
      const headers = {
        'Content-Type': types[ext] || 'application/octet-stream',
        'Cache-Control': 'no-cache',
        ETag: etag,
        'X-Content-Type-Options': 'nosniff',
        'Referrer-Policy': 'no-referrer',
      };
      if (req.headers['if-none-match'] === etag) { res.writeHead(304, headers); return res.end(); }
      fs.readFile(file, (e, data) => {
        if (e) { res.writeHead(404); return res.end('not found'); }
        res.writeHead(200, headers);
        res.end(data);
      });
    });
  });
}).listen(port, '127.0.0.1', () => console.log(`Website: http://localhost:${port}  (API forwarded to ${api.origin})`));
