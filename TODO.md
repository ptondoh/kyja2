# À faire — KYJA BEAUTÉ

Liste vivante des choses qui attendent un accès, une décision ou du temps. Les cases cochées sont faites.

## En attente d'accès externes (rien n'est envoyé pour de vrai tant qu'ils manquent)

- [~] **Resend (courriel)** : compte créé et **testé pour de vrai** (courriel d'essai et prix proposé par le worker, reçus). En mode essai
      (`EMAIL_FROM=onboarding@resend.dev`), Resend n'écrit **qu'à l'adresse du compte** (les autres sont refusés : « failed » après 3 essais) et
      Hotmail classe les messages en courrier indésirable. Reste : **un nom de domaine à vous**, à vérifier chez Resend (SPF/DKIM), puis
      `EMAIL_FROM=no-reply@votredomaine`. D'ici là, seuls les messages à l'adresse du compte partent.
  - [x] envoyer un vrai courriel de test et vérifier l'arrivée (fait : boîte Hotmail, dossier indésirables) ;
  - [ ] ajouter l'en-tête `List-Unsubscribe` aux courriels promotionnels (désabonnement en un clic dans Gmail/Outlook) ; le lien de désabonnement dans le message existe déjà.
- [~] **Twilio (SMS)** : compte d'**essai** créé et **testé pour de vrai** (SMS d'essai et prix proposé par le worker, reçus). Limites de l'essai :
      n'écrit qu'aux numéros **vérifiés** dans la console, préfixe « Sent from your Twilio trial account », expire après 30 jours.
      Reste, pour écrire à de vraies clientes : **passer au compte payant** (et un numéro canadien, vérification des numéros sans frais).
  - [x] envoyer un vrai SMS de test (fait) ;
  - [ ] **SMS trop long** : le prix proposé fait ~180 caractères (lien de 73 caractères) donc 2 messages, lien coupé. Raccourcir le texte et le jeton du lien ;
  - [ ] **numéros** : `normalize_phone` ajoute +1 aux 10 chiffres ; un numéro français tapé `06…` devient `+1 06…` (invalide). Refuser les indicatifs régionaux commençant par 0 ou 1 ;
  - [ ] une cliente doit **cocher « SMS » dans son profil** (désactivé par défaut) pour en recevoir ;
  - [ ] les messages vers les comptes de démonstration (`@demo.kyja`) échouent chez Resend (3 essais chacun) : les traiter comme non envoyables ;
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

## Prochaines fonctions (décidées, à faire dans cet ordre)

- [ ] **Validation des numéros de téléphone** (une seule règle `normalize_phone`, appliquée à l'inscription, au profil et à la saisie de l'admin) :
  - 10 chiffres : l'indicatif régional et l'indicatif de central ne commencent ni par 0 ni par 1 (sinon refusé) ; 11 chiffres commençant par 1 : mêmes règles ;
  - `+` suivi de 8 à 15 chiffres : numéro international accepté tel quel ; tout le reste refusé ;
  - message d'erreur clair à la saisie (« Au Canada et aux États-Unis, entrez 10 chiffres… Pour un autre pays, commencez par + et l'indicatif ») ;
  - le numéro reste enregistré tel que tapé, seul l'envoi utilise la forme `+1…` ; les anciens numéros ne sont pas modifiés, mais le profil explique
    « ce numéro n'est pas valide pour les SMS » ; tests des cas valides/invalides et des trois formulaires. À trancher : bibliothèque `phonenumbers` (tous les pays) ou règles maison.
- [ ] **SMS plus court** : texte du prix sans jour ni année, jeton du lien plus court (22 caractères, 128 bits) pour tenir en un seul SMS (voir Twilio plus haut).
- [ ] **Vérification par code du courriel et du téléphone à l'inscription**, **activable par l'administrateur** (Admin → Paramètres) :
  - deux interrupteurs indépendants : « vérifier le courriel par un code » et « vérifier le téléphone par un code » ; l'administrateur peut activer l'un, l'autre, les deux ou aucun ;
  - à l'inscription, un code à 6 chiffres est envoyé à l'adresse (courriel) ou au numéro (SMS) saisis ; la cliente le tape pour valider ;
  - sécurité : code stocké haché, valable 10 minutes, 5 essais maximum, renvoi limité (1 par minute), limite par adresse IP et par compte ;
  - nouvelles données : code, date d'expiration, essais, et « courriel vérifié le » / « téléphone vérifié le » sur la cliente ;
  - changer de courriel ou de téléphone dans le profil redemande un code (si l'interrupteur est actif) ;
  - à trancher : ce qu'une cliente non vérifiée peut faire (se connecter mais pas réserver ?), le cas des comptes existants (considérés vérifiés ?), les clientes créées par le salon
    (réservation par téléphone, sans mot de passe), et le coût : chaque code par SMS est un SMS facturé avec un compte Twilio payant (ne fonctionne qu'avec les numéros vérifiés en essai) ;
  - dépend de : Resend avec domaine (courriel vers de vraies clientes), Twilio payant (SMS), validation des numéros ci-dessus ; tests (dont Playwright), puis mise à jour de `PRD.md`, `ARCHITECTURE.md`, `README.md`.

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
