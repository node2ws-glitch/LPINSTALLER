#!/usr/bin/env bash
# Pterodactyl Panel 2.x + Wings installer for a fresh Ubuntu 24.04 VPS.
# Run: sudo bash petro.sh
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

PANEL_DIR=/var/www/pterodactyl
WINGS_DIR=/etc/pterodactyl
LOG_DIR=/var/log/pterodactyl-installer
LOG_FILE="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"
CREDENTIALS=/root/pterodactyl-credentials.txt
DB_NAME=panel
DB_USER=pterodactyl
WORK=$(mktemp -d)
mkdir -p "$LOG_DIR"
chmod 700 "$LOG_DIR"
# Log installer output, but never put admin/database passwords in the log.
exec > >(tee -a "$LOG_FILE") 2>&1
RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; BLUE=$'\033[0;34m'; YELLOW=$'\033[1;33m'; NC=$'\033[0m'
info(){ printf '%s[INFO]%s %s\n' "$BLUE" "$NC" "$*"; }
ok(){ printf '%s[ OK ]%s %s\n' "$GREEN" "$NC" "$*"; }
warn(){ printf '%s[WARN]%s %s\n' "$YELLOW" "$NC" "$*"; }
die(){ printf '%s[FAIL]%s %s\n' "$RED" "$NC" "$*" >&2; exit 1; }
on_error(){ local rc=$? line=${BASH_LINENO[0]:-unknown}; printf '%s[FAIL]%s command failed near line %s (exit %s). Log: %s\n' "$RED" "$NC" "$line" "$rc" "$LOG_FILE" >&2; exit "$rc"; }
trap on_error ERR
cleanup(){ rm -rf "$WORK"; }
trap cleanup EXIT

