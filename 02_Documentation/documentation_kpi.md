# Documentation des KPI - Entrepôt de Données M1

## 1. Vue d'ensemble

Ce document décrit les **indicateurs clés de performance (KPI)** implémentés dans le projet d'entrepôt de données e-commerce. Chaque KPI est documenté avec :
- **Objectif métier** : Pourquoi cet indicateur est important
- **Formule de calcul** : Comment il est calculé
- **Granularité** : Niveau de détail disponible
- **Source de données** : Tables utilisées
- **Seuils d'alerte** : Valeurs critiques à surveiller

---

## 2. KPI Financiers

### KPI-FIN-01 : Chiffre d'Affaires Net (CA Net)

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Mesurer le revenu total généré par les ventes après remises, indicateur principal de performance commerciale |
| **Formule** | `CA_Net = Σ (quantité × prix_unitaire - remise)` |
| **Devise** | EUR (conversion via API Frankfurter) |
| **Granularité** | Global, mensuel, par canal, par région, par catégorie |
| **Tables sources** | `fait_ventes`, `dim_temps`, `dim_geographie`, `dim_produit` |
| **Fréquence calcul** | Temps réel (rafraîchi à chaque ETL) |
| **Seuil alerte** | Variation > ±15% vs mois précédent |

**Valeur actuelle** : **45 557 664 €**

### KPI-FIN-02 : Panier Moyen

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Évaluer le montant moyen dépensé par transaction, indicateur de cross-selling |
| **Formule** | `Panier_Moyen = CA_Net / Nombre_Commandes` |
| **Devise** | EUR |
| **Granularité** | Global, par canal, par segment client |
| **Tables sources** | `fait_ventes` |
| **Fréquence calcul** | Quotidien |
| **Seuil alerte** | < 80% de l'objectif mensuel |

**Valeur actuelle** : **~5 953 €** (valeur élevée due à produits électroniques haut de gamme)

### KPI-FIN-03 : CA par Canal de Vente

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Comparer l'efficacité des canaux de distribution (WEB, MOBILE, STORE) |
| **Formule** | `CA_Canal = Σ montant_net_eur WHERE canal = X` |
| **Devise** | EUR |
| **Granularité** | Par canal, mensuel |
| **Tables sources** | `fait_ventes`, `dim_canal` |
| **Fréquence calcul** | Quotidien |
| **Décision associée** | Allocation budget marketing par canal |

**Distribution actuelle** :
- WEB : ~33%
- MOBILE : ~33%
- STORE : ~33%

---

## 3. KPI Opérationnels

### KPI-OPS-01 : Nombre de Commandes

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Mesurer le volume d'activité transactionnelle |
| **Formule** | `Nb_Commandes = COUNT(DISTINCT order_id)` |
| **Granularité** | Global, mensuel, par canal |
| **Tables sources** | `fait_ventes` |
| **Fréquence calcul** | Temps réel |
| **Seuil alerte** | -20% vs période précédente |

**Valeur actuelle** : **7 653 commandes**

### KPI-OPS-02 : Quantité Moyenne par Commande

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Évaluer la profondeur des paniers |
| **Formule** | `Qté_Moyenne = Σ quantité / Nb_Commandes` |
| **Granularité** | Global, par catégorie |
| **Tables sources** | `fait_ventes` |
| **Décision associée** | Stratégie de bundling produits |

### KPI-OPS-03 : Taux de Retour

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Mesurer la satisfaction client et la qualité produit |
| **Formule** | `Taux_Retour = Nb_Retours / Nb_Commandes × 100` |
| **Unité** | Pourcentage |
| **Granularité** | Global, par produit, par raison |
| **Tables sources** | `fait_retours`, `fait_ventes` |
| **Seuil alerte** | > 5% global, > 10% par produit |

**Valeur actuelle** : **1.29%** (excellent)

---

## 4. KPI Qualité

### KPI-QUA-01 : Retours Imputables au Vendeur

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Identifier les problèmes de qualité internes vs changements d'avis clients |
| **Formule** | `Pct_Imputable = COUNT(imputable_vendeur=TRUE) / COUNT(*) × 100` |
| **Unité** | Pourcentage |
| **Catégories imputables** | Défectueux, Non conforme, Endommagé transport, Mauvais article |
| **Tables sources** | `fait_retours`, `dim_raison_retour` |
| **Seuil alerte** | > 70% |
| **Décision associée** | Actions qualité fournisseurs, amélioration logistique |

**Valeur actuelle** : **79.1%** (attention requise)

### KPI-QUA-02 : Montant des Retours

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Mesurer l'impact financier des retours |
| **Formule** | `Montant_Retours = Σ amount FROM retours` |
| **Devise** | EUR |
| **Granularité** | Global, par raison, par catégorie produit |
| **Tables sources** | `fait_retours` |
| **Ratio surveillé** | Montant retours / CA Net < 1% |

**Valeur actuelle** : **22 610 €** (0.05% du CA - excellent)

---

## 5. KPI Clients

