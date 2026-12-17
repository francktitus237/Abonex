# Abonex — Cahier des charges fonctionnel & technique

| | |
|---|---|
| **Version du document** | 2.0 |
| **Date de rédaction** | 17 décembre 2025 |
| **Version applicative** | 1.0.0 (Android, minSdk 26) |
| **Statut** | Version de référence — reflète le produit implémenté |
| **Classification** | Interne — Projet Abonex |

## Contrôle du document

### Historique des versions

| Version | Date | Auteur | Nature des modifications |
|---|---|---|---|
| 1.0 | Novembre 2025 | Équipe Abonex | Étude initiale du compte Entreprise (`doc_entreprise.txt`) |
| 2.0 | 17/12/2025 | Équipe Abonex | Réécriture complète : alignement sur le produit livré, inventaire API, modèle de données, exigences numérotées |

### Documents de référence

- `doc_entreprise.txt` — étude d'origine du compte Entreprise
- `README.md` — présentation produit et guide de démarrage
- `DEPLOYMENT.md` — procédure de mise en production
- `backend/README.md`, `mobile/README.md` — documentation par composant
- Code source : `backend/api/` (Django REST), `mobile/lib/` (Flutter)

---

## 1. Contexte et présentation du projet

### 1.1 Objet du document

Le présent cahier des charges définit les exigences **fonctionnelles**, **techniques** et **non fonctionnelles** de l'application Abonex. Il constitue le document de référence contractuel entre le maître d'ouvrage et l'équipe de réalisation. Il reflète l'état du produit **tel qu'implémenté** (version 1.0.0) et trace les évolutions restantes.

### 1.2 Présentation du produit

**Abonex** est une solution de gestion des dépenses récurrentes destinée aux entreprises (TPE/PME), aux indépendants et aux foyers. Elle centralise toutes les obligations de paiement — abonnements, factures (eau, électricité, télécom, internet), loyers, salaires, assurances, logiciels, événements et rendez-vous — calcule les dépenses dans la devise locale de l'utilisateur, alerte avant chaque échéance et réduit la saisie manuelle grâce à l'import de fichiers et aux intégrations fournisseurs.

Le compte **Entreprise** transforme Abonex en outil de pilotage : workflow d'approbation des paiements, départements et budgets par centre de coûts, journal d'audit, gestion de la paie, fiches fournisseurs, prévision de trésorerie et exports professionnels (CSV, Excel, PDF).

### 1.3 Enjeux métier

- **Fiabiliser** le paiement des obligations récurrentes : zéro échéance oubliée, zéro pénalité de retard.
- **Centraliser** la visibilité des dépenses : un seul tableau de bord, une seule devise de référence, un historique complet.
- **Contrôler** les dépenses en organisation : déclaration, validation, traçabilité — sans outil comptable lourd.
- **Réduire la saisie** : import CSV, agrégation bancaire PSD2, connecteurs fournisseurs, catalogue local.

### 1.4 Utilisateurs cibles

| Segment | Profil | Besoin principal |
|---|---|---|
| Foyers / particuliers | Chef de famille, colocation | Ne plus rater une échéance ; « reste à vivre » |
| Indépendants | Freelances, professions libérales | Suivre abonnements pro, multi-devises, rappels |
| TPE/PME | Afrique francophone en priorité (Cameroun…) | Pilotage des dépenses, validation, paie simple, trésorerie |
| Associations / ONG | Trésorier, coordinateur | Mêmes fonctions entreprise, vocabulaire adapté |

### 1.5 Périmètre du projet

**Composants livrés :**

| Composant | Technologie | Emplacement |
|---|---|---|
| API REST | Django 5.2 / DRF 3.16 — JWT (SimpleJWT) | `backend/` |
| Application mobile | Flutter (Dart) — Android 8.0+ (API 26) | `mobile/` |
| Infrastructure | Docker Compose : nginx + gunicorn + PostgreSQL 17 | `backend/docker-compose.yml` |
| Intégration continue | GitHub Actions : tests + build APK | `.github/workflows/apk.yml` |

**Hors périmètre (version 1.0) :** application iOS, application web, paiement depuis l'application (Mobile Money direct), mode hors-ligne, multi-entités consolidées, connecteurs comptables (Odoo, Sage…).

### 1.6 Glossaire

| Terme | Définition |
|---|---|
| Échéance | Obligation de paiement récurrente ou ponctuelle (abonnement, facture, loyer, salaire, rendez-vous) |
| Espace (Workspace) | Conteneur de données isolé : un compte personnel ou une organisation |
| Membership | Lien utilisateur ↔ espace : rôle, statut et permissions personnalisées |
| Déclaration de paiement | Paiement saisi par un Assistant, en attente de validation (`pending`) |
| Verdict | Décision du propriétaire/gestionnaire : `approved` ou `rejected` |
| Centre de coûts | Département utilisé pour le pilotage budgétaire |
| Payroll item | Élément variable de paie : prime, avance, retenue, heure sup., cotisation, impôt |
| Justificatif | Pièce jointe (photo/PDF) rattachée à une échéance ou à un paiement |
| Connecteur | Intégration à un fournisseur (OVH, Stripe…) : synchronise services et factures |
| Powens | Agrégateur bancaire PSD2 — détection automatique des prélèvements |
| TOTP | Time-based One-Time Password — second facteur d'authentification |
| FCM | Firebase Cloud Messaging — notifications push Android |

---

## 2. Types de compte et plans tarifaires

### 2.1 Personnel vs Entreprise

