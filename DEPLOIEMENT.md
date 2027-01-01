# Déploiement et développement sous Linux (RHEL 9 ou 10)

Ce guide installe, sur **une machine virtuelle RHEL 9 ou 10**, deux choses qui cohabitent :

| | Développement | Site « type production » |
|---|---|---|
| Où | `~/kyja` (clone git), vous y travaillez avec VS Code et Claude | `/opt/kyja` (installé par script) |
| Base | `kyja_dev` (et `kyja_test` pour les tests) | `kyja` |
| Démarrage | à la main : `uvicorn --reload` | services systemd qui redémarrent seuls |
| Accès | `http://localhost:8001` (VS Code transmet le port) ou `http://<adresse de la VM>:8001` | `https://<adresse de la VM>` (nginx, HTTPS) |
| Réglage `APP_ENV` | `dev` | `production` (cookies sécurisés, pas de `/docs`, clé secrète obligatoire) |
| Redis / Celery | Redis installé ; Celery lancé à la main si besoin | worker et planificateur (`beat`) en services |

> **RHEL 10 :** Python 3.12 y est fourni sous le paquet `python3`, les modules `dnf` n'existent plus, et **Redis est remplacé par Valkey**
> (même protocole, même port 6379 ; Celery et le site ne voient aucune différence). Les scripts détectent la version tout seuls.
> Sous RHEL 10, lisez « redis » comme « valkey » dans les commandes de ce guide (`sudo systemctl status valkey`, `valkey-cli`).
> Il n'est pas testé non plus sur RHEL 10.

> **Ce qui est vérifié et ce qui ne l'est pas.** Les scripts ont été écrits et relus sous Windows : leur syntaxe est vérifiée,
> toutes les dépendances Python existent en version Linux (Python 3.12), et le site démarre en mode `production` avec la configuration
> décrite ici (essai sous Windows). **Ils n'ont jamais été exécutés sur un vrai RHEL 9.** Attendez-vous à corriger un détail ou
> deux (dépôts, SELinux). La section 9 dit où chercher.

## 1. Prérequis de la VM