### KPI-CLI-01 : Nombre de Clients Actifs

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Mesurer la base client avec au moins une commande |
| **Formule** | `Nb_Clients = COUNT(DISTINCT customer_id) FROM fait_ventes` |
| **Granularité** | Global, par région, par segment |
| **Tables sources** | `fait_ventes`, `dim_client` |
| **Seuil objectif** | Croissance > 5% mensuel |

**Valeur actuelle** : **989 clients actifs**

### KPI-CLI-02 : CA par Client

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Mesurer la valeur moyenne d'un client |
| **Formule** | `CA_Client = CA_Net / Nb_Clients_Actifs` |
| **Devise** | EUR |
| **Granularité** | Global, par tranche d'âge, par genre |
| **Tables sources** | `fait_ventes`, `dim_client` |
| **Utilisation** | Segmentation, ciblage marketing |

**Valeur actuelle** : **~46 065 €/client**

### KPI-CLI-03 : Performance par Tranche d'Âge

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Identifier les segments démographiques les plus rentables |
| **Formule** | `CA par tranche = Σ montant_net_eur GROUP BY tranche_age` |
| **Tranches** | <18, 18-25, 26-35, 36-45, 46-55, 56-65, 65+ |
| **Tables sources** | `fait_ventes`, `dim_client` |
| **Décision associée** | Stratégie marketing ciblée |

---

## 6. KPI Géographiques

### KPI-GEO-01 : CA par Région

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Identifier les marchés géographiques performants |
| **Formule** | `CA_Region = Σ montant_net_eur GROUP BY region` |
| **Régions** | Europe Ouest, Europe Sud, Europe Centrale |
| **Tables sources** | `fait_ventes`, `dim_geographie` |
| **Décision associée** | Expansion géographique, ressources commerciales |

### KPI-GEO-02 : CA par Pays

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Détail pays pour analyse fine |
| **Formule** | `CA_Pays = Σ montant_net_eur GROUP BY pays` |
| **Pays** | FR, UK, DE, ES, IT, BE, PT |
| **Tables sources** | `fait_ventes`, `dim_geographie` |

---

## 7. KPI Produits

### KPI-PRO-01 : Top 10 Produits par CA

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Identifier les produits best-sellers |
| **Formule** | `TOP 10 par Σ montant_net_eur GROUP BY product_id` |
| **Granularité** | Par produit |
| **Tables sources** | `fait_ventes`, `dim_produit` |
| **Décision associée** | Gestion des stocks, mise en avant |

### KPI-PRO-02 : CA par Catégorie

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Analyser la performance par gamme de produits |
| **Formule** | `CA_Cat = Σ montant_net_eur GROUP BY categorie` |
| **Catégories** | Phones, Laptops, TV, Audio, Gaming, etc. |
| **Tables sources** | `fait_ventes`, `dim_produit` |
| **Décision associée** | Stratégie catalogue, négociation fournisseurs |

### KPI-PRO-03 : Taux de Retour par Produit

| Attribut | Description |
|----------|-------------|
| **Objectif métier** | Identifier les produits problématiques |
| **Formule** | `Taux = Nb_Retours_Produit / Nb_Ventes_Produit × 100` |
| **Unité** | Pourcentage |
| **Seuil alerte** | > 10% |
| **Tables sources** | `fait_ventes`, `fait_retours`, `dim_produit` |
| **Décision associée** | Déréférencement, action qualité |

---

## 8. Récapitulatif Dashboard

| KPI | Valeur Actuelle | Tendance | Statut |
|-----|-----------------|----------|--------|
| CA Net EUR | 45 557 664 € | - | 🟢 |
| Nb Commandes | 7 653 | - | 🟢 |
| Panier Moyen | 5 953 € | - | 🟢 |
| Clients Actifs | 989 | - | 🟢 |
| Taux Retour | 1.29% | - | 🟢 |
| % Retours imputables | 79.1% | - | 🟡 |
| Montant Retours | 22 610 € | - | 🟢 |

---

## 9. Sources de Données

### API Externe
- **Frankfurter API** : `https://api.frankfurter.app/latest`
- **Usage** : Conversion des devises (EUR, USD, GBP) vers EUR
- **Fréquence** : Récupéré à chaque exécution ETL

### Fichiers Sources
| Fichier | Description | Nb lignes |
|---------|-------------|-----------|
| customers_1000.csv | Base clients | 1 000 |
| products_1000_fnac.json | Catalogue produits | 1 000 |
| orders_10000.csv | Commandes | 10 000 |
| order_list_15000.csv | Lignes de commande | 15 000 |
| returns_100.csv | Retours | 100 |

---

## 10. Règles de Gestion Qualité

1. **Exclusion automatique** :
   - order_id <= 0
   - product_id invalides (> 1000 ou <= 0)
   - quantité <= 0
   - prix_unitaire <= 0
   - dates hors plage 2020-2030

2. **Conversion devise** :
   - Taux temps réel via API Frankfurter
   - Taux de secours si API indisponible

3. **Imputabilité retours** :
   - "Customer changed mind" → Non imputable
   - Autres raisons → Imputable vendeur

---

*Document généré le : Janvier 2025*
*Projet : Entrepôt de Données M1 - Validation*
