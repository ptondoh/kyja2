#!/usr/bin/env bash
# KYJA BEAUTÉ : étape 2 sur RHEL 9 — installer ou METTRE À JOUR le site « type production » (avec sudo).
#
# Usage, depuis la copie du dépôt (celle où vous développez) :
#     sudo bash deploy/02-deployer.sh [nom-ou-adresse-du-site]
# Exemple : sudo bash deploy/02-deployer.sh 192.168.122.50
#
# Ce qui est déployé : le dernier COMMIT de la branche courante (les modifications non commitées ne partent pas).
# Disposition sur le serveur :
#     /opt/kyja/app     le code (remplacé à chaque déploiement)
#     /opt/kyja/venv    l'environnement Python
#     /opt/kyja/data    photos, médias, brouillons (conservés entre deux déploiements)
#     /etc/kyja/kyja.env  la configuration (créée au premier passage, jamais écrasée ensuite)
# Le script peut être relancé : il met à jour le code, les dépendances et la base, puis redémarre les services.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Lancez ce script avec sudo."; exit 1; }
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -d "$SRC/.git" ] || { echo "Ce script doit être lancé depuis un clone git du projet."; exit 1; }
[ -f /etc/kyja/secrets.env ] || { echo "Lancez d'abord l'étape 1 : sudo bash deploy/01-systeme-rhel9.sh"; exit 1; }
# shellcheck disable=SC1091
. /etc/kyja/secrets.env
REDIS_SVC="${REDIS_SVC:-redis}"
PY="$(command -v python3.12 || command -v python3)"

SITE="${1:-$(hostname -I | awk '{print $1}')}"
APP=/opt/kyja/app
VENV=/opt/kyja/venv
ENVFILE=/etc/kyja/kyja.env
cd /tmp

echo "== 1/7  Code (dernier commit de $(git -C "$SRC" rev-parse --abbrev-ref HEAD) : $(git -C "$SRC" rev-parse --short HEAD))"
if [ -n "$(git -C "$SRC" status --porcelain --untracked-files=no)" ]; then
  echo "   ATTENTION : des modifications ne sont pas commitées, elles ne sont pas déployées."
fi
NEW=/opt/kyja/app.new
rm -rf "$NEW" && mkdir -p "$NEW"
git -C "$SRC" archive HEAD | tar -x -C "$NEW"
rm -rf /opt/kyja/app.old
[ -d "$APP" ] && mv "$APP" /opt/kyja/app.old
mv "$NEW" "$APP"
chown -R kyja:kyja "$APP"
rm -rf /opt/kyja/app.old

echo "== 2/7  Environnement Python"
if [ ! -x "$VENV/bin/python" ]; then
  runuser -u kyja -- "$PY" -m venv "$VENV"
fi
runuser -u kyja -- "$VENV/bin/python" -m pip install --quiet --upgrade pip
# On installe les dépendances listées dans pyproject.toml (+ ffmpeg embarqué pour les vidéos), pas le projet lui-même.
runuser -u kyja -- "$VENV/bin/python" - "$APP/pyproject.toml" > /tmp/kyja-requirements.txt <<'PY'
import sys, tomllib
print("\n".join(tomllib.load(open(sys.argv[1], "rb"))["project"]["dependencies"]))
print("imageio-ffmpeg>=0.5")
PY
runuser -u kyja -- "$VENV/bin/python" -m pip install --quiet -r /tmp/kyja-requirements.txt
rm -f /tmp/kyja-requirements.txt
# SELinux : l'environnement Python doit porter les étiquettes d'un programme et de ses bibliothèques.
for spec in "bin_t:/opt/kyja/venv/bin(/.*)?" "lib_t:/opt/kyja/venv/lib(/.*)?" "lib_t:/opt/kyja/venv/lib64(/.*)?"; do
  semanage fcontext -a -t "${spec%%:*}" "${spec#*:}" 2>/dev/null || semanage fcontext -m -t "${spec%%:*}" "${spec#*:}"
done
restorecon -R /opt/kyja/venv

echo "== 3/7  Configuration (/etc/kyja/kyja.env)"
chgrp kyja /etc/kyja && chmod 750 /etc/kyja   # « kyja » doit pouvoir lire le dossier (corrige aussi une installation déjà faite)
if [ ! -f "$ENVFILE" ]; then
  IP="$(hostname -I | awk '{print $1}')"
  umask 027
  cat > "$ENVFILE" <<EOF
