import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const PORT = 3000;
const HOST = '0.0.0.0';
const INDEX_PATH = path.join(__dirname, 'public', 'index.html');

const server = http.createServer((_req, res) => {
  fs.readFile(INDEX_PATH, 'utf-8', (err, html) => {
    if (err) {
      res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Unable to load Cry Far 67 status page');
      return;
    }
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(html);
  });
});

server.listen(PORT, HOST, () => {
  console.log(`Cry Far 67 workspace preview listening on http://${HOST}:${PORT}`);
});
