# KYJA BEAUTÉ

Application web du salon (réservation, catalogue images/vidéos, RH, finance, livraison, fidélité).
Voir `PRD.md` (besoins) et `ARCHITECTURE.md` (technique).

## Démarrage (dev)

```
cp .env.example .env
# PostgreSQL et Redis doivent être installés et lancés en local
python -m venv .venv && .venv/Scripts/activate
pip install -e ".[dev]"
alembic upgrade head
uvicorn app.main:app --reload
```

Pour voir le site avec des données (coiffeuses, horaires, prestations) : `python -m scripts.seed_demo`
(retrait : `--remove`). Premier compte admin : `python -m scripts.create_admin email "Nom"`.

`ffmpeg` doit être installé pour le traitement des vidéos.

## Linux (RHEL 9) : développement et site « type production »

Voir **`DEPLOIEMENT.md`** : deux scripts (`deploy/01-systeme-rhel9.sh`, `deploy/02-deployer.sh`) installent PostgreSQL, Redis, nginx (HTTPS),
les services `kyja-web`, `kyja-worker` et `kyja-beat`, et le guide explique l'environnement de développement (VS Code Remote-SSH),
Claude Code sous Linux (`CLAUDE.md`, reprise de la conversation) et le cycle de mise à jour.
Les tests de navigateur utilisent Edge sous Windows ; sous Linux : `E2E_CHANNEL=chromium`.

## Tâches de fond (Redis + Celery)

Optionnel en développement : sans `USE_CELERY=true`, le site envoie les messages et nettoie tout seul, dans son processus.
Avec Celery, les envois sont mis en file (reprise automatique en cas d'échec) et un planificateur lance :
rappels de rendez-vous (la veille et 2 h avant), annulation des prix sans réponse, reprise des messages restés en file,
nettoyage des brouillons.

1. Démarrer Redis (sur Linux : `sudo apt install redis-server` ; sur Windows : Memurai ou Redis dans WSL — pas de Docker).
2. Dans `.env` : `USE_CELERY=true` (et `REDIS_URL` si Redis n'est pas sur `localhost:6379`).
3. Lancer le **worker** et le **planificateur** (`beat`) dans **deux fenêtres** distinctes. Sous Windows, l'option `-B` (planificateur
   intégré au worker) n'existe pas, et `-P solo` est nécessaire :

```
.\.venv\Scripts\celery.exe -A app.tasks.celery_app worker -P solo -l info
.\.venv\Scripts\celery.exe -A app.tasks.celery_app beat -l info
```

   (Sous Linux, en production : `celery -A app.tasks.celery_app worker -l info` et **un seul** `celery -A app.tasks.celery_app beat -l info`.)
   Redis sous Windows : Memurai Developer (testé avec la version 4.3.2, Redis 7.2) ; installer en **administrateur**.
   Un essai rapide d'une tâche : `.\.venv\Scripts\celery.exe -A app.tasks.celery_app call kyja.send_reminders`.
Si Redis tombe, le site continue de répondre et envoie alors les messages lui-même.

**Essayer les rappels sans attendre la veille** (depuis le dossier du projet, avec le Python du projet) :

```
.\.venv\Scripts\python.exe -m scripts.simulate_reminders                    # liste les rendez-vous confirmés
.\.venv\Scripts\python.exe -m scripts.simulate_reminders 12 --avant 20h     # simule le rappel de la veille
.\.venv\Scripts\python.exe -m scripts.simulate_reminders 12 --avant 1h50    # rappel 2 h avant
.\.venv\Scripts\python.exe -m scripts.simulate_reminders 12 --reset         # recommencer
```

Les courriels et SMS restent en « aperçu » (rien ne part) tant que Resend et Twilio ne sont pas configurés ; ils se lisent dans **Admin → Messages envoyés**.

## Utilisateurs, promotions et statuts (administration)

- **Admin → Utilisateurs** : liste des comptes avec courriel, téléphone, rôle, statut et accord pour les promotions (filtres en tête de colonne).
- **Admin → Promotions** : écrire un courriel et/ou SMS promotionnel, voir le nombre de destinataires, s'envoyer un essai, puis envoyer.
  Seules les clientes qui ont **accepté** les promotions le reçoivent ; chaque message contient un lien de désabonnement.
  Avant le premier envoi, renseigner l'**adresse postale du salon** dans **Admin → Réglages** (obligatoire, LCAP / CASL).
  Sans clé Resend ni compte Twilio, les messages restent en « aperçu » dans **Admin → Messages envoyés**.
- **Actif / désactivé** : bouton « Désactiver / Activer » dans les listes des prestations, produits, catégories et équipements, et filtre « Statut » dans chaque liste.

## Design (Tailwind, sans Node)

Le binaire autonome Tailwind v4.3.3 se place dans `bin/tailwindcss.exe` (non versionné, voir
https://github.com/tailwindlabs/tailwindcss/releases/tag/v4.3.3 et vérifier le SHA-256 publié).

```
bin\tailwindcss.exe -i app/static/css/input.css -o app/static/css/style.css --watch      # dev
bin\tailwindcss.exe -i app/static/css/input.css -o app/static/css/style.css --minify    # build
```

`style.css` (généré) est versionné pour que le site fonctionne sans le binaire.
Le logo détouré se régénère avec `python scripts/make_logo.py` (source : `design/logo-source.png`).
Polices (Cormorant Garamond, Jost) hébergées dans `app/static/fonts/` : la CSP interdit les CDN.

## Tests

Les tests tournent sur une base **séparée `kyja_test`** (créée une fois : `CREATE DATABASE kyja_test OWNER kyja;`),
avec leurs propres dossiers de fichiers : ils ne touchent jamais à vos données de développement.
Le schéma de test se met à jour tout seul (migrations Alembic). `TEST_DATABASE_URL` permet d'en choisir une autre
(son nom doit finir par `_test`).

```
pytest                 # unitaires + intégration + e2e (Playwright, Edge)
python scripts/security_check.py   # bandit + pip-audit
```