# Configuration du site (type production). Modifier puis : sudo systemctl restart kyja-web kyja-worker kyja-beat
APP_ENV=production
SECRET_KEY=$(openssl rand -hex 32)
DATABASE_URL=postgresql+psycopg://kyja:${DB_PASSWORD}@localhost:5432/kyja
REDIS_URL=redis://:${REDIS_PASSWORD}@localhost:6379/0
USE_CELERY=true

PUBLIC_BASE_URL=https://${SITE}
ALLOWED_HOSTS='["${SITE}","${IP}","localhost","127.0.0.1"]'
SALON_TIMEZONE=America/Toronto

MEDIA_DIR=/opt/kyja/data/media
PRIVATE_DIR=/opt/kyja/data/private
UPLOAD_TMP_DIR=/opt/kyja/data/uploads

# À remplir quand vous aurez les comptes (sans eux, courriels et SMS restent en « aperçu ») :
RESEND_API_KEY=
EMAIL_FROM="KYJA BEAUTÉ <no-reply@example.com>"
TWILIO_ACCOUNT_SID=
TWILIO_AUTH_TOKEN=
TWILIO_FROM=
R2_ENDPOINT=
R2_ACCESS_KEY=
R2_SECRET_KEY=
R2_BUCKET=kyja-beaute
R2_PRIVATE_BUCKET=kyja-private
R2_PUBLIC_BASE_URL=
EOF
  chown root:kyja "$ENVFILE"
  chmod 640 "$ENVFILE"
  echo "   créée"
else
  echo "   déjà présente (conservée)"
fi

run_app() {  # lance une commande Python de l'application avec la configuration du serveur
  runuser -u kyja -- bash -c "set -a; . $ENVFILE; set +a; cd $APP && $VENV/bin/python $*"
}

echo "== 4/7  Base de données (migrations)"
run_app -m alembic upgrade head

echo "== 5/7  Services systemd (site, worker, planificateur)"
install -m 644 "$APP"/deploy/systemd/kyja-web.service    /etc/systemd/system/
install -m 644 "$APP"/deploy/systemd/kyja-worker.service /etc/systemd/system/
install -m 644 "$APP"/deploy/systemd/kyja-beat.service   /etc/systemd/system/
systemctl daemon-reload
systemctl enable kyja-web kyja-worker kyja-beat >/dev/null 2>&1

echo "== 6/7  nginx et certificat HTTPS (auto-signé)"
CRT=/etc/pki/tls/certs/kyja.crt
KEY=/etc/pki/tls/private/kyja.key
if [ ! -f "$CRT" ]; then
  IP="$(hostname -I | awk '{print $1}')"
  SAN="DNS:${SITE},DNS:localhost,IP:${IP},IP:127.0.0.1"
  openssl req -x509 -nodes -newkey rsa:2048 -days 825 -keyout "$KEY" -out "$CRT" \
    -subj "/CN=${SITE}" -addext "subjectAltName=${SAN}" 2>/dev/null
  chmod 600 "$KEY"
  restorecon -v "$CRT" "$KEY" >/dev/null
  echo "   certificat créé (auto-signé : le navigateur demandera de l'accepter)"
fi
install -m 644 "$APP"/deploy/nginx/kyja.conf /etc/nginx/conf.d/kyja.conf
nginx -t
systemctl enable nginx >/dev/null 2>&1

echo "== 7/7  Démarrage"
systemctl restart kyja-web kyja-worker kyja-beat
systemctl restart nginx
for _ in $(seq 1 30); do  # le site met quelques secondes à démarrer
  curl -sf --max-time 2 http://127.0.0.1:8000/health >/dev/null 2>&1 && break
  sleep 1
done
for s in kyja-web kyja-worker kyja-beat nginx "$REDIS_SVC" postgresql; do
  printf "   %-12s %s\n" "$s" "$(systemctl is-active "$s")"
done
echo -n "   /health      "
curl -sk --max-time 10 https://127.0.0.1/health -H "Host: localhost" || echo "pas de réponse"
echo
echo
echo "Site : https://${SITE}   (certificat auto-signé : acceptez l'avertissement du navigateur)"
echo "Premier compte administrateur :"
echo "   sudo runuser -u kyja -- bash -c 'set -a; . /etc/kyja/kyja.env; set +a; cd /opt/kyja/app && /opt/kyja/venv/bin/python -m scripts.create_admin vous@exemple.com \"Votre nom\"'"
echo "Journaux : sudo journalctl -u kyja-web -u kyja-worker -u kyja-beat -f"
