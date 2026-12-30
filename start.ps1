param(
    [switch]$WithApp,
    [switch]$Check,
    [string]$Xampp = 'C:\xampp',
    [int]$Port = 3306
)
$ErrorActionPreference = 'Stop'
$api = $null
Push-Location (Join-Path $PSScriptRoot 'server')
try {
    if ([int](node -p "process.versions.node.split('.')[0]") -lt 22) {
        throw 'Install Node.js 22 or newer.'
    }
    if (!(Test-Path node_modules/mysql2/package.json) -or
        (Get-Item package-lock.json).LastWriteTimeUtc -gt (Get-Item node_modules/mysql2/package.json).LastWriteTimeUtc) {
        npm.cmd ci --ignore-scripts --no-audit --no-fund
        if ($LASTEXITCODE) { throw 'Dependency installation failed.' }
    }

    if (Test-Path .env) {
        $Port = [int](node -p "require('node:util').parseEnv(require('fs').readFileSync('.env','utf8')).DB_PORT || 3306")
    }
    function Test-DatabasePort {
        $client = [Net.Sockets.TcpClient]::new()
        try { $client.Connect('127.0.0.1', $Port); return $true }
        catch { return $false }
        finally { $client.Dispose() }
    }
    if (!(Test-DatabasePort)) {
        $bin = Join-Path $Xampp 'mysql\bin'
        if (!(Test-Path "$bin\mysqld.exe") -or !(Test-Path "$bin\my.ini")) {
            throw "Start MySQL on port $Port or specify -Xampp with your XAMPP directory."
        }
        Write-Host 'Starting XAMPP MariaDB...'
        $mysql = Start-Process "$bin\mysqld.exe" -WorkingDirectory $Xampp -WindowStyle Hidden -PassThru -ArgumentList "--defaults-file=`"$bin\my.ini`" --standalone --bind-address=127.0.0.1"
        for ($i=0; $i -lt 30 -and !$mysql.HasExited; $i++) {
            Start-Sleep -Seconds 1
            if (Test-DatabasePort) { break }
        }
        if (!(Test-DatabasePort)) { throw "MySQL unavailable on port $Port. Check XAMPP logs." }
    }

    @'
const fs = require('node:fs');
const mysql = require('mysql2/promise');
const local = {host:'127.0.0.1', port:Number(process.argv[2]), connectTimeout:5000};
async function setup() {
  if (!fs.existsSync('.env')) {
    const admin = await mysql.createConnection({...local, user:process.env.FIELDLOG_ADMIN_USER || 'root',
      password:process.env.FIELDLOG_ADMIN_PASSWORD || ''});
    try {
      const crypto = require('node:crypto');
      const user = 'fieldlog_' + crypto.randomBytes(5).toString('hex');
      const password = crypto.randomBytes(24).toString('hex') + 'Aa1!';
      const account = mysql.escape(user) + "@'127.0.0.1'";
      await admin.query('CREATE DATABASE IF NOT EXISTS fieldlog CHARACTER SET utf8mb4');
      await admin.query('CREATE USER ' + account + ' IDENTIFIED BY ?', [password]);
      await admin.query('GRANT CREATE, SELECT, INSERT, UPDATE ON fieldlog.* TO ' + account);
      fs.writeFileSync('.env', 'DB_USER='+user+'\nDB_PASSWORD='+password+'\nDB_PORT='+local.port+'\n',
        {flag:'wx',mode:0o600});
    } finally { await admin.end(); }
  }
  const env = require('node:util').parseEnv(fs.readFileSync('.env','utf8'));
  const db = await mysql.createConnection({...local,user:env.DB_USER || 'fieldlog',
    password:env.DB_PASSWORD,database:'fieldlog'});
  try {
    await require('./schema')(db);
    await db.query('SELECT id, shop, outcome, note, visited_ms FROM visits LIMIT 0');
    console.log('Fieldlog database and visits table ready.');
  } finally { await db.end(); }
}
setup().catch(err => { console.error('Database setup failed:', err.code); process.exitCode=1; });
'@ | node - $Port
    if ($LASTEXITCODE) { throw 'Check server/.env or first-run FIELDLOG_ADMIN_USER and FIELDLOG_ADMIN_PASSWORD.' }
    if ($Check) { return }
    function Test-Fieldlog {
        try {
            $health = Invoke-RestMethod 'http://127.0.0.1:8787/health' -TimeoutSec 2
            return $health.service -eq 'fieldlog' -and $health.photos -eq $true
        }
        catch { return $false }
    }
    if (!(Test-Fieldlog)) {
        if (Get-NetTCPConnection -LocalPort 8787 -State Listen -ErrorAction SilentlyContinue) {
            throw 'TCP 8787 is occupied. Stop the previous API in its terminal, then rerun this command.'
        }
        $api = Start-Process node -WorkingDirectory $PWD.Path -ArgumentList '--env-file=.env index.js' -NoNewWindow -PassThru
        for ($i=0; $i -lt 15 -and !$api.HasExited; $i++) {
            Start-Sleep -Milliseconds 500
            if (Test-Fieldlog) { break }
        }
        if ($api.HasExited -or !(Test-Fieldlog)) { throw 'API failed to start. Check TCP 8787 and UDP 8788.' }
    }
    Write-Host 'Fieldlog ready on TCP 8787 and UDP 8788.'
    if ($WithApp) {
        Set-Location $PSScriptRoot
        flutter run
        if ($LASTEXITCODE) { throw 'Flutter launch failed.' }
    } elseif ($api) {
        Write-Host 'Press Ctrl+C to stop the API.'
        while (!$api.WaitForExit(500)) {}
        if ($api.ExitCode) { throw 'API stopped unexpectedly.' }
    }
} finally {
    if ($api -and !$api.HasExited) { $api.Kill() }
    Pop-Location
}
