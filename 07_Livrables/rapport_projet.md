# Rapport de Projet - Entrepôt de Données E-commerce
## Projet de Validation M1 - Master Big Data

**Auteur** : Jeremy JEBANE / Badr KAMAL
**Date** : Janvier 2026  
**Formation** : M1 Big Data  
**Dossier** : Envoyé par mail

---

## Table des matières

1. [Introduction et contexte](#1-introduction-et-contexte)
2. [Sources de données](#2-sources-de-données)
3. [Architecture Kimball (Bottom-Up)](#3-architecture-kimball-bottom-up)
4. [Architecture Inmon (Top-Down)](#4-architecture-inmon-top-down)
5. [Comparaison des architectures](#5-comparaison-des-architectures)
6. [Intégration API externe](#6-intégration-api-externe)
7. [Indicateurs clés de performance (KPI)](#7-indicateurs-clés-de-performance-kpi)
8. [Interprétation décisionnelle des KPI](#8-interprétation-décisionnelle-des-kpi)
9. [Gestion de la qualité des données](#9-gestion-de-la-qualité-des-données)
10. [Conformité RGPD](#10-conformité-rgpd)
11. [Gouvernance des données](#11-gouvernance-des-données)
12. [Conclusion et perspectives](#12-conclusion-et-perspectives)
13. [Annexes](#13-annexes)

---

## 1. Introduction et contexte

### 1.1 Objectif du projet

Ce projet vise à concevoir et implémenter un **entrepôt de données (Data Warehouse)** pour une entreprise de e-commerce spécialisée dans l'électronique grand public (type Fnac). L'objectif est de permettre l'analyse des performances commerciales à travers différents axes :
- Évolution du chiffre d'affaires
- Performance par canal de vente
- Analyse géographique
- Comportement des retours

### 1.2 Périmètre fonctionnel

Le projet couvre :
- **Gestion des clients** : informations démographiques et géographiques
- **Catalogue produits** : catégories, marques, prix
- **Transactions** : commandes multi-devises, multi-canaux
- **Service après-vente** : retours et raisons associées

### 1.3 Technologies utilisées

| Composant | Technologie |
|-----------|-------------|
| ETL Python | pandas, requests |
| ETL SQL | PostgreSQL (compatible) |
| Visualisation | matplotlib, seaborn |
| API externe | Frankfurter (taux de change) |
| Environnement | VS Code, Jupyter Notebooks |

---

## 2. Sources de données

### 2.1 Fichiers d'entrée

| Fichier | Format | Lignes | Description |
|---------|--------|--------|-------------|
| customers_1000.csv | CSV sans en-tête | 1 000 | Base clients (ID, genre, naissance, ville, pays, inscription) |
| products_1000_fnac.json | JSON | 1 000 | Catalogue produits (ID, nom, catégorie, sous-catégorie, marque, prix) |
| orders_10000.csv | CSV | 10 000 | Commandes (ID, client, date, statut, canal, devise) |
| order_list_15000.csv | CSV | 15 000 | Lignes de commande (order_id, product_id, qty, prix, remise) |
| returns_100.csv | CSV | 100 | Retours (ID, commande, produit, date, raison, montant) |

### 2.2 API externe

**Frankfurter API** : Service gratuit de taux de change
- URL : `https://api.frankfurter.app/latest?from=EUR`
- Devises : EUR, USD, GBP
- Utilisation : Conversion de toutes les transactions en EUR pour analyse unifiée

### 2.3 Qualité des données sources

Anomalies détectées et traitées :
- **order_id <= 0** : 18 lignes exclues
- **product_id hors plage (< 1 ou > 1000)** : 34 lignes exclues
- **qty <= 0** : Quantités non valides exclues
- **Villes invalides** : "1234", "UnknownCity" → Clients exclus
- **Dates aberrantes** : Retours hors plage 2020-2030 exclus

---

## 3. Architecture Kimball (Bottom-Up)

### 3.1 Présentation de l'approche

L'approche **Kimball** (Bus Architecture) est caractérisée par :
- Modèle **dénormalisé** en schéma étoile
- Construction **bottom-up** : Data Marts d'abord
- Optimisé pour les **requêtes analytiques**
- Accepte la **redondance** pour la performance

### 3.2 Modèle dimensionnel

```
                         ┌─────────────────┐
                         │   DIM_TEMPS     │
                         │   (date_id)     │
                         └────────┬────────┘
                                  │
┌───────────────┐       ┌────────┴────────┐       ┌─────────────────┐
│  DIM_CLIENT   │       │  FAIT_VENTES    │       │   DIM_PRODUIT   │
│ (customer_id) │───────│   (vente_id)    │───────│  (product_id)   │
└───────────────┘       │  - quantite     │       └─────────────────┘
                        │  - montant_brut │
┌───────────────┐       │  - montant_net  │
│DIM_GEOGRAPHIE │───────│  - montant_eur  │
│   (geo_id)    │       │  - remise       │
└───────────────┘       └────────┬────────┘
                                 │
                                 │ (lien via date_id, product_id)
                                 │
┌───────────────┐       ┌────────┴────────┐
│DIM_RAISON_RET │───────│  FAIT_RETOURS   │
│  (raison_id)  │       │  (return_id)    │
└───────────────┘       │  - montant      │
                        │  - nb_retours   │
                        └─────────────────┘
```

### 3.3 Tables dimensionnelles

| Dimension | Clé primaire | Attributs clés | Lignes |
|-----------|--------------|----------------|--------|
| DIM_TEMPS | date_id | jour, mois, année, trimestre, semestre, weekend | 820 |
| DIM_CLIENT | customer_id | genre, tranche_age, geo_id, ancienneté | 990 |
| DIM_PRODUIT | product_id | nom, catégorie, marque, gamme_prix | 996 |
| DIM_GEOGRAPHIE | geo_id | ville, pays, région | 8 |
| DIM_RAISON_RETOUR | raison_id | libellé, catégorie, imputable_vendeur | 6 |

### 3.4 Tables de faits

| Fait | Clé | Mesures | Lignes |
|------|-----|---------|--------|
| FAIT_VENTES | vente_id | quantité, montant_brut, montant_net, montant_eur, remise | 14 680 |
| FAIT_RETOURS | return_id | montant_retour, nb_retours | 78 |

### 3.5 Implémentation

- **SQL DDL** : Script `05_DataWarehouse/kimball/01_create_tables.sql`
- **SQL ETL** : Script `05_DataWarehouse/kimball/02_kimball_etl.sql`
- **Données** : Dossier `05_DataWarehouse/kimball/data/`
- **Base SQLite** : `05_DataWarehouse/kimball/entrepot_donnees.db`

---

## 4. Architecture Inmon (Top-Down)

### 4.1 Présentation de l'approche

L'approche **Inmon** (Corporate Information Factory) est caractérisée par :
- Modèle **normalisé 3NF** (3ème forme normale)
- Construction **top-down** : DW central d'abord
- **ODS** (Operational Data Store) intégré
- Data Marts **dérivés** du DW

### 4.2 Modèle 3NF

```
┌──────────────────────────────────────────────────────────────────┐
│                    OPERATIONAL DATA STORE (3NF)                  │
├──────────────────────────────────────────────────────────────────┤
│                                                                  │
│  ┌─────────────┐     ┌─────────────┐     ┌─────────────────────┐ │
│  │   PAYS      │◄────│   VILLE     │◄────│      CLIENT         │ │
│  │  (pays_id)  │     │  (ville_id) │     │   (client_id)       │ │
│  └─────────────┘     └─────────────┘     └─────────────────────┘ │
│                                                                  │
│  ┌─────────────┐     ┌─────────────┐     ┌─────────────────────┐ │
│  │  CATEGORIE  │◄────│   PRODUIT   │     │      MARQUE         │ │
│  │ (cat_id)    │     │ (produit_id)│◄────│   (marque_id)       │ │
│  └─────────────┘     └─────────────┘     └─────────────────────┘ │
│                                                                  │
│  ┌─────────────────────────────────────────────────────────────┐ │
│  │                    COMMANDE (commande_id)                   │ │
│  │    client_id, date, statut, canal_id, devise_id             │ │
│  └──────────────────────────┬──────────────────────────────────┘ │
│                             │                                    │
│  ┌──────────────────────────┴──────────────────────────────────┐ │
│  │           LIGNE_COMMANDE (commande_id, ligne_id)            │ │
│  │       produit_id, quantite, prix_unitaire, remise           │ │
│  └─────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────┘
```

### 4.3 Tables normalisées (ODS)

| Table | Clé | Description | Lignes |
|-------|-----|-------------|--------|
| PAYS | pays_id | Référentiel géographique niveau 1 | 7 |
| VILLE | ville_id | Référentiel géographique niveau 2 (→ pays_id) | 8 |
| CLIENT | client_id | Données client normalisées (→ ville_id) | 990 |
| CATEGORIE | categorie_id | Catégories/sous-catégories produits | ~20 |
| MARQUE | marque_id | Référentiel marques | ~50 |
| PRODUIT | produit_id | Catalogue (→ categorie_id, marque_id) | 1 000 |
| CANAL | canal_id | WEB, MOBILE, STORE | 3 |
| DEVISE | devise_id | EUR, USD, GBP + taux API | 3 |
| COMMANDE | commande_id | En-tête commande | ~7 600 |
| LIGNE_COMMANDE | commande_id, ligne_id | Détail lignes | ~14 700 |
| RAISON_RETOUR | raison_id | Référentiel raisons | 6 |
| RETOUR | retour_id | Transactions retours | 79 |

### 4.4 Data Marts dérivés

Les Data Marts sont **générés à partir de l'ODS** par jointures :
- **DM_VENTES** : Vue dénormalisée des ventes avec toutes les dimensions
- **DM_RETOURS** : Vue dénormalisée des retours

### 4.5 Implémentation

- **Python ETL** : Notebook `04_ETL/inmon/inmon_3nf_pipeline.ipynb`
- **Export ODS** : Dossier `05_DataWarehouse/inmon/inmon_3nf/`
- **Export Data Marts** : Dossier `05_DataWarehouse/inmon/inmon_3nf/datamarts/`
- **Chargement SQLite** : Notebook `05_DataWarehouse/inmon/load_inmon_to_sqlite.ipynb`
- **Base SQLite** : `05_DataWarehouse/inmon/inmon_3nf.db`

---

## 5. Comparaison des architectures

### 5.1 Tableau comparatif

| Critère | Kimball | Inmon |
|---------|---------|-------|
| **Approche** | Bottom-Up | Top-Down |
| **Modèle** | Étoile dénormalisé | 3NF normalisé |
| **Focus** | Data Mart métier | Entreprise globale |
| **Redondance** | Acceptée (performance) | Minimisée (cohérence) |
| **Complexité requêtes** | Simple (peu de jointures) | Complexe (nombreuses jointures) |
| **Maintenance** | Évolution par mart | Centralisation |
| **Performance lecture** | ⭐⭐⭐⭐⭐ | ⭐⭐⭐ |
| **Cohérence données** | ⭐⭐⭐ | ⭐⭐⭐⭐⭐ |
| **Temps implémentation** | Rapide | Long |

### 5.2 Recommandations par cas d'usage

| Besoin | Architecture recommandée |
|--------|--------------------------|
| Reporting opérationnel rapide | Kimball |
| Analyse ad-hoc exploratoire | Kimball |
| Source de vérité unique | Inmon |
| Intégration multi-sources | Inmon |
| Time-to-market court | Kimball |
| Gouvernance stricte | Inmon |

### 5.3 Choix pour ce projet

Les **deux architectures** ont été implémentées pour démontrer leur complémentarité :
- **Kimball** : Utilisé pour le reporting et les KPI (accès rapide)
- **Inmon** : Utilisé comme source normalisée et traçable

---

## 6. Intégration API externe

### 6.1 API Frankfurter

L'**API Frankfurter** fournit les taux de change en temps réel.

**Endpoint** : `https://api.frankfurter.app/latest?from=EUR`

**Réponse** :
```json
{
  "amount": 1,
  "base": "EUR",
  "date": "2025-01-24",
  "rates": {
    "USD": 1.0424,
    "GBP": 0.84145
  }
}
```

### 6.2 Utilisation dans l'ETL - Taux Historiques

Pour une conversion précise, l'ETL récupère les **taux historiques** au 1er de chaque mois présent dans les données (15 mois : janvier 2023 → mars 2024).

```python
def get_historical_rates_by_month(orders_df):
    """Récupère les taux pour chaque mois unique dans les données"""
    unique_months = orders_df['order_date'].dt.to_period('M').unique()
    rates = {}
    for period in unique_months:
        date_str = f"{period.year}-{period.month:02d}-01"
        url = f"https://api.frankfurter.app/{date_str}?from=EUR&to=USD,GBP"
        response = requests.get(url, timeout=10)
        data = response.json()
        rates[(period.year, period.month)] = {
            'EUR': 1.0, 'USD': data['rates']['USD'], 'GBP': data['rates']['GBP']
        }
    return rates
```

Ainsi, une commande de janvier 2023 en USD utilise le taux du 01/01/2023 (1 EUR = 1.0666 USD), pas le taux du jour.

### 6.3 Conversion des montants

Toutes les transactions sont converties en EUR :
```
montant_eur = montant_devise / taux_change[devise]
```

### 6.4 Gestion des erreurs

En cas d'indisponibilité de l'API, des **taux de secours** sont utilisés :
- EUR : 1.0
- USD : 1.08
- GBP : 0.85

---

## 7. Indicateurs clés de performance (KPI)

### 7.1 KPI Financiers

| KPI | Valeur | Description |
|-----|--------|-------------|
| CA Net (EUR) | 45 557 664 € | Chiffre d'affaires après remises (avec taux historiques) |
| Nb Commandes | 7 653 | Volume transactionnel |
| Panier Moyen | 5 953 € | CA / Commandes |

### 7.2 KPI par Canal

| Canal | CA (EUR) | Part (%) |
|-------|----------|----------|
| WEB | ~15 M€ | 33% |
| MOBILE | ~15 M€ | 33% |
| STORE | ~15 M€ | 33% |

Distribution équilibrée entre les canaux.

### 7.3 KPI Retours

| KPI | Valeur | Seuil | Statut |
|-----|--------|-------|--------|
| Taux de retour | 1.29% | < 5% | 🟢 Excellent |
| Montant retours | 22 610 € | - | - |
| Nombre retours | 78 | - | - |
| % Imputable vendeur | ~76% | < 70% | 🟡 À surveiller |

*Note : Le taux de retour (78 retours / 7 653 commandes ≈ 1.29%) est calculé après exclusion des retours sur commandes CANCELLED (règle métier RM1).*

### 7.4 Interprétation métier

1. **Taux de retour excellent** (0.53%) : Qualité produit satisfaisante
2. **Part élevée retours imputables** (~76%) : 
   - Actions recommandées : 
     - Audit qualité fournisseurs
     - Amélioration emballage transport
     - Fiches produits plus précises
3. **Canaux équilibrés** : Stratégie omnicanale réussie

---

## 8. Interprétation décisionnelle des KPI

### 8.1 Synthèse pour la Direction

| KPI | Valeur | Diagnostic | Action prioritaire |
|-----|--------|------------|-------------------|
| CA Net | 45.5 M€ | ✅ Excellent | Maintenir la stratégie |
| Taux retour | 1.29% | ✅ Excellent | Surveiller |
| % Retours imputables | ~76% | ⚠️ Élevé | **Action urgente** |
| Répartition canaux | 33/33/33 | ✅ Équilibré | Optimiser |

### 8.2 Recommandations stratégiques

#### Court terme (< 3 mois)
1. **Audit logistique** : Réduire les erreurs de picking (retours "mauvais article")
2. **Révision transporteurs** : Réduire les dommages transport
3. **Mise à jour fiches produits** : Réduire les retours "non conforme"

#### Moyen terme (3-6 mois)
1. **Programme fidélité** : Capitaliser sur les clients à fort panier
2. **Expansion Allemagne** : Diversifier la dépendance Europe Ouest (48.6% CA)
3. **Audit qualité fournisseurs** : Réduire les produits défectueux

### 8.3 Objectifs N+1

| KPI | Actuel | Objectif | Variation |
|-----|--------|----------|-----------|
| CA Net | 45.5 M€ | 50 M€ | +10% |
| Retours imputables | ~76% | < 50% | ~-26 pts |
| Part CA Allemagne | 13.6% | 20% | +6.4 pts |

### 8.4 Impact financier estimé

- Réduction retours imputables : **~5 000 €/an** d'économie
- Expansion Allemagne : **+3 M€** CA potentiel
- Programme fidélité : **+5%** rétention → **+2.3 M€**

---

## 9. Gestion de la qualité des données

### 9.1 Règles de filtrage

| Règle | Champ | Condition | Impact |
|-------|-------|-----------|--------|
| R1 | order_id | > 0 | Exclusion commandes test |
| R2 | product_id | 1-1000 | Exclusion produits invalides |
| R3 | qty | > 0 | Exclusion quantités nulles |
| R4 | unit_price | > 0 | Exclusion prix invalides |
| R5 | city | ≠ "1234", "UnknownCity" | Exclusion adresses invalides |
| R6 | return_ts | 2020-2030 | Exclusion dates aberrantes |
| R7 | list_price | > 0 | Exclusion produits prix négatifs |
| **R8** | **statut + retour** | **CANCELLED → pas de retour** | **Règle métier : une commande annulée ne peut pas être retournée** |
| **R9 (F29)** | **retour + statut commande** | **order_id NOT IN (CANCELLED)** | **Exclusion retours sur commandes CANCELLED = fraudes** |

### 9.2 Règles métier

| Règle | Description | Justification |
|-------|-------------|---------------|
| RM1 | Une commande CANCELLED ne peut pas avoir de retour | Logique métier : pas de livraison = pas de retour possible |
| RM2 | Un retour ne peut concerner que des commandes PAID ou REFUNDED | Seules les commandes livrées peuvent être retournées |
| RM3 | La date de retour doit être postérieure à la date de commande | Cohérence temporelle |

#### ⚠️ Anomalie détectée dans les données sources

| Anomalie | Quantité | Impact |
|----------|----------|--------|
| Retours sur commandes CANCELLED | **~20-21 sur 100** (~20%) | Incohérence métier majeure |

**Action corrective appliquée** : Les retours sur commandes CANCELLED sont exclus car ils violent la règle RM1. Après filtrage :
- **Kimball FAIT_RETOURS** : 78 retours valides (21 exclus, dont 1 date invalide)
- **Inmon ODS_RETOUR** : 79 retours valides (20 exclus)

### 9.3 Transformations

- **Genre** : M → Homme, F → Femme
- **Tranche d'âge** : Calcul depuis date de naissance
- **Gamme prix** : Budget (<50€), Moyen, Premium, Luxe (>1000€)
- **Région** : Mapping pays → région européenne
- **Canal** : Standardisation en majuscules

### 9.3 Traçabilité

Chaque enregistrement dans le DW contient :
- `load_date` : Date de chargement
- Clés étrangères vers tables sources

---

## 10. Conformité RGPD

### 10.1 Données personnelles identifiées

| Donnée | Catégorie RGPD | Sensibilité | Finalité |
|--------|----------------|-------------|----------|
| customer_id | Identifiant | Faible | Identification |
| gender | Données personnelles | Moyenne | Segmentation |
| birth_date | Données personnelles | Moyenne | Analyse démographique |
| city, country | Données personnelles | Faible | Analyse géographique |

### 10.2 Mesures de conformité

#### Privacy by Design
- **Minimisation** : Pas de collecte de nom, email, téléphone
- **Pseudonymisation** : Utilisation d'identifiants techniques
- **Agrégation** : Tranches d'âge plutôt que dates précises

#### Politique de rétention
| Type de données | Durée conservation | Justification |
|-----------------|-------------------|---------------|
| Transactions | 10 ans | Obligation comptable |
| Données client | 3 ans après inactivité | Prescription |
| Agrégats | Illimitée | Anonymes |

### 10.3 Droits des personnes

Procédures implémentées :
- ✅ **Droit d'accès** : Export CSV sous 30 jours
- ✅ **Droit à l'effacement** : Anonymisation (préserve les agrégats)
- ✅ **Droit à la portabilité** : Export JSON/CSV

### 10.4 Mesures de sécurité recommandées

| Mesure | Priorité | Statut |
|--------|----------|--------|
| Chiffrement au repos (AES-256) | Haute | À implémenter |
| Contrôle d'accès RBAC | Haute | À implémenter |
| Journalisation des accès | Moyenne | À implémenter |

---

## 11. Gouvernance des données

### 11.1 Organisation

#### Rôles et responsabilités (RACI)

| Activité | Data Owner | Data Steward | Data Engineer |
|----------|------------|--------------|---------------|
| Définition données | **R** | A | C |
| Qualité données | A | **R** | C |
| ETL et pipelines | I | C | **R** |
| Conformité RGPD | A | C | C |

### 11.2 Dimensions de qualité

| Dimension | Métrique | Seuil | Valeur actuelle |
|-----------|----------|-------|-----------------|
| Complétude | % champs renseignés | > 95% | 99% ✅ |
| Exactitude | % données vérifiées | > 99% | 100% ✅ |
| Unicité | % doublons | 0% | 0% ✅ |
| Fraîcheur | Délai mise à jour | < 24h | ✅ |

### 11.3 Lineage des données

```
customers_1000.csv ──┬──► DIM_CLIENT ──┬──► FAIT_VENTES
orders_10000.csv ────┼──► DIM_TEMPS ───┤
order_list_15000.csv ┼──► DIM_PRODUIT ─┤
products_1000.json ──┘                 │
API Frankfurter ─────► Taux change ────┘
returns_100.csv ─────► DIM_RAISON ─────► FAIT_RETOURS
```

### 11.4 Processus de gestion des incidents

| Niveau | Exemple | Délai résolution |
|--------|---------|------------------|
| P1 | DW indisponible | < 4h |
| P2 | ETL en échec | < 8h |
| P3 | Anomalie qualité | < 24h |

---

## 12. Conclusion et perspectives

### 12.1 Résultats obtenus

✅ **Objectifs atteints** :
- Deux architectures fonctionnelles (Kimball et Inmon)
- ETL Python et SQL opérationnels
- Intégration API Frankfurter réussie
- KPI calculés et documentés
- Gestion qualité des données
- **Conformité RGPD analysée**
- **Gouvernance des données formalisée**
- **Interprétation décisionnelle des KPI**

### 12.2 Points forts du projet

1. **Double architecture** : Démonstration de maîtrise des deux approches
2. **API temps réel** : Conversion devises automatique
3. **Qualité données** : Filtrage et nettoyage rigoureux
4. **Documentation** : KPI formalisés avec objectifs métier
5. **RGPD** : Analyse complète de conformité
6. **Gouvernance** : Cadre formel de gestion des données
7. **Aide à la décision** : Interprétation métier des indicateurs

### 12.3 Perspectives d'amélioration

| Amélioration | Description | Priorité |
|--------------|-------------|----------|
| Historisation SCD | Gestion des changements lents (Type 2) | Haute |
| Temps réel | Streaming avec Kafka | Moyenne |
| ML | Prédiction retours, segmentation | Moyenne |
| Catalogue données | DataHub / Apache Atlas | Basse |

---

## 13. Annexes

### A. Structure des fichiers

```
Entrepot de donnée/
├── 01_Sources/                    # Fichiers bruts (CSV, JSON)
├── 02_Documentation/              # Exploration + KPI + RGPD + Gouvernance
│   ├── exploration_donnees.ipynb
│   ├── documentation_kpi.md
│   ├── interpretation_decisionnelle_kpi.md
│   ├── conformite_rgpd.md
│   └── gouvernance_donnees.md
├── 03_Modelisation/               # Schémas dimensionnels
├── 04_ETL/                        # Pipelines ETL
│   └── inmon/                     # ═══ ETL INMON (Python) ═══
│       └── inmon_3nf_pipeline.ipynb
├── 05_DataWarehouse/              # Entrepôts de données
│   ├── kimball/                   # ═══ KIMBALL (100% SQL) ═══
│   │   ├── 01_create_tables.sql   #     DDL création tables
│   │   ├── 02_kimball_etl.sql     #     ETL complet (staging→dim→fait→KPI)
│   │   ├── data/                  #     CSV dimensions + faits
│   │   └── entrepot_donnees.db    #     Base SQLite Kimball
│   └── inmon/                     # ═══ INMON (3NF + Data Marts) ═══
│       ├── inmon_3nf/             #     Tables 3NF (12 fichiers CSV)
│       │   └── datamarts/         #     Data Marts dénormalisés
│       ├── load_inmon_to_sqlite.ipynb  # Chargement en base
│       └── inmon_3nf.db           #     Base SQLite Inmon
├── 06_Reporting/                  # Analyses et visualisations
└── 07_Livrables/                  # Rapports finaux
```

### B. Conformité des ETL

| Architecture | Langage | Fichier | DataFrame ? |
|--------------|---------|---------|-------------|
| **Kimball** | SQL pur | `05_DataWarehouse/kimball/02_kimball_etl.sql` | ❌ Non |
| **Inmon** | Python | `04_ETL/inmon/inmon_3nf_pipeline.ipynb` | ✅ Oui (pandas) |

### C. Bases de données

| Base | Architecture | Emplacement | Tables |
|------|--------------|-------------|--------|
| `entrepot_donnees.db` | **Kimball** (Étoile) | `05_DataWarehouse/kimball/` | dim_*, fait_* |
| `inmon_3nf.db` | **Inmon** (3NF) | `05_DataWarehouse/inmon/` | pays, ville, client, produit, commande... |

### D. Commandes d'exécution

```bash
# ═══════════════════════════════════════════════════════════
# ETL KIMBALL (100% SQL - Aucun DataFrame)
# ═══════════════════════════════════════════════════════════

# Option PostgreSQL :
psql -d entrepot -f 05_DataWarehouse/kimball/02_kimball_etl.sql
# Puis charger les CSV avec \copy

# Option SQLite :
sqlite3 05_DataWarehouse/kimball/entrepot_donnees.db < 05_DataWarehouse/kimball/02_kimball_etl.sql

# ═══════════════════════════════════════════════════════════
# ETL INMON (Python avec pandas)
# ═══════════════════════════════════════════════════════════
jupyter notebook 04_ETL/inmon/inmon_3nf_pipeline.ipynb

# Chargement en base SQLite
jupyter notebook 05_DataWarehouse/inmon/load_inmon_to_sqlite.ipynb

# ═══════════════════════════════════════════════════════════
# Reporting
# ═══════════════════════════════════════════════════════════
jupyter notebook 06_Reporting/reporting_analyses.ipynb
```

### E. Références

- Kimball, R. (2013). *The Data Warehouse Toolkit*
- Inmon, W.H. (2005). *Building the Data Warehouse*
- API Frankfurter : https://www.frankfurter.app/
- CNIL (2018). *Guide RGPD du développeur*
- DAMA International (2017). *DMBOK - Data Management Body of Knowledge*

---

