
#!/usr/bin/env bash
#
# Reverse SSH setup for Raspberry Pi 5
#
# Usage:
#   ./reverse_ssh_pi_setup.sh
#   ./reverse_ssh_pi_setup.sh install
#   ./reverse_ssh_pi_setup.sh test
#   ./reverse_ssh_pi_setup.sh uninstall
#
# Run as user bliss, without sudo.

set -Eeuo pipefail

# ============================================================
# CONFIGURATION
# ============================================================

VPS_HOST="185.157.212.47"
VPS_USER="root"
VPS_PORT="22"

PI_USER="bliss"
PI_SSH_PORT="22"

REMOTE_PORT="2222"

KEY_NAME="vdsn2_reverse_tunnel_ed25519"

SERVICE="reverse-ssh-pi"
TIMER="${SERVICE}.timer"

BOOT_DELAY="60"

# ============================================================

ACTION="${1:-install}"

log()  { echo -e "\n[+] $*"; }
die()  { echo -e "\n[ERROR] $*" >&2; exit 1; }

case "$ACTION" in
    install|test|uninstall) ;;
    *) echo "Usage: $0 {install|test|uninstall}"; exit 1 ;;
esac

[[ $EUID -ne 0 ]] || die "Run as bliss, without sudo."
[[ "$(id -un)" == "$PI_USER" ]] || die "Run as $PI_USER."

sudo -v

HOME_DIR="$(getent passwd "$PI_USER" | cut -d: -f6)"
SSH_DIR="$HOME_DIR/.ssh"

KEY="$SSH_DIR/$KEY_NAME"
PUBKEY="$KEY.pub"

KNOWN_HOSTS="$SSH_DIR/known_hosts"
UNIT_DIR="/etc/systemd/system"

# ============================================================
# COMMON FUNCTIONS
# ============================================================

vps_ssh() {
    ssh -p "$VPS_PORT" \
        -o BatchMode=yes \
        -o ConnectTimeout=15 \
        -o StrictHostKeyChecking=yes \
        -o UserKnownHostsFile="$KNOWN_HOSTS" \
        -o GlobalKnownHostsFile=/dev/null \
        "$VPS_USER@$VPS_HOST" "$@"
}

check_vps() {
    vps_ssh true || die "Cannot authenticate to VPS using existing SSH key."
}

trust_vps_host() {
    if ssh-keygen -F "$VPS_HOST" -f "$KNOWN_HOSTS" >/dev/null 2>&1; then
        return
    fi

    log "VPS host key not found in $KNOWN_HOSTS"

    local scan answer
    scan="$(mktemp)"

    ssh-keyscan -T 15 -t ed25519 -p "$VPS_PORT" "$VPS_HOST" > "$scan" 2>/dev/null || true

    if [[ ! -s "$scan" ]]; then
        rm -f "$scan"
        die "Cannot fetch VPS host key."
    fi

    ssh-keygen -lf "$scan"
    read -r -p "Trust this host key? [y/N] " answer || answer=""

    if [[ "$answer" != [yY] ]]; then
        rm -f "$scan"
        die "VPS host key not trusted."
    fi

    grep -v '^#' "$scan" >> "$KNOWN_HOSTS"
    rm -f "$scan"
}

# ============================================================
# INSTALL
# ============================================================

install_mode() {

    log "Checking packages"

    if ! dpkg -s openssh-client openssh-server >/dev/null 2>&1; then

        sudo apt-get update

        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
            openssh-client openssh-server
    fi

    log "Enabling SSH server"

    sudo systemctl enable --now ssh

    install -d -m 700 "$SSH_DIR"

    log "Checking VPS host key"

    trust_vps_host

    log "Checking VPS authentication"

    check_vps

    # Generate dedicated key only if missing.
    if [[ ! -f "$KEY" && ! -f "$PUBKEY" ]]; then

        log "Generating tunnel key"

        ssh-keygen -q -t ed25519 -N "" \
            -C "pi5home reverse SSH" \
            -f "$KEY"

    elif [[ -f "$KEY" && ! -f "$PUBKEY" ]]; then

        ssh-keygen -y -f "$KEY" > "$PUBKEY"

    elif [[ ! -f "$KEY" || ! -f "$PUBKEY" ]]; then

        die "Incomplete tunnel key pair."

    else
        log "Existing tunnel key preserved"
    fi

    chmod 600 "$KEY"
    chmod 644 "$PUBKEY"

    read -r KEY_TYPE KEY_BLOB _ < "$PUBKEY"

    [[ "$KEY_TYPE" == "ssh-ed25519" && -n "$KEY_BLOB" ]] || die "Invalid key."

    # Install restricted key on VPS.
    log "Configuring VPS"

    vps_ssh "bash -s -- '$KEY_TYPE' '$KEY_BLOB' '$REMOTE_PORT'" <<'REMOTE'
set -euo pipefail

KEY_TYPE="$1"
KEY_BLOB="$2"
PORT="$3"

[[ -n "$KEY_BLOB" ]] || { echo "Empty public key."; exit 1; }

CONFIG="$(sshd -T -C user=root,host=localhost,addr=127.0.0.1)"

ALLOW="$(awk '$1=="allowtcpforwarding"{print $2}' <<< "$CONFIG" | tail -n1)"
GATEWAY="$(awk '$1=="gatewayports"{print $2}' <<< "$CONFIG" | tail -n1)"

case "$ALLOW" in
    yes|all|remote) ;;
    *) echo "AllowTcpForwarding must allow remote forwarding."; exit 1 ;;
esac

case "$GATEWAY" in
    no|clientspecified) ;;
    *) echo "GatewayPorts must be no or clientspecified."; exit 1 ;;
esac

