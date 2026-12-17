#!/bin/bash
export GOGC=30
export GOMEMLIMIT=85MiB

# Wrapper systemctl ringan untuk status indikator panel
cat << 'SHIM' > /usr/bin/systemctl
#!/bin/bash
ACTION=""
SVC=""
NOW=0
VALUE_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --now) NOW=1 ;;
    --value) VALUE_ONLY=1 ;;
    -p|--property|ActiveState|SubState|LoadState|UnitFileState|-*) ;;
    *)
      if [ -z "$ACTION" ]; then ACTION="$arg"
      elif [ -z "$SVC" ]; then SVC="${arg%.service}"
      fi ;;
  esac
done
[ "$ACTION" = "enable" ] && [ "$NOW" -eq 1 ] && ACTION="start"

is_running() {
  pgrep -f "[/]$1" >/dev/null 2>&1 || pgrep -x "$1" >/dev/null 2>&1
}

case "$ACTION" in
  daemon-reload|enable|disable|mask|unmask) exit 0 ;;
  is-active)
    if is_running "$SVC"; then echo "active"; exit 0; else echo "inactive"; exit 3; fi ;;
  show)
    if is_running "$SVC"; then
      [ "$VALUE_ONLY" -eq 1 ] && echo "active" || echo -e "ActiveState=active\nSubState=running\nLoadState=loaded\nUnitFileState=enabled"
    else
      [ "$VALUE_ONLY" -eq 1 ] && echo "inactive" || echo -e "ActiveState=inactive\nSubState=dead\nLoadState=loaded\nUnitFileState=enabled"
    fi
    exit 0 ;;
  stop)
    pkill -x "$SVC" >/dev/null 2>&1 || true
    exit 0 ;;
  start|restart|reload|reload-or-restart|try-restart)
    mkdir -p /run/haproxy /var/log/nginx
    if [ "$SVC" = "haproxy" ] && [ -f /etc/haproxy/haproxy.cfg ]; then
      pkill -x haproxy >/dev/null 2>&1 || true
      /usr/sbin/# Auto-start SSH-WS bridge on port 8880
if [ -f /root/ssh_ws.py ] && ! pgrep -f "/root/ssh_ws.py" >/dev/null 2>&1; then
  setsid -f python3 /root/ssh_ws.py > /tmp/ssh_ws.log 2>&1 < /dev/null
fi
haproxy -f /etc/haproxy/haproxy.cfg -D -p /run/haproxy.pid
    elif [ "$SVC" = "nginx" ]; then
      grep -rl '\[::\]:' /etc/nginx/ 2>/dev/null | xargs -r sed -i '/\[::\]:/d'
      pkill -x nginx >/dev/null 2>&1 || true
      /usr/sbin/nginx >/var/log/nginx/startup.log 2>&1 || true
    elif [ "$SVC" = "xray" ] && [ -f /etc/xray/config.json ]; then
      pkill -x xray >/dev/null 2>&1 || true
      setsid /usr/local/bin/xray run -config /etc/xray/config.json >/dev/null 2>&1 &
    fi
    exit 0 ;;
esac
exit 0
SHIM
chmod +x /usr/bin/systemctl

# 4. Pastikan file .env panel siap
export PORT="${PORT:-3000}"
export API_PASSWORD="${API_PASSWORD:-noobzvpns}"
export KEY_SALT="${KEY_SALT:-$(head -c 32 /dev/urandom | sha256sum | awk '{print $1}')}"
if [ ! -f /etc/noobzvpns/.env ]; then
  cat << ENVEOF > /etc/noobzvpns/.env
PORT=$PORT
API_PASSWORD=$API_PASSWORD
KEY_SALT=$KEY_SALT
ENVEOF
fi

# 5. Jalankan layanan secara berurutan tanpa lonjakan beban
mkdir -p /run/haproxy /var/log/nginx
[ -f /etc/haproxy/haproxy.cfg ] && /usr/sbin/haproxy -f /etc/haproxy/haproxy.cfg -D -p /run/haproxy.pid
if [ -f /etc/xray/config.json ]; then
  setsid /usr/local/bin/xray run -config /etc/xray/config.json >/dev/null 2>&1 &
fi
grep -rl '\[::\]:' /etc/nginx/ 2>/dev/null | xargs -r sed -i '/\[::\]:/d'
/usr/sbin/nginx >/var/log/nginx/startup.log 2>&1 || true

cd /etc/noobzvpns
NODE_ENV=production /etc/noobzvpns/noobzvpns-api >/var/log/noobzvpns.log 2>&1 &

if [ -n "$CF_TOKEN" ] && ! pgrep -x cloudflared >/dev/null 2>&1; then
  setsid /usr/local/bin/cloudflared tunnel --no-autoupdate run --token "$CF_TOKEN" >/var/log/cloudflared.log 2>&1 &
fi

exec tail -f /dev/null
