# 🛠️ Maâlem On-Demand - Home Services Marketplace

> **Plateforme mobile de services domestiques à la demande au Maroc.**  
> Connectez en temps réel des clients avec des techniciens indépendants compétents (Maâlemens : plombiers, électriciens, mécaniciens) via un système de géolocalisation, d'enchères en direct (Live Bidding), et de chat sécurisé.

---

## 📱 Aperçu du Projet

**Maâlem On-Demand** est une application mobile moderne résolvant la problématique d'accès aux techniciens qualifiés et de confiance au Maroc. Grâce à une interface intuitive intégrant l'arabe de tous les jours (Darija), le français, et des icônes explicites, l'application est accessible à tous.

### Fonctionnalités Clés
*   **📍 Géolocalisation Intelligente :** Recherche automatique des Maâlemens disponibles à proximité du quartier (ex: Maârif, Agdal, Gueliz).
*   **⚖️ Enchères en Direct (Live Bidding) :** Les techniciens proposent un prix (en MAD/Dirham) et un créneau. Le client compare les meilleures offres en temps réel.
*   **💬 Chat Instantané Réactif :** Une messagerie privée s'ouvre via WebSockets dès qu'un client valide l'enchère d'un technicien.
*   **🔒 Profils Vérifiés & Notés :** Notation objective et commentaires authentifiés pour valoriser le savoir-faire des artisans certifiés.
*   **📷 Partage de Panne :** Upload immédiat de photos sur Supabase Storage pour que l'artisan estime au mieux la panne avant de partir.

---

## 🏗️ Architecture Logicielle & Temps Réel

Le temps réel est le cœur névralgique de l'application. L'orchestration est pensée pour être légère et tolérante aux coupures de réseau :

```
[ Supabase Database & Realtime ] <==== WebSockets (Supabase CLI/Cloud) ====> [ Zustand Storage Local ] ====> [ React Native UI ]
```

1.  **Supabase Realtime :** Diffuse les mutations de tables de manière asynchrone par `pg_development` à l'écoute des actions Postgres (`INSERT`, `UPDATE`).
2.  **Zustand (React Native) :** Intercepte les événements de la socket d'écoute, filtre les données, et déclenche une mise à jour d'interface réactive, sans rafraîchissement global.
3.  **Résilience Mobile :** Cache persistant asynchrone supportant la reconnexion automatique exponentielle et le maintien d'une interface utilisateur réactive (Optimistic UI) pour l'envoi de messages et d'enchères.

Pour en savoir plus, consultez la [Proposition d'Architecture Complète](./ARCHITECTURE.md).

---

## 🗄️ Structure de la Base de Données

Le schéma de base de données PostgreSQL de Supabase est disponible dans [supabase_schema.sql](./supabase_schema.sql). Il inclut :
*   `profiles` : Pour les clients et techniciens (Maâlems) avec leur statut de vérification, ratings, ville et quartier au Maroc.
*   `service_requests` : Pour décrire la panne, associer des coordonnées GPS, la catégorie de réparation et l'image de la panne.
*   `bids` : Pour gérer les enchères des artisans en temps réel (montant proposé, message, statut).
*   `messages` : Pour l'historique et la messagerie instantanée.

Le contrôle d'accès est durci au niveau de la base de données via **Row Level Security (RLS)** pour interdire aux artisans de lire les offres de leurs concurrents directs.

---

## 🚀 Démarrage & Installation rapide

### Prérequis
*   Node.js (v18+)
*   React Native CLI (ou Expo)
*   Un compte [Supabase](https://supabase.com/) ou une instance Supabase locale.

### Étape 1 : Cloner le Répertoire
```bash
git clone https://github.com/votre-compte/maalem-on-demand.git
cd maalem-on-demand
```

### Étape 2 : Configurer les Variables d'Environnement
Copiez le fichier exemple :
```bash
cp .env.example .env
```
Renseignez vos clés d'API Supabase :
```env
SUPABASE_URL="https://votre-projet.supabase.co"
SUPABASE_ANON_KEY="votre_anon_key"
```

### Étape 3 : Installer les Dépendances
```bash
npm install
```

### Étape 4 : Déployer le schéma Supabase
1. Accédez à l'éditeur SQL sur votre tableau de bord Supabase.
2. Copiez-collez le contenu de du fichier [```supabase_schema.sql```](./supabase_schema.sql).
3. Exécutez les requêtes pour créer les tables, index, RLS Policies et Triggers.

### Étape 5 : Lancer l'Application Mobile
*   **Android :** `npm run android`
*   **iOS :** `npm run ios`

---

## 📁 Structure du Projet

```text
├── assets/                 # Ressources graphiques et bannières
├── ios/                    # Dossier natif Apple iOS
├── android/                # Dossier natif Google Android
├── src/
│   ├── components/         # Composants réutilisables (Boutons, Cartes, Modals)
│   ├── navigation/         # Configuration des écrans (React Navigation / Expo Router)
│   ├── screens/            # Écrans principaux (Home, RequestDetail, LiveBidding, Chat)
│   ├── store/              # Stores de gestion d'état Zustand (authStore, requestStore)
│   └── utils/              # Fonctions utilitaires, traduction et instances API
├── ARCHITECTURE.md         # Document explicatif de l'architecture temps réel
├── supabase_schema.sql     # Schéma SQL de la base de données PostgreSQL avec RLS et déclencheurs
└── README.md               # Présentation générale du projet
```

---

## 🎨 Accessibilité & Identité Visuelle Locale

Afin d'offrir une expérience rassurante et professionnelle pour l'utilisateur marocain :
*   **Traduction Visuelle :** Utilisation systématique d'icônes très descriptives à côté des textes (ex: un robinet pour la plomberie 🚰, etc.) pour pallier l'illettrisme.
*   **Vocabulaire Familier :** Intégration de termes locaux compréhensibles par tous (*Maâlem*, *Darija*, *Dépannage*, *S'il vous plaît*).
*   **Design Chaleureux :** Couleurs chaudes rappelant l'artisanat marocain avec des touches de vert moderne et terracotta, sur fond blanc épuré pour le professionnalisme.

---

## 📄 Licence

Ce projet est distribué sous Apache-2.0 License. Voir le fichier de licence pour plus de détails.  
*Développé pour dynamiser et valoriser le travail des artisans au Maroc.* 🇲🇦
