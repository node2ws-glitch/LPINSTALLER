#!/usr/bin/env bash
# Pterodactyl Panel 2.0 + Wings installer for Ubuntu 24.04 LTS.
# Fresh VPS only. Run as root: bash setup.sh

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

PANEL_VERSION="2.0.0"
PANEL_DIR="/var/www/pterodactyl"
DB_NAME="panel"
DB_USER="pterodactyl"
WINGS_DIR="/etc/pterodactyl"
LOG_FILE="/var/log/pterodactyl-setup.log"

exec > >(tee -a "$LOG_FILE") 2>&1

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
info() { echo -e "${BLUE}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[ OK ]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
die()  { echo -e "${RED}[FAIL]${NC} $*" >&2; exit 1; }
trap 'rc=$?; echo -e "${RED}[FAIL]${NC} Line $LINENO exited with status $rc. Log: '"$LOG_FILE" >&2; exit "$rc"' ERR

need_cmd() { command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"; }
ask() { local prompt="$1" var="$2" value; read -r -p "$prompt" value; printf -v "$var" '%s' "$value"; }
ask_secret() { local prompt="$1" var="$2" value; read -r -s -p "$prompt" value; echo; printf -v "$var" '%s' "$value"; }

valid_domain() {
  [[ "$1" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$ ]]
}
valid_email() { [[ "$1" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; }
valid_username() { [[ "$1" =~ ^[A-Za-z0-9_]{3,32}$ ]]; }

[[ $EUID -eq 0 ]] || die "Run this script as root: sudo bash setup.sh"
[[ -r /etc/os-release ]] || die "Cannot identify operating system."
. /etc/os-release
[[ "${ID:-}" == "ubuntu" && "${VERSION_ID:-}" == "24.04" ]] || die "This installer supports Ubuntu 24.04 LTS only."
[[ "$(systemd-detect-virt 2>/dev/null || true)" != "lxc" ]] || warn "LXC detected. Docker/Wings may not work unless nesting is enabled."
[[ "$(systemd-detect-virt 2>/dev/null || true)" != "openvz" ]] || die "OpenVZ is not supported for Wings. Use KVM or a Docker-capable host."

clear || true
echo "=============================================================="
echo "       PTERODACTYL PANEL 2.0 + WINGS INSTALLER"
echo "       Ubuntu 24.04 | NGINX | MariaDB | Redis | Docker"
echo "=============================================================="
echo
warn "Fresh VPS only. This script installs system packages and writes /var/www/pterodactyl."
warn "Back up any existing websites/databases before proceeding."
echo

if [[ -e "$PANEL_DIR/.env" ]]; then
  die "An existing Panel installation was detected at $PANEL_DIR. Refusing to overwrite it."
fi

ask "Panel domain (example: panel.example.com): " PANEL_DOMAIN
valid_domain "$PANEL_DOMAIN" || die "Invalid domain name."
PANEL_URL="https://${PANEL_DOMAIN}"
NODE_DOMAIN="node.${PANEL_DOMAIN}"

ask "Admin username: " ADMIN_USERNAME
valid_username "$ADMIN_USERNAME" || die "Username must be 3-32 characters (letters, numbers, underscore)."
ask "Admin first name: " ADMIN_FIRST
[[ -n "$ADMIN_FIRST" ]] || die "First name is required."
ask "Admin middle name (leave blank if none): " ADMIN_MIDDLE
ask "Admin surname: " ADMIN_LAST
[[ -n "$ADMIN_LAST" ]] || die "Surname is required."
ask "Admin email: " ADMIN_EMAIL
valid_email "$ADMIN_EMAIL" || die "Invalid email address."
echo
warn "The admin password will be shown on screen and saved in the root-only setup log."
ask "Admin password (minimum 12 characters): " ADMIN_PASSWORD
[[ ${#ADMIN_PASSWORD} -ge 12 ]] || die "Use a password of at least 12 characters."
[[ "$ADMIN_PASSWORD" =~ [A-Z] && "$ADMIN_PASSWORD" =~ [a-z] && "$ADMIN_PASSWORD" =~ [0-9] ]] || die "Password must include uppercase, lowercase, and a number."

echo
echo "Blueprint compatibility:"
echo "  Blueprint currently supports Pterodactyl v1.x only."
echo "  This installer targets Pterodactyl 2.0 stable."
echo "  Installing Blueprint into Panel 2.0 can break the installation."
read -r -p "Install Blueprint anyway? (y/N): " BLUEPRINT_CHOICE
case "${BLUEPRINT_CHOICE,,}" in
  y|yes)
    die "Blueprint is not compatible with this Panel 2.0 install. Re-run and choose N. If Blueprint is mandatory, use a separate legacy Panel 1.x installer."
    ;;
  ""|n|no) info "Skipping Blueprint; installing the native Midnight theme for Panel 2.0." ;;
  *) die "Please answer y or n." ;;
esac

echo
read -r -p "Continue with Panel + Wings installation? (y/N): " CONFIRM
[[ "${CONFIRM,,}" == "y" || "${CONFIRM,,}" == "yes" ]] || die "Cancelled by user."

echo
info "Checking DNS for $PANEL_DOMAIN and $NODE_DOMAIN ..."
SERVER_IP="$(curl -4fsS --max-time 10 https://api.ipify.org || true)"
[[ -n "$SERVER_IP" ]] || die "Could not determine this VPS public IPv4 address."
PANEL_IP="$(getent ahostsv4 "$PANEL_DOMAIN" | awk 'NR==1{print $1}' || true)"
NODE_IP="$(getent ahostsv4 "$NODE_DOMAIN" | awk 'NR==1{print $1}' || true)"
[[ "$PANEL_IP" == "$SERVER_IP" ]] || die "$PANEL_DOMAIN does not resolve to this VPS ($SERVER_IP). Point its A record here and rerun."
[[ "$NODE_IP" == "$SERVER_IP" ]] || die "$NODE_DOMAIN does not resolve to this VPS ($SERVER_IP). Create its A record and rerun."

info "Installing packages ..."
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y upgrade
apt-get install -y \
  ca-certificates curl wget gnupg lsb-release apt-transport-https \
  nginx mariadb-server redis-server \
  php8.3 php8.3-cli php8.3-common php8.3-gd php8.3-mysql php8.3-mbstring \
  php8.3-bcmath php8.3-xml php8.3-fpm php8.3-curl php8.3-zip php8.3-intl \
  tar unzip git cron certbot python3-certbot-nginx ufw jq openssl

systemctl enable --now nginx mariadb redis-server php8.3-fpm cron

if ! command -v composer >/dev/null 2>&1; then
  info "Installing Composer 2 ..."
  EXPECTED_CHECKSUM="$(curl -fsSL https://composer.github.io/installer.sig)"
  php -r "copy('https://getcomposer.org/installer', 'composer-setup.php');"
  ACTUAL_CHECKSUM="$(php -r "echo hash_file('sha384', 'composer-setup.php');")"
  [[ "$EXPECTED_CHECKSUM" == "$ACTUAL_CHECKSUM" ]] || { rm -f composer-setup.php; die "Composer installer checksum verification failed."; }
  php composer-setup.php --install-dir=/usr/local/bin --filename=composer
  rm -f composer-setup.php
fi
composer --version

DB_PASSWORD="$(openssl rand -hex 24)"
info "Creating MariaDB database and restricted local user ..."
mariadb <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASSWORD}';
ALTER USER '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL

info "Downloading Pterodactyl Panel ${PANEL_VERSION} ..."
install -d -o www-data -g www-data "$PANEL_DIR"
cd "$PANEL_DIR"
curl -fL --retry 3 -o panel.tar.gz "https://github.com/pterodactyl/panel/releases/download/v${PANEL_VERSION}/panel.tar.gz"
tar -xzf panel.tar.gz
rm -f panel.tar.gz
cp .env.example .env
chown -R www-data:www-data "$PANEL_DIR"
chmod -R 755 storage bootstrap/cache

info "Installing PHP dependencies ..."
COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --optimize-autoloader --no-interaction

APP_KEY="$(php artisan key:generate --show)"
cat > .env <<EOF
APP_ENV=production
APP_DEBUG=false
APP_KEY=${APP_KEY}
APP_THEME=default
APP_URL=${PANEL_URL}
APP_TIMEZONE=UTC
APP_LOCALE=en
APP_ENVIRONMENT_ONLY=false
LOG_CHANNEL=stack
LOG_LEVEL=info
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=${DB_NAME}
DB_USERNAME=${DB_USER}
DB_PASSWORD=${DB_PASSWORD}
CACHE_STORE=redis
CACHE_DRIVER=redis
SESSION_DRIVER=redis
QUEUE_CONNECTION=redis
REDIS_HOST=127.0.0.1
REDIS_PASSWORD=null
REDIS_PORT=6379
HASHIDS_SALT=
HASHIDS_LENGTH=8
EOF
chown www-data:www-data .env
chmod 640 .env

info "Running database migrations and seeders ..."
php artisan config:clear
php artisan migrate --seed --force

ADMIN_FULL_FIRST="$ADMIN_FIRST"
[[ -n "$ADMIN_MIDDLE" ]] && ADMIN_FULL_FIRST="$ADMIN_FIRST $ADMIN_MIDDLE"
info "Creating administrator account ..."
php artisan p:user:make \
  --email="$ADMIN_EMAIL" \
  --username="$ADMIN_USERNAME" \
  --name-first="$ADMIN_FULL_FIRST" \
  --name-last="$ADMIN_LAST" \
  --password="$ADMIN_PASSWORD" \
  --admin=1

info "Installing Midnight theme (native Panel 2 theme system) ..."
install -d -o www-data -g www-data "$PANEL_DIR/themes/midnight"
cat > "$PANEL_DIR/themes/midnight/theme.json" <<'EOF'
{
  "id": "midnight",
  "name": "Midnight Blue",
  "version": "1.0.0"
}
EOF
cat > "$PANEL_DIR/themes/midnight/tokens.css" <<'EOF'
.dark {
  --background: oklch(0.16 0.025 255);
  --card: oklch(0.205 0.03 255);
  --popover: oklch(0.19 0.03 255);
  --primary: oklch(0.69 0.16 245);
  --primary-foreground: oklch(0.12 0.02 255);
  --accent: oklch(0.29 0.055 250);
  --accent-foreground: oklch(0.94 0.015 245);
  --muted: oklch(0.25 0.025 255);
  --muted-foreground: oklch(0.70 0.025 250);
  --border: oklch(0.33 0.035 255);
  --input: oklch(0.27 0.03 255);
  --ring: oklch(0.69 0.16 245);
  --radius: 0.8rem;
}
EOF
chown -R www-data:www-data "$PANEL_DIR/themes"
chmod 644 "$PANEL_DIR/themes/midnight/"*
# Theme is installed in the Panel's native themes directory; choose it in the Panel theme selector if exposed by this build.

info "Configuring NGINX for the Panel ..."
cat > /etc/nginx/sites-available/pterodactyl.conf <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${PANEL_DOMAIN};
    root ${PANEL_DIR}/public;
    index index.php;
    client_max_body_size 100m;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \\.php$ {
        fastcgi_split_path_info ^(.+\\.php)(/.+)$;
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
    }

    location ~ /\\. {
        deny all;
    }
}
EOF
ln -sfn /etc/nginx/sites-available/pterodactyl.conf /etc/nginx/sites-enabled/pterodactyl.conf
rm -f /etc/nginx/sites-enabled/default

# Temporary HTTP vhost for the Wings hostname, used only for ACME webroot validation.
cat > /etc/nginx/sites-available/pterodactyl-node-acme.conf <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${NODE_DOMAIN};
    root /var/www/html;
    location ^~ /.well-known/acme-challenge/ { try_files \$uri =404; }
    location / { return 404; }
}
EOF
ln -sfn /etc/nginx/sites-available/pterodactyl-node-acme.conf /etc/nginx/sites-enabled/pterodactyl-node-acme.conf
nginx -t
systemctl reload nginx

info "Requesting Let's Encrypt certificates ..."
certbot --nginx --non-interactive --agree-tos --register-unsafely-without-email -d "$PANEL_DOMAIN" --redirect
certbot certonly --webroot -w /var/www/html --non-interactive --agree-tos --register-unsafely-without-email -d "$NODE_DOMAIN"

info "Installing Panel scheduler and queue worker ..."
cat > /etc/systemd/system/pteroq.service <<EOF
[Unit]
Description=Pterodactyl Queue Worker
After=redis-server.service
Wants=redis-server.service

[Service]
User=www-data
Group=www-data
Restart=always
ExecStart=/usr/bin/php ${PANEL_DIR}/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
cat > /etc/cron.d/pterodactyl <<EOF
* * * * * www-data /usr/bin/php ${PANEL_DIR}/artisan schedule:run >> /dev/null 2>&1
EOF
chmod 644 /etc/cron.d/pterodactyl
systemctl daemon-reload
systemctl enable --now pteroq

info "Installing Docker Engine ..."
if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sh
fi
systemctl enable --now docker
docker info >/dev/null

info "Installing latest Wings binary ..."
ARCH="$(dpkg --print-architecture)"
case "$ARCH" in
  amd64) WINGS_ARCH="amd64" ;;
  arm64) WINGS_ARCH="arm64" ;;
  *) die "Unsupported CPU architecture for Wings: $ARCH" ;;
