# Penginstal KlikStudio 3.16.1 — Windows 10/11 (PowerShell). Tidak butuh hak administrator.
# Pakai:   irm https://klikhemat.github.io/klikstudio/pasang.ps1 | iex
# Hapus:   $env:KLIK_HAPUS=1; irm https://klikhemat.github.io/klikstudio/pasang.ps1 | iex
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$VERSI = '3.16.1'; $URL = 'https://klikhemat.github.io/klikstudio/'; $PAKET = 'klikstudio-3.16.1.tar.gz'; $NODE_VER = '22.12.0'
$APP = if ($env:KLIK_APP) { $env:KLIK_APP } else { Join-Path $env:LOCALAPPDATA 'KlikStudio' }
$DATA = if ($env:KLIK_HOME) { $env:KLIK_HOME } else { Join-Path $env:USERPROFILE '.klikstudio' }
$TASK = 'KlikStudio'

function Step($n, $t) { Write-Host ""; Write-Host "[$n/6] $t" -ForegroundColor Green }
function Ok($t) { Write-Host "   v $t" -ForegroundColor Green }
function Info($t) { Write-Host "   $t" -ForegroundColor DarkGray }
function Fail($t, $h) { Write-Host ""; Write-Host "   x $t" -ForegroundColor Red; if ($h) { Write-Host "   $h" }; throw $t }
function Get-File($src, $dst) { if ($src -like 'file:*') { Copy-Item ([Uri]$src).LocalPath $dst } else { Invoke-WebRequest -UseBasicParsing -Uri $src -OutFile $dst } }
function Stop-Klik { Stop-ScheduledTask -TaskName $TASK -ErrorAction SilentlyContinue; Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine -like "*$APP*" -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; $pf = Join-Path $DATA 'klikstudio.pid'; if (Test-Path $pf) { Stop-Process -Id (Get-Content $pf) -Force -ErrorAction SilentlyContinue; Remove-Item $pf -Force } }

if ($env:KLIK_HAPUS) {
  Stop-Klik; Unregister-ScheduledTask -TaskName $TASK -Confirm:$false -ErrorAction SilentlyContinue
  Remove-Item -Recurse -Force $APP -ErrorAction SilentlyContinue
  Ok 'Aplikasi dihapus.'; Info "Data Anda tetap di $DATA — dipakai lagi bila memasang ulang."
  Remove-Item Env:KLIK_HAPUS; return
}

Write-Host ""; Write-Host "KlikStudio $VERSI — penginstal" -ForegroundColor White; Info 'Sekitar 1-3 menit. Biarkan jendela ini terbuka sampai selesai.'

Step 1 'Memeriksa komputer'
$AR = if ([Environment]::Is64BitOperatingSystem) { if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' } } else { Fail 'Windows 32-bit belum didukung.' }
if (-not (Get-Command tar -ErrorAction SilentlyContinue)) { Fail 'Perintah tar tidak ada.' 'Perbarui Windows ke versi 10 (1803) atau lebih baru.' }
Ok "Windows ($AR)"

Step 2 'Menyiapkan mesin Node.js'
$NODE = $null
$n = Get-Command node -ErrorAction SilentlyContinue
if ($n) { $m = [int]((& node -p "process.versions.node.split('.')[0]") 2>$null); if ($m -ge 18) { $NODE = $n.Source; Ok "Memakai Node.js $(& node -v) yang sudah ada" } }
$own = Join-Path $APP 'node\node.exe'
if (-not $NODE -and (Test-Path $own)) { $NODE = $own; Ok 'Memakai Node.js bawaan KlikStudio' }
if (-not $NODE) {
  Info "Mengunduh Node.js $NODE_VER resmi dari nodejs.org…"
  $t = Join-Path $env:TEMP ("klik-" + [guid]::NewGuid()); New-Item -ItemType Directory $t | Out-Null
  try { Invoke-WebRequest -UseBasicParsing "https://nodejs.org/dist/v$NODE_VER/node-v$NODE_VER-win-$AR.zip" -OutFile "$t\node.zip" } catch { Fail 'Gagal mengunduh Node.js.' 'Periksa koneksi internet lalu jalankan ulang.' }
  Expand-Archive "$t\node.zip" $t -Force
  Remove-Item -Recurse -Force (Join-Path $APP 'node') -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $APP | Out-Null
  Move-Item (Join-Path $t "node-v$NODE_VER-win-$AR") (Join-Path $APP 'node')
  Remove-Item -Recurse -Force $t; $NODE = $own; Ok "Node.js $NODE_VER terpasang (khusus KlikStudio)"
}

Step 3 "Mengunduh KlikStudio $VERSI"
Stop-Klik
$t = Join-Path $env:TEMP ("klik-" + [guid]::NewGuid()); New-Item -ItemType Directory $t | Out-Null
try { Get-File ($URL + $PAKET) "$t\app.tgz" } catch { Fail 'Gagal mengunduh KlikStudio.' 'Periksa koneksi internet lalu jalankan ulang.' }
$DEST = Join-Path $APP "versi\$VERSI"
Remove-Item -Recurse -Force $DEST -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $DEST | Out-Null
tar -xzf "$t\app.tgz" -C $DEST --strip-components=1; if ($LASTEXITCODE) { Fail 'File KlikStudio rusak saat diunduh.' 'Jalankan ulang perintahnya.' }
Remove-Item -Recurse -Force $t
Set-Content (Join-Path $APP 'current.txt') $DEST
Ok "Terpasang di $APP"

Step 4 'Mencari port yang kosong'
New-Item -ItemType Directory -Force $DATA | Out-Null
$old = 0; $inst = Join-Path $DATA 'instalasi.json'; if (Test-Path $inst) { try { $old = (Get-Content $inst | ConvertFrom-Json).port } catch {} }
$PORT = $null
foreach ($p in (@($old) + (47800..47899)) | Where-Object { $_ }) {
  try { $l = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $p); $l.Start(); $l.Stop(); $PORT = $p; break } catch {}
}
if (-not $PORT) { Fail 'Tidak ada port kosong di 47800-47899.' }
Ok "Port $PORT (tidak bentrok dengan aplikasi lain)"

