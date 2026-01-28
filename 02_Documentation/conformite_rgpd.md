# Conformité RGPD - Entrepôt de Données
## Analyse et Plan de Mise en Conformité

**Date** : Janvier 2026  
**Référence** : Règlement (UE) 2016/679 - RGPD  

---

## 1. Cartographie des Données Personnelles

### 1.1 Inventaire des données collectées

| Donnée | Table | Catégorie RGPD | Sensibilité | Finalité |
|--------|-------|----------------|-------------|----------|
| customer_id | DIM_CLIENT | Identifiant | Faible | Identification unique |
| gender | DIM_CLIENT | Données personnelles | Moyenne | Segmentation marketing |
| birth_date | DIM_CLIENT | Données personnelles | Moyenne | Analyse démographique |
| city | DIM_GEOGRAPHIE | Données personnelles | Faible | Analyse géographique |
| country | DIM_GEOGRAPHIE | Données personnelles | Faible | Analyse géographique |
| registration_date | DIM_CLIENT | Données personnelles | Faible | Ancienneté client |

### 1.2 Données NON collectées (bonne pratique)

✅ Pas de collecte de :
- Nom, prénom
- Adresse email
- Numéro de téléphone
- Adresse postale complète
- Données bancaires

---

## 2. Base Légale du Traitement

### 2.1 Analyse par finalité

| Finalité | Base légale (Art. 6 RGPD) | Justification |
|----------|---------------------------|---------------|
| Gestion commandes | Exécution contrat | Nécessaire à la livraison |
| Analyse statistique | Intérêt légitime | Amélioration des services |
| Segmentation marketing | Consentement | Opt-in requis |
| Détection fraude | Intérêt légitime | Protection entreprise |

### 2.2 Documentation du consentement

Pour les traitements basés sur le consentement :
- ☐ Formulaire de consentement explicite
- ☐ Preuve de consentement horodatée
- ☐ Possibilité de retrait facile

---

## 3. Principes RGPD Appliqués

### 3.1 Minimisation des données (Art. 5.1.c)

**Situation actuelle** :
| Donnée | Nécessaire ? | Action |
|--------|--------------|--------|
| customer_id | ✅ Oui | Conserver |
| gender | ⚠️ Optionnel | Anonymiser si non consenti |
| birth_date | ⚠️ Optionnel | Convertir en tranche d'âge |
| city | ✅ Oui (livraison) | Conserver |

**Recommandation** : Remplacer `birth_date` par `tranche_age` dans le DW

### 3.2 Pseudonymisation (Art. 4.5)

**Mesures implémentées** :
```
customer_id : Identifiant technique (pas de données nominatives)
             ↳ Liaison avec données sources via table de correspondance sécurisée
```

**Mesures à implémenter** :
- [ ] Chiffrement de la table de correspondance
- [ ] Séparation physique données identifiantes / données analytiques

### 3.3 Limitation de conservation (Art. 5.1.e)

**Politique de rétention proposée** :

| Type de données | Durée de conservation | Justification |
|-----------------|----------------------|---------------|
| Transactions | 10 ans | Obligation légale comptable |
| Données client | 3 ans après dernière activité | Prescription commerciale |
| Logs ETL | 1 an | Traçabilité technique |
| Données agrégées | Illimitée | Anonymes |

**Procédure de purge** :
```sql
-- Script de purge RGPD (à exécuter mensuellement)
DELETE FROM fait_ventes 
WHERE date_id < (CURRENT_DATE - INTERVAL '10 years');

DELETE FROM dim_client 
WHERE customer_id NOT IN (
    SELECT DISTINCT customer_id FROM fait_ventes
    WHERE date_id > (CURRENT_DATE - INTERVAL '3 years')
);
```

---

## 4. Droits des Personnes Concernées

### 4.1 Droit d'accès (Art. 15)

**Procédure** :
1. Réception demande client (email/formulaire)
2. Vérification identité (2 pièces)
3. Extraction données sous 30 jours
4. Format : Export CSV/PDF

**Requête d'extraction** :
```sql
-- Export données personnelles pour droit d'accès
SELECT 
    c.customer_id,
    c.genre,
    c.tranche_age,
    g.ville,
    g.pays,
    COUNT(v.order_id) as nb_commandes,
    SUM(v.montant_net_eur) as total_achats
FROM dim_client c
JOIN dim_geographie g ON c.geo_id = g.geo_id
LEFT JOIN fait_ventes v ON c.customer_id = v.customer_id
WHERE c.customer_id = :id_demandeur
GROUP BY c.customer_id, c.genre, c.tranche_age, g.ville, g.pays;
```

### 4.2 Droit à l'effacement (Art. 17)

**Procédure** :
1. Réception demande "droit à l'oubli"
2. Vérification absence d'obligation légale de conservation
3. Anonymisation (vs suppression) pour préserver les agrégats

