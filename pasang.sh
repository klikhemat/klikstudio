#!/usr/bin/env bash
# Penginstal KlikStudio 3.15.1 — Linux, macOS, dan server (VPS).
# Pakai:   curl -fsSL https://klikhemat.github.io/klikstudio/pasang.sh | bash
# Hapus:   curl -fsSL https://klikhemat.github.io/klikstudio/pasang.sh | bash -s -- --hapus
# Aman dijalankan ulang (untuk memperbarui). Tidak butuh sudo/administrator.
set -euo pipefail

VERSI="3.15.1"
URL="https://klikhemat.github.io/klikstudio/"
PAKET="klikstudio-3.15.1.tar.gz"
NODE_VER="22.12.0"
APP="${KLIK_APP:-$HOME/.klikstudio-app}"
DATA="${KLIK_HOME:-$HOME/.klikstudio}"
UNIT="${KLIK_UNIT_NAME:-klikstudio-app}"
PORT_MIN=47800
PORT_MAX=47899

c_g=$'\033[1;32m'; c_r=$'\033[1;31m'; c_d=$'\033[2m'; c_b=$'\033[1m'; c_0=$'\033[0m'
step() { printf "\n${c_g}[%s/6]${c_0} ${c_b}%s${c_0}\n" "$1" "$2"; }
ok()   { printf "   ${c_g}✓${c_0} %s\n" "$1"; }
info() { printf "   ${c_d}%s${c_0}\n" "$1"; }
fail() { printf "\n   ${c_r}✗ %s${c_0}\n   %s\n\n" "$1" "${2:-Kirim tangkapan layar pesan ini ke grup bantuan KlikStudio.}"; exit 1; }

OS="$(uname -s)"; ARCH="$(uname -m)"

stop_service() {
  if [ "$OS" = "Darwin" ]; then
    launchctl unload "$HOME/Library/LaunchAgents/id.klikstudio.app.plist" 2>/dev/null || true
  elif command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
    systemctl --user stop "$UNIT.service" 2>/dev/null || true
  fi
  if [ -f "$DATA/klikstudio.pid" ]; then kill "$(cat "$DATA/klikstudio.pid")" 2>/dev/null || true; rm -f "$DATA/klikstudio.pid"; fi
}

if [ "${1:-}" = "--hapus" ]; then
  printf "\n${c_b}Menghapus KlikStudio dari komputer ini…${c_0}\n"
  stop_service
  if [ "$OS" = "Darwin" ]; then rm -f "$HOME/Library/LaunchAgents/id.klikstudio.app.plist"
  elif command -v systemctl >/dev/null 2>&1; then systemctl --user disable "$UNIT.service" 2>/dev/null || true; rm -f "$HOME/.config/systemd/user/$UNIT.service"; systemctl --user daemon-reload 2>/dev/null || true; fi
  rm -rf "$APP"
  ok "Aplikasi dihapus."
  info "Data Anda (lisensi, proyek, Paket) tetap tersimpan di $DATA — dipakai lagi bila Anda memasang ulang."
  info "Untuk menghapus data juga: rm -rf \"$DATA\""
  exit 0
fi

printf "\n${c_b}KlikStudio %s — penginstal${c_0}\n${c_d}Sekitar 1–3 menit. Biarkan jendela ini terbuka sampai selesai.${c_0}\n" "$VERSI"

# 1 — komputer
step 1 "Memeriksa komputer"
case "$OS" in Linux) OSN=linux; OSL="Linux";; Darwin) OSN=darwin; OSL="macOS";; *) fail "Sistem $OS belum didukung." "Gunakan Windows, macOS, atau Linux.";; esac
case "$ARCH" in x86_64|amd64) AR=x64;; arm64|aarch64) AR=arm64;; *) fail "Prosesor $ARCH belum didukung.";; esac
command -v curl >/dev/null 2>&1 || fail "Perintah curl tidak ditemukan." "Pasang curl lalu jalankan ulang."
command -v tar >/dev/null 2>&1 || fail "Perintah tar tidak ditemukan." "Pasang tar lalu jalankan ulang."
ok "$OSL ($AR)"

# 2 — Node.js
step 2 "Menyiapkan mesin Node.js"
NODE=""
if command -v node >/dev/null 2>&1; then
  M="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
  if [ "$M" -ge 18 ] 2>/dev/null; then NODE="$(command -v node)"; ok "Memakai Node.js $(node -v) yang sudah ada"; fi