esac
install -d -m 755 "$WINGS_DIR"
curl -fL --retry 3 -o /usr/local/bin/wings "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_${WINGS_ARCH}"
chmod 755 /usr/local/bin/wings
/usr/local/bin/wings version || true

# Configure Wings only after the user has created the node and generated its token in the Panel.
cat > /etc/systemd/system/wings.service <<'EOF'
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
ExecStart=/usr/local/bin/wings
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable wings

info "Configuring firewall ..."
ufw allow OpenSSH
# Preserve a non-standard SSH port if one is configured.
SSH_PORT="$(sshd -T 2>/dev/null | awk '$1=="port"{print $2; exit}' || true)"
if [[ -n "$SSH_PORT" ]]; then ufw allow "${SSH_PORT}/tcp"; fi
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 8080/tcp
ufw allow 2022/tcp
ufw --force enable

info "Applying final permissions and checking services ..."
chown -R www-data:www-data "$PANEL_DIR"
chmod 640 "$PANEL_DIR/.env"
systemctl restart php8.3-fpm nginx mariadb redis-server pteroq docker
systemctl is-active --quiet nginx || die "Nginx is not active."
systemctl is-active --quiet mariadb || die "MariaDB is not active."
systemctl is-active --quiet redis-server || die "Redis is not active."
systemctl is-active --quiet docker || die "Docker is not active."
systemctl is-active --quiet pteroq || die "Panel queue worker is not active."
curl -kfsS --max-time 15 "$PANEL_URL" >/dev/null || warn "Panel HTTPS probe did not return success; inspect Nginx/Certbot logs."

