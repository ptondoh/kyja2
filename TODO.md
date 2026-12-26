# À faire — KYJA BEAUTÉ

Liste vivante des choses qui attendent un accès, une décision ou du temps. Les cases cochées sont faites.

## En attente d'accès externes (rien n'est envoyé pour de vrai tant qu'ils manquent)

- [ ] **Clé Resend (courriel)** : créer un compte Resend, vérifier le domaine du salon (enregistrements SPF/DKIM),
      puis renseigner `RESEND_API_KEY` et `EMAIL_FROM` dans `.env`. D'ici là, les courriels sont enregistrés
      en « aperçu » et visibles dans **Admin → Messages envoyés**. Une fois la clé en place :
  - [ ] envoyer un vrai courriel de test et vérifier l'arrivée (hors courriers indésirables) ;
  - [ ] ajouter l'en-tête `List-Unsubscribe` aux courriels promotionnels (désabonnement en un clic dans Gmail/Outlook) ; le lien de désabonnement dans le message existe déjà.
- [ ] **Compte Twilio (SMS)** : créer un compte, acheter un numéro canadien, puis renseigner `TWILIO_ACCOUNT_SID`,
      `TWILIO_AUTH_TOKEN`, `TWILIO_FROM` dans `.env`. D'ici là, les SMS sont en « aperçu » (Admin → Messages envoyés).
  - [ ] envoyer un vrai SMS de test ;
  - [ ] vérifier le texte de consentement SMS avec les règles canadiennes (LCAP/CASL) ;
  - [ ] gérer la réponse « STOP » des clientes.
- [ ] **`PUBLIC_BASE_URL`** : adresse publique du site (ex. `https://www.kyjabeaute.ca`) pour que les liens des
      courriels et SMS soient valides. En développement : `http://localhost:8000`.
- [x] **Redis + Celery testés pour de vrai** (Memurai 4.3.2 sous Windows) : worker et planificateur démarrent, les quatre tâches
      planifiées et l'envoi des messages passent par Redis, un rappel de la veille réel est créé. Reste, en production (Linux) :
      installer Redis, lancer le worker et **un seul** `beat` comme services (systemd), mettre `USE_CELERY=true`.
- [ ] **Cloudflare R2** : créer les deux buckets (`kyja-beaute` public, `kyja-private` privé) et tester avec de vrais fichiers.
- [ ] **Alertes du navigateur quand le site est fermé** (Web Push : service worker + clés VAPID). Aujourd'hui l'alerte
      fonctionne seulement quand le site est ouvert dans le navigateur.

## Mise en production
- [ ] **Essai sous RHEL 9** : scripts, services systemd et nginx prêts (`DEPLOIEMENT.md`, dossier `deploy/`), mais **jamais exécutés
      sur un vrai RHEL 9** (écrits et relus sous Windows : syntaxe, dépendances Linux et démarrage en mode production vérifiés).
      À faire : les lancer dans la VM, corriger ce qui échoue (SELinux, dépôts), refaire les essais Celery sous Linux,
      essayer les tests Playwright avec Chromium (`E2E_CHANNEL=chromium`).
- [ ] Serveur (VPS au Canada), Nginx, HTTPS, `SECRET_KEY` solide, sauvegardes de la base testées, journaux.
- [ ] Limitation des tentatives de connexion partagée entre processus (Redis), aujourd'hui en mémoire.
- [ ] Chiffrement du téléphone et de l'adresse dans la base (demande des droits super-utilisateur PostgreSQL ou un chiffrement applicatif).

## Fonctions prévues (cahier des charges, phases 2 et 3)
- [ ] Restaurer une catégorie depuis sa sauvegarde ZIP (aujourd'hui : copie lisible, sans import).
- [ ] Portail des coiffeuses indépendantes (inscription, portfolio privé), commissions et finance.
- [ ] Livraison à domicile, fidélité, vente au comptoir, application mobile.
- [ ] Produits : archivage au lieu de la suppression dès qu'il y aura des commandes.

## Fait
- [x] Admin : liste des utilisateurs avec coordonnées, promotions aux clientes consentantes (essai, désabonnement, adresse du salon), statut actif / désactivé et filtre « Statut » partout.
- [x] Rappels de rendez-vous (la veille et 2 h avant), envoi des messages et nettoyages par Celery (repli intégré sans Redis).
- [x] Prix final d'une demande sur mesure : proposition, lien de confirmation, alertes (site, navigateur, courriel/SMS en aperçu).
- [x] Agenda de la coiffeuse (« Mon agenda »).
- [x] Carrousel des photos et vidéos.
- [x] Changer la date ou l'heure d'un rendez-vous confirmé (cliente), avec alerte à la coiffeuse et à l'admin.
- [x] Pagination et filtres des listes (rendez-vous, prestations, produits, coiffeuses, messages, alertes).
- [x] Menu actif, cloche rouge, carrousel avec flèches, fenêtre de confirmation centrée, format des vidéos respecté.
- [x] Réservation en ligne (2 modes), calendrier, durée calculée, photos d'inspiration.
- [x] Profil client, export des données, droit à l'oubli.
- [x] Catégories, suppression/archivage, sauvegarde de catégorie, stock faible, avis de prix estimatif.
