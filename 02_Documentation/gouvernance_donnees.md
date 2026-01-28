# Gouvernance des Données
## Cadre de Gouvernance pour l'Entrepôt de Données E-commerce

**Version** : 1.0  
**Date** : Janvier 2026  

---

## 1. Introduction

### 1.1 Objectifs de la gouvernance

La gouvernance des données vise à :
- **Garantir la qualité** des données dans l'entrepôt
- **Assurer la conformité** réglementaire (RGPD)
- **Définir les responsabilités** de chaque acteur
- **Standardiser** les processus de gestion des données

### 1.2 Périmètre

Ce cadre s'applique à :
- L'entrepôt de données (Kimball + Inmon)
- Les sources de données (5 fichiers + API Frankfurter)
- Les Data Marts dérivés
- Les rapports et KPI

---

## 2. Organisation et Rôles

### 2.1 Matrice RACI

| Activité | Data Owner | Data Steward | Data Engineer | Analyste | DPO |
|----------|------------|--------------|---------------|----------|-----|
| Définition des données | **R** | A | C | I | C |
| Qualité des données | A | **R** | C | I | I |
| ETL et pipelines | I | C | **R** | I | I |
| Création KPI | C | C | A | **R** | I |
| Conformité RGPD | A | C | C | I | **R** |
| Accès aux données | **R** | A | C | I | C |

*R = Responsable, A = Approbateur, C = Consulté, I = Informé*

### 2.2 Définition des rôles

#### Data Owner (Propriétaire des données)
- **Qui** : Direction métier (Commercial, Marketing)
- **Responsabilités** :
  - Définir les règles métier
  - Valider les définitions de données
  - Autoriser les accès
  - Arbitrer les conflits de qualité

#### Data Steward (Gardien des données)
- **Qui** : Référent fonctionnel
- **Responsabilités** :
  - Maintenir le dictionnaire de données
  - Surveiller la qualité quotidienne
  - Documenter les anomalies
  - Former les utilisateurs

#### Data Engineer
- **Qui** : Équipe technique Data
- **Responsabilités** :
  - Développer et maintenir les ETL
  - Optimiser les performances
  - Implémenter les contrôles qualité
  - Gérer les incidents techniques

#### Data Analyst
- **Qui** : Équipe BI/Analytics
- **Responsabilités** :
  - Créer les rapports et dashboards
  - Analyser les données
  - Définir les KPI avec le métier
  - Alerter sur les anomalies

---

## 3. Dictionnaire de Données

### 3.1 Catalogue des entités

#### DIM_CLIENT

| Attribut | Type | Description | Règle métier | Source |
|----------|------|-------------|--------------|--------|
| customer_id | INT | Identifiant unique client | PK, auto-généré | customers_1000.csv |
| genre | VARCHAR | Genre du client | M=Homme, F=Femme, Autre | customers_1000.csv |
| tranche_age | VARCHAR | Segment d'âge | Calculé depuis birth_date | Dérivé |
| geo_id | INT | Lien géographie | FK vers DIM_GEOGRAPHIE | customers_1000.csv |
| date_inscription | DATE | Date création compte | Format YYYY-MM-DD | customers_1000.csv |

#### DIM_PRODUIT

| Attribut | Type | Description | Règle métier | Source |
|----------|------|-------------|--------------|--------|
| product_id | INT | Identifiant produit | PK, 1-1000 | products_1000.json |
| nom | VARCHAR | Nom commercial | Non null | products_1000.json |
| categorie | VARCHAR | Catégorie principale | Liste fermée | products_1000.json |
| marque | VARCHAR | Marque fabricant | Non null | products_1000.json |
| gamme_prix | VARCHAR | Segment prix | Budget/Moyen/Premium/Luxe | Dérivé |

#### FAIT_VENTES

| Attribut | Type | Description | Règle métier | Source |
|----------|------|-------------|--------------|--------|
| vente_id | INT | Identifiant transaction | PK, auto-généré | Dérivé |
| order_id | INT | Numéro commande | > 0 obligatoire | orders_10000.csv |
| montant_net_eur | DECIMAL | Montant après remise en EUR | Calculé avec taux API | Dérivé |
| quantite | INT | Nombre d'unités | > 0 obligatoire | order_list_15000.csv |

### 3.2 Glossaire métier

| Terme | Définition | Calcul |
|-------|------------|--------|
| CA Net | Chiffre d'affaires après remises | Σ(qty × prix - remise) |
| Panier moyen | Montant moyen par commande | CA Net / Nb commandes |
| Taux de retour | % de commandes avec retour | Nb retours / Nb commandes × 100 |
| Client actif | Client avec ≥1 commande | COUNT(DISTINCT customer_id) |

---

## 4. Gestion de la Qualité

### 4.1 Dimensions de la qualité

| Dimension | Définition | Métrique | Seuil acceptable |
|-----------|------------|----------|------------------|
| **Complétude** | Absence de valeurs nulles | % champs renseignés | > 95% |
| **Exactitude** | Conformité à la réalité | % données vérifiées | > 99% |
| **Cohérence** | Uniformité entre sources | Nb incohérences | 0 |
| **Fraîcheur** | Actualité des données | Délai mise à jour | < 24h |
| **Unicité** | Absence de doublons | % doublons | 0% |

