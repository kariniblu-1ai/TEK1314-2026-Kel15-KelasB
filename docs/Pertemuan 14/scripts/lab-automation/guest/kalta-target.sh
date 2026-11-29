#!/usr/bin/env bash
# =============================================================================
# KALTA FARM - target node bootstrap, hardening, and evidence capture
# =============================================================================
# Run inside the Ubuntu target VM from the extracted automation bundle:
#
#   sudo bash guest/kalta-target.sh baseline
#   sudo KALTA_SSH_PUBKEY_FILE=/tmp/kalta-key.pub \
#        KALTA_ADMIN_USER=blueadmin bash guest/kalta-target.sh harden
#   sudo bash guest/kalta-target.sh verify
#
# The baseline phase intentionally leaves the target weak (HTTP only, anonymous
# MQTT, no UFW, demo passwords) so the "before" evidence is real. The harden
# phase applies A1, A2 (when a public key is supplied), A4, B1-B4, C1, C2, C4,
# C5, and C6, then runs the verification checks.
#
# This script is idempotent enough to rerun, but it is a lab tool: take a
# VirtualBox snapshot before each phase.
# =============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUNDLE_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
PAYLOAD="$BUNDLE_ROOT/payload/replica"
STATE_DIR="/var/lib/kalta-lab"
SECRETS_FILE="/root/kalta-secrets.env"
ENV_FILE="/etc/iot-dashboard.env"
APP_DIR="/opt/iot-dashboard"
EVIDENCE_ROOT="/root/kalta-evidence"
LOG_FILE="$STATE_DIR/target-setup.log"

TARGET_IP="${TARGET_IP:-192.168.56.20}"
NET_IFACE=""
LAB_CIDR="${LAB_CIDR:-192.168.56.0/24}"
DEVICE_ID="${DEVICE_ID:-kaltafarm-01}"
DASH_ADMIN_USER="${DASH_ADMIN_USER:-admin}"
DASH_PETANI_USER="${DASH_PETANI_USER:-petani}"
MQTT_BRIDGE_USER="${MQTT_BRIDGE_USER:-kalta-bridge}"
MQTT_DEVICE_USER="${MQTT_DEVICE_USER:-kalta-device-01}"
MQTT_DASHBOARD_USER="${MQTT_DASHBOARD_USER:-kalta-dashboard}"
OS_ADMIN_USER="${KALTA_ADMIN_USER:-${SUDO_USER:-}}"

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
log()  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
warn() { printf '[%s] WARNING: %s\n' "$(date +%H:%M:%S)" "$*" >&2; }
die()  { printf '[%s] ERROR: %s\n' "$(date +%H:%M:%S)" "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage:
  sudo bash guest/kalta-target.sh network --interface enp0s8
  sudo bash guest/kalta-target.sh baseline
  sudo bash guest/kalta-target.sh harden [--ssh-pubkey-file FILE]
  sudo bash guest/kalta-target.sh verify

Environment:
  TARGET_IP=192.168.56.20       target address used in netplan and TLS
  LAB_CIDR=192.168.56.0/24      only this network may reach SSH/HTTP/HTTPS/MQTT-TLS
  DEVICE_ID=kaltafarm-01        device id in the MQTT ACL
  KALTA_ADMIN_USER=blueadmin    OS user that receives the SSH public key
  KALTA_SSH_PUBKEY_FILE=...     public key installed before password auth is disabled
  KALTA_SKIP_UPGRADE=1          skip apt full-upgrade during harden (not recommended)
  --interface IFACE             netplan interface for the "network" mode
EOF
}

require_root() {
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
        die "run this script with sudo/root"
    fi
    mkdir -p "$STATE_DIR"
    chmod 700 "$STATE_DIR"
    exec > >(tee -a "$LOG_FILE") 2>&1
    trap 'die "command failed at line $LINENO: $BASH_COMMAND"' ERR
}

ensure_dir() {
    mkdir -p "$1"
}

gen_hex() {
    openssl rand -hex "${1:-24}"
}

pkg_install() {
    export DEBIAN_FRONTEND=noninteractive
    export NEEDRESTART_MODE=a
    apt-get update -y
    apt-get install -y --no-install-recommends "$@"
}

save_secrets() {
    umask 077
    cat > "$SECRETS_FILE" <<EOF
# KALTA FARM lab secrets - root only. Do not commit.
TARGET_IP=$TARGET_IP
ADMIN_USER=$DASH_ADMIN_USER
ADMIN_PASSWORD=$ADMIN_PASSWORD
PETANI_USER=$DASH_PETANI_USER
PETANI_PASSWORD=$PETANI_PASSWORD
DB_OWNER_PASSWORD=$DB_OWNER_PASSWORD
DB_APP_PASSWORD=$DB_APP_PASSWORD
MQTT_BRIDGE_USER=$MQTT_BRIDGE_USER
MQTT_BRIDGE_PASSWORD=$MQTT_BRIDGE_PASSWORD
MQTT_DEVICE_USER=$MQTT_DEVICE_USER
MQTT_DEVICE_PASSWORD=$MQTT_DEVICE_PASSWORD
MQTT_DASHBOARD_USER=$MQTT_DASHBOARD_USER
MQTT_DASHBOARD_PASSWORD=$MQTT_DASHBOARD_PASSWORD
SECRET_KEY=$SECRET_KEY
DEVICE_ID=$DEVICE_ID
DEVICE_API_KEY=$DEVICE_API_KEY
EOF
    chmod 600 "$SECRETS_FILE"
}