# Keep dead tunnel sessions from holding the port after a network drop.
DROPIN="/etc/ssh/sshd_config.d/reverse-ssh-pi.conf"

install -d -m 755 /etc/ssh/sshd_config.d
printf '%s\n' "ClientAliveInterval 30" "ClientAliveCountMax 3" > "$DROPIN"

if ! sshd -t; then
    rm -f "$DROPIN"
    echo "sshd configuration is invalid."
    exit 1
fi

systemctl reload ssh

install -d -m 700 /root/.ssh

AUTH="/root/.ssh/authorized_keys"
touch "$AUTH"
chmod 600 "$AUTH"

# Replace only this project's key entry.
TMP="$(mktemp)"

rc=0
grep -Fv -- "$KEY_BLOB" "$AUTH" > "$TMP" || rc=$?

if [[ $rc -gt 1 ]]; then
    rm -f "$TMP"
    echo "Cannot read $AUTH."
    exit 1
fi

echo "restrict,port-forwarding,permitlisten=\"127.0.0.1:${PORT}\",command=\"/bin/false\" ${KEY_TYPE} ${KEY_BLOB} pi5home-reverse-ssh" >> "$TMP"

install -m 600 "$TMP" "$AUTH"
rm -f "$TMP"

echo "VPS configured."
REMOTE

    # Install systemd service.
    log "Creating systemd service"

    sudo tee "$UNIT_DIR/$SERVICE.service" >/dev/null <<EOF
[Unit]
Description=Reverse SSH tunnel to vdsn2
Wants=network-online.target
After=network-online.target
StartLimitIntervalSec=0

[Service]
Type=simple
User=$PI_USER
ExecStart=/usr/bin/ssh -N -T -i $KEY -p $VPS_PORT -R 127.0.0.1:$REMOTE_PORT:127.0.0.1:$PI_SSH_PORT -o BatchMode=yes -o IdentitiesOnly=yes -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o ConnectTimeout=15 -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$KNOWN_HOSTS -o GlobalKnownHostsFile=/dev/null $VPS_USER@$VPS_HOST
Restart=always
RestartSec=10
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF

    # Install delayed startup timer.
    log "Creating systemd timer"

    sudo tee "$UNIT_DIR/$TIMER" >/dev/null <<EOF
[Unit]
Description=Start reverse SSH after boot

[Timer]
OnBootSec=${BOOT_DELAY}s
AccuracySec=1s
Unit=${SERVICE}.service

[Install]
WantedBy=timers.target
EOF

    sudo systemctl daemon-reload

    sudo systemctl disable "$SERVICE.service" 2>/dev/null || true

    sudo systemctl enable --now "$TIMER"

    sudo systemctl restart "$SERVICE.service"

    log "Installation complete"
    echo "Tunnel startup delay: ${BOOT_DELAY} seconds"
}

# ============================================================
# TEST
# ============================================================

test_mode() {

    log "Testing installation"

    check_vps

    sudo systemctl is-active --quiet ssh \
        && echo "[OK] Pi SSH server" \
        || die "Pi SSH server is not running."

    [[ -f "$KEY" && -f "$PUBKEY" ]] \
        && echo "[OK] Tunnel key" \
        || die "Tunnel key missing."

    sudo systemctl is-enabled --quiet "$TIMER" \
        && echo "[OK] Boot timer enabled" \
        || die "Boot timer is not enabled."

    if sudo systemctl is-active --quiet "$SERVICE.service"; then
        echo "[OK] Tunnel service running"
    else
        echo "[WARN] Tunnel service not running (possibly waiting for boot timer)"
    fi

    if vps_ssh "ss -ltn | grep -q '127.0.0.1:${REMOTE_PORT}'"; then
        echo "[OK] VPS tunnel listener"
    else
        die "VPS tunnel listener not found."
    fi

    log "Basic tests passed"
}

# ============================================================
# UNINSTALL
# ============================================================

uninstall_mode() {

    log "Stopping systemd units"

    sudo systemctl disable --now "$TIMER" 2>/dev/null || true
    sudo systemctl disable --now "$SERVICE.service" 2>/dev/null || true

    sudo rm -f \
        "$UNIT_DIR/$SERVICE.service" \
        "$UNIT_DIR/$TIMER"

    sudo systemctl daemon-reload

    log "Removing dedicated VPS key"

    if [[ -f "$PUBKEY" ]]; then

        read -r KEY_TYPE KEY_BLOB _ < "$PUBKEY"

        [[ -n "$KEY_BLOB" ]] || die "Public key is empty."

        vps_ssh "bash -s -- '$KEY_BLOB'" <<'REMOTE'
set -euo pipefail

KEY_BLOB="$1"
AUTH="/root/.ssh/authorized_keys"
DROPIN="/etc/ssh/sshd_config.d/reverse-ssh-pi.conf"

if [[ -f "$AUTH" ]]; then
    TMP="$(mktemp)"

    rc=0
    grep -Fv -- "$KEY_BLOB" "$AUTH" > "$TMP" || rc=$?

    if [[ $rc -gt 1 ]]; then
        rm -f "$TMP"
        echo "Cannot read $AUTH."
        exit 1
    fi

    install -m 600 "$TMP" "$AUTH"
    rm -f "$TMP"
fi

if [[ -f "$DROPIN" ]]; then
    rm -f "$DROPIN"
    systemctl reload ssh
fi

echo "VPS key removed."
REMOTE

    else
        die "Public key missing. Cannot safely identify the VPS key."
    fi

    log "Removing local tunnel key"

    rm -f "$KEY" "$PUBKEY"

    log "Uninstallation complete"
}

# ============================================================
# MAIN
# ============================================================

case "$ACTION" in
    install)   install_mode ;;
    test)      test_mode ;;
    uninstall) uninstall_mode ;;
esac