# Save credentials separately with root-only permissions.
install -d -m 700 /root/pterodactyl-credentials
cat > /root/pterodactyl-credentials/panel.txt <<EOF
Panel URL: ${PANEL_URL}
Admin username: ${ADMIN_USERNAME}
Admin email: ${ADMIN_EMAIL}
Admin password: ${ADMIN_PASSWORD}
Database: ${DB_NAME}
Database user: ${DB_USER}
Database password: ${DB_PASSWORD}
Panel APP_KEY: ${APP_KEY}
Wings hostname: ${NODE_DOMAIN}
Wings certificate: /etc/letsencrypt/live/${NODE_DOMAIN}/fullchain.pem
Wings private key: /etc/letsencrypt/live/${NODE_DOMAIN}/privkey.pem
EOF
chmod 600 /root/pterodactyl-credentials/panel.txt

echo
echo "=============================================================="
ok "PTERODACTYL PANEL INSTALLATION COMPLETE"
echo "=============================================================="
echo "Panel URL:       ${PANEL_URL}"
echo "Admin username:  ${ADMIN_USERNAME}"
echo "Admin email:     ${ADMIN_EMAIL}"
echo "Admin password:  ${ADMIN_PASSWORD}"
echo "Wings hostname:  ${NODE_DOMAIN}"
echo
echo "Credentials saved to /root/pterodactyl-credentials/panel.txt (root only)."
echo
echo "NEXT: FINISH WINGS NODE CONNECTION"
echo "1. Sign in to ${PANEL_URL}."
echo "2. Admin -> Nodes -> Create New."
echo "3. Node FQDN: ${NODE_DOMAIN}"
echo "4. Communicate over SSL: YES"
echo "5. Behind proxy: NO"
echo "6. Daemon port: 8080"
echo "7. SFTP port: 2022"
echo "8. Save the node. Open its Configuration tab -> Auto-Deploy -> Generate Token."
echo "9. Run the generated wings configure command on this VPS, for example:"
echo "   cd /etc/pterodactyl && wings configure --panel-url ${PANEL_URL} --token ptla_REPLACE_ME --node NODE_ID"
echo "10. Then run: systemctl enable --now wings"
echo "11. Check: systemctl status wings --no-pager"
echo
echo "Create allocations on the node using this VPS public IP and the game ports you intend to expose."
echo "Add those game ports to your provider firewall and UFW before creating servers."
echo "=============================================================="