load_or_create_secrets() {
    ensure_dir "$(dirname "$SECRETS_FILE")"
    if [[ -f "$SECRETS_FILE" ]]; then
        # shellcheck disable=SC1090
        set -a
        . "$SECRETS_FILE"
        set +a
    fi

    DB_OWNER_PASSWORD="${DB_OWNER_PASSWORD:-$(gen_hex 24)}"
    DB_APP_PASSWORD="${DB_APP_PASSWORD:-$(gen_hex 24)}"
    MQTT_BRIDGE_PASSWORD="${MQTT_BRIDGE_PASSWORD:-$(gen_hex 24)}"
    MQTT_DEVICE_PASSWORD="${MQTT_DEVICE_PASSWORD:-$(gen_hex 24)}"
    MQTT_DASHBOARD_PASSWORD="${MQTT_DASHBOARD_PASSWORD:-$(gen_hex 24)}"
    SECRET_KEY="${SECRET_KEY:-$(gen_hex 32)}"
    DEVICE_API_KEY="${DEVICE_API_KEY:-$(gen_hex 24)}"

    # The deliberately weak demo passwords exist only for the baseline phase.
    # harden() replaces them and verifies the database login works afterwards.
    if [[ -z "${ADMIN_PASSWORD:-}" ]]; then
        ADMIN_PASSWORD="admin123"
    fi
    if [[ -z "${PETANI_PASSWORD:-}" ]]; then
        PETANI_PASSWORD="petani123"
    fi
    save_secrets
}

set_env() {
    local key="$1"
    local value="$2"
    if grep -q "^${key}=" "$ENV_FILE" 2>/dev/null; then
        sed -i "s|^${key}=.*|${key}=${value}|" "$ENV_FILE"
    else
        printf '%s=%s\n' "$key" "$value" >> "$ENV_FILE"
    fi
}

write_env_baseline() {
    cat > "$ENV_FILE" <<EOF
# Managed by scripts/lab-automation/guest/kalta-target.sh
# Baseline: database owner, HTTP, anonymous MQTT. Hardening changes this file.
SECRET_KEY=$SECRET_KEY
DATABASE_URL=postgresql+psycopg2://iot_owner:${DB_OWNER_PASSWORD}@127.0.0.1:5432/iotdb
ADMIN_USER=$DASH_ADMIN_USER
ADMIN_PASSWORD=$ADMIN_PASSWORD
PETANI_USER=$DASH_PETANI_USER
PETANI_PASSWORD=$PETANI_PASSWORD
DEVICE_ID=$DEVICE_ID
DEVICE_API_KEY=$DEVICE_API_KEY
COOKIE_SECURE=0
MQTT_HOST=127.0.0.1
MQTT_PORT=1883
MQTT_TOPIC=kaltafarm/+/telemetry
MQTT_USERNAME=
MQTT_PASSWORD=
MQTT_TLS=0
MQTT_CA_CERT=
MQTT_INSECURE=0
MQTT_SETPOINT_INTERVAL=5
EOF
    chown root:iotapp "$ENV_FILE"
    chmod 640 "$ENV_FILE"
}

run_as_iotapp() {
    local cmd="$1"
    if command -v runuser >/dev/null 2>&1; then
        runuser -u iotapp -- bash -c "set -a; . '$ENV_FILE'; set +a; cd '$APP_DIR'; $cmd"
    else
        sudo -u iotapp bash -c "set -a; . '$ENV_FILE'; set +a; cd '$APP_DIR'; $cmd"
    fi
}

psql_admin() {
    runuser -u postgres -- psql -v ON_ERROR_STOP=1 "$@"
}

setup_network() {
    [[ -n "$NET_IFACE" ]] || die "network mode needs --interface, e.g. --interface enp0s8 (run: ip -brief link)"
    ip link show "$NET_IFACE" >/dev/null 2>&1 || die "interface not found: $NET_IFACE"
    command -v netplan >/dev/null 2>&1 || die "netplan not found; configure the static IP with nmcli/nmtui"
    local file="/etc/netplan/99-kalta-lab.yaml"
    cat > "$file" <<EOF
# Managed by scripts/lab-automation/guest/kalta-target.sh
network:
  version: 2
  ethernets:
    $NET_IFACE:
      dhcp4: false
      optional: true
      addresses:
        - $TARGET_IP/24
EOF
    chmod 600 "$file"
    netplan generate
    netplan apply
    log "static address applied to $NET_IFACE:"
    ip -brief addr show "$NET_IFACE"
    ip route
    warn "If SSH dropped, reconnect to the VM console and check: ip -brief addr"
}

# ---------------------------------------------------------------------------
# baseline
# ---------------------------------------------------------------------------
install_packages() {
    pkg_install \
        ca-certificates curl jq openssl \
        nginx \
        postgresql postgresql-contrib \
        mosquitto mosquitto-clients \
        python3 python3-venv python3-pip \
        ufw fail2ban
}

create_runtime_user() {
    if ! id iotapp >/dev/null 2>&1; then
        useradd --system --home-dir "$APP_DIR" --shell /usr/sbin/nologin iotapp
        log "created system user iotapp"
    fi
}

