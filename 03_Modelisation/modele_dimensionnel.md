# 📐 Modélisation Dimensionnelle - Entrepôt de Données E-Commerce

## 1. Schéma en Étoile

```
                              ┌─────────────────┐
                              │   DIM_TEMPS     │
                              │─────────────────│
                              │ PK date_id      │
                              │    date_complete│
                              │    jour         │
                              │    mois         │
                              │    annee        │
                              │    trimestre    │
                              │    jour_semaine │
                              │    est_weekend  │
                              └────────┬────────┘
                                       │
┌─────────────────┐           ┌────────┴────────┐           ┌─────────────────┐
│  DIM_CLIENT     │           │  FAIT_VENTES    │           │  DIM_PRODUIT    │
│─────────────────│           │─────────────────│           │─────────────────│
│ PK customer_id  │◄──────────│ FK customer_id  │──────────►│ PK product_id   │
│    genre        │           │ FK product_id   │           │    nom          │
│    date_naiss   │           │ FK date_id      │           │    categorie    │
│    tranche_age  │           │ FK geo_id       │           │    sous_categorie│
│ FK geo_id       │           │─────────────────│           │    marque       │
│    date_inscr   │           │    order_id     │           │    prix_catalogue│
└─────────────────┘           │    quantite     │           └─────────────────┘
                              │    prix_unitaire│
                              │    remise       │
                              │    montant_total│
                              │    devise       │
                              └────────┬────────┘
                                       │
                              ┌────────┴────────┐
                              │ DIM_GEOGRAPHIE  │
                              │─────────────────│
                              │ PK geo_id       │
                              │    ville        │
                              │    pays         │
                              │    code_pays    │
                              │    region       │
                              └─────────────────┘


                              ┌─────────────────┐
                              │  FAIT_RETOURS   │
                              │─────────────────│
                              │ PK return_id    │
                              │ FK order_id     │
                              │ FK product_id   │
                              │ FK date_id      │
                              │ FK raison_id    │
                              │─────────────────│
                              │    montant      │
                              └─────────────────┘

                              ┌─────────────────┐
                              │ DIM_RAISON_RETOUR│
                              │─────────────────│
                              │ PK raison_id    │
                              │    libelle      │
                              │    categorie    │
                              └─────────────────┘
```

---

## 2. Description des Dimensions

### 2.1 DIM_TEMPS (Dimension Temps)
| Colonne | Type | Description |
|---------|------|-------------|
| `date_id` | INT (PK) | Clé primaire (format YYYYMMDD) |
| `date_complete` | DATE | Date complète |
| `jour` | INT | Jour du mois (1-31) |
| `mois` | INT | Mois (1-12) |
| `nom_mois` | VARCHAR(20) | Nom du mois (Janvier, Février...) |
| `annee` | INT | Année (2023, 2024...) |
| `trimestre` | INT | Trimestre (1-4) |
| `semestre` | INT | Semestre (1-2) |
| `jour_semaine` | INT | Jour de la semaine (1=Lundi, 7=Dimanche) |
| `nom_jour` | VARCHAR(10) | Nom du jour (Lundi, Mardi...) |
| `est_weekend` | BOOLEAN | True si samedi ou dimanche |
| `est_ferie` | BOOLEAN | True si jour férié |

**Grain** : 1 ligne = 1 jour

---

### 2.2 DIM_CLIENT (Dimension Client)
| Colonne | Type | Description | Source |
|---------|------|-------------|--------|
| `customer_id` | INT (PK) | Identifiant client | customers.customer_id |
| `genre` | VARCHAR(10) | Genre (Homme/Femme/Autre) | customers.gender (M→Homme, F→Femme) |
| `date_naissance` | DATE | Date de naissance | customers.birth_date |
| `tranche_age` | VARCHAR(20) | Tranche d'âge calculée | Calculé (18-25, 26-35, 36-45...) |
| `geo_id` | INT (FK) | Référence géographie | Lookup vers DIM_GEOGRAPHIE |
| `date_inscription` | DATE | Date d'inscription | customers.registration_date |
| `anciennete_mois` | INT | Ancienneté en mois | Calculé |

**Grain** : 1 ligne = 1 client

**Transformations ETL** :
- `gender` : M → "Homme", F → "Femme", X → "Non spécifié"
- Calcul de `tranche_age` basé sur date_naissance
- Exclure ou traiter les villes aberrantes (1234, UnknownCity)

---

### 2.3 DIM_PRODUIT (Dimension Produit)
| Colonne | Type | Description | Source |
|---------|------|-------------|--------|
| `product_id` | INT (PK) | Identifiant produit | products.product_id |
| `nom` | VARCHAR(100) | Nom du produit | products.name |
| `categorie` | VARCHAR(50) | Catégorie principale | products.category |
| `sous_categorie` | VARCHAR(50) | Sous-catégorie | products.subcategory |
| `marque` | VARCHAR(50) | Marque | products.brand |
| `prix_catalogue` | DECIMAL(10,2) | Prix de référence | products.list_price |
| `gamme_prix` | VARCHAR(20) | Gamme de prix | Calculé (Budget/Moyen/Premium/Luxe) |