### 4.2 Règles de qualité implémentées

#### Contrôles à l'extraction
```python
# Règle Q1 : order_id valide
df = df[df['order_id'] > 0]

# Règle Q2 : product_id dans plage
df = df[(df['product_id'] > 0) & (df['product_id'] <= 1000)]

# Règle Q3 : quantité positive
df = df[df['qty'] > 0]

# Règle Q4 : prix positif
df = df[df['unit_price'] > 0]

# Règle Q5 : prix catalogue valide
# Exclut les produits avec prix négatif dans le catalogue
df = df[df['product_id'].isin(produits_prix_valide)]

# Règle Q6 : order_id existant (via INNER JOIN)
# Exclut les lignes orphelines sans commande correspondante
ventes = order_items.merge(orders, on='order_id', how='inner')
```

#### Contrôles à la transformation
```python
# Règle Q7 : Ville valide
df = df[~df['city'].isin(['1234', 'UnknownCity', ''])]

# Règle Q8 : Date cohérente
df = df[df['date'].dt.year.between(2020, 2030)]

# Règle Q9 : Clients complets (pas de valeurs manquantes critiques)
df = df[df['gender'].notna() & df['country'].notna() & df['registration_date'].notna()]

# Règle Q10 : Produits avec catégorie
df = df[df['category'].notna()]

# Règle Q11 (F29) : Retours sur commandes CANCELLED exclus (fraudes)
# Une commande annulée ne peut pas avoir de retour légitime
orders_cancelled = set(orders[orders['status'] == 'CANCELLED']['order_id'])
returns = returns[~returns['order_id'].isin(orders_cancelled)]
```

### 4.3 Anomalies de prix détectées et corrigées

> **Analyse effectuée** : Comparaison entre `list_price` (catalogue produit) et `unit_price` (prix de vente)

#### Incohérences identifiées

| Type d'anomalie | Description | Produits concernés | Impact |
|-----------------|-------------|-------------------|--------|
| **Prix catalogue négatif** | `list_price < 0` | 991 (Bic OO380: -305.89€), 992 (Tefal NH446: -255.08€) | 38 lignes exclues |
| **Écart prix important** | `unit_price` très différent de `list_price` | 74.3% des ventes | Données de test indépendantes |

#### Statistiques des écarts

| Métrique | Prix catalogue (`list_price`) | Prix vente (`unit_price`) |
|----------|------------------------------|---------------------------|
| Minimum | -305.89 € ⚠️ | 5.14 € |
| Maximum | 3 733.88 € | 2 499.87 € |
| Moyenne | 680.36 € | 1 246.59 € |

#### Décision de correction

```python
# RÈGLE APPLIQUÉE : Exclusion des produits avec prix catalogue aberrant
produits_prix_valide = products_df[products_df['list_price'] > 0]['product_id'].tolist()
order_items_clean = order_items_clean[order_items_clean['product_id'].isin(produits_prix_valide)]
```

**Justification** : Les prix négatifs sont des erreurs de données qui faussent :
- Les calculs de marge
- La segmentation par gamme de prix
- Les analyses de rentabilité

**Impact** : 38 lignes exclues (0.26% des données), soit 96 663 € de CA (0.21%)

### 4.4 Tableau de bord qualité

| Indicateur | Valeur actuelle | Seuil | Statut |
|------------|-----------------|-------|--------|
| Complétude clients | 99% | 95% | ✅ |
| Exactitude order_id | 100% | 99% | ✅ |
| Cohérence FK produits | 100% | 100% | ✅ |
| Doublons ventes | 0% | 0% | ✅ |
| Produits prix valide | 99.8% | 95% | ✅ |
| Données exclues | 1.8% | < 5% | ✅ |

### 4.5 Processus de remédiation

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│  Détection  │────►│   Analyse   │────►│ Correction  │
│  anomalie   │     │   cause     │     │   source    │
└─────────────┘     └─────────────┘     └─────────────┘
       │                   │                   │
       ▼                   ▼                   ▼
   Alerte auto       Ticket JIRA         Validation
   Data Steward      Data Engineer       Data Owner
```

---

## 5. Gestion des Métadonnées

### 5.1 Types de métadonnées

| Type | Exemple | Stockage |
|------|---------|----------|
| **Techniques** | Types, tailles, index | Schéma BDD |
| **Métier** | Définitions, règles | Dictionnaire |
| **Opérationnelles** | Date chargement, source | Colonnes audit |
| **Lineage** | Origine, transformations | Documentation |

### 5.2 Traçabilité (Lineage)

```
┌─────────────────────────────────────────────────────────────────┐
│                        DATA LINEAGE                              │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  customers_1000.csv ──┬──► DIM_CLIENT ──┬──► FAIT_VENTES        │
│                       │                 │                        │
│  orders_10000.csv ────┼──► DIM_TEMPS ───┤                        │
│                       │                 │                        │
│  order_list_15000.csv ┼──► DIM_PRODUIT ─┤                        │
│                       │                 │                        │
│  products_1000.json ──┘                 │                        │
│                                         │                        │
│  API Frankfurter ─────► Taux change ────┘                        │
│                                                                  │
│  returns_100.csv ─────► DIM_RAISON ─────► FAIT_RETOURS          │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 6. Gestion des Accès