Step 5 'Memasang agar menyala otomatis'
$RELAY = Join-Path $DEST 'automation\relay\relay.js'
New-Item -ItemType Directory -Force (Join-Path $DATA 'log') | Out-Null
$cmd = Join-Path $APP 'jalankan.cmd'
# Berulang: bila KlikStudio berhenti (mis. setelah pembaruan otomatis), jalankan lagi dari versi terbaru di current.txt.
Set-Content $cmd "@echo off`r`nset PORT=$PORT`r`nset HOST=127.0.0.1`r`nset KLIK_HOME=$DATA`r`nset KLIK_UNIT=$TASK`r`nset KLIK_MODE=task`r`n:ulang`r`nset /p CUR=<`"$APP\current.txt`"`r`n`"$NODE`" `"%CUR%\automation\relay\relay.js`" >> `"$DATA\log\klikstudio.log`" 2>&1`r`ntimeout /t 2 /nobreak >nul`r`ngoto ulang"
$vbs = Join-Path $APP 'jalankan.vbs'
Set-Content $vbs "CreateObject(`"WScript.Shell`").Run `"cmd /c `"`"$cmd`"`"`", 0, False"
$act = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$vbs`""
$trg = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit 0 -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName $TASK -Action $act -Trigger $trg -Settings $set -Force | Out-Null
Start-ScheduledTask -TaskName $TASK
Ok 'Menyala otomatis setiap Anda masuk Windows'

Step 6 'Menyalakan & memeriksa'
$ready = $false
for ($i = 0; $i -lt 40; $i++) { try { Invoke-WebRequest -UseBasicParsing "http://127.0.0.1:$PORT/api/klik/state" -TimeoutSec 2 | Out-Null; $ready = $true; break } catch { Start-Sleep -Milliseconds 500 } }
if (-not $ready) { Fail 'KlikStudio belum menjawab.' "Lihat log: $DATA\log\klikstudio.log" }
@{ versi = $VERSI; port = $PORT; lokasi = $APP; mode = 'task'; dipasang = (Get-Date).ToUniversalTime().ToString('o') } | ConvertTo-Json | Set-Content $inst
Ok "KlikStudio menjawab di port $PORT"
$LINK = "http://127.0.0.1:$PORT/"
# Pintasan di Desktop dengan ikon KlikStudio
try {
  $desk = [Environment]::GetFolderPath('Desktop')
  Set-Content -Path (Join-Path $desk 'KlikStudio.url') -Value "[InternetShortcut]`r`nURL=$LINK`r`nIconFile=$(Join-Path $DEST 'klik\ikon.ico')`r`nIconIndex=0"
  Ok 'Pintasan KlikStudio dibuat di Desktop'
} catch { Info 'Pintasan Desktop tidak bisa dibuat — buka alamat di atas secara manual.' }
Write-Host ""; Write-Host "  KlikStudio siap!  Buka:  $LINK" -ForegroundColor Green; Write-Host ""
Start-Process $LINK