valid_domain(){ [[ "$1" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$ ]]; }
valid_email(){ [[ "$1" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; }
need_root(){ [[ $EUID -eq 0 ]] || die 'Run as root: sudo bash petro.sh'; }

clear 2>/dev/null || true
printf '%s\n' '==============================================================' '          PTERODACTYL PANEL + WINGS INSTALLER' '       Ubuntu 24.04 | Midnight theme | Docker' '                    MADE BY DEVARU' '=============================================================='
need_root
for frame in '|' '/' '-' '\\'; do printf '\r%sPreparing installer ... %s' "$frame"; sleep 0.12; done; printf '\r\033[K'
[[ -r /etc/os-release ]] || die 'Cannot detect operating system.'
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_ID" == 24.04 ]] || die 'This script supports Ubuntu 24.04 LTS only.'
[[ ! -e "$PANEL_DIR/.env" ]] || die "Existing Panel found at $PANEL_DIR; refusing to overwrite it."
[[ "$(systemd-detect-virt 2>/dev/null || true)" != openvz ]] || die 'OpenVZ is unsupported for Wings. Use KVM or a Docker-capable VPS.'

read -r -p 'Panel domain (e.g. panel.example.com): ' PANEL_DOMAIN
valid_domain "$PANEL_DOMAIN" || die 'Invalid Panel domain.'
read -r -p "Node domain [node.$PANEL_DOMAIN]: " NODE_DOMAIN
NODE_DOMAIN=${NODE_DOMAIN:-node.$PANEL_DOMAIN}
valid_domain "$NODE_DOMAIN" || die 'Invalid node domain.'
read -r -p 'LetsEncrypt email: ' LE_EMAIL
valid_email "$LE_EMAIL" || die 'Invalid email.'
PANEL_URL="https://$PANEL_DOMAIN"
read -r -p 'Continue on this fresh VPS? Type INSTALL: ' CONFIRM
[[ "$CONFIRM" == INSTALL ]] || die 'Cancelled.'

info 'Checking DNS records ...'
PUBLIC_IP=$(curl -4fsS --max-time 10 https://api.ipify.org || true)
[[ -n "$PUBLIC_IP" ]] || warn 'Could not determine public IPv4; verify DNS manually.'
for d in "$PANEL_DOMAIN" "$NODE_DOMAIN"; do
  RESOLVED=$(getent ahostsv4 "$d" | awk 'NR==1{print $1}')
  [[ -n "$RESOLVED" ]] || die "$d does not resolve to IPv4. Create its A record first."
  [[ -z "$PUBLIC_IP" || "$RESOLVED" == "$PUBLIC_IP" ]] || die "$d resolves to $RESOLVED, but this VPS is $PUBLIC_IP. Fix DNS first."
done

info 'Installing system packages ...'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl wget gnupg lsb-release apt-transport-https \
  nginx mariadb-server redis-server \
  php8.3 php8.3-cli php8.3-common php8.3-gd php8.3-mysql php8.3-mbstring \
  php8.3-bcmath php8.3-xml php8.3-fpm php8.3-curl php8.3-zip php8.3-intl \
  php8.3-sqlite3 php8.3-readline tar unzip git cron certbot python3-certbot-nginx \
  ufw jq openssl socat expect sysstat
systemctl enable --now nginx mariadb redis-server php8.3-fpm cron

info 'Installing Composer ...'
EXPECTED=$(curl -fsSL https://composer.github.io/installer.sig)
curl -fsSL https://getcomposer.org/installer -o "$WORK/composer-setup.php"
ACTUAL=$(php -r "echo hash_file('sha384', '$WORK/composer-setup.php');")
[[ "$EXPECTED" == "$ACTUAL" ]] || die 'Composer installer checksum mismatch.'
php "$WORK/composer-setup.php" --install-dir=/usr/local/bin --filename=composer
rm -f "$WORK/composer-setup.php"

info 'Creating MariaDB database and restricted user ...'
DB_PASSWORD=$(openssl rand -hex 24)
mariadb <<SQL
CREATE DATABASE IF NOT EXISTS ${DB_NAME};
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASSWORD}';
ALTER USER '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL

info 'Resolving latest stable Pterodactyl 2.x release ...'
PANEL_TAG=$(curl -fsSL https://api.github.com/repos/pterodactyl/panel/releases | jq -r '[.[] | select(.draft == false and .prerelease == false) | select(.tag_name | test("^v?2\\."))][0].tag_name // empty')
[[ -n "$PANEL_TAG" ]] || die 'Could not find a stable Pterodactyl 2.x release.'
PANEL_VERSION=${PANEL_TAG#v}
info "Installing Panel $PANEL_TAG ..."
mkdir -p "$PANEL_DIR"
curl -fL --retry 3 "https://github.com/pterodactyl/panel/releases/download/${PANEL_TAG}/panel.tar.gz" -o "$WORK/panel.tar.gz"
tar -xzf "$WORK/panel.tar.gz" -C "$PANEL_DIR"
cd "$PANEL_DIR"
cp .env.example .env
composer install --no-dev --optimize-autoloader --no-interaction
php artisan key:generate --force

# Configure environment non-interactively; escape values for dotenv.
export PANEL_URL DB_NAME DB_USER DB_PASSWORD
php -r '
$f=".env"; $s=file_get_contents($f);
$values=["APP_URL"=>getenv("PANEL_URL"),"DB_HOST"=>"127.0.0.1","DB_PORT"=>"3306","DB_DATABASE"=>getenv("DB_NAME"),"DB_USERNAME"=>getenv("DB_USER"),"DB_PASSWORD"=>getenv("DB_PASSWORD"),"CACHE_DRIVER"=>"redis","CACHE_STORE"=>"redis","SESSION_DRIVER"=>"redis","QUEUE_CONNECTION"=>"redis","REDIS_HOST"=>"127.0.0.1"];
foreach($values as $k=>$v){$v=str_replace(["\\","\"","\n","\r"],["\\\\","\\\"","",""],(string)$v);$line=$k."=\"".$v."\"";if(preg_match("/^".preg_quote($k,"/")."=.*/m",$s))$s=preg_replace("/^".preg_quote($k,"/")."=.*/m",$line,$s);else $s.="\n".$line;}
file_put_contents($f,$s);
'
php artisan migrate --seed --force

info 'Creating the Panel administrator. Enter the requested details at the prompts.'
warn 'The administrator password is entered interactively and is not written to the installer log.'
php artisan p:user:make

chown -R www-data:www-data "$PANEL_DIR"
chmod 640 "$PANEL_DIR/.env"

info 'Configuring Nginx and obtaining Panel TLS certificate ...'
cat > /etc/nginx/sites-available/pterodactyl.conf <<NGINX
server {
    listen 80;
    server_name ${PANEL_DOMAIN};
    root ${PANEL_DIR}/public;
    index index.php;
    charset utf-8;
    client_max_body_size 100m;
    location / { try_files \$uri \$uri/ /index.php?\$query_string; }
    location ~ \.php$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param PHP_VALUE "upload_max_filesize=100M \\n post_max_size=100M";
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
    }
    location ~ /\. { deny all; }
}
server {
    listen 80;
    server_name ${NODE_DOMAIN};
    location /.well-known/acme-challenge/ { root /var/www/html; }
    location / { return 404; }
}
NGINX
ln -sfn /etc/nginx/sites-available/pterodactyl.conf /etc/nginx/sites-enabled/pterodactyl.conf
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx
certbot --nginx --non-interactive --agree-tos -m "$LE_EMAIL" -d "$PANEL_DOMAIN" --redirect
certbot --nginx --non-interactive --agree-tos -m "$LE_EMAIL" -d "$NODE_DOMAIN" --redirect
systemctl enable --now certbot.timer
certbot renew --dry-run

info 'Installing Docker Engine ...'
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
. /etc/os-release
printf 'Types: deb\nURIs: https://download.docker.com/linux/ubuntu\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/docker.asc\n' "$VERSION_CODENAME" "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/docker.sources
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

info 'Installing Wings binary ...'
ARCH=$(dpkg --print-architecture)
case "$ARCH" in amd64) WINGS_ARCH=amd64 ;; arm64) WINGS_ARCH=arm64 ;; *) die "Unsupported Wings architecture: $ARCH" ;; esac
install -d -m 755 "$WINGS_DIR"
curl -fL --retry 3 "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_${WINGS_ARCH}" -o /usr/local/bin/wings
chmod 755 /usr/local/bin/wings
/usr/local/bin/wings version || true
cat > /etc/systemd/system/wings.service <<'UNIT'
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
UNIT
systemctl daemon-reload
# Enable for boot, but do not start until the Panel node configuration exists.
systemctl enable wings

info 'Installing Theme Studio (free MIT extension) ...'
THEME_REPO=Rustix-Development/pterodactyl-themes
THEME_URL=$(curl -fsSL "https://api.github.com/repos/${THEME_REPO}/releases/latest" | jq -r '[.assets[]? | select(.name | endswith(".pteroext"))][0].browser_download_url // empty')
if [[ -n "$THEME_URL" ]]; then
  curl -fL --retry 3 "$THEME_URL" -o "$WORK/theme-studio.pteroext"
  if php artisan p:extension:install "$WORK/theme-studio.pteroext" --enable; then
    php artisan p:theme:activate themes || warn 'Theme Studio installed; activate the Themes theme in the Panel if needed.'
    ok 'Theme Studio installed. Select Midnight in its theme settings.'
  else
    warn 'Theme Studio install failed; see installer log. Panel remains installed.'
  fi
else
  warn 'No .pteroext release asset found for Theme Studio; skipped rather than using an unverified package.'
fi

info 'Installing official Pterodactyl admin utility extensions ...'
OFFICIAL_EXT_API=https://api.github.com/repos/pterodactyl/extensions/releases/latest
for ext in announcements custom-buttons; do
  EXT_URL=$(curl -fsSL "$OFFICIAL_EXT_API" | jq -r --arg name "${ext}.zip" '[.assets[]? | select(.name == $name)][0].browser_download_url // empty')
  if [[ -n "$EXT_URL" ]]; then
    curl -fL --retry 3 "$EXT_URL" -o "$WORK/${ext}.zip"
    php artisan p:extension:install "$WORK/${ext}.zip" --enable || warn "Official extension ${ext} failed to install."
  else
    warn "No release asset found for ${ext}; skipped."
  fi
done

info 'Installing compatible off-site backup extension if a release package is available ...'
BACKUP_REPO=CCBlueX/Pterodactyl-Extension-Offsite-Backups
BACKUP_URL=$(curl -fsSL "https://api.github.com/repos/${BACKUP_REPO}/releases/latest" | jq -r '[.assets[]? | select(.name | endswith(".pteroext"))][0].browser_download_url // empty' || true)
if [[ -n "$BACKUP_URL" ]]; then
  curl -fL --retry 3 "$BACKUP_URL" -o "$WORK/offsite-backups.pteroext"
  php artisan p:extension:install "$WORK/offsite-backups.pteroext" --enable || warn 'Off-site backup extension did not install; native backup features remain available.'
  warn 'Configure S3/SFTP credentials and backup policies in the extension UI before relying on off-site backups.'
else
  warn 'No compatible .pteroext release asset found for off-site backups; skipped.'
fi

info 'Setting up native Panel services and scheduler ...'
cat > /etc/systemd/system/pteroq.service <<'UNIT'
[Unit]
Description=Pterodactyl Queue Worker
After=redis-server.service
[Service]
User=www-data
Group=www-data
Restart=always
ExecStart=/usr/bin/php /var/www/pterodactyl/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now pteroq
( crontab -u www-data -l 2>/dev/null | grep -v 'schedule:run' || true; echo '* * * * * php /var/www/pterodactyl/artisan schedule:run >> /dev/null 2>&1' ) | crontab -u www-data -

info 'Setting up local database backups and retention cleanup ...'
install -d -m 700 /var/backups/pterodactyl
cat > /root/.my.cnf <<MYCNF
[client]
user=${DB_USER}
password=${DB_PASSWORD}
host=127.0.0.1
MYCNF
chmod 600 /root/.my.cnf
cat > /usr/local/sbin/pterodactyl-db-backup <<'BACKUP'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
DEST=/var/backups/pterodactyl
mkdir -p "$DEST"
mariadb-dump --defaults-extra-file=/root/.my.cnf --single-transaction --quick panel | gzip -9 > "$DEST/panel-$(date +%F-%H%M%S).sql.gz"
find "$DEST" -type f -name 'panel-*.sql.gz' -mtime +14 -delete
BACKUP
chmod 700 /usr/local/sbin/pterodactyl-db-backup
cat > /etc/cron.d/pterodactyl-db-backup <<'CRON'
17 3 * * * root /usr/local/sbin/pterodactyl-db-backup
CRON
chmod 644 /etc/cron.d/pterodactyl-db-backup

info 'Adding service health check and automatic recovery timer ...'
cat > /usr/local/sbin/pterodactyl-healthcheck <<'HEALTH'
#!/usr/bin/env bash
set -u
for svc in nginx mariadb redis-server php8.3-fpm pteroq docker; do
  if ! systemctl is-active --quiet "$svc"; then
    logger -t pterodactyl-healthcheck "${svc} inactive; attempting restart"
    systemctl restart "$svc" || logger -t pterodactyl-healthcheck "restart failed: ${svc}"
  fi
done
if [[ -f /etc/pterodactyl/config.yml ]] && ! systemctl is-active --quiet wings; then
  logger -t pterodactyl-healthcheck 'Wings inactive; attempting restart'
  systemctl restart wings || logger -t pterodactyl-healthcheck 'Wings restart failed'
fi
HEALTH
chmod 700 /usr/local/sbin/pterodactyl-healthcheck
cat > /etc/systemd/system/pterodactyl-healthcheck.service <<'UNIT'
[Unit]
Description=Pterodactyl service health check
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/pterodactyl-healthcheck
UNIT
cat > /etc/systemd/system/pterodactyl-healthcheck.timer <<'UNIT'
[Unit]
Description=Run Pterodactyl health check every five minutes
[Timer]
OnBootSec=3min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now pterodactyl-healthcheck.timer

info 'Configuring firewall ...'
SSH_PORT=$(sshd -T 2>/dev/null | awk '$1=="port"{print $2; exit}' || true)
ufw allow OpenSSH
[[ -z "$SSH_PORT" ]] || ufw allow "${SSH_PORT}/tcp"
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 8080/tcp
ufw allow 2022/tcp
ufw --force enable

info 'Final service checks ...'
chown -R www-data:www-data "$PANEL_DIR"
chmod 640 "$PANEL_DIR/.env"
systemctl restart php8.3-fpm nginx mariadb redis-server pteroq docker
for svc in nginx mariadb redis-server php8.3-fpm pteroq docker; do systemctl is-active --quiet "$svc" || die "$svc is not active."; done
curl -fsS --max-time 20 "$PANEL_URL" >/dev/null || warn 'Panel HTTPS probe failed; check certbot and Nginx logs.'

cat > "$CREDENTIALS" <<CREDS
Panel URL: $PANEL_URL
Panel version: $PANEL_VERSION
Node FQDN: $NODE_DOMAIN
Database name: $DB_NAME
Database user: $DB_USER
Database password: $DB_PASSWORD
Installer log: $LOG_FILE
CREDS
chmod 600 "$CREDENTIALS"

printf '\n%s\n' '==============================================================' 'PANEL INSTALLATION FINISHED' '=============================================================='
ok "Panel: $PANEL_URL"
ok "Node hostname: $NODE_DOMAIN"
ok "Credentials file: $CREDENTIALS (root only)"
ok "Installer log: $LOG_FILE"
warn 'Native Panel features include Egg import/catalog, server schedules, server databases, and backup management.'
warn 'Off-site backups require S3/SFTP destination configuration. Local DB backups run nightly.'
warn 'No Discord event-notification extension was installed because a trusted free Panel 2 compatible package was not verified.'
warn 'Theme Studio is installed when its official .pteroext release asset is available. Choose Midnight in Theme Studio settings.'
echo
printf '%s\n' 'NEXT: CREATE THE NODE IN THE PANEL'
printf '1. Open %s and sign in with the administrator account you created.\n' "$PANEL_URL"
printf '2. Admin -> Nodes -> Create New. FQDN: %s; SSL: yes; daemon port: 8080; SFTP: 2022.\n' "$NODE_DOMAIN"
echo '3. Save the node, open Configuration, and generate an Auto-Deploy token.'
printf '4. On this VPS run: wings configure --panel-url %s --token YOUR_TOKEN --node YOUR_NODE_ID\n' "$PANEL_URL"
echo '5. Then run: systemctl enable --now wings'
echo '6. Verify: systemctl status wings --no-pager'
echo '7. A separate LetsEncrypt certificate has been requested for the node hostname.'
echo '8. Add your game allocation ports to UFW and your VPS provider firewall.'
echo '=============================================================='