Le type de compte (`Workspace.kind`) est choisi à l'inscription. Le changement ultérieur est **réservé au propriétaire** (`PATCH workspace/setup/`).

| Dimension | Personnel | Entreprise |
|---|---|---|
| Usage | Individuel ou familial | Organisation avec membres et rôles |
| Profil | Pays, devise, budget | + raison sociale, NIU/RCCM/SIRET, secteur, taille |
| Gouvernance | — | Départements, budgets, approbations, audit |
| Paie | Optionnelle (employé de maison) | Module complet : bulletins, paie groupée, portail |
| Rôles | Simples | 4 rôles + permissions personnalisées |
| Rapports | Catégories, prévisions | + départements, fournisseurs, exports |

### 2.2 Profil société (entreprise)

- `legal_name` — raison sociale affichée sur rapports et exports
- `tax_id` — numéro fiscal : NIU (Cameroun), RCCM, SIRET…
- `sector` — secteur d'activité · `size` — taille : solo | tpe | pme | eti
- Le nom d'affichage `name` reste librement éditable.

### 2.3 Plans tarifaires

Trois offres (`Workspace.plan` : `free` | `pro` | `business`, ordonnées). Catalogue exposé par `GET /plans/` ; bascule réservée au propriétaire (`PATCH /workspace/plan/`). Le verrouillage est appliqué par `_require_plan()` → réponse **402 Payment Required**.

| Plan | Prix catalogue | Fonctions incluses |
|---|---|---|
| **Free** | 0 € | Échéances & rappels · multi-devises · notifications app fermée |
| **Pro** | 4,99 €/mois | + Départements & budgets · exports Excel/PDF · justificatifs · trésorerie |
| **Business** | 14,99 €/mois | + Employés & paie · fournisseurs · webhooks · rôles personnalisés · 2FA |

*Note : la bascule de plan est actuellement directe — aucune passerelle de paiement n'est branchée (checkout à connecter : Stripe, Mobile Money). Le verrouillage 402 n'est appliqué aujourd'hui qu'aux webhooks.*

---

## 3. Spécifications fonctionnelles

Chaque exigence est identifiée par un code **F-XXX-nn**. Statut : ✅ livré · 🚧 partiel · ⏳ planifié. Priorité selon MoSCoW.

### 3.1 Comptes et authentification

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-AUT-01 | Inscription par e-mail + mot de passe ; création automatique d'un espace « Espace de {prénom} » | Must | ✅ |
| F-AUT-02 | Connexion JWT : access token 30 min + refresh 30 jours, rotation et blacklist | Must | ✅ |
| F-AUT-03 | Vérification d'e-mail par lien signé (`auth/verify/<uid>/<token>/`) ; renvoi possible | Must | ✅ |
| F-AUT-04 | Mot de passe oublié → e-mail de réinitialisation (`forgot/` + `reset/`) | Must | ✅ |
| F-AUT-05 | Changement de mot de passe authentifié (`password/change/`) | Must | ✅ |
| F-AUT-06 | 2FA TOTP optionnelle : setup → enable → login en 2 étapes (pré-jeton signé + code) | Should | ✅ |
| F-AUT-07 | Photo de profil (avatar uploadé, validation type/taille côté vue) | Could | ✅ |
| F-AUT-08 | Langue du compte (FR/EN) persistée côté profil | Must | ✅ |
| F-AUT-09 | Enregistrement du jeton FCM (`POST devices/`) — socle du push distant | Should | 🚧 |
| F-AUT-10 | Déconnexion : révocation du refresh token | Must | ✅ |
| F-AUT-11 | Anti force brute : throttling login 10/min, password 5/min | Must | ✅ |
| F-AUT-12 | Verrouillage biométrique local (empreinte/Face ID) à l'ouverture de l'app | Should | ✅ |
| F-AUT-13 | Contrôle de version applicative (`meta/app-version/` + bouton de mise à jour) | Could | ✅ |
| F-AUT-14 | Liste des appareils connectés + déconnexion à distance | Could | ⏳ |
| F-AUT-15 | 2FA obligatoire au choix de l'entreprise ; politique de mot de passe | Could | ⏳ |

### 3.2 Espaces de travail et membres

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-ESP-01 | Configuration initiale : pays, devise principale, devises secondaires (max 2-3), budget mensuel | Must | ✅ |
| F-ESP-02 | Multi-espaces : un utilisateur appartient à plusieurs espaces (compte perso + entreprise) | Must | ✅ |
| F-ESP-03 | Bascule d'espace actif (`memberships/<id>/activate/`) + sélecteur dans le Profil | Must | ✅ |
| F-ESP-04 | Invitations par e-mail avec jeton ; acceptation confirmée par l'invité | Must | ✅ |
| F-ESP-05 | Suspension/révocation de membre (statut active/suspended) sans suppression du compte | Must | ✅ |
| F-ESP-06 | Retrait de membre et gestion des utilisateurs (`users/`, `users/<id>/`) | Must | ✅ |
| F-ESP-07 | Permissions personnalisées par membre : `employees`, `payments`, `budgets`, `audit` | Should | ✅ |
| F-ESP-08 | Changement du type de compte réservé au propriétaire | Must | ✅ |
| F-ESP-09 | Nom de l'espace librement éditable | Must | ✅ |
| F-ESP-10 | Multi-entités (filiales/agences) avec vue consolidée | Could | ⏳ |

