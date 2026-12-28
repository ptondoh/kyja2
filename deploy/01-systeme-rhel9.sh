#!/usr/bin/env bash
# KYJA BEAUTÉ : étape 1 sur RHEL 9 ou 10 — le système (à lancer UNE fois, avec sudo).
#
# Installe et configure : Python 3.12, PostgreSQL, Redis (ou Valkey, son remplaçant dans RHEL 10), nginx, pare-feu, SELinux, l'utilisateur « kyja »
# et les trois bases (kyja = site type production, kyja_dev = développement, kyja_test = tests).
# Les mots de passe sont générés et rangés dans /etc/kyja/secrets.env (lisible par root seulement).
# Le script peut être relancé sans danger.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Lancez ce script avec sudo : sudo bash deploy/01-systeme-rhel9.sh"; exit 1; }
. /etc/os-release
case "${ID}:${VERSION_ID%%.*}" in
  rhel:9|rocky:9|almalinux:9|centos:9|rhel:10|rocky:10|almalinux:10|centos:10) ;;
  *) echo "Ce script est prévu pour RHEL 9 ou 10 (ou équivalent). Système détecté : ${PRETTY_NAME}"; exit 1 ;;
esac
EL="${VERSION_ID%%.*}"   # 9 ou 10
cd /tmp

echo "== 1/7  Mots de passe"
install -d -m 750 /etc/kyja
SECRETS=/etc/kyja/secrets.env
if [ ! -f "$SECRETS" ]; then
  umask 077
  {
    echo "DB_PASSWORD=$(openssl rand -hex 16)"
    echo "REDIS_PASSWORD=$(openssl rand -hex 16)"
  } > "$SECRETS"
  echo "   créés dans $SECRETS"
else
  echo "   déjà présents dans $SECRETS (conservés)"
fi
chmod 600 "$SECRETS"
# shellcheck disable=SC1090
. "$SECRETS"

echo "== 2/7  Paquets (Python 3.12, PostgreSQL, Redis/Valkey, nginx, outils)"
dnf -y install git nginx openssl file-libs tar curl firewalld policycoreutils-python-utils
# Python 3.12 : paquet « python3.12 » sous RHEL 9, paquet « python3 » (qui est la 3.12) sous RHEL 10.
if dnf -q list --available python3.12 >/dev/null 2>&1; then PYPKG=python3.12; else PYPKG=python3; fi
dnf -y install "$PYPKG" "${PYPKG}-pip"
PY="$(command -v python3.12 || command -v python3)"
"$PY" -c 'import sys; assert sys.version_info >= (3, 12), sys.version' || { echo "Python 3.12 ou plus est requis (trouvé : $("$PY" --version))."; exit 1; }
# PostgreSQL
if [ "$EL" = "9" ]; then dnf -y module enable postgresql:16 >/dev/null 2>&1 || echo "   (module postgresql:16 introuvable : version par défaut)"; fi
dnf -y install postgresql-server || dnf -y install postgresql16-server
# Redis sous RHEL 9 ; Valkey (compatible, même protocole) sous RHEL 10
if dnf -q list --available redis >/dev/null 2>&1 || rpm -q redis >/dev/null 2>&1; then
  [ "$EL" = "9" ] && { dnf -y module enable redis:7 >/dev/null 2>&1 || true; }
  dnf -y install redis
  REDIS_SVC=redis; REDIS_CONF=/etc/redis/redis.conf; REDIS_CLI=redis-cli; REDIS_SRV=redis-server
else
  dnf -y install valkey
  REDIS_SVC=valkey; REDIS_CONF=/etc/valkey/valkey.conf; REDIS_CLI=valkey-cli; REDIS_SRV=valkey-server
fi
grep -q '^REDIS_SVC=' "$SECRETS" && sed -i "s/^REDIS_SVC=.*/REDIS_SVC=${REDIS_SVC}/" "$SECRETS" || echo "REDIS_SVC=${REDIS_SVC}" >> "$SECRETS"

echo "== 3/7  PostgreSQL"
if [ ! -f /var/lib/pgsql/data/PG_VERSION ]; then
  postgresql-setup --initdb || runuser -u postgres -- initdb -D /var/lib/pgsql/data
fi
# Connexion par mot de passe (au lieu de « ident ») pour les connexions locales de l'application.
sed -i -E '/^host/ s/ident[[:space:]]*$/scram-sha-256/' /var/lib/pgsql/data/pg_hba.conf
systemctl enable --now postgresql
systemctl reload postgresql
psql_admin() { runuser -u postgres -- psql -v ON_ERROR_STOP=1 -tA "$@"; }
psql_admin -c "ALTER SYSTEM SET password_encryption = 'scram-sha-256'" >/dev/null
systemctl reload postgresql
if [ "$(psql_admin -c "SELECT 1 FROM pg_roles WHERE rolname='kyja'")" != "1" ]; then
  psql_admin -c "CREATE ROLE kyja LOGIN PASSWORD '${DB_PASSWORD}'"
else
  psql_admin -c "ALTER ROLE kyja PASSWORD '${DB_PASSWORD}'"
fi
for db in kyja kyja_dev kyja_test; do
  if [ "$(psql_admin -c "SELECT 1 FROM pg_database WHERE datname='${db}'")" != "1" ]; then
    psql_admin -c "CREATE DATABASE ${db} OWNER kyja ENCODING 'UTF8'"
    echo "   base ${db} créée"
  fi
done

echo "== 4/7  ${REDIS_SVC} (mot de passe, accessible seulement depuis cette machine)"
RC="$REDIS_CONF"
if grep -qE '^[[:space:]]*requirepass' "$RC"; then
  sed -i -E "s|^[[:space:]]*requirepass.*|requirepass ${REDIS_PASSWORD}|" "$RC"
else
  echo "requirepass ${REDIS_PASSWORD}" >> "$RC"
fi
systemctl enable --now "$REDIS_SVC"
systemctl restart "$REDIS_SVC"
sleep 1
REDISCLI_AUTH="$REDIS_PASSWORD" "$REDIS_CLI" ping | grep -q PONG && echo "   ${REDIS_SVC} répond (PONG)"

echo "== 5/7  Utilisateur « kyja » et dossiers"
id kyja >/dev/null 2>&1 || useradd --system --home-dir /opt/kyja --create-home --shell /sbin/nologin kyja
# Le dossier de configuration doit être traversable par « kyja » (secrets.env, lui, reste lisible par root seul).
chgrp kyja /etc/kyja && chmod 750 /etc/kyja
install -d -o kyja -g kyja -m 750 /opt/kyja /opt/kyja/data /opt/kyja/data/media /opt/kyja/data/private /opt/kyja/data/uploads

echo "== 6/7  Pare-feu et SELinux"
systemctl enable --now firewalld
firewall-cmd --permanent --add-service=http --add-service=https >/dev/null
firewall-cmd --reload >/dev/null
# nginx a le droit de parler au site (127.0.0.1:8000).
setsebool -P httpd_can_network_connect 1

echo "== 7/7  Résumé"
"$PY" --version
runuser -u postgres -- psql -tAc "SHOW server_version" | sed 's/^/   PostgreSQL /'
"$REDIS_SRV" --version | sed 's/^/   /'
nginx -v 2>&1 | sed 's/^/   /'
echo
echo "Étape 1 terminée. Les mots de passe sont dans $SECRETS (sudo cat $SECRETS)."
echo "Suite : étape 2 (installer le site) et/ou la configuration de développement : voir DEPLOIEMENT.md"
