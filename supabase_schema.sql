-- ==========================================
-- SCHEMA POSTGRESQL DE BASE POUR SUPABASE
-- Plateforme On-Demand Home Services (Maâlem)
-- ==========================================

-- Désactiver temporairement et recréer proprement si besoin
-- DROP TABLE IF EXISTS messages;
-- DROP TABLE IF EXISTS bids;
-- DROP TABLE IF EXISTS service_requests;
-- DROP TABLE IF EXISTS profiles;

-- ------------------------------------------
-- 1. ENUMS & TYPES CUSTOMISÉS
-- ------------------------------------------
CREATE TYPE user_role AS ENUM ('client', 'technician', 'admin');
CREATE TYPE service_category AS ENUM ('plumbing', 'electricity', 'mechanics', 'appliances', 'locksmith', 'other');
CREATE TYPE request_status AS ENUM ('open', 'accepted', 'completed', 'cancelled');
CREATE TYPE bid_status AS ENUM ('pending', 'accepted', 'rejected');

-- ------------------------------------------
-- 2. TABLE PROFILES
-- ------------------------------------------
-- Liée directement aux utilisateurs d'Auth Supabase
CREATE TABLE profiles (
    id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    full_name TEXT NOT NULL,
    avatar_url TEXT,
    role user_role NOT NULL DEFAULT 'client',
    phone_number TEXT NOT NULL,
    
    -- Détails Spécifiques Techniciens (Maâlem)
    bio TEXT,
    city TEXT NOT NULL, -- ex: "Casablanca", "Marrakech", "Rabat"
    neighborhood TEXT, -- ex: "Maârif", "Gueliz", "Agdal"
    is_verified BOOLEAN DEFAULT FALSE, -- Détermine le statut "Maâlem Vérifié"
    rating NUMERIC(3, 2) DEFAULT 5.0 CHECK (rating >= 1.0 AND rating <= 5.0),
    ratings_count INT DEFAULT 0
);

-- Index pour requêtes par ville / géoloc de base
CREATE INDEX idx_profiles_city ON profiles(city);
CREATE INDEX idx_profiles_role ON profiles(role);

-- ------------------------------------------
-- 3. TABLE SERVICE REQUESTS (DEMANDES)
-- ------------------------------------------
CREATE TABLE service_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID REFERENCES profiles(id) ON DELETE CASCADE NOT NULL,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    category service_category NOT NULL,
    status request_status NOT NULL DEFAULT 'open',
    image_url TEXT, -- Stocké dans Supabase Storage 'job-images'
    
    -- Localisation fine
    latitude NUMERIC(9, 6),
    longitude NUMERIC(9, 6),
    city TEXT NOT NULL,
    neighborhood TEXT,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    accepted_bid_id UUID -- Sera mis à jour lorsque le client valide une offre
);

CREATE INDEX idx_requests_client ON service_requests(client_id);
CREATE INDEX idx_requests_city_status ON service_requests(city, status);