### 3.3 Échéances (abonnements)

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-ECH-01 | Cycles : mensuel, trimestriel, annuel, quotidien, hebdomadaire, ponctuel (`once`) | Must | ✅ |
| F-ECH-02 | Champs : nom, fournisseur, montant, devise, catégorie, dates début/fin, heure, pays, description, URL de paiement, drapeau « partagé » | Must | ✅ |
| F-ECH-03 | 10 catégories : logiciels, loyers, assurances, télécom, énergie, eau, salaires, transport, événement, autre | Must | ✅ |
| F-ECH-04 | Saisie rétroactive : prochaine occurrence calculée automatiquement | Must | ✅ |
| F-ECH-05 | Statuts recalculés à la lecture : `paid`, `dueSoon`, `overdue` ; un `once` payé est terminal | Must | ✅ |
| F-ECH-06 | Suppression douce : `archived_at` conserve l'historique de paiements | Must | ✅ |
| F-ECH-07 | Rattachement entreprise : département, responsable assigné (reçoit les rappels), préavis de résiliation | Should | ✅ |
| F-ECH-08 | Import CSV en masse (`subscriptions/bulk/`, 500 lignes max) | Should | ✅ |
| F-ECH-09 | Historique de paiements par échéance (`subscriptions/<id>/history/`) | Must | ✅ |
| F-ECH-10 | Commentaires d'équipe par échéance | Could | ✅ |
| F-ECH-11 | Catégories entreprise supplémentaires (taxes, fournitures, marketing, carburant, maintenance…) | Could | ⏳ |
| F-ECH-12 | Flag « abonnement inutilisé / à résilier » décidé par le responsable | Could | ⏳ |
| F-ECH-13 | Escalade : relance du manager si échéance non payée à J+1 | Should | ⏳ |

### 3.4 Paiements et workflow d'approbation

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-PAY-01 | Paiement réel : montant payé (`amount_paid`, partiel possible), mode (Mobile Money, Orange Money, virement, espèces, carte, chèque, autre), référence de transaction | Must | ✅ |
| F-PAY-02 | Statuts : `pending` (déclaré) → `approved` \| `rejected` + motif, validateur tracé | Must | ✅ |
| F-PAY-03 | L'Assistant déclare un paiement → statut `pending` automatique | Must | ✅ |
| F-PAY-04 | Verdict propriétaire/gestionnaire : `payments/<id>/verdict/` (approve/reject + motif) | Must | ✅ |
| F-PAY-05 | Seuil d'approbation (`approval_threshold`) : au-delà, validation obligatoire | Should | ✅ |
| F-PAY-06 | File des validations en attente (`payments/` + écran dédié) | Must | ✅ |
| F-PAY-07 | Justificatifs : photo reçu / PDF facture sur échéance ou paiement (`attachments/`) | Should | ✅ |
| F-PAY-08 | Notification au demandeur lors du verdict | Should | ⏳ |
| F-PAY-09 | Écart prévu/réel mis en évidence et pénalités de retard repérées | Could | 🚧 |

### 3.5 Tableau de bord et pilotage

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-TAB-01 | Montants du mois : dépensé, reste à payer, consommation budgétaire, retards | Must | ✅ |
| F-TAB-02 | Budget mensuel global éditable (`workspace/budget/`) | Must | ✅ |
| F-TAB-03 | Répartition par catégorie ; totaux convertis dans la devise de base | Must | ✅ |
| F-TAB-04 | Insights : total mensuel équivalent, doublons, alternatives moins chères, « reste à vivre » | Should | ✅ |
| F-TAB-05 | Rapports : répartition, prévisions 6 mois ; calendrier des échéances | Must | ✅ |
| F-TAB-06 | Tableaux de bord par rôle (directeur / comptable / employé) | Could | 🚧 |
| F-TAB-07 | Vocabulaire entreprise : « marge budgétaire » vs « reste à vivre » | Could | ⏳ |

### 3.6 Gouvernance (compte entreprise)

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-GOV-01 | Départements / centres de coûts avec responsable ; échéances et employés rattachés | Must | ✅ |
| F-GOV-02 | Budgets par catégorie OU par département, seuil d'alerte configurable (80 % par défaut) | Must | ✅ |
| F-GOV-03 | Journal d'audit : create/update/delete/pay/approve/reject/role_change/member_remove/kind_change/budget_change — valeurs avant/après | Must | ✅ |
| F-GOV-04 | Consultation de l'audit réservée au propriétaire (écran dédié) | Must | ✅ |
| F-GOV-05 | Responsable d'échéance assigné, destinataire des rappels | Should | ✅ |
| F-GOV-06 | Rôles personnalisés : permissions à la carte par membre | Should | ✅ |
| F-GOV-07 | Escalade automatique en cas de non-paiement | Should | ⏳ |

### 3.7 Paie et RH (entreprise)

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-RH-01 | Fiche employé : nom, poste, salaire, devise, jour de paie, actif, embauche, contrat, département, coordonnées de versement | Must | ✅ |
| F-RH-02 | Échéance « Paie — Nom » mensuelle générée automatiquement et synchronisée | Must | ✅ |
| F-RH-03 | Confidentialité : salaires visibles du seul propriétaire ; lignes `payroll` exclues pour les autres rôles | Must | ✅ |
| F-RH-04 | Éléments de paie par période : prime, avance, retenue, heures sup., cotisation, impôt | Must | ✅ |
| F-RH-05 | Bulletin de paie PDF par employé et période (`employees/<id>/payslip/`) | Must | ✅ |
| F-RH-06 | Paie groupée : payer tous les salaires du mois en une action (`employees/pay-all/`) | Should | ✅ |
| F-RH-07 | Portail employé : compte utilisateur lié, consultation de ses seuls bulletins (`employees/me/payslip/`) | Should | ✅ |
| F-RH-08 | Cotisations paramétrables (CNPS…) — taux à valider par un comptable, jamais codés en dur | Could | 🚧 |
| F-RH-09 | Historique de paie par employé et paliers de salaire dans le temps | Could | 🚧 |

