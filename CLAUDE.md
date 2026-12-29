# KYJA BEAUTÉ : consignes pour Claude Code

Application web d'un salon de coiffure, **en français**. FastAPI + Jinja2 + HTMX + Tailwind v4, SQLAlchemy 2 / Alembic, PostgreSQL,
Celery + Redis (Valkey sous RHEL 10 / CentOS Stream 10). Branche de travail : `master` (dépôt https://github.com/ptondoh/kyja2). Les branches `v01` et `v02` ne se touchent pas.
Documents de référence : `PRD.md` (besoins), `ARCHITECTURE.md` (technique), `README.md`, `TODO.md` (ce qui reste), `DEPLOIEMENT.md` (Linux).

## Règles données par le propriétaire (toujours valables)
- **Jamais de commit ni de push sans un « oui » explicite** (« commit et push »). Messages de commit terminés par
  `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- **Pas de Docker.**
- Ne jamais toucher aux données de la base de développement. Les tests tournent sur `kyja_test` (variable `TEST_DATABASE_URL`).
- Tester pour de vrai, et dire honnêtement ce qui n'est pas vérifié. Avant de dire « c'est bon » : tests Playwright, y compris sur le
  serveur de développement réel, puis remettre en état ce que l'essai a changé.
- À chaque nouvelle fonctionnalité : mettre à jour `PRD.md`, `ARCHITECTURE.md`, `README.md` et `TODO.md`.
- Tous les filtres ont le même format : zone de saisie avec liste déroulante dans l'en-tête de colonne ; toutes les listes sont paginées.
- Dans l'administration, ce qui concerne les rendez-vous va dans la tuile « Rendez-vous ». « Messages envoyés » ne contient que
  ce qui est écrit aux clientes.
- Interface : pas de JavaScript en ligne (CSP stricte), les scripts sont dans `app/static/js`. Protection CSRF sur les formulaires.
- Rappeler à l'utilisateur de fournir la clé Resend, le compte Twilio et `PUBLIC_BASE_URL` quand ils deviennent utiles (voir `TODO.md`).

## Commandes (Linux ; sous Windows : `.venv\Scripts\python.exe`)
```
python -m pytest -q -x --ignore=tests/e2e        # tests rapides (base kyja_test)
E2E_CHANNEL=chrome python -m pytest tests/e2e    # tests de navigateur (Playwright) ; Linux : chrome ou chromium ; Windows : Edge par défaut
python -m alembic upgrade head                   # migrations ; `alembic check` doit rester propre
python -m scripts.security_check                 # bandit + pip-audit
python -m scripts.seed_demo                      # données de démonstration ; create_admin pour un compte administrateur
python -m uvicorn app.main:app --reload --port 8001   # développement (http://localhost:8001 ; sous Windows : 8000). Sous Linux le port 8000 est pris par kyja-web
```
CSS : `bin/tailwindcss -i app/static/css/input.css -o app/static/css/style.css --minify` (le résultat `style.css` est versionné).

## Tâches de fond
`USE_CELERY=true` : worker (`celery -A app.tasks.celery_app worker -l info`) et **un seul** `beat`. Sans Celery, le site fait tout dans son processus.
Les messages passent par la table `message_outbox` (statut `preview` tant que Resend/Twilio ne sont pas configurés).

## Déploiement
Voir `DEPLOIEMENT.md` : RHEL 9/10 ou CentOS Stream 10 (VM d'essai : CentOS Stream 10), services systemd (`kyja-web`, `kyja-worker`, `kyja-beat`), nginx en HTTPS, PostgreSQL, Redis/Valkey.
Le code déployé est le dernier commit ; la configuration du serveur est dans `/etc/kyja/kyja.env`.