**Script d'anonymisation** :
```sql
-- Anonymisation client (préserve les statistiques)
UPDATE dim_client 
SET 
    genre = 'Non spécifié',
    date_naissance = NULL,
    tranche_age = 'Non spécifié',
    geo_id = (SELECT geo_id FROM dim_geographie WHERE ville = 'Anonyme')
WHERE customer_id = :id_demandeur;

-- Log de l'opération
INSERT INTO rgpd_log (customer_id, operation, date_operation, operateur)
VALUES (:id_demandeur, 'ANONYMISATION', CURRENT_TIMESTAMP, :operateur);
```

### 4.3 Droit à la portabilité (Art. 20)

**Format d'export** : JSON ou CSV
**Délai** : 30 jours maximum

### 4.4 Droit d'opposition (Art. 21)

Pour les traitements basés sur l'intérêt légitime :
- Possibilité d'opt-out du profilage marketing
- Conservation d'une liste d'opposition

---

## 5. Mesures de Sécurité (Art. 32)

### 5.1 Sécurité technique

| Mesure | Statut | Priorité |
|--------|--------|----------|
| Chiffrement au repos (AES-256) | ☐ À implémenter | Haute |
| Chiffrement en transit (TLS 1.3) | ☐ À implémenter | Haute |
| Contrôle d'accès RBAC | ☐ À implémenter | Haute |
| Journalisation des accès | ☐ À implémenter | Moyenne |
| Sauvegarde chiffrée | ☐ À implémenter | Haute |

### 5.2 Sécurité organisationnelle

- [ ] Sensibilisation équipe Data aux enjeux RGPD
- [ ] Procédure de gestion des incidents
- [ ] Revue annuelle des accès

### 5.3 Privacy by Design

Principes appliqués dans le DW :
1. **Données minimales** : Pas de collecte de données nominatives directes
2. **Agrégation** : Tranches d'âge plutôt que dates précises
3. **Séparation** : Tables de faits sans données personnelles directes

---

## 6. Analyse d'Impact (AIPD)

### 6.1 Nécessité d'une AIPD

Critères de la CNIL :
| Critère | Applicable ? |
|---------|--------------|
| Évaluation/scoring | ⚠️ Segmentation client |
| Décision automatique | ❌ Non |
| Surveillance systématique | ❌ Non |
| Données sensibles | ❌ Non |
| Grande échelle | ⚠️ ~1000 clients |
| Croisement de données | ✅ Oui (ventes + clients) |

**Conclusion** : AIPD recommandée mais non obligatoire

### 6.2 Évaluation des risques

| Risque | Probabilité | Impact | Mitigation |
|--------|-------------|--------|------------|
| Fuite de données | Faible | Moyen | Chiffrement + accès restreint |
| Utilisation détournée | Faible | Moyen | Journalisation + audit |
| Non-conformité | Moyenne | Élevé | Formation + procédures |

---

## 7. Registre des Traitements (Art. 30)

### 7.1 Fiche traitement "Entrepôt de données"

| Champ | Valeur |
|-------|--------|
| **Nom du traitement** | Data Warehouse E-commerce |
| **Responsable** | [Direction SI] |
| **Finalités** | Analyse commerciale, pilotage activité |
| **Catégories de personnes** | Clients |
| **Catégories de données** | Identifiants, données démographiques, transactions |
| **Destinataires** | Équipe Data, Direction commerciale |
| **Transferts hors UE** | Non |
| **Durée de conservation** | 3 ans (clients), 10 ans (transactions) |
| **Mesures de sécurité** | Pseudonymisation, contrôle d'accès |

---

## 8. Plan de Mise en Conformité

### Phase 1 : Immédiat (< 1 mois)
- [x] Cartographie des données personnelles
- [ ] Politique de rétention
- [ ] Procédure droit d'accès

### Phase 2 : Court terme (1-3 mois)
- [ ] Chiffrement des données
- [ ] Mise en place RBAC
- [ ] Formation équipe

### Phase 3 : Moyen terme (3-6 mois)
- [ ] Audit de conformité
- [ ] AIPD formalisée
- [ ] Certification DPO si nécessaire

---

## 9. Contacts

| Rôle | Nom | Contact |
|------|-----|---------|
| DPO (si désigné) | [À nommer] | dpo@entreprise.com |
| Responsable Data | [Nom] | data@entreprise.com |
| CNIL | - | www.cnil.fr |

---

## 10. Annexes

### A. Modèle de réponse droit d'accès

```
Objet : Réponse à votre demande d'accès (Art. 15 RGPD)

Madame, Monsieur,

Suite à votre demande du [DATE], nous vous transmettons l'ensemble 
des données personnelles vous concernant dans notre entrepôt de données.

Données traitées :
- Identifiant client : [ID]
- Catégorie : [Tranche d'âge]
- Localisation : [Ville, Pays]
- Historique : [Nb commandes] commandes

Vous disposez d'un droit de rectification, d'effacement et de portabilité.

Cordialement,
[Responsable de traitement]
```

### B. Checklist audit RGPD

- [ ] Registre des traitements à jour
- [ ] Procédures droits des personnes documentées
- [ ] Mesures de sécurité en place
- [ ] Contrats sous-traitants conformes
- [ ] Formation personnel effectuée

---

*Document de conformité RGPD - Version 1.0*
*À réviser annuellement*