### 6.1 Matrice d'habilitations

| Rôle | Lecture DIM | Lecture FAIT | Écriture | Admin |
|------|-------------|--------------|----------|-------|
| Data Owner | ✅ | ✅ | ❌ | ❌ |
| Data Steward | ✅ | ✅ | ✅ | ❌ |
| Data Engineer | ✅ | ✅ | ✅ | ✅ |
| Analyste | ✅ | ✅ | ❌ | ❌ |
| Direction | ✅ (agrégé) | ✅ (agrégé) | ❌ | ❌ |

### 6.2 Procédure de demande d'accès

1. **Demande** : Formulaire avec justification métier
2. **Validation** : Data Owner + DPO (si données personnelles)
3. **Implémentation** : Data Engineer (création compte/rôle)
4. **Revue** : Audit trimestriel des accès

---

## 7. Cycle de Vie des Données

### 7.1 États des données

```
┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐
│  Brute   │───►│ Validée  │───►│ Publiée  │───►│ Archivée │
│ (Staging)│    │  (ODS)   │    │   (DW)   │    │          │
└──────────┘    └──────────┘    └──────────┘    └──────────┘
     ▲               │                               │
     │               ▼                               ▼
   Source      Contrôle qualité              Purge (RGPD)
```

### 7.2 Politique de rétention

| Type de données | Durée active | Archive | Purge |
|-----------------|--------------|---------|-------|
| Transactions | 3 ans | 10 ans | Après 10 ans |
| Clients | 3 ans inactivité | - | Anonymisation |
| Logs ETL | 1 an | - | Suppression |
| Agrégats | Illimitée | - | - |

---

## 8. Processus Opérationnels

### 8.1 ETL quotidien

| Étape | Heure | Durée | Responsable |
|-------|-------|-------|-------------|
| Extraction sources | 02:00 | 15 min | Auto |
| Appel API Frankfurter | 02:15 | 1 min | Auto |
| Transformation | 02:20 | 30 min | Auto |
| Contrôle qualité | 02:50 | 10 min | Auto |
| Chargement DW | 03:00 | 20 min | Auto |
| Notification | 03:30 | - | Email |

### 8.2 Gestion des incidents

| Niveau | Exemple | Délai résolution | Escalade |
|--------|---------|------------------|----------|
| **P1** | DW indisponible | < 4h | Direction SI |
| **P2** | ETL en échec | < 8h | Data Engineer |
| **P3** | Anomalie qualité | < 24h | Data Steward |
| **P4** | Demande évolution | Sprint suivant | Product Owner |

---

## 9. Indicateurs de Gouvernance

### 9.1 KPI de gouvernance

| Indicateur | Cible | Fréquence mesure |
|------------|-------|------------------|
| Score qualité global | > 95% | Quotidien |
| Couverture documentation | 100% | Mensuel |
| Incidents P1/P2 | 0/mois | Mensuel |
| Conformité RGPD | 100% | Trimestriel |
| Satisfaction utilisateurs | > 4/5 | Semestriel |

### 9.2 Revue de gouvernance

**Fréquence** : Mensuelle
**Participants** : Data Owner, Data Steward, Data Engineer, DPO
**Ordre du jour** :
1. Revue des incidents
2. Indicateurs qualité
3. Demandes d'évolution
4. Points RGPD
5. Plan d'action

---

## 10. Évolutions et Améliorations

### 10.1 Roadmap gouvernance

| Trimestre | Action | Priorité |
|-----------|--------|----------|
| Q1 2025 | Mise en place cadre | ✅ Fait |
| Q2 2025 | Automatisation contrôles | Haute |
| Q3 2025 | Catalogue de données (DataHub) | Moyenne |
| Q4 2025 | Certification Data Stewards | Basse |

### 10.2 Outils recommandés

| Besoin | Outil | Statut |
|--------|-------|--------|
| Catalogue données | Apache Atlas / DataHub | À évaluer |
| Qualité automatisée | Great Expectations | À évaluer |
| Lineage | OpenLineage | À évaluer |
| Observabilité | Monte Carlo | À évaluer |

---

## 11. Annexes

### A. Template de fiche de données

```
=== FICHE DONNÉE ===
Nom : [Nom de l'attribut]
Table : [Table concernée]
Type : [Type SQL]
Description : [Description métier]
Source : [Origine]
Règles : [Règles de validation]
Propriétaire : [Data Owner]
Sensibilité : [Public/Interne/Confidentiel/Secret]
RGPD : [Oui/Non]
Dernière mise à jour : [Date]
```

### B. Checklist onboarding nouvel utilisateur

- [ ] Présentation du cadre de gouvernance
- [ ] Formation dictionnaire de données
- [ ] Attribution des accès
- [ ] Sensibilisation RGPD
- [ ] Contact Data Steward référent

---

*Cadre de gouvernance des données - Version 1.0*
*À réviser annuellement*
