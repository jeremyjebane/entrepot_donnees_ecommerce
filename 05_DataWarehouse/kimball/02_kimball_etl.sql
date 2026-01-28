-- ============================================================
-- ETL KIMBALL - ARCHITECTURE BOTTOM-UP (100% SQL)
-- Projet Entrepôt de Données M1
-- ============================================================
-- Ce script implémente l'approche Kimball ENTIÈREMENT EN SQL :
-- 1. Tables de staging (données brutes)
-- 2. Chargement des CSV (COPY pour PostgreSQL / .import pour SQLite)
-- 3. Dimensions (schéma en étoile) avec transformations SQL
-- 4. Tables de faits avec calculs SQL
-- 5. KPI via SQL analytique (vues)
-- 
-- AUCUN DATAFRAME / PYTHON UTILISÉ - 100% SQL NATIF
-- ============================================================
-- 
-- RÈGLES DE FILTRAGE APPLIQUÉES (Data Quality Firewall) :
-- ============================================================
-- 
-- 1. DIMENSION CLIENTS (dim_client):
--    - F1: Dédoublonnage (DISTINCT)
--    - F2: Genre normalisé (F→Female, M→Male, NULL→Unknown)
--    - F3: Pays standardisé (FR→France, UK→United Kingdom, etc.)
--    - F4: Ville en "Nom Propre" (INITCAP)
--    - F5: Exclusion pays invalides (NULL, ZZ, XX)
--    - F6: Exclusion villes invalides (1234, Unknown, Test, N/A, vide)
--    - F7: Exclusion genre NULL
--    - F8: Exclusion dates naissance aberrantes (<1900 ou futur)
--    - F9: Exclusion dates inscription dans le futur
-- 
-- 2. DIMENSION PRODUITS (dim_produit):
--    - F10: Renommage subcategory → sub_category, name → product_name
--    - F11: Prix converti en REAL
--    - F12: Exclusion prix <= 0
--    - F13: Exclusion catégorie NULL ou vide
--    - F14: Exclusion nom produit NULL ou vide
-- 
-- 3. DIMENSION TEMPS (dim_temps):
--    - F15: Extraction Année, Mois, Année-Mois
--    - F16: Calcul Trimestre = (Mois + 2) / 3
--    - F17: Jour semaine (0-6) traduit en français
--    - F18: Exclusion dates futures (> DATE('now'))
--    - F19: Exclusion dates NULL
-- 
-- 4. TABLE FAITS VENTES (fait_ventes):
--    - F20: Statut en majuscules (UPPER)
--    - F21: sales_amount_local = Quantité × Prix unitaire
--    - F22: net_sales_amount_eur = 0 si CANCELLED ou retourné
--    - F23: is_fraud = 1 si CANCELLED, sinon 0
--    - F24: is_returned = 1 si order_id dans retours
--    - F25: Exclusion quantité <= 0
--    - F26: Exclusion prix unitaire <= 0
--    - F27: Exclusion dates futures
--    - F28: Exclusion retours orphelins (order_id doit exister)
--    - F29: Exclusion retours sur commandes CANCELLED (fraudes)
-- 
-- ============================================================
-- 
-- INSTRUCTIONS D'EXÉCUTION :
-- 
-- PostgreSQL :
--   psql -d ma_base -f 02_kimball_etl.sql
--   \copy staging_customers FROM '../01_Sources/customers_1000.csv' CSV HEADER;
--   etc.
--
-- SQLite :
--   sqlite3 entrepot_kimball.db < 02_kimball_etl.sql
--   .mode csv
--   .import ../01_Sources/customers_1000.csv staging_customers
--   etc.
-- ============================================================

-- ============================================================
-- ÉTAPE 1 : CRÉATION DES TABLES DE STAGING
-- ============================================================

DROP TABLE IF EXISTS staging_customers CASCADE;
DROP TABLE IF EXISTS staging_products CASCADE;
DROP TABLE IF EXISTS staging_orders CASCADE;
DROP TABLE IF EXISTS staging_order_items CASCADE;
DROP TABLE IF EXISTS staging_returns CASCADE;
DROP TABLE IF EXISTS staging_exchange_rates CASCADE;