- RHEL 9 **enregistré** (sinon `dnf` n'a pas accès aux dépôts) : `sudo subscription-manager register` puis
  `sudo dnf repolist` doit lister AppStream et BaseOS. Le compte développeur Red Hat est gratuit.
- 2 Go de mémoire minimum (4 Go confortables), 20 Go de disque.
- Un utilisateur avec `sudo`, SSH activé (`sudo systemctl enable --now sshd`).
- Une adresse joignable depuis Windows : réseau « pont » (bridge) ou « Default Switch » de Hyper-V. Relevez-la : `hostname -I`.

## 2. Récupérer le projet

Le déploiement installe **le dernier commit**. Il faut donc d'abord que les derniers changements soient poussés sur GitHub
(depuis Windows, dites-moi « commit et push »). Puis, dans la VM :

```
sudo dnf install -y git
git clone https://github.com/ptondoh/kyja2.git ~/kyja
cd ~/kyja
git config core.autocrlf input
```

Si le dépôt est privé, Git demandera un identifiant : utilisez votre nom d'utilisateur GitHub et un *personal access token*
comme mot de passe (GitHub → Settings → Developer settings → Tokens).

## 3. Étape 1 — le système (une seule fois)

```
cd ~/kyja
sudo bash deploy/01-systeme-rhel9.sh
```

Installe Python 3.12, PostgreSQL (16), Redis (RHEL 9) ou Valkey (RHEL 10), nginx ; ouvre les ports 80 et 443 ; autorise nginx
à parler au site (SELinux) ; crée l'utilisateur `kyja` et les trois bases. Les mots de passe générés sont dans
`/etc/kyja/secrets.env` (`sudo cat /etc/kyja/secrets.env`). Le script peut être relancé sans danger.

## 4. Étape 2 — le site « type production »

```
cd ~/kyja
sudo bash deploy/02-deployer.sh 192.168.X.Y        # l'adresse (ou le nom) de la VM
```

Le script copie le dernier commit dans `/opt/kyja/app`, crée l'environnement Python, écrit la configuration
(`/etc/kyja/kyja.env`, avec une `SECRET_KEY` générée), applique les migrations, installe les trois services
(`kyja-web`, `kyja-worker`, `kyja-beat`), crée un certificat HTTPS **auto-signé**, configure nginx et démarre tout.
À la fin il affiche l'état des services et la réponse de `/health`.

Créez le premier compte administrateur :

```
sudo runuser -u kyja -- bash -c 'set -a; . /etc/kyja/kyja.env; set +a; cd /opt/kyja/app && /opt/kyja/venv/bin/python -m scripts.create_admin vous@exemple.com "Votre nom"'
```

Données de démonstration (coiffeuses, prestations) : même commande avec `-m scripts.seed_demo`.

Ouvrez `https://192.168.X.Y` dans le navigateur de Windows et **acceptez l'avertissement** (certificat auto-signé : normal).

## 5. Vérifier que tout fonctionne

```
systemctl is-active kyja-web kyja-worker kyja-beat nginx redis postgresql     # six fois « active » (RHEL 10 : valkey au lieu de redis)
curl -sk https://127.0.0.1/health                                              # {"status":"ok"}
sudo journalctl -u kyja-worker -u kyja-beat -n 30 --no-pager
```

- Le journal du **beat** doit montrer `Scheduler: Sending due task …` toutes les 5 à 10 minutes ; celui du **worker**
  `Task kyja.… succeeded` juste après.
- Connectez-vous sur le site avec l'administrateur, puis refaites les essais Celery du `README.md` : proposer un prix sur une demande
  sur mesure (le message passe par le worker), un rappel de rendez-vous, un prix sans réponse qui expire.
  Les commandes SQL se lancent ici avec `sudo runuser -u postgres -- psql -d kyja -c "…"`, et une tâche se déclenche à la main avec :
  ```
  sudo runuser -u kyja -- bash -c 'set -a; . /etc/kyja/kyja.env; set +a; cd /opt/kyja/app && /opt/kyja/venv/bin/python -m celery -A app.tasks.celery_app call kyja.send_reminders'
  ```
- Panne de Redis : `sudo systemctl stop redis` (RHEL 10 : `valkey`), proposez un prix (le courriel doit quand même apparaître en « Aperçu »), puis
  `sudo systemctl start redis`.

## 6. L'environnement de développement (celui où vous et Claude travaillez)

### 6.1 Outils

```
sudo dnf install -y python3 python3-pip git        # RHEL 9 : python3.12 python3.12-pip
cd ~/kyja
python3 -m venv .venv                              # RHEL 9 : python3.12 -m venv .venv
python --version                                   # doit afficher 3.12 ou plus
source .venv/bin/activate
pip install -e ".[dev]"
```

### 6.2 Configuration (`~/kyja/.env`, jamais commitée)

Lisez les mots de passe : `sudo cat /etc/kyja/secrets.env`, puis créez `.env` :

```
APP_ENV=dev
SECRET_KEY=change-me
DATABASE_URL=postgresql+psycopg://kyja:<DB_PASSWORD>@localhost:5432/kyja_dev
REDIS_URL=redis://:<REDIS_PASSWORD>@localhost:6379/1
USE_CELERY=false
PUBLIC_BASE_URL=http://localhost:8001
ALLOWED_HOSTS=["localhost","127.0.0.1","<adresse de la VM>"]
```

Les tests utilisent `kyja_test` ; ajoutez dans `~/.bashrc` :

```
export TEST_DATABASE_URL="postgresql+psycopg://kyja:<DB_PASSWORD>@localhost:5432/kyja_test"
```

(`APP_ENV=dev` permet de travailler en `http://localhost:8001`. Le port 8000 est pris par le site « type production », qui tourne à côté avec sa propre base.)

### 6.3 Premier démarrage

```
python -m alembic upgrade head
python -m scripts.seed_demo
python -m scripts.create_admin vous@exemple.com "Votre nom"
python -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8001
```

Pour y accéder depuis Windows par l'adresse de la VM, ouvrez le port : `sudo firewall-cmd --add-port=8001/tcp` (temporaire ; ajoutez `--permanent` puis `--reload` pour le garder).

### 6.4 VS Code (Remote-SSH)

Sur Windows, dans VS Code : extension **Remote - SSH**, puis *Connect to Host* `utilisateur@192.168.X.Y`, et ouvrez le dossier
`~/kyja`. Choisissez l'interpréteur `~/kyja/.venv/bin/python`. Lancez `uvicorn` dans le terminal intégré : VS Code transmet
le port 8001, donc `http://localhost:8001` s'ouvre dans le navigateur de Windows.

### 6.5 Tests

```
python -m pytest -q -x --ignore=tests/e2e
```

Tests de navigateur (non essayés sous Linux ; Playwright ne supporte pas officiellement RHEL, il faudra peut-être ajuster) :

```
sudo dnf install -y nss atk at-spi2-atk cups-libs libdrm libxkbcommon libXcomposite libXdamage libXrandr mesa-libgbm pango alsa-lib libXfixes
playwright install chromium
E2E_CHANNEL=chromium python -m pytest tests/e2e -q
```

## 7. Claude Code sous Linux et reprise de notre conversation

1. Installez Claude Code dans la VM (méthode officielle, voir https://docs.claude.com : à ce jour `curl -fsSL https://claude.ai/install.sh | bash`),
   puis `claude` une fois dans `~/kyja` pour vous connecter.
2. **Le fichier `CLAUDE.md`** (à la racine du dépôt) est lu automatiquement : il contient les règles du projet (français, jamais de commit
   sans votre « oui », pas de Docker, tests, mise à jour des documents…). C'est la reprise garantie.
3. **Pour retrouver la conversation elle-même**, sur Windows, à la racine du projet :
   ```
   .\deploy\exporter-contexte-claude.ps1
   ```
   Cela crée `claude-contexte.tar.gz` (conversation + mémoire de Claude). Copiez-le dans la VM
   (`scp claude-contexte.tar.gz utilisateur@192.168.X.Y:~/kyja/` ou glisser-déposer dans VS Code), puis :
   ```
   cd ~/kyja
   bash deploy/importer-contexte-claude.sh claude-contexte.tar.gz
   claude --resume
   ```
   et choisissez la conversation. Le dossier de destination dépend du chemin du projet : lancez l'import depuis le dossier où vous lancerez `claude`.
   Cette reprise n'est **pas garantie** (elle dépend du format interne de Claude Code) ; si `--resume` ne la montre pas, `CLAUDE.md` et la
   mémoire suffisent pour continuer. L'archive contient les mots de passe de test cités dans la conversation : ne la partagez pas
   et supprimez-la après l'import.
4. Les autorisations d'outils déjà accordées sous Windows (`.claude/settings.local.json`) ne suivent pas : Claude les redemandera.

## 8. Le cycle de travail

1. Développer et tester dans `~/kyja` (section 6).
2. Dire à Claude « commit et push ».
3. Mettre le site « type production » à jour, dans la VM :
   ```
   cd ~/kyja && git pull && sudo bash deploy/02-deployer.sh 192.168.X.Y
   ```
   Le code est remplacé, les dépendances et les migrations appliquées, les services redémarrés. `/etc/kyja/kyja.env`, la base et les
   photos (`/opt/kyja/data`) ne sont jamais touchés.

Pour garder les données de Windows (facultatif) : l'archive `pg_dump` de PostgreSQL 17 ne se lit pas toujours avec PostgreSQL 16.
Le plus simple est de repartir avec `seed_demo`. Les photos de `media_files/` et `private_files/` se copient à la main dans `/opt/kyja/data/`.

## 9. Si quelque chose ne marche pas

| Symptôme | Où regarder |
|---|---|
| `dnf` ne trouve rien | VM non enregistrée : `sudo subscription-manager register --auto-attach` |
| `python3.12` introuvable | Normal sous RHEL 10 (le paquet s'appelle `python3`) ; sous RHEL 9, il faut la 9.4 ou plus |
| Un service ne démarre pas | `sudo journalctl -u kyja-web -n 50 --no-pager` (idem `kyja-worker`, `kyja-beat`) |
| « Permission denied » ou refus sans raison apparente | SELinux : `sudo ausearch -m avc -ts recent`, puis `sudo restorecon -Rv /opt/kyja /etc/kyja`. Essai : `sudo setenforce 0` ; si cela règle le problème, c'est SELinux (ne laissez pas ce réglage). |
| `502 Bad Gateway` | `kyja-web` arrêté, ou nginx interdit par SELinux : `getsebool httpd_can_network_connect` doit afficher `on` |
| `400 Bad Request` en ouvrant le site | L'adresse n'est pas dans `ALLOWED_HOSTS` de `/etc/kyja/kyja.env` ; modifier puis `sudo systemctl restart kyja-web` |
| Connexion impossible (la page revient au login) | Le site en `production` exige HTTPS : utilisez `https://`, pas `http://` |
| PostgreSQL : « password authentication failed » | Mot de passe de `/etc/kyja/secrets.env` différent de celui de `kyja.env` ; relancer l'étape 1 puis corriger `kyja.env` |
| Aucun courriel ne part | Normal sans clé Resend : statut « Aperçu » dans Admin → Messages envoyés |

Commandes utiles : `sudo systemctl restart kyja-web kyja-worker kyja-beat`, `sudo journalctl -u kyja-web -f`, `sudo nginx -t`.

## 9 bis. Resend et Twilio (essais réels faits sur cette VM)

Clés dans `/etc/kyja/kyja.env` (site « type production ») et `~/kyja/.env` (développement), puis
`sudo systemctl restart kyja-web kyja-worker kyja-beat` : `RESEND_API_KEY`, `EMAIL_FROM`, `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM`.
Sans elles, tout reste en « aperçu ». Le circuit complet (prix proposé, file Valkey, worker, Resend, Twilio) a été vérifié.

| | Compte d'essai (gratuit) | Pour de vraies clientes |
|---|---|---|
| Resend | 3 000 courriels/mois, 100/jour ; écrit **seulement à l'adresse du compte** ; `onboarding@resend.dev` ; Hotmail classe en indésirable | Domaine vérifié (SPF/DKIM), `EMAIL_FROM` à ce domaine |
| Twilio | écrit **seulement aux numéros vérifiés** (console Twilio) ; préfixe « Sent from your Twilio trial account » ; 30 jours | Compte payant + numéro canadien |

Dans le site, une cliente reçoit un SMS seulement si elle a un téléphone **et** a coché « SMS » dans son profil (`/clients/me`).

## 10. Ce qui reste pour une vraie production

Nom de domaine et certificat Let's Encrypt (remplacer le certificat auto-signé dans `deploy/nginx/kyja.conf`), clés Resend et Twilio
dans `/etc/kyja/kyja.env`, `PUBLIC_BASE_URL` réel, stockage des photos sur Cloudflare R2, sauvegardes de PostgreSQL (`pg_dump` planifié, copie hors machine),
limiteur de requêtes partagé dans Redis (le site tourne avec 2 processus : les limites sont comptées séparément dans chacun),
chiffrement du téléphone et de l'adresse en base. La liste suivie est dans `TODO.md`.
