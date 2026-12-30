const http = require('node:http');
const udp = require('node:dgram');
const mysql = require('mysql2/promise');

const db = mysql.createPool({
  host: '127.0.0.1', port: Number(process.env.DB_PORT || 3306), user: process.env.DB_USER || 'fieldlog',
  password: process.env.DB_PASSWORD, database: 'fieldlog', charset: 'utf8mb4'
});

async function start() {
  await require('./schema')(db);
  http.createServer(async (req, res) => {
    const finish = status => res.writeHead(status).end();
    if (req.method === 'GET' && req.url === '/health') {
      try {
        await db.query('SELECT 1');
        return res.writeHead(200, {'Content-Type':'application/json'}).end('{"service":"fieldlog","photos":true}');
      } catch { return finish(503); }
    }
    if (req.url !== '/visits' || req.method !== 'POST') return finish(404);
    let visit;
    try {
      let body = '';
      req.setEncoding('utf8');
      for await (const chunk of req) {
        body += chunk;
        if (body.length > 1032768) return finish(413);
      }
      visit = JSON.parse(body);
    } catch { return finish(400); }
    const {id, shop, outcome, note, visited_ms, photo} = visit || {};
    if (photo != null && (typeof photo !== 'string' || photo.length > 1000000)) return finish(400);
    const jpeg = photo == null ? null : Buffer.from(photo, 'base64');
    if (jpeg && (jpeg.length < 4 || jpeg.readUInt16BE(0) !== 0xffd8 ||
        jpeg.readUInt16BE(jpeg.length - 2) !== 0xffd9 || jpeg.toString('base64') !== photo)) return finish(400);
    if (typeof id !== 'string' || !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)
      || typeof shop !== 'string' || !shop.trim() || shop.length > 120
      || !['Order placed','Follow up','No sale','Closed'].includes(outcome)
      || typeof note !== 'string' || note.length > 2000
      || !Number.isSafeInteger(visited_ms)) return finish(400);
    let connection;
    try {
      connection = await db.getConnection();
      await connection.beginTransaction();
      await connection.execute('INSERT INTO visits VALUES (?,?,?,?,?) ON DUPLICATE KEY UPDATE id=id',
        [id, shop, outcome, note, visited_ms]);
      if (jpeg) await connection.execute(
        'INSERT INTO visit_photos VALUES (?,?) ON DUPLICATE KEY UPDATE visit_id=visit_id', [id, jpeg]);
      await connection.commit();
      res.writeHead(200, {'Content-Type':'application/json'}).end(JSON.stringify({id, photoSaved: !!jpeg}));
    } catch (error) {
      if (connection) await connection.rollback().catch(() => connection.destroy());
      console.error(error.code);
      finish(503);
    } finally {
      connection?.release();
    }
  }).listen(8787, '0.0.0.0', () => console.log('Fieldlog HTTP on 8787'));
  const socket = udp.createSocket('udp4');
  socket.on('message', (data, peer) => {
    if (data.toString() === 'fieldlog-find-v1') {
      socket.send('fieldlog-api-v1', peer.port, peer.address);
    }
  });
  socket.bind(8788);
}
start().catch(error => { console.error(error.code); process.exitCode = 1; db.end(); });