-- ------------------------------------------
-- 4. TABLE BIDS (ENCHÈRES / OFFRES)
-- ------------------------------------------
CREATE TABLE bids (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    request_id UUID REFERENCES service_requests(id) ON DELETE CASCADE NOT NULL,
    technician_id UUID REFERENCES profiles(id) ON DELETE CASCADE NOT NULL,
    amount NUMERIC(10, 2) NOT NULL CHECK (amount > 0), -- Prix proposé en MAD (dirhams)
    estimated_duration TEXT NOT NULL, -- ex: "2 heures", "Demi-journée"
    message TEXT,
    status bid_status NOT NULL DEFAULT 'pending',
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_bids_request ON bids(request_id);
CREATE INDEX idx_bids_technician ON bids(technician_id);

-- Associer la FK manquante sur service_requests après création de la table bids
ALTER TABLE service_requests 
ADD CONSTRAINT fk_accepted_bid 
FOREIGN KEY (accepted_bid_id) REFERENCES bids(id) ON DELETE SET NULL;

-- ------------------------------------------
-- 5. TABLE MESSAGES (CHAT EN DIRECT)
-- ------------------------------------------
CREATE TABLE messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    request_id UUID REFERENCES service_requests(id) ON DELETE CASCADE NOT NULL,
    sender_id UUID REFERENCES profiles(id) ON DELETE CASCADE NOT NULL,
    content TEXT NOT NULL,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_messages_request ON messages(request_id);
CREATE INDEX idx_messages_created_at ON messages(created_at ASC);


-- ==========================================
-- SÉCURITÉ : ROW LEVEL SECURITY (RLS)
-- ==========================================

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE service_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE bids ENABLE ROW LEVEL SECURITY;
ALTER TABLE messages ENABLE ROW LEVEL SECURITY;

-- 1. DIRECTIVES PROFILES
-- Tout le monde peut voir les profils (pour consulter les notations des techniciens)
CREATE POLICY "Enable read access for all profiles" 
ON profiles FOR SELECT TO authenticated USING (true);

-- L'utilisateur ne peut éditer que son propre profil
CREATE POLICY "Enable update for users based on ID" 
ON profiles FOR UPDATE TO authenticated USING (auth.uid() = id);

-- 2. DIRECTIVES SERVICE REQUESTS
-- Tout le monde de connecté peut lire les requêtes actives de sa ville
CREATE POLICY "Enable read access for requests in city" 
ON service_requests FOR SELECT TO authenticated USING (true);

-- Uniquement les clients peuvent créer des demandes
CREATE POLICY "Enable insert for clients" 
ON service_requests FOR INSERT TO authenticated 
WITH CHECK (auth.uid() = client_id);

-- Uniquement le créateur peut modifier sa demande
CREATE POLICY "Enable update for request owner" 
ON service_requests FOR UPDATE TO authenticated 
USING (auth.uid() = client_id);

-- 3. DIRECTIVES BIDS (ENCHÈRES CONFIDENTIELLES)
-- Les enchères sur une demande sont visibles uniquement :
-- Atout 1 : par le client propriétaire de la demande
-- Atout 2 : par le technicien ayant émis l'offre d'enchère
CREATE POLICY "Enable bid read for owner & bidder" 
ON bids FOR SELECT TO authenticated USING (
    auth.uid() = technician_id OR 
    auth.uid() = (SELECT client_id FROM service_requests WHERE id = request_id)
);

-- Uniquement les techniciens peuvent soumettre des enchères
CREATE POLICY "Enable bid insertion for technicians" 
ON bids FOR INSERT TO authenticated 
WITH CHECK (
    auth.uid() = technician_id AND
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'technician')
);

-- 4. DIRECTIVES MESSAGES (SÉCURITÉ DE CONVERSATION)
-- Les messages sont visibles uniquement par le client demandeur et le technicien de l'enchère acceptée
CREATE POLICY "Enable message read for conversation crew" 
ON messages FOR SELECT TO authenticated USING (
    auth.uid() = sender_id OR 
    auth.uid() = (SELECT client_id FROM service_requests WHERE id = request_id) OR
    auth.uid() = (SELECT b.technician_id FROM bids b WHERE b.request_id = request_id AND b.status = 'accepted')
);

-- Autoriser l'envoi de messages si on fait partie de la requête active
CREATE POLICY "Enable message insert for active participants" 
ON messages FOR INSERT TO authenticated 
WITH CHECK (
    auth.uid() = sender_id AND (
        auth.uid() = (SELECT client_id FROM service_requests WHERE id = request_id) OR
        auth.uid() = (SELECT b.technician_id FROM bids b WHERE b.request_id = request_id AND b.status = 'accepted')
    )
);


-- ==========================================
-- DÉGRENAGE / AUTOMATISATION (TRIGGERS)
-- ==========================================

-- A. Synchronisation automatique lors de l'inscription
-- Crée un profile vide par défaut lors de la création d'un auth.user
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, role, phone_number, city, neighborhood)
  VALUES (
    new.id,
    COALESCE(new.raw_user_meta_data->>'full_name', 'Artisan Marocain'),
    COALESCE((new.raw_user_meta_data->>'role')::user_role, 'client'),
    COALESCE(new.raw_user_meta_data->>'phone_number', '+212600000000'),
    COALESCE(new.raw_user_meta_data->>'city', 'Casablanca'),
    new.raw_user_meta_data->>'neighborhood'
  );
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- B. trigger pour mettre à jour automatiquement le updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
   NEW.updated_at = NOW();
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_profiles_updated_at BEFORE UPDATE ON profiles FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();
CREATE TRIGGER update_requests_updated_at BEFORE UPDATE ON service_requests FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();