**Grain** : 1 ligne = 1 produit

**Transformations ETL** :
- Calcul de `gamme_prix` :
  - < 50€ → "Budget"
  - 50-200€ → "Moyen"
  - 200-1000€ → "Premium"
  - > 1000€ → "Luxe"

---

### 2.4 DIM_GEOGRAPHIE (Dimension Géographie)
| Colonne | Type | Description | Source |
|---------|------|-------------|--------|
| `geo_id` | INT (PK) | Clé surrogate | Auto-généré |
| `ville` | VARCHAR(50) | Nom de la ville | customers.city |
| `pays` | VARCHAR(50) | Nom complet du pays | Lookup (FR→France, UK→United Kingdom...) |
| `code_pays` | VARCHAR(3) | Code ISO pays | customers.country |
| `region` | VARCHAR(50) | Région/Zone | Calculé (Europe Ouest, Europe Sud...) |

**Grain** : 1 ligne = 1 combinaison ville/pays

**Mapping des pays** :
| Code | Pays | Région |
|------|------|--------|
| FR | France | Europe Ouest |
| UK | United Kingdom | Europe Ouest |
| DE | Germany | Europe Centrale |
| ES | Spain | Europe Sud |
| IT | Italy | Europe Sud |
| BE | Belgium | Europe Ouest |
| PT | Portugal | Europe Sud |

---

### 2.5 DIM_RAISON_RETOUR (Dimension Raison de Retour)
| Colonne | Type | Description | Source |
|---------|------|-------------|--------|
| `raison_id` | INT (PK) | Clé surrogate | Auto-généré |
| `libelle` | VARCHAR(50) | Raison complète | returns.reason |
| `categorie` | VARCHAR(30) | Catégorie de raison | Calculé |
| `imputable_vendeur` | BOOLEAN | Responsabilité vendeur | Calculé |

**Mapping des raisons** :
| Raison source | Catégorie | Imputable vendeur |
|---------------|-----------|-------------------|
| Customer changed mind | Client | Non |
| Wrong item | Logistique | Oui |
| Defective product | Qualité | Oui |
| Not as described | Qualité | Oui |
| Damaged during transport | Logistique | Oui |

---

## 3. Description des Tables de Faits

### 3.1 FAIT_VENTES (Fact Table - Ventes)
| Colonne | Type | Description | Source |
|---------|------|-------------|--------|
| `vente_id` | INT (PK) | Clé surrogate | Auto-généré |
| `order_id` | INT | ID commande | orders.order_id |
| `customer_id` | INT (FK) | Réf. client | orders.customer_id |
| `product_id` | INT (FK) | Réf. produit | order_items.product_id |
| `date_id` | INT (FK) | Réf. date | Lookup (orders.order_ts) |
| `geo_id` | INT (FK) | Réf. géographie | Via DIM_CLIENT |
| **Mesures** |
| `quantite` | INT | Quantité vendue | order_items.qty |
| `prix_unitaire` | DECIMAL(10,2) | Prix unitaire | order_items.unit_price |
| `remise` | DECIMAL(10,2) | Remise appliquée | order_items.discount |
| `montant_brut` | DECIMAL(10,2) | qty × unit_price | Calculé |
| `montant_net` | DECIMAL(10,2) | brut - remise | Calculé |
| `devise` | VARCHAR(3) | Devise | orders.currency |

**Grain** : 1 ligne = 1 ligne de commande (1 produit dans 1 commande)

---

### 3.2 FAIT_RETOURS (Fact Table - Retours)
| Colonne | Type | Description | Source |
|---------|------|-------------|--------|
| `return_id` | INT (PK) | ID retour | returns.return_id |
| `order_id` | INT | ID commande | returns.order_id |
| `product_id` | INT (FK) | Réf. produit | returns.product_id |
| `date_id` | INT (FK) | Réf. date retour | Lookup (returns.return_ts) |
| `raison_id` | INT (FK) | Réf. raison | Lookup |
| **Mesures** |
| `montant_retour` | DECIMAL(10,2) | Montant remboursé | returns.amount |
| `nb_retours` | INT | Compteur (=1) | Calculé |

**Grain** : 1 ligne = 1 retour

---

## 4. Indicateurs Clés (KPIs) possibles

### Ventes
- Chiffre d'affaires total / par période / par catégorie
- Panier moyen
- Quantité moyenne par commande
- Taux de remise moyen
- Top 10 produits / catégories / marques
- Évolution mensuelle des ventes

### Retours
- Taux de retour (nb retours / nb ventes)
- Montant total des retours
- Répartition par raison
- Taux de retour par catégorie produit

### Clients
- Répartition par tranche d'âge
- Répartition géographique
- Nouveaux clients par période

---

## 5. Prochaines Étapes

1. **Créer les scripts SQL** de création des tables (DDL)
2. **Développer l'ETL** pour alimenter l'entrepôt
3. **Charger les données** transformées
4. **Créer les requêtes analytiques** et dashboards