fi
if [ -z "$NODE" ] && [ -x "$APP/node/bin/node" ]; then NODE="$APP/node/bin/node"; ok "Memakai Node.js bawaan KlikStudio"; fi
if [ -z "$NODE" ]; then
  info "Mengunduh Node.js $NODE_VER resmi dari nodejs.org…"
  T="$(mktemp -d)"
  curl -fsSL "https://nodejs.org/dist/v$NODE_VER/node-v$NODE_VER-$OSN-$AR.tar.gz" -o "$T/node.tgz" || fail "Gagal mengunduh Node.js." "Periksa koneksi internet lalu jalankan ulang perintahnya."
  rm -rf "$APP/node"; mkdir -p "$APP/node"
  tar -xzf "$T/node.tgz" -C "$APP/node" --strip-components=1
  rm -rf "$T"
  NODE="$APP/node/bin/node"
  ok "Node.js $NODE_VER terpasang (khusus KlikStudio)"
fi

# 3 — unduh aplikasi
step 3 "Mengunduh KlikStudio $VERSI"
stop_service
T="$(mktemp -d)"
curl -fsSL "$URL$PAKET" -o "$T/app.tgz" || fail "Gagal mengunduh KlikStudio." "Periksa koneksi internet lalu jalankan ulang perintahnya."
DEST="$APP/versi/$VERSI"
rm -rf "$DEST"; mkdir -p "$DEST"
tar -xzf "$T/app.tgz" -C "$DEST" --strip-components=1 || fail "File KlikStudio rusak saat diunduh." "Jalankan ulang perintahnya."
rm -rf "$T"
ln -sfn "$DEST" "$APP/current"
ls -1dt "$APP"/versi/* 2>/dev/null | tail -n +3 | xargs rm -rf 2>/dev/null || true  # simpan 2 versi terakhir untuk cadangan
ok "Terpasang di $APP"

# 4 — port
step 4 "Mencari port yang kosong"
mkdir -p "$DATA"
OLD="$("$NODE" -e 'try{process.stdout.write(String(require(process.argv[1]).port||""))}catch(e){}' "$DATA/instalasi.json" 2>/dev/null || true)"
PORT="$("$NODE" -e '
const net=require("net");const [a,b,pref]=process.argv.slice(1).map(Number);
const list=[...(pref?[pref]:[])];for(let p=a;p<=b;p++)if(p!==pref)list.push(p);
(function next(i){if(i>=list.length){process.exit(1)}const s=net.createServer();s.once("error",()=>next(i+1));s.once("listening",()=>s.close(()=>{process.stdout.write(String(list[i]))}));s.listen(list[i],"127.0.0.1")})(0);
' "$PORT_MIN" "$PORT_MAX" "${OLD:-0}")" || fail "Tidak ada port kosong di $PORT_MIN–$PORT_MAX."
ok "Port $PORT (tidak bentrok dengan aplikasi lain)"

# 5 — layanan otomatis
step 5 "Memasang agar menyala otomatis"
RELAY="$APP/current/automation/relay/relay.js"
MODE=""
if [ "$OS" = "Darwin" ]; then
  PL="$HOME/Library/LaunchAgents/id.klikstudio.app.plist"; mkdir -p "$(dirname "$PL")" "$DATA/log"
  cat > "$PL" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>id.klikstudio.app</string>
  <key>ProgramArguments</key><array><string>$NODE</string><string>$RELAY</string></array>
  <key>EnvironmentVariables</key><dict><key>PORT</key><string>$PORT</string><key>HOST</key><string>127.0.0.1</string><key>KLIK_HOME</key><string>$DATA</string><key>KLIK_UNIT</key><string>$UNIT</string><key>KLIK_MODE</key><string>launchd</string></dict>
  <key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$DATA/log/klikstudio.log</string><key>StandardErrorPath</key><string>$DATA/log/klikstudio.log</string>
</dict></plist>
EOF
  launchctl load -w "$PL" && MODE="launchd"
elif command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  U="$HOME/.config/systemd/user/$UNIT.service"; mkdir -p "$(dirname "$U")"
  cat > "$U" <<EOF
[Unit]
Description=KlikStudio (http://127.0.0.1:$PORT)
After=network.target

[Service]
Type=simple
Environment=PORT=$PORT
Environment=HOST=127.0.0.1
Environment=KLIK_HOME=$DATA
Environment=KLIK_UNIT=$UNIT
Environment=KLIK_MODE=systemd
WorkingDirectory=$APP/current/automation/relay
ExecStart=$NODE $RELAY
Restart=always
RestartSec=2s

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload && systemctl --user enable "$UNIT.service" >/dev/null 2>&1 && systemctl --user restart "$UNIT.service" && MODE="systemd"
  if command -v loginctl >/dev/null 2>&1 && [ -n "${SSH_CONNECTION:-}" ]; then loginctl enable-linger "$USER" 2>/dev/null || info "Di server: jalankan 'sudo loginctl enable-linger $USER' agar KlikStudio tetap hidup setelah Anda keluar."; fi
fi
if [ -z "$MODE" ]; then
  mkdir -p "$DATA/log"
  PORT="$PORT" HOST=127.0.0.1 KLIK_HOME="$DATA" KLIK_UNIT="$UNIT" KLIK_MODE=manual nohup "$NODE" "$RELAY" >>"$DATA/log/klikstudio.log" 2>&1 &
  echo $! > "$DATA/klikstudio.pid"; MODE="manual"
  info "Layanan otomatis tidak tersedia — KlikStudio dijalankan sekarang, tetapi perlu dijalankan ulang setelah komputer restart."
fi
ok "Mode: $MODE"

# 6 — periksa
step 6 "Menyalakan & memeriksa"
for i in $(seq 1 40); do
  if curl -fsS "http://127.0.0.1:$PORT/api/klik/state" >/dev/null 2>&1; then READY=1; break; fi
  sleep 0.5
done
[ "${READY:-}" = "1" ] || fail "KlikStudio belum menjawab." "Lihat log: $DATA/log atau 'journalctl --user -u $UNIT -n 30'."
printf '{"versi":"%s","port":%s,"lokasi":"%s","mode":"%s","dipasang":"%s"}\n' "$VERSI" "$PORT" "$APP" "$MODE" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$DATA/instalasi.json"
ok "KlikStudio menjawab di port $PORT"

LINK="http://127.0.0.1:$PORT/"
# Pintasan di Desktop (ikon KlikStudio) — sekali klik untuk membuka aplikasi
if [ "$OS" = "Darwin" ]; then
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>URL</key><string>%s</string></dict></plist>\n' "$LINK" > "$HOME/Desktop/KlikStudio.webloc" 2>/dev/null && ok "Pintasan KlikStudio dibuat di Desktop"
elif [ -z "${SSH_CONNECTION:-}" ]; then
  ICON="$APP/current/klik/ikon.png"
  ENTRY="[Desktop Entry]\nType=Application\nName=KlikStudio\nComment=Buka KlikStudio ($LINK)\nExec=xdg-open $LINK\nIcon=$ICON\nTerminal=false\nCategories=Graphics;AudioVideo;\n"
  mkdir -p "$HOME/.local/share/applications" && printf "$ENTRY" > "$HOME/.local/share/applications/klikstudio.desktop"
  DESK="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
  if [ -d "$DESK" ]; then printf "$ENTRY" > "$DESK/KlikStudio.desktop"; chmod +x "$DESK/KlikStudio.desktop"; gio set "$DESK/KlikStudio.desktop" metadata::trusted true 2>/dev/null || true; ok "Pintasan KlikStudio dibuat di Desktop & menu aplikasi"; fi
fi
printf "\n${c_g}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${c_0}\n"
printf "  ${c_b}KlikStudio siap!${c_0}  Buka:  ${c_b}%s${c_0}\n" "$LINK"
printf "  Halaman panduan juga mendeteksinya otomatis.\n"
if [ -n "${SSH_CONNECTION:-}" ]; then printf "  ${c_d}Di server: buka dari laptop dengan  ssh -L %s:127.0.0.1:%s %s@<alamat-server>  lalu buka %s${c_0}\n" "$PORT" "$PORT" "$USER" "$LINK"; fi
printf "${c_g}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${c_0}\n\n"
if [ -z "${SSH_CONNECTION:-}" ]; then
  if [ "$OS" = "Darwin" ]; then open "$LINK" 2>/dev/null || true; elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$LINK" >/dev/null 2>&1 || true; fi
fi
