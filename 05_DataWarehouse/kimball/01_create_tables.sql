-- ============================================
-- ENTREPÔT DE DONNÉES E-COMMERCE
-- Script de création des tables (DDL)
-- ============================================

-- Suppression des tables existantes (dans l'ordre des dépendances)
DROP TABLE IF EXISTS FAIT_RETOURS;
DROP TABLE IF EXISTS FAIT_VENTES;
DROP TABLE IF EXISTS DIM_RAISON_RETOUR;
DROP TABLE IF EXISTS DIM_CLIENT;
DROP TABLE IF EXISTS DIM_PRODUIT;
DROP TABLE IF EXISTS DIM_GEOGRAPHIE;
DROP TABLE IF EXISTS DIM_TEMPS;

-- ============================================
-- DIMENSIONS
-- ============================================

-- ---------------------------------------------
-- DIM_TEMPS : Dimension temporelle
-- ---------------------------------------------
CREATE TABLE DIM_TEMPS (
    date_id         INT PRIMARY KEY,          -- Format YYYYMMDD
    date_complete   DATE NOT NULL,
    jour            INT NOT NULL,             -- 1-31
    mois            INT NOT NULL,             -- 1-12
    nom_mois        VARCHAR(20) NOT NULL,     -- Janvier, Février...
    annee           INT NOT NULL,
    trimestre       INT NOT NULL,             -- 1-4
    semestre        INT NOT NULL,             -- 1-2
    jour_semaine    INT NOT NULL,             -- 1=Lundi, 7=Dimanche
    nom_jour        VARCHAR(10) NOT NULL,     -- Lundi, Mardi...
    est_weekend     BOOLEAN NOT NULL,
    est_ferie       BOOLEAN DEFAULT FALSE
);

-- Index pour les recherches fréquentes
CREATE INDEX idx_temps_annee_mois ON DIM_TEMPS(annee, mois);
CREATE INDEX idx_temps_trimestre ON DIM_TEMPS(annee, trimestre);

-- ---------------------------------------------
-- DIM_GEOGRAPHIE : Dimension géographique
-- ---------------------------------------------
CREATE TABLE DIM_GEOGRAPHIE (
    geo_id          SERIAL PRIMARY KEY,
    ville           VARCHAR(50) NOT NULL,
    pays            VARCHAR(50) NOT NULL,
    code_pays       VARCHAR(3) NOT NULL,
    region          VARCHAR(50) NOT NULL,
    
    CONSTRAINT uk_geo_ville_pays UNIQUE (ville, code_pays)
);

CREATE INDEX idx_geo_pays ON DIM_GEOGRAPHIE(code_pays);
CREATE INDEX idx_geo_region ON DIM_GEOGRAPHIE(region);

-- ---------------------------------------------
-- DIM_CLIENT : Dimension client
-- ---------------------------------------------
CREATE TABLE DIM_CLIENT (
    customer_id         INT PRIMARY KEY,
    genre               VARCHAR(15) NOT NULL,      -- Homme, Femme, Non spécifié
    date_naissance      DATE,
    tranche_age         VARCHAR(20),               -- 18-25, 26-35, etc.
    geo_id              INT NOT NULL,
    date_inscription    DATE NOT NULL,
    anciennete_mois     INT,
    
    CONSTRAINT fk_client_geo FOREIGN KEY (geo_id) 
        REFERENCES DIM_GEOGRAPHIE(geo_id)
);

CREATE INDEX idx_client_geo ON DIM_CLIENT(geo_id);
CREATE INDEX idx_client_tranche_age ON DIM_CLIENT(tranche_age);

-- ---------------------------------------------
-- DIM_PRODUIT : Dimension produit
-- ---------------------------------------------
CREATE TABLE DIM_PRODUIT (
    product_id          INT PRIMARY KEY,
    nom                 VARCHAR(100) NOT NULL,
    categorie           VARCHAR(50) NOT NULL,
    sous_categorie      VARCHAR(50),
    marque              VARCHAR(50),
    prix_catalogue      DECIMAL(10,2) NOT NULL,
    gamme_prix          VARCHAR(20) NOT NULL       -- Budget, Moyen, Premium, Luxe
);

CREATE INDEX idx_produit_categorie ON DIM_PRODUIT(categorie);
CREATE INDEX idx_produit_marque ON DIM_PRODUIT(marque);
CREATE INDEX idx_produit_gamme ON DIM_PRODUIT(gamme_prix);

-- ---------------------------------------------
-- DIM_RAISON_RETOUR : Dimension raison de retour
-- ---------------------------------------------
CREATE TABLE DIM_RAISON_RETOUR (
    raison_id           SERIAL PRIMARY KEY,
    libelle             VARCHAR(50) NOT NULL UNIQUE,
    categorie           VARCHAR(30) NOT NULL,      -- Client, Logistique, Qualité
    imputable_vendeur   BOOLEAN NOT NULL
);

-- ============================================
-- TABLES DE FAITS
-- ============================================

-- ---------------------------------------------
-- FAIT_VENTES : Faits des ventes
-- ---------------------------------------------
CREATE TABLE FAIT_VENTES (
    vente_id            SERIAL PRIMARY KEY,
    order_id            INT NOT NULL,
    customer_id         INT NOT NULL,
    product_id          INT NOT NULL,
    date_id             INT NOT NULL,
    geo_id              INT NOT NULL,
    -- Mesures
    quantite            INT NOT NULL,
    prix_unitaire       DECIMAL(10,2) NOT NULL,
    remise              DECIMAL(10,2) DEFAULT 0,
    montant_brut        DECIMAL(10,2) NOT NULL,    -- quantite × prix_unitaire
    montant_net         DECIMAL(10,2) NOT NULL,    -- montant_brut - remise
    devise              VARCHAR(3) NOT NULL,
    
    -- Clés étrangères
    CONSTRAINT fk_ventes_client FOREIGN KEY (customer_id) 
        REFERENCES DIM_CLIENT(customer_id),
    CONSTRAINT fk_ventes_produit FOREIGN KEY (product_id) 
        REFERENCES DIM_PRODUIT(product_id),
    CONSTRAINT fk_ventes_temps FOREIGN KEY (date_id) 
        REFERENCES DIM_TEMPS(date_id),
    CONSTRAINT fk_ventes_geo FOREIGN KEY (geo_id) 
        REFERENCES DIM_GEOGRAPHIE(geo_id)
);

-- Index pour les analyses fréquentes
CREATE INDEX idx_ventes_date ON FAIT_VENTES(date_id);
CREATE INDEX idx_ventes_client ON FAIT_VENTES(customer_id);
CREATE INDEX idx_ventes_produit ON FAIT_VENTES(product_id);
CREATE INDEX idx_ventes_geo ON FAIT_VENTES(geo_id);
CREATE INDEX idx_ventes_order ON FAIT_VENTES(order_id);

-- ---------------------------------------------
-- FAIT_RETOURS : Faits des retours
-- ---------------------------------------------
CREATE TABLE FAIT_RETOURS (
    return_id           INT PRIMARY KEY,
    order_id            INT NOT NULL,
    product_id          INT NOT NULL,
    date_id             INT NOT NULL,
    raison_id           INT NOT NULL,
    -- Mesures
    montant_retour      DECIMAL(10,2) NOT NULL,
    nb_retours          INT DEFAULT 1,
    
    -- Clés étrangères
    CONSTRAINT fk_retours_produit FOREIGN KEY (product_id) 
        REFERENCES DIM_PRODUIT(product_id),
    CONSTRAINT fk_retours_temps FOREIGN KEY (date_id) 
        REFERENCES DIM_TEMPS(date_id),
    CONSTRAINT fk_retours_raison FOREIGN KEY (raison_id) 
        REFERENCES DIM_RAISON_RETOUR(raison_id)
);

CREATE INDEX idx_retours_date ON FAIT_RETOURS(date_id);
CREATE INDEX idx_retours_produit ON FAIT_RETOURS(product_id);
CREATE INDEX idx_retours_raison ON FAIT_RETOURS(raison_id);

-- ============================================
-- DONNÉES DE RÉFÉRENCE
-- ============================================

-- Insertion des raisons de retour
INSERT INTO DIM_RAISON_RETOUR (libelle, categorie, imputable_vendeur) VALUES
    ('Customer changed mind', 'Client', FALSE),
    ('Wrong item', 'Logistique', TRUE),
    ('Defective product', 'Qualité', TRUE),
    ('Not as described', 'Qualité', TRUE),
    ('Damaged during transport', 'Logistique', TRUE);

-- ============================================
-- VUES ANALYTIQUES
-- ============================================

-- Vue : Ventes avec toutes les dimensions
CREATE OR REPLACE VIEW V_VENTES_DETAIL AS
SELECT 
    f.vente_id,
    f.order_id,
    -- Temps
    t.date_complete,
    t.nom_mois,
    t.annee,
    t.trimestre,
    t.nom_jour,
    -- Client
    c.customer_id,
    c.genre,
    c.tranche_age,
    -- Produit
    p.product_id,
    p.nom AS produit_nom,
    p.categorie,
    p.sous_categorie,
    p.marque,
    p.gamme_prix,
    -- Géographie
    g.ville,
    g.pays,
    g.region,
    -- Mesures
    f.quantite,
    f.prix_unitaire,
    f.remise,
    f.montant_brut,
    f.montant_net,
    f.devise
FROM FAIT_VENTES f
JOIN DIM_TEMPS t ON f.date_id = t.date_id
JOIN DIM_CLIENT c ON f.customer_id = c.customer_id
JOIN DIM_PRODUIT p ON f.product_id = p.product_id
JOIN DIM_GEOGRAPHIE g ON f.geo_id = g.geo_id;

-- Vue : Résumé des ventes par mois
CREATE OR REPLACE VIEW V_VENTES_MENSUEL AS
SELECT 
    t.annee,
    t.mois,
    t.nom_mois,
    COUNT(DISTINCT f.order_id) AS nb_commandes,
    COUNT(*) AS nb_lignes,
    SUM(f.quantite) AS quantite_totale,
    SUM(f.montant_brut) AS ca_brut,
    SUM(f.remise) AS remises_totales,
    SUM(f.montant_net) AS ca_net,
    AVG(f.montant_net) AS panier_moyen
FROM FAIT_VENTES f
JOIN DIM_TEMPS t ON f.date_id = t.date_id
GROUP BY t.annee, t.mois, t.nom_mois
ORDER BY t.annee, t.mois;

-- Vue : Résumé des retours
CREATE OR REPLACE VIEW V_RETOURS_RESUME AS
SELECT 
    r.libelle AS raison,
    r.categorie,
    r.imputable_vendeur,
    COUNT(*) AS nb_retours,
    SUM(f.montant_retour) AS montant_total
FROM FAIT_RETOURS f
JOIN DIM_RAISON_RETOUR r ON f.raison_id = r.raison_id
GROUP BY r.libelle, r.categorie, r.imputable_vendeur
ORDER BY nb_retours DESC;