### 3.8 Fournisseurs et contrats

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-FOU-01 | Fiches fournisseurs : contact, téléphone, e-mail, mode de règlement, délai de paiement, préavis, notes | Must | ✅ |
| F-FOU-02 | Catalogue par pays : autocomplétion fournisseurs locaux (ENEO, Camwater, Orange, MTN…) et internationaux | Should | ✅ |
| F-FOU-03 | Préavis de résiliation sur échéance : alerte « résilier avant le… » | Should | ✅ |
| F-FOU-04 | Détection des doublons d'abonnements | Should | ✅ |
| F-FOU-05 | Pièce jointe du contrat sur la fiche fournisseur | Could | 🚧 |
| F-FOU-06 | Total dépensé par fournisseur et liste de ses échéances | Should | 🚧 |

### 3.9 Trésorerie

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-TRE-01 | Prévision : solde de départ + échéances projetées → solde final, solde minimum, première date « solde insuffisant » (horizon ≤ 365 j) | Must | ✅ |
| F-TRE-02 | Montants multi-devises convertis dans la devise de base | Must | ✅ |
| F-TRE-03 | Import de relevé CSV (Mobile Money, banque) : rapprochement par similarité de nom → paiement validé | Should | ✅ |
| F-TRE-04 | « À recevoir » : factures clients et loyers perçus → trésorerie nette | Could | ⏳ |
| F-TRE-05 | Intégration API Mobile Money directe (au-delà de l'import CSV) | Could | ⏳ |

### 3.10 Multi-devises et international

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-DEV-01 | Pays, devise principale et devises secondaires au premier démarrage | Must | ✅ |
| F-DEV-02 | Suggestion automatique devise/langue selon le pays | Should | ✅ |
| F-DEV-03 | Taux de change en ligne (`rates/`), cache 12 h, repli public | Must | ✅ |
| F-DEV-04 | Totaux toujours affichés dans la devise de base — aucun mélange de devises | Must | ✅ |
| F-DEV-05 | Couverture : Afrique francophone/anglophone, UE, Amériques, Asie | Must | ✅ |
| F-DEV-06 | Interface FR/EN extensible (`app_strings.dart`) | Must | ✅ |

### 3.11 Notifications et rappels

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-NOT-01 | Rappels locaux : J-14, J-7, J-3, J-2, J-1, J (jours configurables, défaut 14/7/3/2/1/0) | Must | ✅ |
| F-NOT-02 | Heure de rappel configurable (défaut 9 h) | Must | ✅ |
| F-NOT-03 | Alarme plein écran avec sonnerie le jour J ; canaux Android dédiés | Must | ✅ |
| F-NOT-04 | Notifications conservées après redémarrage du téléphone | Must | ✅ |
| F-NOT-05 | Résumé hebdomadaire local « liste à jour ? » | Could | ✅ |
| F-NOT-06 | Centre de notifications dans l'app | Should | ✅ |
| F-NOT-07 | E-mails : invitations, vérification, reset mot de passe, rapport mensuel | Must | ✅ |
| F-NOT-08 | Push FCM distant (token enregistré, envoi serveur à brancher) | Should | 🚧 |
| F-NOT-09 | SMS et WhatsApp en complément du push | Could | ⏳ |
| F-NOT-10 | Notification au demandeur quand sa déclaration est validée/refusée | Should | ⏳ |

### 3.12 Exports et reporting

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-EXP-01 | Export CSV des échéances et paiements | Must | ✅ |
| F-EXP-02 | Export Excel (XLSX) — openpyxl | Should | ✅ |
| F-EXP-03 | Export PDF — reportlab, en-tête société | Should | ✅ |
| F-EXP-04 | Rapport mensuel envoyé par e-mail (`report/monthly/send/`) | Should | ✅ |
| F-EXP-05 | Export « comptable » : journal des paiements | Could | 🚧 |

### 3.13 Intégrations et automatisation

| Réf. | Exigence | Priorité | Statut |
|---|---|---|---|
| F-INT-01 | Connecteurs fournisseurs extensibles : OVH, IONOS, Hetzner, DigitalOcean, Vultr, UpCloud, Linode, Cloudflare, Gandi, GoDaddy, Namecheap, Stripe, Mollie, Paddle, GoCardless | Should | ✅ |
| F-INT-02 | Agrégation bancaire Powens (PSD2) : webview OAuth, détection des prélèvements récurrents | Should | ✅ |
| F-INT-03 | Comptes connectés : re-synchronisation en un tap, identifiants chiffrés Fernet | Must | ✅ |
| F-INT-04 | Webhooks sortants signés (`X-Abonex-Secret`) sur payment/subscription/overdue — plan Business | Should | ✅ |
| F-INT-05 | API publique avec jetons par espace | Could | ⏳ |
| F-INT-06 | Connecteurs comptables : Odoo, Zoho Books, Sage | Could | ⏳ |
| F-INT-07 | OCR de factures PDF/photo (montant, fournisseur, échéance) | Could | ⏳ |

---

## 4. Rôles et permissions

Quatre rôles appliqués **côté serveur** — les contrôles Flutter ne font que masquer l'interface. Un rôle personnalisé peut ajouter des capacités (`custom_permissions`) au-delà du rôle de base.

| Action | Lecteur | Assistant | Gestionnaire | Propriétaire |
|---|---|---|---|---|
| Voir les échéances (hors paie) | ✓ | ✓ | ✓ | ✓ |
| Déclarer un paiement | — | ✓ → pending | ✓ | ✓ |
| Créer / modifier une échéance | — | — | ✓ | ✓ |
| Supprimer une échéance | — | — | — | ✓ |
| Valider / refuser un paiement | — | — | ✓ | ✓ |
| Employés (montants masqués) | — | — | lecture + création | ✓ |
| Salaires / lignes payroll | — | — | — | ✓ |
| Budgets, départements, webhooks | — | — | ✓ | ✓ |
| Audit, plan, type de compte | — | — | — | ✓ |
| Capacités personnalisées | sur attribution | sur attribution | ✓ | ✓ |

Capacités personnalisées attribuables : `employees`, `payments`, `budgets`, `audit` — éditées via `PATCH memberships/<id>/permissions/` (propriétaire).

---

## 5. Modèle de données

Seize entités principales (PostgreSQL en production, SQLite en développement).

### Workspace
Organisation ou compte personnel — racine de toutes les données.

| Champ | Type | Description |
|---|---|---|
| name | CharField(120) | Nom affiché, éditable |
| kind | CharField | personal \| business |
| country / default_currency | CharField | Pays ISO + devise de base |
| extra_currencies | JSONField | Devises secondaires (max 2-3) |
| configured | BooleanField | Onboarding terminé |
| monthly_budget | Decimal | Budget mensuel global |
| approval_threshold | Decimal | Seuil d'approbation des paiements |
| plan | CharField | free \| pro \| business |
| legal_name / tax_id / sector / size | CharField | Profil société (entreprise) |

### Profile
Rôle métier et préférences attachés au User Django.

| Champ | Type | Description |
|---|---|---|
| user / workspace | OneToOne / FK | Compte et espace actif |
| role | CharField | owner \| manager \| assistant \| viewer |
| language | CharField(8) | fr par défaut |
| totp_secret / totp_enabled | CharField / Bool | 2FA TOTP |
| avatar | FileField | Photo de profil |
| email_verified | BooleanField | Adresse confirmée par lien |
| fcm_token | CharField(255) | Jeton push du dernier appareil |

### Membership
Registre des espaces accessibles à un utilisateur (multi-espaces).

| Champ | Type | Description |
|---|---|---|
| user / workspace | FK + unique | Un lien par couple utilisateur-espace |
| role | CharField | Rôle dans CET espace |
| status | CharField | active \| suspended |
| custom_permissions | CharField(200) | CSV : employees, payments, budgets, audit |

### Invitation
Invitation e-mail → rôle dans un espace (workspace+email unique, token unique, statut pending/accepted, invited_by).

### ProviderConnection
Compte externe connecté — `credentials_encrypted` chiffré Fernet.

### Subscription
Échéance récurrente ou ponctuelle.

| Champ | Type | Description |
|---|---|---|
| owner / workspace | FK | Créateur et espace |
| name / provider / description | CharField | Identification et note libre |
| category / cycle / status | CharField | 10 catégories · 6 cycles · 3 statuts |
| amount / currency | Decimal / CharField(8) | Montant et devise |
| start_date / next_due_date / due_time / end_date | Dates | Début, prochaine échéance, heure, fin |
| country | CharField(2) | Pays où le service est actif |
| is_shared / payment_url | Bool / URL | Charge du foyer, lien de paiement |
| archived_at | DateTime | Suppression douce |
| department / assignee / notice_period_days | FK / FK / int | Pilotage entreprise |

### Payment
Paiement réel + workflow d'approbation.

| Champ | Type | Description |
|---|---|---|
| subscription / workspace / recorded_by | FK | Échéance, espace, déclarant |
| amount | Decimal | Montant prévu de l'échéance |
| amount_paid | Decimal (null) | Montant réellement payé — partiel possible |
| method / reference | CharField | momo \| om \| virement \| especes \| carte \| cheque \| autre |
| status | CharField | pending \| approved \| rejected |
| approved_by / rejection_reason | FK / CharField | Validateur et motif |
| due_date / paid_at | Date / DateTime | Échéance couverte et date d'enregistrement |

### Employee
Employé d'un espace entreprise — sa paie génère une échéance mensuelle.

| Champ | Type | Description |
|---|---|---|
| name / position | CharField | Identité et fonction |
| salary / currency / pay_day | Decimal / CharField / int | Rémunération et jour de paie |
| active / subscription | Bool / OneToOne | Actif ↔ échéance payroll générée |
| hire_date / contract / department | Date / CharField / FK | Fiche enrichie |
| payment_info | CharField(255) | Coordonnées de versement (MoMo, RIB) |
| user | OneToOne (null) | Compte lié — portail employé |

### PayrollItem
Élément variable de paie : `kind` = bonus | advance | deduction | overtime | contribution | tax ; `period` = YYYY-MM.

### Department
Département / centre de coûts — `name`, `manager` (responsable).

### Budget
Budget par catégorie OU par département — `amount`, `alert_threshold` (80 % par défaut).

### Supplier
Fournisseur / contrat — contact, téléphone, e-mail, `payment_method`, `payment_terms_days`, `notice_period_days`, notes.

### Attachment
Justificatif rattaché à une échéance OU à un paiement — `file`, `name`, `uploaded_by`.

### Comment
Commentaire d'équipe sur une échéance — `text` (1000), `author`.

### Webhook
Notification sortante (plan Business) — `url`, `secret`, `events` (payment | subscription | overdue), `active`.

### AuditLog
Traçabilité — `actor`, `action`, `object_type`, `object_repr`, `before`/`after` JSON.

---

## 6. Référence API

Base : `/api/v1`. Authentification : `Authorization: Bearer <access_token>`. 68 endpoints.

### 6.1 Authentification et compte

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| POST | auth/register/ | public | Inscription + création de l'espace |
| POST | auth/login/ | public | Connexion → tokens JWT (ou pré-jeton 2FA) |
| POST | auth/token/refresh/ | public | Renouvellement de l'access token |
| POST | auth/logout/ | connecté | Révocation du refresh token |
| GET/PATCH/DEL | auth/me/ | connecté | Profil : lecture, modification, suppression |
| POST | auth/password/change/ | connecté | Changement de mot de passe |
| POST | auth/password/forgot/ | public | Demande de réinitialisation |
| POST | auth/password/reset/ | public | Réinitialisation par jeton |
| GET | auth/verify/<uid>/<token>/ | public | Vérification d'e-mail |
| POST | auth/verify/resend/ | connecté | Renvoi du lien de vérification |
| POST | auth/2fa/setup/ · enable · disable | connecté | Cycle de vie TOTP |
| POST | auth/2fa/verify/ | public* | Vérification du code (login 2e étape) |
| POST | devices/ | connecté | Enregistrement du jeton FCM |
| GET | meta/app-version/ | connecté | Dernière version publiée |

### 6.2 Espace, membres et invitations

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| PATCH | workspace/setup/ | owner* | Pays, devises, kind |
| GET/PATCH | workspace/budget/ | owner+manager | Budget mensuel |
| PATCH | workspace/plan/ | owner | Changement d'offre |
| GET | plans/ | connecté | Catalogue des offres |
| GET | memberships/ | connecté | Espaces accessibles |
| POST | memberships/<id>/activate/ | membre | Bascule d'espace actif |
| PATCH | memberships/<id>/permissions/ | owner | Permissions personnalisées |
| GET | users/ | connecté | Membres de l'espace |
| GET/PATCH/DEL | users/<id>/ | owner | Gestion d'un membre |
| GET/POST | invites/ | owner+manager | Invitations par e-mail |
| POST | invites/accept/ | public* | Acceptation par jeton |

### 6.3 Échéances, paiements, commentaires

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| GET/POST | subscriptions/ | selon action | Liste et création |
| GET/PATCH/DEL | subscriptions/<id>/ | §4 | Détail, modification, archivage |
| POST | subscriptions/bulk/ | owner+manager | Import CSV en masse |
| GET | subscriptions/<id>/history/ | connecté | Historique de paiements |
| GET/POST | subscriptions/<id>/comments/ | connecté | Commentaires |
| DELETE | comments/<id>/ | auteur/owner | Suppression |
| GET | payments/ | owner+manager+cap | Déclarations en attente |
| POST | payments/<id>/verdict/ | owner+manager+cap | Approbation / refus |
| GET/POST | attachments/ | connecté | Justificatifs (multipart) |
| DELETE | attachments/<id>/ | owner+manager | Suppression d'une pièce |

### 6.4 Pilotage : départements, budgets, audit, trésorerie

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| GET/POST | departments/ | owner+manager | Centres de coûts |
| GET/PATCH/DEL | departments/<id>/ | owner+manager | Détail |
| GET/POST | budgets/ | owner+manager+cap | Budgets |
| GET/PATCH/DEL | budgets/<id>/ | owner+manager+cap | Détail |
| GET | audit/ | owner+cap | Journal d'audit |
| GET | treasury/ | connecté | Prévision de trésorerie |
| GET | insights/ | connecté | Recommandations intelligentes |

### 6.5 Paie, fournisseurs, RH

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| GET/POST | employees/ | owner (+manager limité) | Employés |
| GET/PATCH/DEL | employees/<id>/ | owner | Fiche employé |
| GET | employees/<id>/payslip/ | owner | Bulletin de paie PDF |
| GET | employees/me/payslip/ | employé lié | Portail employé |
| POST | employees/pay-all/ | owner | Paie groupée du mois |
| GET/POST | payroll-items/ | owner | Éléments de paie |
| DELETE | payroll-items/<id>/ | owner | Suppression d'un élément |
| GET/POST | suppliers/ | owner+manager | Fournisseurs |
| GET/PATCH/DEL | suppliers/<id>/ | owner+manager | Fiche fournisseur |

### 6.6 Exports, imports, intégrations

| Méthode | Endpoint | Rôle | Description |
|---|---|---|---|
| GET | export/csv/ · export/xlsx/ · export/pdf/ | connecté | Exports |
| POST | report/monthly/send/ | owner+manager | Rapport mensuel par e-mail |
| POST | import/transactions/ | owner+manager | Import de relevé (CSV multipart) |
| GET | providers/catalog/ | connecté | Catalogue fournisseurs par pays |
| GET | rates/ | connecté | Taux de change |
| GET | connectors/ | connecté | Connecteurs disponibles |
| POST | connectors/<slug>/sync/ | owner+manager | Synchronisation |
| GET/POST | connectors/powens/login · callback | connecté | OAuth Powens |
| GET | connections/ | connecté | Comptes connectés |
| POST/DELETE | connections/<id>/resync · <id> | owner+manager | Re-sync / déconnexion |
| GET/POST | webhooks/ | owner+manager · Business | Webhooks sortants |
| GET/PATCH/DEL | webhooks/<id>/ | owner+manager · Business | Détail webhook |

---

## 7. Interface mobile — écrans

Navigation : 5 onglets (Accueil, Abonnements, Calendrier, Rapports, Profil) + routes secondaires. Router `go_router`, état `flutter_bloc` (Cubit).

| Route | Écran | Contenu |
|---|---|---|
| /splash | Splash | Restauration de session, redirection |
| /onboarding | Premier démarrage | Pays, langue, devise, type de compte |
| /login · /register | Authentification | Connexion (2FA), inscription, reset |
| /invite | Invitation | Acceptation par jeton |
| / | Accueil | Dépensé, reste à payer, budget, retards, prochaines échéances |
| /subscriptions | Abonnements | Liste filtrable, création, détail, déclaration |
| /calendar | Calendrier | Vue mensuelle des échéances |
| /reports | Rapports | Répartition, prévisions 6 mois |
| /profile | Profil | Compte, espaces (sélecteur), réglages, entrées entreprise |
| /users | Membres | Rôles, permissions personnalisées, invitations |
| /notifications | Notifications | Centre de notifications |
| /pending-payments | Validations | Déclarations à valider/refuser |
| /audit | Journal d'audit | Actions tracées (propriétaire) |
| /governance | Gouvernance | Départements, budgets, webhooks |
| /integrations | Intégrations | Connecteurs, Powens, comptes connectés |
| /employees | Employés | Fiches, bulletins PDF, paie groupée |

---

## 8. Architecture technique

### 8.1 Vue d'ensemble

```
┌────────────┐   HTTPS/JSON    ┌──────────────┐   SQL   ┌──────────────┐
│ App Flutter│ ◄────────────► │  nginx →      │ ◄─────► │ PostgreSQL 17 │
│  (Android) │    /api/v1     │  gunicorn     │         │               │
└────────────┘                │  Django/DRF   │         └──────────────┘
                              └──────┬───────┘
                                     │ secrets chiffrés Fernet
                              ┌──────▼───────┐
                              │ Connecteurs  │ OVH, Stripe, Powens…
                              └──────────────┘
```

### 8.2 Backend

- Django 5.2.5 + DRF 3.16.1, SimpleJWT 5.5.1 (rotation + blacklist)
- psycopg 3 (PostgreSQL), cryptography (Fernet), openpyxl, reportlab, gunicorn
- Permissions dédiées : `IsOwner`, `IsOwnerOrManager`, `SubscriptionPermission`, `EmployeePermission`, `has_cap()`
- Throttling scoped : login 10/min, password 5/min
- ~3 200 lignes de vues, 68 endpoints, journal d'audit centralisé
- `seed.py` : données de démonstration ; `smoke_test.py` : test bout en bout

### 8.3 Mobile

- Flutter — `com.abonex.abonex`, version 1.0.0+1, minSdk 26
- Architecture par fonctionnalité en couches data / domain / presentation
- `flutter_bloc` (Cubit), `go_router`, `dio`, `getIt`, `local_auth` (biométrie)
- Notifications locales programmées (`zonedSchedule`), alarme plein écran, sons d'alarme en assets

### 8.4 Production

- docker-compose : nginx (reverse proxy, TLS) → gunicorn (3 workers) → PostgreSQL 17
- Migrations automatiques au démarrage, healthcheck `/health/`
- Sauvegarde : `pg_dump` ; secrets en variables d'environnement
- CI GitHub Actions : tests backend + build APK à chaque push

---

## 9. Exigences non fonctionnelles

| Réf. | Exigence | Critère / valeur |
|---|---|---|
| NF-PER-01 | Cache des taux de change | 12 heures, repli public |
| NF-PER-02 | Timeout envoi webhooks | 5 s — jamais bloquant |
| NF-PER-03 | Limite import CSV | 500 lignes par fichier |
| NF-SEC-01 | JWT | access 30 min · refresh 30 j · rotation + blacklist |
| NF-SEC-02 | Throttling | login 10/min · password 5/min |
| NF-SEC-03 | Chiffrement secrets | Fernet (credentials + tokens Powens) |
| NF-SEC-04 | Transport | HTTPS, HSTS, ALLOWED_HOSTS, CORS/CSRF |
| NF-SEC-05 | 2FA | TOTP optionnelle par compte |
| NF-SEC-06 | Confidentialité salaires | payroll exclu des listes non-owner |
| NF-CMP-01 | Android | minSdk 26 (Android 8.0) — iOS hors périmètre |
| NF-CMP-02 | Langues | Français + anglais, extensible |
| NF-RLB-01 | Disponibilité | healthcheck /health/, 3 workers gunicorn |
| NF-RLB-02 | Notifications | locales — survivent au redémarrage ; push FCM à brancher |
| NF-DTA-01 | Sauvegarde | pg_dump PostgreSQL, volume persistant |
| NF-DTA-02 | Conformité | protection des données personnelles à vérifier localement |

---

## 10. Sécurité

- **Authentification** : JWT courts, rotation + blacklist, 2FA TOTP, vérification d'e-mail, throttling
- **Autorisation** : permissions côté serveur sur chaque vue — jamais uniquement masquage d'interface
- **Confidentialité** : salaires réservés au propriétaire ; catégorie payroll exclue pour les autres rôles
- **Chiffrement** : secrets fournisseurs et tokens Powens chiffrés Fernet ; webhooks signés `X-Abonex-Secret`
- **Traçabilité** : journal d'audit exhaustif
- **Transport** : HTTPS, HSTS, ALLOWED_HOSTS, CORS et CSRF restreints
- **Application** : verrouillage biométrique local optionnel

---

## 11. Critères d'acceptation et recette

| Réf. | Scénario | Critère de succès |
|---|---|---|
| CA-01 | Inscription → onboarding → création d'échéance | Échéance visible au dashboard, rappel programmé |
| CA-02 | Assistant déclare un paiement | Statut pending ; verdict owner → approved |
| CA-03 | Déclaration > seuil d'approbation | Passage obligatoire en pending |
| CA-04 | Lecteur liste les employés | 403 — salaires jamais exposés hors owner |
| CA-05 | Import de relevé MoMo CSV | Rapprochements → paiements approved |
| CA-06 | Archivage d'une échéance | Sortie des listes ; historique conservé |
| CA-07 | Changement de type par non-owner | 403 — réservé au propriétaire |
| CA-08 | Webhook sur plan Free | 402 Payment Required |
| CA-09 | Bulletin de paie PDF | Salaire + éléments agrégés ; portail limité à soi |
| CA-10 | Trésorerie 90 j avec solde de départ | Solde min et date « insuffisant » retournés |

---

## 12. Contraintes, risques et feuille de route

### 12.1 Contraintes

- Marché prioritaire Afrique francophone : Mobile Money avant agrégation bancaire classique ; vocabulaire fiscal local (NIU, CNPS)
- Powens production exige un accord PSD2 validé ; le sandbox fonctionne immédiatement
- Taux de cotisations non codés en dur — validation par un comptable requise
- Un seul jeton FCM par utilisateur (dernier appareil connecté)

### 12.2 Risques identifiés

| Risque | Impact | Mitigation |
|---|---|---|
| Fuite de secrets si archive du repo partagée | Élevé | .gitignore ; régénérer les secrets si diffusion |
| Verrouillage plan appliqué seulement aux webhooks | Moyen | Étendre _require_plan aux fonctions Pro/Business |
| Push FCM non branché (token stocké seulement) | Moyen | Câbler l'envoi serveur ou documenter les limites |
| Absence de checkout pour les plans | Moyen | Brancher Stripe / Mobile Money |
| Pas de mode hors-ligne | Moyen | File d'attente locale des déclarations — à étudier |

### 12.3 Feuille de route

| Priorité | Élément | Statut |
|---|---|---|
| P1 | Checkout réel des plans (Stripe / Mobile Money) | ⏳ |
| P1 | Verrouillage plan étendu au-delà des webhooks | 🚧 |
| P1 | Escalade : relance du manager si non payé à J+1 | ⏳ |
| P1 | Envoi push FCM serveur | 🚧 |
| P1 | Notifications e-mail/SMS/WhatsApp + verdict | 🚧 |
| P1 | Catégories entreprise | ⏳ |
| P2 | « À recevoir » : trésorerie nette | ⏳ |
| P2 | API publique + jetons par espace | ⏳ |
| P2 | Connecteurs comptables | ⏳ |
| P2 | OCR de factures | ⏳ |
| P2 | Multi-entités consolidées | ⏳ |
| P3 | Mode hors-ligne | ⏳ |
| P3 | Paiement depuis l'app | ⏳ |

### 12.4 Points ouverts à arbitrer

- Cible prioritaire confirmée : TPE/PME camerounaises — à valider avant TVA, CNPS chiffrée ou vocabulaire sectoriel
- Calcul complet des cotisations : validation par un comptable requise
- Publication Play Store : appbundle + signature release (aujourd'hui APK + APP_UPDATE_URL)
- Paiement depuis l'app : valeur ajoutée vs obligations réglementaires

---

## Annexes

### A. Énumérations métier

| Enum | Valeurs |
|---|---|
| Catégories d'échéance | software · rent · insurance · telecom · energy · water · payroll · transport · event · other |
| Cycles | monthly · quarterly · yearly · daily · weekly · once |
| Statuts d'échéance | paid · dueSoon · overdue |
| Statuts de paiement | pending · approved · rejected |
| Modes de paiement | momo · om · virement · especes · carte · cheque · autre |
| Rôles | owner · manager · assistant · viewer |
| Tailles d'entreprise | solo · tpe · pme · eti |
| Types de payroll item | bonus · advance · deduction · overtime · contribution · tax |
| Plans | free · pro · business |
| Événements webhook | payment · subscription · overdue |
| Capacités personnalisées | employees · payments · budgets · audit |
| Actions d'audit | create · update · delete · pay · approve · reject · role_change · member_remove · kind_change · budget_change |

### B. Connecteurs disponibles

| Groupe | Connecteurs |
|---|---|
| Cloud / hébergement | OVH, IONOS, Hetzner, DigitalOcean, Vultr, UpCloud, Linode, Cloudflare |
| Domaines | Gandi, GoDaddy, Namecheap |
| Paiements | Stripe, Mollie, Paddle, GoCardless |
| Banque | Powens (agrégation PSD2) |

### C. Variables d'environnement essentielles

| Variable | Rôle |
|---|---|
| DJANGO_SECRET_KEY / DEBUG / ALLOWED_HOSTS | Sécurité Django |
| POSTGRES_DB / USER / PASSWORD | Base de données |
| PROVIDER_SECRET_KEY | Clé Fernet |
| POWENS_CLIENT_ID / SECRET / DOMAIN | Agrégation bancaire |
| APP_LATEST_VERSION / APP_UPDATE_URL | Mise à jour in-app |
| EMAIL_* | SMTP : invitations, vérification, rapports |
| RATES_* | API Forex interne |

---

*— Fin du document —*
