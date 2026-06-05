# Proposition d'Architecture Logicielle
## Orchestration Temps Réel : React Native, Zustand & Supabase

Ce document présente l'architecture de la plateforme de services à domicile à la demande adaptée au contexte marocain. L'objectif est d'assurer une expérience fluide, réactive et résiliente, même sur des réseaux mobiles fluctuants (3G/4G).

---

## 1. Vue d'Ensemble de la Stack Technique

Notre architecture repose sur trois piliers majeurs assurant une synchronisation parfaite :

*   **Client (React Native + TypeScript) :** Construit l'interface utilisateur multi-plateforme (iOS/Android), gère les capteurs de géolocalisation et l'accès à la caméra pour les photos.
*   **Gestion State Local (Zustand) :** Un store léger, ultra-rapide et modulaire qui sert de source unique de vérité ("Single Source of Truth") côté client. Il filtre et organise les mises à jour temps réel reçues de la couche réseau.
*   **Backend & Temps Réel (Supabase) :** Fournit à la fois l'authentification sécurisée, la base de données PostgreSQL, le stockage d'images (Supabase Storage) et le moteur de synchronisation par WebSockets (**Supabase Realtime**).

```
   ┌──────────────────────────────────────────────────────────────┐
   │                 MOBILE CLIENT (React Native)                 │
   │                                                              │
   │   ┌─────────────────────┐          ┌─────────────────────┐   │
   │   │     UI Components   │◄─────────┤    Zustand Store    │   │
   │   │  (Offers, Chat, Map)│  (State) │ (State management)  │   │
   │   └──────────┬──────────┘          └──────────▲──────────┘   │
   └──────────────┼────────────────────────────────┼──────────────┘
                  │                                │
                  │ Auth / Actions                 │ Realtime Events
                  │ (HTTP / RPC)                   │ (WebSockets)
                  ▼                                │
   ┌───────────────────────────────────────────────┴──────────────┐
   │                       SUPABASE PLATFORM                      │
   │                                                              │
   │   ┌──────────────────────────────────────────────────────┐   │
   │   │                  Supabase Gateway                    │   │
   │   └──────────┬───────────────┬───────────────────┬───────┘   │
   │              │               │                   │           │
   │              ▼               ▼                   ▼           │
   │         ┌─────────┐     ┌─────────┐        ┌───────────┐     │
   │         │  Auth   │     │ Storage │        │ Realtime  │     │
   │         │ (Users) │     │ (Photos)│        │(Postgres) │     │
   │         └─────────┘     └─────────┘        └─────┬─────┘     │
   │                                                  │           │
   │                      ┌───────────────────────────▼           │
   │                      ▼                                       │
   │               ┌─────────────┐                                │
   │               │ PostgreSQL  │                                │
   │               │  Database   │                                │
   │               └─────────────┘                                │
   └──────────────────────────────────────────────────────────────┘
```

---

## 2. Orchestration du Temps Réel (WebSockets & Flux)

### A. Le Cycle d'une Requête de Service & Enchère (Live Bidding)

1.  **Publication :** Le client publie un besoin (`service_requests`). Les coordonnées géographiques et l'image chargée sur Supabase Storage y sont rattachées.
2.  **Notification & Diffusion :** Supabase détecte un nouvel enregistrement dans `service_requests`. Par le biais du canal temps réel, Supabase Realtime diffuse l'événement aux techniciens situés dans le rayon d'impact.
3.  **Réception Client :** L'application du technicien reçoit l'événement. Le store **Zustand** local capte la mise à jour et rafraîchit instantanément la liste des demandes à proximité.
4.  **Bidding (Enchère) :** Le technicien soumet une offre (`bids`) via une écriture simple en base.
5.  **Mise à jour en temps réel :** Le client initiateur de la demande reçoit les enchères au fur et à mesure sur son écran grâce à sa souscription active au canal de la requête active (`service_request_id`).

### B. Gestion des Canaux de Chat après acceptation
Une fois qu'une offre (`bid`) est acceptée par le client :
*   Le statut de la requête passe à `accepted`.
*   Un ID de canal dédié est ouvert, filtré sur la relation clé (`service_request_id`).
*   Le client et le technicien souscrivent à la table `messages` filtrée sur ce canal précis.

---

## 3. Architecture du Store Local (Zustand)

Zustand agit comme un tampon intelligent entre la base de données distante et l'interface utilisateur. Nous divisons les stores de manière modulaire :

### 1. `useAuthStore`
Gère la session de l'utilisateur connecté, son statut (Client vs Technicien) et ses informations de profil.

### 2. `useRequestStore`
Gère les demandes de services actives et l'agrégation des enchères en direct.
*   **Actions :** `fetchRequests()`, `addRequest()`, `subscribeToBids(requestId)`...
*   **Logique Temps Réel :** Il écoute les événements `INSERT` de la table `bids` pour la requête sélectionnée et met à jour instantanément la liste locale.

### 3. `useChatStore`
Mémoire morte du canal de messagerie en cours.
*   **Actions :** `loadMessages(requestId)`, `sendMessage(requestId, content)`, `subscribeToChannel(requestId)`...
*   **Optimistic UI / Résilience :** Lors de l'envoi d'un message, celui-ci est immédiatement injecté dans l'état local avec l'état `sending`. Si l'insertion échoue par manque de réseau, il passe en `failed` pour permettre un renvoi.

---

## 4. Résilience et Gestion Réseau au Maroc

Le réseau mobile au Maroc pouvant être instable (zones rurales ou sous-sols urbains), l'architecture intègre des mécanismes de résilience :

1.  **Reconnexion Automatique :** Le client Supabase est configuré pour tenter des reconnexions exponentielles en cas de rupture de la connexion WebSocket.
2.  **Gestion de l'État Civil / Hors-ligne :**
    *   **Lectures :** Les données essentielles déjà chargées (profil, conversations passées) sont persistées localement via Zustand avec le middleware `persist` (qui utilise `AsyncStorage` sous React Native).
    *   **Validation d'Offres :** Si une enchère ou un message échoue, Zustand offre à l'utilisateur un état visuel clair, évitant de bloquer l'écorce applicative.
3.  **Compression des Images :** Avant envoi sur Supabase Storage, les photos de pannes subissent une compression locale agressive (JPEG, max 1024px) pour économiser la data (Go d'Internet mobile précieux).

---

## 5. RLS (Row Level Security) & Sécurité

La sécurité des données est confiée aux politiques RLS de PostgreSQL dans Supabase :

*   **Profiles :** Tout utilisateur authentifié peut lire le profil public des techniciens (essentiel pour les notes/avis). Seul le propriétaire peut éditer son propre profil.
*   **Service Requests :** Les clients peuvent créer, modifier ou supprimer leurs requêtes. Les techniciens à proximité peuvent uniquement voir les requêtes ouvertes.
*   **Bids (Enchères) :** Seul le technicien créateur peut poser ou modifier une enchère. Seul le client auteur de la requête et le technicien ayant fait l'offre peuvent la lire en temps réel (pour préserver la confidentialité des prix face aux concurrents).
*   **Messages :** RLS strict imposant que l'utilisateur soit ou bien le client, ou bien le technicien associé à la demande de service originale pour pouvoir lire/écrire des messages.