-- Staging Clients
CREATE TABLE staging_customers (
    customer_id INTEGER PRIMARY KEY,
    gender VARCHAR(1),
    birth_date DATE,
    city VARCHAR(100),
    country VARCHAR(10),
    registration_date DATE,
    load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Staging Produits
CREATE TABLE staging_products (
    product_id INTEGER PRIMARY KEY,
    name VARCHAR(255),
    category VARCHAR(100),
    subcategory VARCHAR(100),
    brand VARCHAR(100),
    list_price DECIMAL(10,2),
    load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Staging Commandes
CREATE TABLE staging_orders (
    order_id INTEGER PRIMARY KEY,
    customer_id INTEGER,
    order_ts DATE,
    status VARCHAR(20),
    channel VARCHAR(20),
    currency VARCHAR(3),
    load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Staging Lignes de commande
CREATE TABLE staging_order_items (
    order_id INTEGER,
    product_id INTEGER,
    qty INTEGER,
    unit_price DECIMAL(10,2),
    discount DECIMAL(10,2),
    load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (order_id, product_id)
);

-- Staging Retours
CREATE TABLE staging_returns (
    return_id INTEGER PRIMARY KEY,
    order_id INTEGER,
    product_id INTEGER,
    return_ts DATE,
    reason VARCHAR(100),
    amount DECIMAL(10,2),
    load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Staging Taux de change (API Frankfurter)
CREATE TABLE staging_exchange_rates (
    rate_date DATE,
    base_currency VARCHAR(3) DEFAULT 'EUR',
    target_currency VARCHAR(3),
    rate DECIMAL(10,6),
    load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (rate_date, target_currency)
);

-- ============================================================
-- ÉTAPE 2 : CRÉATION DES DIMENSIONS (Schéma en étoile)
-- ============================================================

DROP TABLE IF EXISTS dim_temps CASCADE;
DROP TABLE IF EXISTS dim_geographie CASCADE;
DROP TABLE IF EXISTS dim_client CASCADE;
DROP TABLE IF EXISTS dim_produit CASCADE;
DROP TABLE IF EXISTS dim_raison_retour CASCADE;
DROP TABLE IF EXISTS dim_canal CASCADE;

-- DIM_TEMPS : Dimension temporelle (F15-F19)
CREATE TABLE dim_temps (
    date_id INTEGER PRIMARY KEY,  -- Format YYYYMMDD
    date_complete DATE NOT NULL,
    jour INTEGER,
    mois INTEGER,
    nom_mois VARCHAR(20),
    annee INTEGER,
    annee_mois VARCHAR(7),        -- F15: Format YYYY-MM
    trimestre INTEGER,            -- F16: Calculé (mois + 2) / 3
    semestre INTEGER,
    jour_semaine INTEGER,         -- F17: 0=Lundi, 6=Dimanche
    nom_jour VARCHAR(20),         -- F17: En français
    est_weekend BOOLEAN,
    est_ferie BOOLEAN DEFAULT FALSE
);

-- DIM_GEOGRAPHIE : Dimension géographique
CREATE TABLE dim_geographie (
    geo_id SERIAL PRIMARY KEY,
    ville VARCHAR(100),
    code_pays VARCHAR(10),
    pays VARCHAR(100),
    region VARCHAR(100)
);

-- DIM_CLIENT : Dimension client (F1-F9)
CREATE TABLE dim_client (
    customer_id INTEGER PRIMARY KEY,
    genre VARCHAR(20),            -- F2: Female/Male/Unknown
    date_naissance DATE,
    tranche_age VARCHAR(20),
    geo_id INTEGER REFERENCES dim_geographie(geo_id),
    date_inscription DATE,
    anciennete_mois INTEGER
);

-- DIM_PRODUIT : Dimension produit (F10-F14)
CREATE TABLE dim_produit (
    product_id INTEGER PRIMARY KEY,
    product_name VARCHAR(255),    -- F10: Renommé depuis 'name'
    categorie VARCHAR(100),
    sub_category VARCHAR(100),    -- F10: Renommé depuis 'subcategory'
    marque VARCHAR(100),
    prix_catalogue REAL,          -- F11: Converti en REAL
    gamme_prix VARCHAR(20)
);

-- DIM_RAISON_RETOUR : Dimension raison de retour
CREATE TABLE dim_raison_retour (
    raison_id SERIAL PRIMARY KEY,
    libelle VARCHAR(100),
    categorie VARCHAR(50),
    imputable_vendeur BOOLEAN
);

-- DIM_CANAL : Dimension canal de vente
CREATE TABLE dim_canal (
    canal_id SERIAL PRIMARY KEY,
    nom_canal VARCHAR(20),
    description VARCHAR(100)
);

-- Insertion données référence canal
INSERT INTO dim_canal (nom_canal, description) VALUES
    ('WEB', 'Vente sur site web'),
    ('MOBILE', 'Vente via application mobile'),
    ('STORE', 'Vente en magasin physique');

-- ============================================================
-- ÉTAPE 3 : CRÉATION DES TABLES DE FAITS
-- ============================================================

DROP TABLE IF EXISTS fait_ventes CASCADE;
DROP TABLE IF EXISTS fait_retours CASCADE;

-- FAIT_VENTES : Table de faits des ventes (F20-F27)
CREATE TABLE fait_ventes (
    vente_id SERIAL PRIMARY KEY,
    order_id INTEGER,
    customer_id INTEGER REFERENCES dim_client(customer_id),
    product_id INTEGER REFERENCES dim_produit(product_id),
    date_id INTEGER REFERENCES dim_temps(date_id),
    geo_id INTEGER REFERENCES dim_geographie(geo_id),
    canal VARCHAR(20),
    statut VARCHAR(20),           -- F20: En majuscules
    -- Mesures
    quantite INTEGER,
    prix_unitaire DECIMAL(10,2),
    remise DECIMAL(10,2),
    devise VARCHAR(3),
    -- Montants calculés (F21)
    sales_amount_local DECIMAL(12,2),     -- F21: Quantité × Prix unitaire
    montant_net_devise DECIMAL(12,2),
    taux_change DECIMAL(10,6),
    sales_amount_eur DECIMAL(12,2),       -- Montant brut EUR
    net_sales_amount_eur DECIMAL(12,2),   -- F22: 0 si CANCELLED ou retourné
    -- Flags (F23-F24)
    is_fraud INTEGER DEFAULT 0,           -- F23: 1 si CANCELLED
    is_returned INTEGER DEFAULT 0         -- F24: 1 si dans retours
);

-- FAIT_RETOURS : Table de faits des retours
CREATE TABLE fait_retours (
    return_id INTEGER PRIMARY KEY,
    order_id INTEGER,
    product_id INTEGER REFERENCES dim_produit(product_id),
    date_id INTEGER REFERENCES dim_temps(date_id),
    raison_id INTEGER REFERENCES dim_raison_retour(raison_id),
    -- Mesures
    montant_retour DECIMAL(10,2),
    nb_retours INTEGER DEFAULT 1
);

-- ============================================================
-- ÉTAPE 4 : PROCÉDURES ETL - Transformation et chargement
-- ============================================================

-- 4.1 Peuplement DIM_TEMPS (F15-F19)
INSERT INTO dim_temps (date_id, date_complete, jour, mois, nom_mois, annee, annee_mois,
                       trimestre, semestre, jour_semaine, nom_jour, est_weekend)
SELECT 
    TO_CHAR(d, 'YYYYMMDD')::INTEGER as date_id,
    d as date_complete,
    EXTRACT(DAY FROM d) as jour,
    EXTRACT(MONTH FROM d) as mois,
    -- F17: Mois en français
    CASE EXTRACT(MONTH FROM d)
        WHEN 1 THEN 'Janvier' WHEN 2 THEN 'Février' WHEN 3 THEN 'Mars'
        WHEN 4 THEN 'Avril' WHEN 5 THEN 'Mai' WHEN 6 THEN 'Juin'
        WHEN 7 THEN 'Juillet' WHEN 8 THEN 'Août' WHEN 9 THEN 'Septembre'
        WHEN 10 THEN 'Octobre' WHEN 11 THEN 'Novembre' WHEN 12 THEN 'Décembre'
    END as nom_mois,
    EXTRACT(YEAR FROM d) as annee,
    -- F15: Année-Mois
    TO_CHAR(d, 'YYYY-MM') as annee_mois,
    -- F16: Trimestre calculé (Mois + 2) / 3
    ((EXTRACT(MONTH FROM d)::INTEGER + 2) / 3) as trimestre,
    CASE WHEN EXTRACT(MONTH FROM d) <= 6 THEN 1 ELSE 2 END as semestre,
    -- F17: Jour semaine 0-6 (Lundi=0)
    EXTRACT(ISODOW FROM d) - 1 as jour_semaine,
    -- F17: Nom jour en français
    CASE EXTRACT(ISODOW FROM d)
        WHEN 1 THEN 'Lundi' WHEN 2 THEN 'Mardi' WHEN 3 THEN 'Mercredi'
        WHEN 4 THEN 'Jeudi' WHEN 5 THEN 'Vendredi' WHEN 6 THEN 'Samedi'
        WHEN 7 THEN 'Dimanche'
    END as nom_jour,
    EXTRACT(ISODOW FROM d) IN (6, 7) as est_weekend
FROM generate_series('2022-01-01'::date, '2024-12-31'::date, '1 day'::interval) as d
-- F18: Exclusion dates futures
WHERE d <= CURRENT_DATE
ON CONFLICT (date_id) DO NOTHING;

-- 4.2 Peuplement DIM_GEOGRAPHIE (F3, F4, F5, F6)
INSERT INTO dim_geographie (ville, code_pays, pays, region)
SELECT DISTINCT
    -- F4: Ville en "Nom Propre"
    INITCAP(city) as ville,
    country as code_pays,
    -- F3: Pays standardisé
    CASE 
        WHEN UPPER(country) IN ('FR', 'F', 'FRA', 'FRANCE') THEN 'France'
        WHEN UPPER(country) IN ('UK', 'GB', 'GBR', 'UNITED KINGDOM', 'ENGLAND') THEN 'United Kingdom'
        WHEN UPPER(country) IN ('DE', 'D', 'DEU', 'GERMANY', 'ALLEMAGNE') THEN 'Germany'
        WHEN UPPER(country) IN ('ES', 'E', 'ESP', 'SPAIN', 'ESPAGNE') THEN 'Spain'
        WHEN UPPER(country) IN ('IT', 'I', 'ITA', 'ITALY', 'ITALIE') THEN 'Italy'
        WHEN UPPER(country) IN ('BE', 'B', 'BEL', 'BELGIUM', 'BELGIQUE') THEN 'Belgium'
        WHEN UPPER(country) IN ('PT', 'P', 'PRT', 'PORTUGAL') THEN 'Portugal'
        WHEN UPPER(country) IN ('US', 'USA', 'UNITED STATES') THEN 'United States'
        ELSE 'Unknown'
    END as pays,
    -- Région géographique
    CASE 
        WHEN UPPER(country) IN ('FR', 'F', 'FRA', 'FRANCE', 'UK', 'GB', 'GBR', 'UNITED KINGDOM', 
                                'BE', 'B', 'BEL', 'BELGIUM') THEN 'Europe Ouest'
        WHEN UPPER(country) IN ('DE', 'D', 'DEU', 'GERMANY') THEN 'Europe Centrale'
        WHEN UPPER(country) IN ('ES', 'E', 'ESP', 'SPAIN', 'IT', 'I', 'ITA', 'ITALY', 
                                'PT', 'P', 'PRT', 'PORTUGAL') THEN 'Europe Sud'
        WHEN UPPER(country) IN ('US', 'USA', 'UNITED STATES') THEN 'Amérique Nord'
        ELSE 'Autre'
    END as region
FROM staging_customers
-- F5: Exclusion pays invalides (NULL, ZZ, XX)
WHERE country IS NOT NULL 
  AND UPPER(country) NOT IN ('ZZ', 'XX', '')
-- F6: Exclusion villes invalides
  AND city IS NOT NULL
  AND TRIM(city) != ''
  AND UPPER(TRIM(city)) NOT IN ('1234', 'UNKNOWN', 'UNKNOWNCITY', 'TEST', 'N/A', 'NA', 'NULL', 'NONE');

-- 4.3 Peuplement DIM_CLIENT (F1, F2, F5, F6, F7, F8, F9)
INSERT INTO dim_client (customer_id, genre, date_naissance, tranche_age, geo_id, date_inscription, anciennete_mois)
SELECT DISTINCT  -- F1: Dédoublonnage
    c.customer_id,
    -- F2: Genre normalisé (Female/Male/Unknown)
    CASE 
        WHEN UPPER(c.gender) = 'F' THEN 'Female'
        WHEN UPPER(c.gender) = 'M' THEN 'Male'
        ELSE 'Unknown'
    END as genre,
    c.birth_date,
    -- Tranche d'âge calculée
    CASE 
        WHEN EXTRACT(YEAR FROM AGE(c.birth_date)) < 18 THEN 'Moins de 18'
        WHEN EXTRACT(YEAR FROM AGE(c.birth_date)) < 26 THEN '18-25'
        WHEN EXTRACT(YEAR FROM AGE(c.birth_date)) < 36 THEN '26-35'
        WHEN EXTRACT(YEAR FROM AGE(c.birth_date)) < 46 THEN '36-45'
        WHEN EXTRACT(YEAR FROM AGE(c.birth_date)) < 56 THEN '46-55'
        WHEN EXTRACT(YEAR FROM AGE(c.birth_date)) < 66 THEN '56-65'
        ELSE '65+'
    END as tranche_age,
    g.geo_id,
    c.registration_date,
    EXTRACT(MONTH FROM AGE(CURRENT_DATE, c.registration_date))::INTEGER as anciennete_mois
FROM staging_customers c
-- F4: Jointure avec ville en "Nom Propre"
JOIN dim_geographie g ON INITCAP(c.city) = g.ville AND c.country = g.code_pays
-- F5: Exclusion pays invalides
WHERE c.country IS NOT NULL 
  AND UPPER(c.country) NOT IN ('ZZ', 'XX', '')
-- F6: Exclusion villes invalides
  AND c.city IS NOT NULL
  AND TRIM(c.city) != ''
  AND UPPER(TRIM(c.city)) NOT IN ('1234', 'UNKNOWN', 'UNKNOWNCITY', 'TEST', 'N/A', 'NA', 'NULL', 'NONE')
-- F7: Exclusion genre NULL
  AND c.gender IS NOT NULL
-- F8: Exclusion dates de naissance aberrantes
  AND c.birth_date IS NOT NULL
  AND EXTRACT(YEAR FROM c.birth_date) >= 1900
  AND c.birth_date <= CURRENT_DATE
-- F9: Exclusion dates d'inscription dans le futur
  AND c.registration_date IS NOT NULL
  AND c.registration_date <= CURRENT_DATE;

-- 4.4 Peuplement DIM_PRODUIT (F10, F11, F12, F13, F14)
INSERT INTO dim_produit (product_id, product_name, categorie, sub_category, marque, prix_catalogue, gamme_prix)
SELECT 
    product_id,
    -- F10: Renommage name → product_name
    name as product_name,
    category as categorie,
    -- F10: Renommage subcategory → sub_category
    subcategory as sub_category,
    brand as marque,
    -- F11: Prix en REAL
    list_price::REAL as prix_catalogue,
    -- Gamme de prix calculée
    CASE 
        WHEN list_price < 50 THEN 'Budget'
        WHEN list_price < 200 THEN 'Moyen'
        WHEN list_price < 1000 THEN 'Premium'
        ELSE 'Luxe'
    END as gamme_prix
FROM staging_products
-- F12: Exclusion prix <= 0
WHERE list_price > 0
-- F13: Exclusion catégorie NULL ou vide
  AND category IS NOT NULL
  AND TRIM(category) != ''
-- F14: Exclusion nom produit NULL ou vide
  AND name IS NOT NULL
  AND TRIM(name) != '';

-- 4.5 Peuplement DIM_RAISON_RETOUR
INSERT INTO dim_raison_retour (libelle, categorie, imputable_vendeur)
SELECT DISTINCT
    reason,
    CASE reason
        WHEN 'Customer changed mind' THEN 'Client'
        WHEN 'Wrong item' THEN 'Logistique'
        WHEN 'Defective product' THEN 'Qualité'
        WHEN 'Not as described' THEN 'Qualité'
        WHEN 'Damaged during transport' THEN 'Logistique'
        ELSE 'Autre'
    END as categorie,
    CASE WHEN reason = 'Customer changed mind' THEN FALSE ELSE TRUE END as imputable_vendeur
FROM staging_returns
WHERE reason IS NOT NULL AND TRIM(reason) != '';

-- 4.6 Peuplement FAIT_VENTES (F20-F27)
INSERT INTO fait_ventes (order_id, customer_id, product_id, date_id, geo_id, canal, statut, 
                         quantite, prix_unitaire, remise, devise, 
                         sales_amount_local, montant_net_devise, taux_change,
                         sales_amount_eur, net_sales_amount_eur, is_fraud, is_returned)
SELECT 
    o.order_id,
    o.customer_id,
    oi.product_id,
    TO_CHAR(o.order_ts, 'YYYYMMDD')::INTEGER as date_id,
    c.geo_id,
    UPPER(o.channel) as canal,
    -- F20: Statut en majuscules
    UPPER(o.status) as statut,
    oi.qty as quantite,
    oi.unit_price as prix_unitaire,
    oi.discount as remise,
    o.currency as devise,
    -- F21: sales_amount_local = Quantité × Prix unitaire
    oi.qty * oi.unit_price as sales_amount_local,
    -- Montant net en devise locale
    (oi.qty * oi.unit_price) - COALESCE(oi.discount, 0) as montant_net_devise,
    -- Taux de change
    COALESCE(er.rate, 
        CASE o.currency 
            WHEN 'EUR' THEN 1.0 
            WHEN 'USD' THEN 1.08 
            WHEN 'GBP' THEN 0.85 
        END) as taux_change,
    -- Montant brut en EUR
    (oi.qty * oi.unit_price) / COALESCE(er.rate, 
        CASE o.currency WHEN 'EUR' THEN 1.0 WHEN 'USD' THEN 1.08 WHEN 'GBP' THEN 0.85 END) as sales_amount_eur,
    -- F22: net_sales_amount_eur = 0 si CANCELLED ou retourné, sinon montant net EUR
    CASE 
        WHEN UPPER(o.status) = 'CANCELLED' THEN 0
        WHEN EXISTS (SELECT 1 FROM staging_returns r WHERE r.order_id = o.order_id) THEN 0
        ELSE ((oi.qty * oi.unit_price) - COALESCE(oi.discount, 0)) / 
             COALESCE(er.rate, CASE o.currency WHEN 'EUR' THEN 1.0 WHEN 'USD' THEN 1.08 WHEN 'GBP' THEN 0.85 END)
    END as net_sales_amount_eur,
    -- F23: is_fraud = 1 si CANCELLED
    CASE WHEN UPPER(o.status) = 'CANCELLED' THEN 1 ELSE 0 END as is_fraud,
    -- F24: is_returned = 1 si order_id dans retours
    CASE WHEN EXISTS (SELECT 1 FROM staging_returns r WHERE r.order_id = o.order_id) THEN 1 ELSE 0 END as is_returned
FROM staging_orders o
JOIN staging_order_items oi ON o.order_id = oi.order_id
JOIN dim_client c ON o.customer_id = c.customer_id
JOIN dim_produit p ON oi.product_id = p.product_id  -- Jointure pour filtrer produits valides
LEFT JOIN staging_exchange_rates er ON o.order_ts = er.rate_date AND o.currency = er.target_currency
-- F25: Exclusion quantité <= 0
WHERE oi.qty > 0
-- F26: Exclusion prix unitaire <= 0
  AND oi.unit_price > 0
-- F27: Exclusion dates futures
  AND o.order_ts <= CURRENT_DATE
-- Filtres additionnels
  AND oi.order_id > 0
  AND oi.product_id > 0;

-- 4.7 Peuplement FAIT_RETOURS (F28, F29)
INSERT INTO fait_retours (return_id, order_id, product_id, date_id, raison_id, montant_retour)
SELECT 
    r.return_id,
    r.order_id,
    r.product_id,
    TO_CHAR(r.return_ts, 'YYYYMMDD')::INTEGER as date_id,
    dr.raison_id,
    r.amount
FROM staging_returns r
JOIN dim_raison_retour dr ON r.reason = dr.libelle
-- F28: Exclusion retours orphelins (order_id doit exister dans staging_orders)
JOIN staging_orders o ON r.order_id = o.order_id
-- F29: Exclusion retours sur commandes CANCELLED (fraudes)
WHERE UPPER(o.status) != 'CANCELLED'
-- Exclusion dates NULL (F19)
  AND r.return_ts IS NOT NULL
-- Exclusion dates aberrantes
  AND EXTRACT(YEAR FROM r.return_ts) BETWEEN 2020 AND 2030
-- Exclusion dates futures
  AND r.return_ts <= CURRENT_DATE;

-- ============================================================
-- ÉTAPE 5 : KPI SQL ANALYTIQUE
-- ============================================================

-- ============================================================
-- KPI 1 : Chiffre d'affaires mensuel en EUR
-- Objectif métier : Suivre l'évolution des ventes dans le temps
-- Formule : SUM(net_sales_amount_eur) par mois (exclut fraudes/retours)
-- Granularité : Mensuelle
-- ============================================================
CREATE OR REPLACE VIEW kpi_ca_mensuel AS
SELECT 
    t.annee,
    t.mois,
    t.nom_mois,
    t.annee_mois,
    COUNT(DISTINCT v.order_id) as nb_commandes,
    SUM(v.quantite) as quantite_vendue,
    ROUND(SUM(v.net_sales_amount_eur)::numeric, 2) as ca_net_eur,
    ROUND(AVG(CASE WHEN v.net_sales_amount_eur > 0 THEN v.net_sales_amount_eur END)::numeric, 2) as panier_moyen,
    -- Évolution vs mois précédent
    ROUND(
        (SUM(v.net_sales_amount_eur) - LAG(SUM(v.net_sales_amount_eur)) OVER (ORDER BY t.annee, t.mois)) 
        / NULLIF(LAG(SUM(v.net_sales_amount_eur)) OVER (ORDER BY t.annee, t.mois), 0) * 100
    ::numeric, 2) as evolution_pct
FROM fait_ventes v
JOIN dim_temps t ON v.date_id = t.date_id
WHERE v.is_fraud = 0  -- Exclure les fraudes
GROUP BY t.annee, t.mois, t.nom_mois, t.annee_mois
ORDER BY t.annee, t.mois;

-- ============================================================
-- KPI 2 : Top 10 produits par CA
-- Objectif métier : Identifier les produits les plus rentables
-- Formule : SUM(net_sales_amount_eur) par produit, TOP 10
-- Granularité : Globale
-- ============================================================
CREATE OR REPLACE VIEW kpi_top_produits AS
SELECT 
    p.product_id,
    p.product_name,
    p.categorie,
    p.marque,
    p.gamme_prix,
    SUM(v.quantite) as quantite_vendue,
    COUNT(DISTINCT v.order_id) as nb_commandes,
    ROUND(SUM(v.net_sales_amount_eur)::numeric, 2) as ca_net_eur,
    ROUND(AVG(v.net_sales_amount_eur / NULLIF(v.quantite, 0))::numeric, 2) as prix_moyen_vente,
    RANK() OVER (ORDER BY SUM(v.net_sales_amount_eur) DESC) as rang
FROM fait_ventes v
JOIN dim_produit p ON v.product_id = p.product_id
WHERE v.is_fraud = 0
GROUP BY p.product_id, p.product_name, p.categorie, p.marque, p.gamme_prix
ORDER BY ca_net_eur DESC
LIMIT 10;

-- ============================================================
-- KPI 3 : CA par canal de vente
-- Objectif métier : Comparer performance des canaux de distribution
-- Formule : SUM(net_sales_amount_eur) par canal
-- Granularité : Par canal
-- ============================================================
CREATE OR REPLACE VIEW kpi_ca_par_canal AS
SELECT 
    v.canal,
    COUNT(DISTINCT v.order_id) as nb_commandes,
    COUNT(DISTINCT v.customer_id) as nb_clients,
    SUM(v.quantite) as quantite_vendue,
    ROUND(SUM(v.net_sales_amount_eur)::numeric, 2) as ca_net_eur,
    ROUND(AVG(CASE WHEN v.net_sales_amount_eur > 0 THEN v.net_sales_amount_eur END)::numeric, 2) as panier_moyen,
    ROUND(SUM(v.net_sales_amount_eur) / NULLIF(SUM(SUM(v.net_sales_amount_eur)) OVER (), 0) * 100::numeric, 2) as part_ca_pct
FROM fait_ventes v
WHERE v.is_fraud = 0
GROUP BY v.canal
ORDER BY ca_net_eur DESC;

-- ============================================================
-- KPI 4 : CA par région géographique
-- Objectif métier : Identifier les marchés les plus performants
-- Formule : SUM(net_sales_amount_eur) par région
-- Granularité : Par région/pays
-- ============================================================
CREATE OR REPLACE VIEW kpi_ca_par_region AS
SELECT 
    g.region,
    g.pays,
    COUNT(DISTINCT v.customer_id) as nb_clients,
    COUNT(DISTINCT v.order_id) as nb_commandes,
    ROUND(SUM(v.net_sales_amount_eur)::numeric, 2) as ca_net_eur,
    ROUND(AVG(CASE WHEN v.net_sales_amount_eur > 0 THEN v.net_sales_amount_eur END)::numeric, 2) as panier_moyen,
    ROUND(SUM(v.net_sales_amount_eur) / NULLIF(COUNT(DISTINCT v.customer_id), 0)::numeric, 2) as ca_par_client
FROM fait_ventes v
JOIN dim_geographie g ON v.geo_id = g.geo_id
WHERE v.is_fraud = 0
GROUP BY g.region, g.pays
ORDER BY ca_net_eur DESC;

-- ============================================================
-- KPI 5 : Analyse des retours
-- Objectif métier : Identifier causes de retours pour amélioration
-- Formule : COUNT et SUM par raison, % imputable vendeur
-- Granularité : Par raison
-- ============================================================
CREATE OR REPLACE VIEW kpi_analyse_retours AS
SELECT 
    r.libelle as raison,
    r.categorie,
    r.imputable_vendeur,
    COUNT(*) as nb_retours,
    ROUND(SUM(f.montant_retour)::numeric, 2) as montant_total,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER ()::numeric, 2) as pct_retours,
    ROUND(SUM(f.montant_retour) * 100.0 / SUM(SUM(f.montant_retour)) OVER ()::numeric, 2) as pct_montant
FROM fait_retours f
JOIN dim_raison_retour r ON f.raison_id = r.raison_id
GROUP BY r.libelle, r.categorie, r.imputable_vendeur
ORDER BY nb_retours DESC;

-- ============================================================
-- KPI 6 : Performance par tranche d'âge client
-- Objectif métier : Cibler les segments clients les plus rentables
-- Formule : SUM(net_sales_amount_eur) et CA/client par tranche d'âge
-- Granularité : Par segment client
-- ============================================================
CREATE OR REPLACE VIEW kpi_performance_age AS
SELECT 
    c.tranche_age,
    c.genre,
    COUNT(DISTINCT c.customer_id) as nb_clients,
    COUNT(DISTINCT v.order_id) as nb_commandes,
    ROUND(SUM(v.net_sales_amount_eur)::numeric, 2) as ca_net_eur,
    ROUND(SUM(v.net_sales_amount_eur) / NULLIF(COUNT(DISTINCT c.customer_id), 0)::numeric, 2) as ca_par_client,
    ROUND(COUNT(DISTINCT v.order_id)::numeric / NULLIF(COUNT(DISTINCT c.customer_id), 0), 2) as commandes_par_client
FROM fait_ventes v
JOIN dim_client c ON v.customer_id = c.customer_id
WHERE v.is_fraud = 0
GROUP BY c.tranche_age, c.genre
ORDER BY ca_net_eur DESC;

-- ============================================================
-- KPI 7 : Performance par catégorie produit
-- Objectif métier : Optimiser le catalogue produits
-- Formule : CA, marge, rotation par catégorie
-- Granularité : Par catégorie
-- ============================================================
CREATE OR REPLACE VIEW kpi_performance_categorie AS
SELECT 
    p.categorie,
    COUNT(DISTINCT p.product_id) as nb_produits,
    SUM(v.quantite) as quantite_vendue,
    COUNT(DISTINCT v.order_id) as nb_commandes,
    ROUND(SUM(v.net_sales_amount_eur)::numeric, 2) as ca_net_eur,
    ROUND(AVG(v.prix_unitaire)::numeric, 2) as prix_moyen,
    ROUND(SUM(v.remise)::numeric, 2) as remises_totales,
    ROUND(SUM(v.net_sales_amount_eur) / NULLIF(SUM(SUM(v.net_sales_amount_eur)) OVER (), 0) * 100::numeric, 2) as part_ca_pct
FROM fait_ventes v
JOIN dim_produit p ON v.product_id = p.product_id
WHERE v.is_fraud = 0
GROUP BY p.categorie
ORDER BY ca_net_eur DESC;

-- ============================================================
-- KPI 8 : Taux de retour par produit
-- Objectif métier : Identifier produits problématiques
-- Formule : nb_retours / nb_ventes * 100
-- Granularité : Par produit (top 10 taux retour)
-- ============================================================
CREATE OR REPLACE VIEW kpi_taux_retour_produit AS
WITH ventes_produit AS (
    SELECT product_id, COUNT(*) as nb_ventes, SUM(net_sales_amount_eur) as ca_total
    FROM fait_ventes
    WHERE is_fraud = 0
    GROUP BY product_id
),
retours_produit AS (
    SELECT product_id, COUNT(*) as nb_retours, SUM(montant_retour) as montant_retours
    FROM fait_retours
    GROUP BY product_id
)
SELECT 
    p.product_id,
    p.product_name,
    p.categorie,
    COALESCE(v.nb_ventes, 0) as nb_ventes,
    COALESCE(r.nb_retours, 0) as nb_retours,
    ROUND(COALESCE(r.nb_retours, 0) * 100.0 / NULLIF(v.nb_ventes, 0)::numeric, 2) as taux_retour_pct,
    ROUND(COALESCE(r.montant_retours, 0)::numeric, 2) as montant_retours
FROM dim_produit p
LEFT JOIN ventes_produit v ON p.product_id = v.product_id
LEFT JOIN retours_produit r ON p.product_id = r.product_id
WHERE v.nb_ventes > 0
ORDER BY taux_retour_pct DESC NULLS LAST
LIMIT 10;

-- ============================================================
-- VUE RÉCAPITULATIVE : Tableau de bord global
-- ============================================================
CREATE OR REPLACE VIEW kpi_dashboard_global AS
SELECT 
    (SELECT ROUND(SUM(net_sales_amount_eur)::numeric, 2) FROM fait_ventes WHERE is_fraud = 0) as ca_total_eur,
    (SELECT COUNT(DISTINCT order_id) FROM fait_ventes WHERE is_fraud = 0) as nb_commandes,
    (SELECT COUNT(DISTINCT customer_id) FROM fait_ventes WHERE is_fraud = 0) as nb_clients_actifs,
    (SELECT ROUND(AVG(net_sales_amount_eur)::numeric, 2) FROM fait_ventes WHERE is_fraud = 0 AND net_sales_amount_eur > 0) as panier_moyen,
    (SELECT COUNT(*) FROM fait_retours) as nb_retours,
    (SELECT ROUND(SUM(montant_retour)::numeric, 2) FROM fait_retours) as montant_retours,
    (SELECT ROUND(SUM(remise)::numeric, 2) FROM fait_ventes WHERE is_fraud = 0) as remises_totales,
    (SELECT SUM(is_fraud) FROM fait_ventes) as nb_fraudes,
    (SELECT SUM(is_returned) FROM fait_ventes) as nb_commandes_retournees;

-- ============================================================
-- FIN DU SCRIPT ETL KIMBALL
-- ============================================================