install_payload() {
    [[ -d "$PAYLOAD" ]] || die "payload not found: $PAYLOAD (extract the whole bundle)"
    ensure_dir "$APP_DIR"
    cp -a "$PAYLOAD/." "$APP_DIR/"
    ensure_dir "$APP_DIR/instance"
    chown -R iotapp:iotapp "$APP_DIR"
    if [[ ! -x "$APP_DIR/venv/bin/python" ]]; then
        python3 -m venv "$APP_DIR/venv"
    fi
    "$APP_DIR/venv/bin/pip" install --upgrade pip wheel >/dev/null
    "$APP_DIR/venv/bin/pip" install -r "$APP_DIR/requirements.txt"
}

ensure_postgres_roles() {
    systemctl enable --now postgresql

    if ! runuser -u postgres -- psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='iot_owner'" | grep -q 1; then
        psql_admin -c "CREATE ROLE iot_owner LOGIN PASSWORD '$DB_OWNER_PASSWORD';"
    else
        psql_admin -c "ALTER ROLE iot_owner WITH LOGIN PASSWORD '$DB_OWNER_PASSWORD';"
    fi

    if ! runuser -u postgres -- psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='iot_app'" | grep -q 1; then
        psql_admin -c "CREATE ROLE iot_app LOGIN PASSWORD '$DB_APP_PASSWORD';"
    else
        psql_admin -c "ALTER ROLE iot_app WITH LOGIN PASSWORD '$DB_APP_PASSWORD';"
    fi

    if ! runuser -u postgres -- psql -tAc "SELECT 1 FROM pg_database WHERE datname='iotdb'" | grep -q 1; then
        runuser -u postgres -- createdb -O iot_owner iotdb
        log "created database iotdb owned by iot_owner"
    fi
}

grant_app_privileges() {
    psql_admin -d iotdb <<'SQL'
GRANT CONNECT ON DATABASE iotdb TO iot_app;
GRANT USAGE ON SCHEMA public TO iot_app;
GRANT SELECT, INSERT ON readings TO iot_app;
GRANT SELECT ON nodes, users, setpoints TO iot_app;
GRANT UPDATE ON setpoints TO iot_app;
GRANT SELECT, INSERT, UPDATE ON device_state TO iot_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO iot_app;
SQL
}

seed_database() {
    run_as_iotapp "./venv/bin/python seed.py"
}

install_services() {
    install -m 644 "$APP_DIR/deploy/iot-dashboard.service" /etc/systemd/system/iot-dashboard.service
    install -m 644 "$APP_DIR/deploy/kalta-mqtt-bridge.service" /etc/systemd/system/kalta-mqtt-bridge.service
    systemctl daemon-reload
    systemctl enable --now iot-dashboard kalta-mqtt-bridge
}

install_nginx_baseline() {
    cat > /etc/nginx/sites-available/iot-dashboard <<'EOF'
# Baseline HTTP reverse proxy. Replaced by the TLS config during C6.
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    server_tokens off;
    client_max_body_size 16k;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
EOF
    ln -sfn /etc/nginx/sites-available/iot-dashboard /etc/nginx/sites-enabled/iot-dashboard
    rm -f /etc/nginx/sites-enabled/default
    nginx -t
    systemctl enable --now nginx
    systemctl reload nginx
}

disable_foreign_mosquitto_conf() {
    local keep="$1"
    local f
    shopt -s nullglob
    for f in /etc/mosquitto/conf.d/*.conf; do
        if [[ "$f" != "$keep" ]]; then
            mv "$f" "$f.kalta-disabled" 2>/dev/null || true
        fi
    done
    shopt -u nullglob
}

install_mosquitto_baseline() {
    install -m 644 "$APP_DIR/mosquitto/kalta-baseline.conf" /etc/mosquitto/conf.d/kalta.conf
    disable_foreign_mosquitto_conf /etc/mosquitto/conf.d/kalta.conf
    systemctl enable --now mosquitto
    systemctl restart mosquitto
}

capture_baseline() {
    local out="$EVIDENCE_ROOT/before"
    ensure_dir "$out"
    {
        echo "# KALTA target baseline"
        date -Is
        hostnamectl 2>/dev/null || true
        echo
        ip -brief addr || true
        echo
        ip route || true
    } > "$out/00-host.txt" 2>&1 || true
    ss -tulpn > "$out/10-ss.txt" 2>&1 || true
    ufw status verbose > "$out/20-ufw.txt" 2>&1 || true
    sshd -T > "$out/30-sshd.txt" 2>&1 || true
    systemctl status ssh nginx postgresql mosquitto iot-dashboard kalta-mqtt-bridge --no-pager > "$out/40-services.txt" 2>&1 || true
    curl -sS -m 5 http://127.0.0.1:8080/health > "$out/50-health.txt" 2>&1 || true
    curl -sSI -m 5 http://127.0.0.1/ > "$out/51-http-headers.txt" 2>&1 || true
    timeout 4 mosquitto_sub -h 127.0.0.1 -p 1883 -t 'kaltafarm/#' -v > "$out/60-mqtt-anon.txt" 2>&1 || true
    mosquitto_pub -h 127.0.0.1 -p 1883 -t 'kaltafarm/'"$DEVICE_ID"'/status' -m 'baseline-anonymous' > "$out/61-mqtt-anon-pub.txt" 2>&1 || true
    {
        echo "nmap is not required for baseline capture; ss above is authoritative."
        ss -lntp | awk 'NR==1 || /:(22|80|443|1883|8080|8883|5432)\>/'
    } > "$out/70-listening.txt" 2>&1 || true
    chmod -R go-rwx "$EVIDENCE_ROOT" 2>/dev/null || true
    log "baseline evidence: $out"
}

setup_baseline() {
    log "=== KALTA target baseline ==="
    log "target IP: $TARGET_IP, lab CIDR: $LAB_CIDR, device: $DEVICE_ID"
    if ! grep -qiE '^(ID=ubuntu|ID=debian)' /etc/os-release; then
        warn "this script targets Ubuntu/Debian; continuing on $(. /etc/os-release; echo "$PRETTY_NAME")"
    fi
    if ! python3 -c 'import sys; raise SystemExit(0 if sys.version_info >= (3,9) else 1)'; then
        die "Python >= 3.9 is required by the replica. Use Ubuntu 22.04 or install a newer Python."
    fi

    load_or_create_secrets
    install_packages
    create_runtime_user
    install_payload
    ensure_postgres_roles
    write_env_baseline
    seed_database
    grant_app_privileges
    install_services
    install_nginx_baseline
    install_mosquitto_baseline

    # Baseline must be visibly weak: UFW is not enabled yet.
    ufw --force disable >/dev/null 2>&1 || true

    sleep 2
    capture_baseline

    cat <<EOF

Baseline is running.
  Dashboard : http://$TARGET_IP/  (also http://127.0.0.1 on the VM)
  MQTT      : tcp/1883, anonymous, no ACL
  SSH       : password authentication enabled
  Secrets   : $SECRETS_FILE (root only)
  Evidence  : $EVIDENCE_ROOT/before

Demo dashboard logins:
  owner  : $DASH_ADMIN_USER / $ADMIN_PASSWORD
  petani : $DASH_PETANI_USER / $PETANI_PASSWORD

Take the VirtualBox snapshot "01-baseline" now, then run:
  sudo bash guest/kalta-target.sh harden --ssh-pubkey-file /tmp/kalta-key.pub

EOF
}

# ---------------------------------------------------------------------------
# hardening helpers
# ---------------------------------------------------------------------------
resolve_os_admin_user() {
    if [[ -n "${OS_ADMIN_USER:-}" ]] && id "$OS_ADMIN_USER" >/dev/null 2>&1; then
        return 0
    fi
    OS_ADMIN_USER="$(getent passwd 1000 | cut -d: -f1 || true)"
    if [[ -z "$OS_ADMIN_USER" ]]; then
        OS_ADMIN_USER="$(loginctl list-users --no-legend 2>/dev/null | awk 'NR==1 {print $2}' || true)"
    fi
}

install_ssh_key() {
    local pubfile="${KALTA_SSH_PUBKEY_FILE:-}"
    [[ -n "$pubfile" ]] || return 1
    [[ -r "$pubfile" ]] || { warn "SSH public key not readable: $pubfile"; return 1; }
    resolve_os_admin_user
    [[ -n "${OS_ADMIN_USER:-}" ]] || { warn "cannot determine the OS admin user"; return 1; }
    local home_dir
    home_dir="$(getent passwd "$OS_ADMIN_USER" | cut -d: -f6)"
    [[ -n "$home_dir" && -d "$home_dir" ]] || { warn "home directory not found for $OS_ADMIN_USER"; return 1; }

    install -d -m 700 -o "$OS_ADMIN_USER" -g "$OS_ADMIN_USER" "$home_dir/.ssh"
    touch "$home_dir/.ssh/authorized_keys"
    local key
    key="$(tr -d '\r' < "$pubfile" | head -n 1)"
    [[ "$key" == ssh-* || "$key" == ecdsa-* ]] || { warn "file does not look like an SSH public key"; return 1; }
    if ! grep -qxF "$key" "$home_dir/.ssh/authorized_keys"; then
        printf '%s\n' "$key" >> "$home_dir/.ssh/authorized_keys"
    fi
    chown -R "$OS_ADMIN_USER:$OS_ADMIN_USER" "$home_dir/.ssh"
    chmod 700 "$home_dir/.ssh"
    chmod 600 "$home_dir/.ssh/authorized_keys"
    log "installed SSH public key for $OS_ADMIN_USER"
    return 0
}

set_sshd_option() {
    local key="$1" value="$2"
    if grep -qE "^[[:space:]]*#?[[:space:]]*${key}[[:space:]]+" /etc/ssh/sshd_config; then
        sed -i -E "s|^[[:space:]]*#?[[:space:]]*${key}[[:space:]]+.*|${key} ${value}|" /etc/ssh/sshd_config
    else
        printf '\n%s %s\n' "$key" "$value" >> /etc/ssh/sshd_config
    fi
}

harden_ssh() {
    cp -a /etc/ssh/sshd_config "/etc/ssh/sshd_config.kalta.bak.$(date +%s)"
    set_sshd_option "PermitRootLogin" "no"
    set_sshd_option "PubkeyAuthentication" "yes"
    set_sshd_option "MaxAuthTries" "4"
    set_sshd_option "PermitEmptyPasswords" "no"
    set_sshd_option "X11Forwarding" "no"
    set_sshd_option "AllowAgentForwarding" "no"

    local password_auth="yes"
    if install_ssh_key; then
        password_auth="no"
        set_sshd_option "PasswordAuthentication" "no"
        set_sshd_option "KbdInteractiveAuthentication" "no"
        set_sshd_option "ChallengeResponseAuthentication" "no"
        log "password authentication disabled; test a NEW key-based SSH session before closing this one"
    else
        warn "no SSH public key supplied: password authentication remains enabled"
        warn "A2 is NOT complete. Rerun harden with KALTA_SSH_PUBKEY_FILE or install a key manually."
        set_sshd_option "PasswordAuthentication" "yes"
    fi

    # Ubuntu cloud images put PasswordAuthentication yes in
    # /etc/ssh/sshd_config.d/50-cloud-init.conf. sshd uses the FIRST value it
    # sees, so a 99- file would lose. Use 00- (loaded before 50-).
    ensure_dir /etc/ssh/sshd_config.d
    cat > /etc/ssh/sshd_config.d/00-kalta-hardening.conf <<EOF
# KALTA FARM - loaded before cloud-init/vendor drop-ins.
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication $password_auth
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PermitEmptyPasswords no
MaxAuthTries 4
X11Forwarding no
AllowAgentForwarding no
EOF
    chmod 600 /etc/ssh/sshd_config.d/00-kalta-hardening.conf

    sshd -t
    local effective
    effective="$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication"{print $2; exit}')"
    if [[ "$password_auth" == "no" && "$effective" != "no" ]]; then
        die "sshd still reports PasswordAuthentication=$effective; a vendor drop-in is overriding it (A2 not applied)"
    fi
    systemctl reload ssh 2>/dev/null || systemctl restart ssh
}

harden_fail2ban() {
    cat > /etc/fail2ban/jail.d/kalta.local <<'EOF'
[sshd]
enabled = true
port = ssh
filter = sshd
backend = systemd
maxretry = 5
findtime = 10m
bantime = 1h
EOF
    systemctl enable --now fail2ban
    systemctl restart fail2ban
}

harden_ufw() {
    ufw default deny incoming
    ufw default allow outgoing
    ufw allow from "$LAB_CIDR" to any port 22 proto tcp comment 'KALTA lab SSH'
    ufw allow from "$LAB_CIDR" to any port 80 proto tcp comment 'KALTA lab HTTP redirect'
    ufw allow from "$LAB_CIDR" to any port 443 proto tcp comment 'KALTA lab HTTPS'
    ufw allow from "$LAB_CIDR" to any port 8883 proto tcp comment 'KALTA lab MQTT TLS'
    # 1883, 8080, and 5432 must not be reachable from the lab network.
    ufw --force enable
    ufw status verbose
}

disable_unneeded_services() {
    local svc
    for svc in avahi-daemon cups cups-browsed bluetooth rpcbind nfs-server; do
        systemctl disable --now "$svc" >/dev/null 2>&1 || true
    done
}

patch_system() {
    export DEBIAN_FRONTEND=noninteractive
    export NEEDRESTART_MODE=a
    apt-get update -y
    if [[ "${KALTA_SKIP_UPGRADE:-0}" != "1" ]]; then
        apt-get -y -o Dpkg::Options::=--force-confold full-upgrade
    else
        warn "KALTA_SKIP_UPGRADE=1: package upgrade skipped; B3 is not complete"
    fi
    pkg_install unattended-upgrades
    cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
    systemctl enable --now unattended-upgrades >/dev/null 2>&1 || true
}

rotate_dashboard_passwords() {
    ADMIN_PASSWORD="$(gen_hex 16)"
    PETANI_PASSWORD="$(gen_hex 16)"
    set_env "ADMIN_PASSWORD" "$ADMIN_PASSWORD"
    set_env "PETANI_PASSWORD" "$PETANI_PASSWORD"
    run_as_iotapp "./venv/bin/flask --app app set-password '$DASH_ADMIN_USER' --password '$ADMIN_PASSWORD'"
    run_as_iotapp "./venv/bin/flask --app app set-password '$DASH_PETANI_USER' --password '$PETANI_PASSWORD'"
    save_secrets
    log "dashboard passwords rotated; new values are in $SECRETS_FILE"
}

rotate_app_secrets() {
    SECRET_KEY="$(gen_hex 32)"
    DEVICE_API_KEY="$(gen_hex 24)"
    set_env "SECRET_KEY" "$SECRET_KEY"
    set_env "DEVICE_API_KEY" "$DEVICE_API_KEY"
    chown root:iotapp "$ENV_FILE"
    chmod 640 "$ENV_FILE"
    systemctl restart iot-dashboard
    save_secrets
    log "SECRET_KEY and DEVICE_API_KEY rotated"
}

install_mqtt_auth() {
    MQTT_BRIDGE_PASSWORD="$(gen_hex 24)"
    MQTT_DEVICE_PASSWORD="$(gen_hex 24)"
    MQTT_DASHBOARD_PASSWORD="$(gen_hex 24)"

    touch /etc/mosquitto/passwd
    mosquitto_passwd -b -c /etc/mosquitto/passwd "$MQTT_BRIDGE_USER" "$MQTT_BRIDGE_PASSWORD"
    mosquitto_passwd -b /etc/mosquitto/passwd "$MQTT_DEVICE_USER" "$MQTT_DEVICE_PASSWORD"
    mosquitto_passwd -b /etc/mosquitto/passwd "$MQTT_DASHBOARD_USER" "$MQTT_DASHBOARD_PASSWORD"

    cp "$APP_DIR/mosquitto/aclfile.example" /etc/mosquitto/aclfile
    sed -i "s/kaltafarm-01/$DEVICE_ID/g" /etc/mosquitto/aclfile
    chown mosquitto:mosquitto /etc/mosquitto/passwd /etc/mosquitto/aclfile
    chmod 640 /etc/mosquitto/passwd /etc/mosquitto/aclfile

    install -m 644 "$APP_DIR/mosquitto/kalta-auth.conf" /etc/mosquitto/conf.d/kalta.conf
    systemctl restart mosquitto

    set_env "MQTT_USERNAME" "$MQTT_BRIDGE_USER"
    set_env "MQTT_PASSWORD" "$MQTT_BRIDGE_PASSWORD"
    set_env "MQTT_PORT" "1883"
    set_env "MQTT_TLS" "0"
    systemctl restart kalta-mqtt-bridge

    if timeout 4 mosquitto_sub -h 127.0.0.1 -p 1883 -t 'kaltafarm/#' -v >/tmp/kalta-mqtt-anon.txt 2>&1; then
        die "anonymous MQTT subscribe unexpectedly succeeded after C2"
    fi
    if ! mosquitto_pub -h 127.0.0.1 -p 1883 -u "$MQTT_BRIDGE_USER" -P "$MQTT_BRIDGE_PASSWORD" \
        -t "kaltafarm/$DEVICE_ID/status" -m 'auth-check' >/tmp/kalta-mqtt-auth.txt 2>&1; then
        die "authenticated MQTT publish failed after C2; check /etc/mosquitto/passwd and the ACL"
    fi
    if ! systemctl is-active --quiet kalta-mqtt-bridge; then
        die "kalta-mqtt-bridge is not active after enabling MQTT auth"
    fi
    save_secrets
    log "MQTT authentication and ACL enabled on tcp/1883"
}

switch_db_to_least_privilege() {
    DB_APP_PASSWORD="$(gen_hex 24)"
    psql_admin -c "ALTER ROLE iot_app WITH LOGIN PASSWORD '$DB_APP_PASSWORD';"
    grant_app_privileges
    set_env "DATABASE_URL" "postgresql+psycopg2://iot_app:${DB_APP_PASSWORD}@127.0.0.1:5432/iotdb"
    systemctl restart iot-dashboard kalta-mqtt-bridge
    sleep 2
    if ! curl -fsS -m 5 http://127.0.0.1:8080/health >/dev/null; then
        die "dashboard health check failed after switching to iot_app"
    fi
    if ! systemctl is-active --quiet kalta-mqtt-bridge; then
        die "kalta-mqtt-bridge is not active after switching to iot_app"
    fi
    if PGPASSWORD="$DB_APP_PASSWORD" psql -h 127.0.0.1 -U iot_app -d iotdb -c 'DROP TABLE readings;' >/tmp/kalta-db-drop.txt 2>&1; then
        die "iot_app unexpectedly has DROP privileges (C4 failed)"
    fi
    save_secrets
    log "database runtime role switched to iot_app; DROP TABLE is denied"
}

generate_tls_certs() {
    local certdir="/etc/mosquitto/certs"
    local nginxdir="/etc/nginx/ssl"
    ensure_dir "$certdir"
    ensure_dir "$nginxdir"
    chmod 755 "$certdir" "$nginxdir"

    if [[ ! -f "$certdir/ca.crt" || ! -f "$certdir/server.crt" ]]; then
        local cnf
        cnf="$(mktemp)"
        cat > "$cnf" <<EOF
[req]
distinguished_name = req_distinguished_name
req_extensions = v3_req
prompt = no
[req_distinguished_name]
CN = iot-target.lab
[v3_req]
subjectAltName = @alt_names
[alt_names]
DNS.1 = iot-target.lab
DNS.2 = localhost
IP.1 = $TARGET_IP
IP.2 = 127.0.0.1
EOF
        openssl genrsa -out "$certdir/ca.key" 2048
        openssl req -x509 -new -nodes -key "$certdir/ca.key" -sha256 -days 3650 \
            -subj "/CN=KALTA FARM Lab CA" -out "$certdir/ca.crt"
        openssl genrsa -out "$certdir/server.key" 2048
        openssl req -new -key "$certdir/server.key" -out "$certdir/server.csr" -config "$cnf"
        openssl x509 -req -in "$certdir/server.csr" -CA "$certdir/ca.crt" \
            -CAkey "$certdir/ca.key" -CAcreateserial -out "$certdir/server.crt" \
            -days 825 -sha256 -extfile "$cnf" -extensions v3_req
        rm -f "$cnf" "$certdir/server.csr"
    fi

    install -m 644 "$certdir/server.crt" "$nginxdir/iot-target.crt"
    install -m 600 "$certdir/server.key" "$nginxdir/iot-target.key"
    chown mosquitto:mosquitto "$certdir/ca.crt" "$certdir/server.crt" "$certdir/server.key"
    chmod 640 "$certdir/ca.crt" "$certdir/server.crt" "$certdir/server.key"
    log "TLS certificates generated for $TARGET_IP"
}

enable_tls() {
    generate_tls_certs

    install -m 644 "$APP_DIR/deploy/nginx-iot.conf" /etc/nginx/sites-available/iot-dashboard
    ln -sfn /etc/nginx/sites-available/iot-dashboard /etc/nginx/sites-enabled/iot-dashboard
    rm -f /etc/nginx/sites-enabled/default
    nginx -t
    systemctl reload nginx

    install -m 644 "$APP_DIR/mosquitto/kalta-hardened.conf" /etc/mosquitto/conf.d/kalta.conf
    systemctl restart mosquitto

    set_env "COOKIE_SECURE" "1"
    systemctl restart iot-dashboard
    systemctl restart kalta-mqtt-bridge

    ufw delete allow 1883/tcp >/dev/null 2>&1 || true
    ufw allow from "$LAB_CIDR" to any port 8883 proto tcp comment 'KALTA lab MQTT TLS' >/dev/null

    sleep 2
    if ! curl -kfsS -m 5 https://127.0.0.1/health >/dev/null; then
        die "HTTPS health check failed after C6"
    fi
    local http_code
    http_code="$(curl -s -o /dev/null -w '%{http_code}' -m 5 http://127.0.0.1/ || true)"
    if [[ "$http_code" != "301" && "$http_code" != "308" ]]; then
        die "HTTP did not redirect to HTTPS after C6 (got $http_code)"
    fi
    log "HTTPS and MQTT TLS are active"
}

enable_logging() {
    ensure_dir /var/log/journal
    if grep -qE '^[#[:space:]]*Storage=' /etc/systemd/journald.conf; then
        sed -i -E 's|^[#[:space:]]*Storage=.*|Storage=persistent|' /etc/systemd/journald.conf
    else
        printf '\nStorage=persistent\n' >> /etc/systemd/journald.conf
    fi
    systemctl restart systemd-journald
}

setup_harden() {
    log "=== KALTA target hardening ==="
    [[ -f "$ENV_FILE" ]] || die "baseline has not run: $ENV_FILE missing"
    load_or_create_secrets
    resolve_os_admin_user

    rotate_dashboard_passwords
    rotate_app_secrets
    harden_ssh
    harden_fail2ban
    harden_ufw
    disable_unneeded_services
    patch_system
    install_mqtt_auth
    switch_db_to_least_privilege
    enable_tls
    enable_logging
    save_secrets

    verify_target

    cat <<EOF

Hardening complete.
  Dashboard : https://$TARGET_IP/  (self-signed CA at /etc/mosquitto/certs/ca.crt)
  MQTT      : tcp/8883 TLS only; tcp/1883 bound to 127.0.0.1
  SSH       : root login disabled; key-only if a public key was supplied
  Secrets   : $SECRETS_FILE (root only)
  Evidence  : $EVIDENCE_ROOT/after

If the kernel or OpenSSH was upgraded, reboot and run:
  sudo bash guest/kalta-target.sh verify

EOF
}

# ---------------------------------------------------------------------------
# verification / evidence
# ---------------------------------------------------------------------------
verify_target() {
    local out="$EVIDENCE_ROOT/after"
    ensure_dir "$out"
    resolve_os_admin_user
    load_or_create_secrets

    {
        echo "# KALTA target after hardening"
        date -Is
        hostnamectl 2>/dev/null || true
        echo
        ip -brief addr || true
        echo
        ip route || true
    } > "$out/00-host.txt" 2>&1 || true
    ss -tulpn > "$out/10-ss.txt" 2>&1 || true
    ufw status verbose > "$out/20-ufw.txt" 2>&1 || true
    sshd -T > "$out/30-sshd.txt" 2>&1 || true
    systemctl status ssh nginx postgresql mosquitto iot-dashboard kalta-mqtt-bridge fail2ban --no-pager > "$out/40-services.txt" 2>&1 || true
    systemctl --failed --no-pager > "$out/41-failed.txt" 2>&1 || true
    apt-get -s upgrade > "$out/42-upgradable.txt" 2>&1 || true
    journalctl --disk-usage > "$out/43-journal.txt" 2>&1 || true
    curl -kfsS -m 5 https://127.0.0.1/health > "$out/50-health.txt" 2>&1 || true
    curl -kfsSI -m 5 https://127.0.0.1/ > "$out/51-https-headers.txt" 2>&1 || true
    curl -sSI -m 5 http://127.0.0.1/ > "$out/52-http-redirect.txt" 2>&1 || true
    timeout 4 mosquitto_sub -h 127.0.0.1 -p 1883 -t 'kaltafarm/#' -v > "$out/60-mqtt-anon.txt" 2>&1 || true
    mosquitto_pub -h 127.0.0.1 -p 1883 -t 'kaltafarm/'"$DEVICE_ID"'/status' -m 'baseline-anonymous' > "$out/61-mqtt-anon-pub.txt" 2>&1 || true
    timeout 5 mosquitto_sub -h 127.0.0.1 -p 1883 -u "$MQTT_BRIDGE_USER" -P "$MQTT_BRIDGE_PASSWORD" -t 'kaltafarm/#' -C 1 -W 3 > "$out/61-mqtt-auth.txt" 2>&1 || true
    timeout 5 mosquitto_sub -h 127.0.0.1 -p 8883 --cafile /etc/mosquitto/certs/ca.crt -u "$MQTT_BRIDGE_USER" -P "$MQTT_BRIDGE_PASSWORD" -t 'kaltafarm/#' -C 1 -W 3 > "$out/62-mqtt-tls.txt" 2>&1 || true
    timeout 5 openssl s_client -connect 127.0.0.1:8883 -CAfile /etc/mosquitto/certs/ca.crt -verify_return_error </dev/null > "$out/63-mqtt-tls-handshake.txt" 2>&1 || true
    curl -s -o /dev/null -w '%{http_code}\n' -X POST http://127.0.0.1:8080/api/v1/telemetry -H 'Content-Type: application/json' -d '{}' > "$out/70-api-no-key.txt" 2>&1 || true
    curl -s -o /dev/null -w '%{http_code}\n' -X POST http://127.0.0.1:8080/api/v1/telemetry \
        -H 'Content-Type: application/json' -H "X-API-Key: $DEVICE_API_KEY" \
        -d '{"node_code":"node-ppm","value":701}' > "$out/71-api-with-key.txt" 2>&1 || true
    if PGPASSWORD="$DB_APP_PASSWORD" psql -h 127.0.0.1 -U iot_app -d iotdb -c 'DROP TABLE readings;' > "$out/80-db-drop.txt" 2>&1; then
        echo "UNEXPECTED: DROP succeeded" >> "$out/80-db-drop.txt"
    else
        echo "EXPECTED: DROP denied" >> "$out/80-db-drop.txt"
    fi
    ss -lntp | awk 'NR==1 || /:(22|80|443|1883|8080|8883|5432)\>/' > "$out/81-listening.txt" 2>&1 || true
    {
        echo "=== env permissions ==="
        stat -c '%A %U:%G %n' "$ENV_FILE" "$SECRETS_FILE" /etc/mosquitto/passwd /etc/mosquitto/aclfile 2>&1 || true
        echo
        echo "=== hardcoded placeholder scan (outside venv) ==="
        grep -RInE 'change-me|admin123|petani123|GANTI-PASSWORD' "$APP_DIR" \
            --exclude-dir=venv --exclude='.env.example' --exclude='*.md' 2>/dev/null || true
    } > "$out/90-secrets.txt" 2>&1 || true

    local summary="$out/SUMMARY.txt"
    {
        echo "KALTA FARM target verification"
        echo "Generated: $(date -Is)"
        echo
        echo "Checks to review manually:"
        echo "  [ ] 30-sshd.txt       PermitRootLogin no; PasswordAuthentication no (if key supplied)"
        echo "  [ ] 20-ufw.txt        default deny incoming; 22/80/443/8883 allowed from $LAB_CIDR"
        echo "  [ ] 10-ss.txt         1883 only on 127.0.0.1; 8080 and 5432 only on 127.0.0.1"
        echo "  [ ] 60-mqtt-anon.txt  anonymous subscribe rejected"
        echo "  [ ] 61-mqtt-anon-pub  anonymous publish rejected"
        echo "  [ ] 61-mqtt-auth-pub  authenticated plaintext publish works (localhost only)"
        echo "  [ ] 62-mqtt-tls-pub   authenticated TLS publish works on 8883"
        echo "  [ ] 52-http-redirect  HTTP returns 301/308 to HTTPS"
        echo "  [ ] 70-api-no-key.txt HTTP 401"
        echo "  [ ] 71-api-with-key  HTTP 201"
        echo "  [ ] 80-db-drop.txt    DROP TABLE denied for iot_app"
        echo
        echo "Quick values:"
        printf 'SSH password auth : %s\n' "$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication"{print $2}')"
        printf 'SSH root login    : %s\n' "$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin"{print $2}')"
        printf 'UFW               : %s\n' "$(ufw status 2>/dev/null | head -n1)"
        printf 'API no-key status : %s\n' "$(cat "$out/70-api-no-key.txt" 2>/dev/null || true)"
        printf 'HTTPS health      : %s\n' "$(head -c 80 "$out/50-health.txt" 2>/dev/null || true)"
    } > "$summary"

    chmod -R go-rwx "$EVIDENCE_ROOT" 2>/dev/null || true
    if [[ -n "${OS_ADMIN_USER:-}" && -d "/home/$OS_ADMIN_USER" ]]; then
        ensure_dir "/home/$OS_ADMIN_USER/kalta-evidence"
        cp -a "$EVIDENCE_ROOT/." "/home/$OS_ADMIN_USER/kalta-evidence/"
        chown -R "$OS_ADMIN_USER:$OS_ADMIN_USER" "/home/$OS_ADMIN_USER/kalta-evidence" 2>/dev/null || true
    fi
    log "verification evidence: $out"
}

# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------
main() {
    local mode="${1:-}"
    shift || true
    if [[ "$mode" == "--help" || "$mode" == "-h" || -z "$mode" ]]; then
        usage
        exit 0
    fi
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --ssh-pubkey-file)
                KALTA_SSH_PUBKEY_FILE="${2:?missing value}"
                shift 2
                ;;
            --target-ip)
                TARGET_IP="${2:?missing value}"
                shift 2
                ;;
            --interface)
                NET_IFACE="${2:?missing value}"
                shift 2
                ;;
            *)
                die "unknown option: $1"
                ;;
        esac
    done

    require_root
    case "$mode" in
        network)  setup_network ;;
        baseline) setup_baseline ;;
        harden)   setup_harden ;;
        verify)   verify_target ;;
        *)        usage; exit 2 ;;
    esac
}

main "$@"
