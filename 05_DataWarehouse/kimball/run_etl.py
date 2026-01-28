import pandas as pd
import json
from pathlib import Path
import warnings
warnings.filterwarnings('ignore')

# Chemins
BASE_DIR = Path(r"c:/Users/ti_boug_95100/Desktop/Entrepot de donnée")
SOURCE_DIR = BASE_DIR / "01_Sources"
OUTPUT_DIR = BASE_DIR / "05_DataWarehouse" / "kimball" / "data"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

print("✅ Configuration Kimball ETL initialisée")

# Extraction
customers_df = pd.read_csv(
    SOURCE_DIR / "customers_1000.csv",
    names=['customer_id', 'gender', 'birth_date', 'city', 'country', 'registration_date'],
    parse_dates=['birth_date', 'registration_date']
)

with open(SOURCE_DIR / "products_1000_fnac.json", 'r', encoding='utf-8') as f:
    products_raw = json.load(f)
products_df = pd.DataFrame(products_raw)

orders_df = pd.read_csv(SOURCE_DIR / "orders_10000.csv", parse_dates=['order_ts'])
order_items_df = pd.read_csv(SOURCE_DIR / "order_list_15000.csv")
returns_df = pd.read_csv(SOURCE_DIR / "returns_100.csv", parse_dates=['return_ts'])

print(f"📊 Données extraites: {len(customers_df)} clients, {len(products_df)} produits")
print(f"   {len(orders_df)} commandes, {len(order_items_df)} lignes, {len(returns_df)} retours")

# Taux de change (valeurs fixes)
historical_exchange_rates = {
    (2023, 1): {'EUR': 1.0, 'USD': 1.0666, 'GBP': 0.8869},
    (2023, 2): {'EUR': 1.0, 'USD': 1.0894, 'GBP': 0.8841},
    (2023, 3): {'EUR': 1.0, 'USD': 1.0684, 'GBP': 0.8857},
    (2023, 4): {'EUR': 1.0, 'USD': 1.0875, 'GBP': 0.8792},
    (2023, 5): {'EUR': 1.0, 'USD': 1.0981, 'GBP': 0.8805},
    (2023, 6): {'EUR': 1.0, 'USD': 1.0697, 'GBP': 0.8582},
    (2023, 7): {'EUR': 1.0, 'USD': 1.0866, 'GBP': 0.8583},
    (2023, 8): {'EUR': 1.0, 'USD': 1.0970, 'GBP': 0.8587},
    (2023, 9): {'EUR': 1.0, 'USD': 1.0844, 'GBP': 0.8554},
    (2023, 10): {'EUR': 1.0, 'USD': 1.0594, 'GBP': 0.8646},
    (2023, 11): {'EUR': 1.0, 'USD': 1.0537, 'GBP': 0.8694},
    (2023, 12): {'EUR': 1.0, 'USD': 1.0875, 'GBP': 0.8605},
    (2024, 1): {'EUR': 1.0, 'USD': 1.1050, 'GBP': 0.8690},
    (2024, 2): {'EUR': 1.0, 'USD': 1.0814, 'GBP': 0.8535},
    (2024, 3): {'EUR': 1.0, 'USD': 1.0813, 'GBP': 0.8559},
}
print(f"✅ Taux de change: {len(historical_exchange_rates)} mois")

# DIM_GEOGRAPHIE (F4-F6)
pays_mapping = {
    'FR': ('France', 'Europe Ouest'),
    'UK': ('United Kingdom', 'Europe Ouest'),
    'DE': ('Germany', 'Europe Centrale'),
    'ES': ('Spain', 'Europe Sud'),
    'IT': ('Italy', 'Europe Sud'),
    'BE': ('Belgium', 'Europe Ouest'),
    'PT': ('Portugal', 'Europe Sud')
}

villes_uniques = customers_df[['city', 'country']].drop_duplicates()
villes_uniques = villes_uniques[
    villes_uniques['country'].notna() &
    ~villes_uniques['country'].str.upper().isin(['ZZ', 'XX', ''])
]
villes_invalides = ['1234', 'UNKNOWN', 'UNKNOWNCITY', 'TEST', 'N/A', 'NA', 'NULL', 'NONE', '']
villes_uniques = villes_uniques[
    villes_uniques['city'].notna() &
    (villes_uniques['city'].str.strip() != '') &
    ~villes_uniques['city'].str.upper().str.strip().isin(villes_invalides)
]

dim_geographie = []
for i, (_, row) in enumerate(villes_uniques.iterrows(), 1):
    country_code = row['country']
    pays_info = pays_mapping.get(country_code, (country_code, 'Autre'))
    dim_geographie.append({
        'geo_id': i,
        'ville': row['city'].title(),
        'code_pays': country_code,
        'pays': pays_info[0],
        'region': pays_info[1]
    })
dim_geographie_df = pd.DataFrame(dim_geographie)
print(f"✅ DIM_GEOGRAPHIE: {len(dim_geographie_df)} lignes")

# DIM_CLIENT (F1-F9)
ville_to_geo = {row['ville']: row['geo_id'] for _, row in dim_geographie_df.iterrows()}
dim_client = customers_df.copy()
dim_client = dim_client.drop_duplicates(subset=['customer_id'])
dim_client = dim_client[
    dim_client['country'].notna() &
    ~dim_client['country'].str.upper().isin(['ZZ', 'XX', ''])
]
dim_client = dim_client[
    dim_client['city'].notna() &
    (dim_client['city'].str.strip() != '') &
    ~dim_client['city'].str.upper().str.strip().isin(villes_invalides)
]
dim_client = dim_client[dim_client['gender'].notna()]
dim_client['birth_date'] = pd.to_datetime(dim_client['birth_date'], errors='coerce')
dim_client = dim_client[
    dim_client['birth_date'].notna() &
    (dim_client['birth_date'].dt.year >= 1900) &
    (dim_client['birth_date'] <= pd.Timestamp.now())
]
dim_client['registration_date'] = pd.to_datetime(dim_client['registration_date'], errors='coerce')
dim_client = dim_client[
    dim_client['registration_date'].notna() &
    (dim_client['registration_date'] <= pd.Timestamp.now())
]
dim_client['geo_id'] = dim_client['city'].str.title().map(ville_to_geo)
dim_client = dim_client[dim_client['geo_id'].notna()]
dim_client['genre'] = dim_client['gender'].map({'F': 'Female', 'M': 'Male'}).fillna('Unknown')
dim_client['age'] = ((pd.Timestamp.now() - dim_client['birth_date']).dt.days / 365.25).astype(int)
dim_client['tranche_age'] = pd.cut(dim_client['age'], bins=[0,25,35,45,55,65,150], labels=['<25','25-34','35-44','45-54','55-64','65+'])
dim_client['anciennete_mois'] = ((pd.Timestamp.now() - dim_client['registration_date']).dt.days / 30).astype(int)
dim_client_df = dim_client[['customer_id', 'genre', 'birth_date', 'tranche_age', 'geo_id', 'registration_date', 'anciennete_mois']].copy()
dim_client_df.columns = ['customer_id', 'genre', 'date_naissance', 'tranche_age', 'geo_id', 'date_inscription', 'anciennete_mois']
dim_client_df['geo_id'] = dim_client_df['geo_id'].astype(int)
print(f"✅ DIM_CLIENT: {len(dim_client_df)} clients")

# DIM_PRODUIT (F10-F14)
dim_produit = products_df.copy()
dim_produit = dim_produit[dim_produit['list_price'] > 0]
dim_produit = dim_produit[dim_produit['name'].notna() & (dim_produit['name'].str.strip() != '')]
dim_produit = dim_produit[dim_produit['category'].notna() & (dim_produit['category'].str.strip() != '')]
dim_produit['gamme_prix'] = pd.cut(dim_produit['list_price'], bins=[0,50,200,500,10000], labels=['Entrée','Milieu','Haut','Premium'])
dim_produit_df = dim_produit[['product_id', 'name', 'category', 'subcategory', 'brand', 'list_price', 'gamme_prix']].copy()
dim_produit_df.columns = ['product_id', 'product_name', 'categorie', 'sub_category', 'marque', 'prix_catalogue', 'gamme_prix']
dim_produit_df['prix_catalogue'] = dim_produit_df['prix_catalogue'].astype(float)
print(f"✅ DIM_PRODUIT: {len(dim_produit_df)} produits")

# DIM_TEMPS (F15-F19)
order_dates = orders_df['order_ts'].dropna()
return_dates = returns_df['return_ts'].dropna()
all_dates = pd.concat([order_dates, return_dates])
all_dates = pd.to_datetime(all_dates, errors='coerce')
all_dates = all_dates.dropna()
all_dates = all_dates[(all_dates >= '2020-01-01') & (all_dates <= pd.Timestamp.now())]

jours_fr = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche']
mois_fr = ['', 'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre']

dim_temps = []
for d in sorted(set(all_dates)):
    dt = pd.Timestamp(d)
    dim_temps.append({
        'date_id': int(dt.strftime('%Y%m%d')),
        'date_complete': dt.date(),
        'jour': dt.day,
        'mois': dt.month,
        'nom_mois': mois_fr[dt.month],
        'annee': dt.year,
        'annee_mois': dt.strftime('%Y-%m'),
        'trimestre': (dt.month + 2) // 3,
        'semestre': 1 if dt.month <= 6 else 2,
        'jour_semaine': dt.dayofweek,
        'nom_jour': jours_fr[dt.dayofweek],
        'est_weekend': dt.dayofweek >= 5,
        'est_ferie': False
    })
dim_temps_df = pd.DataFrame(dim_temps)
print(f"✅ DIM_TEMPS: {len(dim_temps_df)} dates")

# DIM_RAISON_RETOUR
raisons_uniques = returns_df['reason'].unique()
categorie_raison = {
    'Customer changed mind': ('Client', False),
    'Wrong item': ('Logistique', True),
    'Defective product': ('Qualité', True),
    'Not as described': ('Qualité', True),
    'Damaged during transport': ('Logistique', True)
}
dim_raison_retour_df = pd.DataFrame({
    'raison_id': range(1, len(raisons_uniques) + 1),
    'libelle': raisons_uniques,
    'categorie': [categorie_raison.get(r, ('Autre', False))[0] for r in raisons_uniques],
    'imputable_vendeur': [categorie_raison.get(r, ('Autre', False))[1] for r in raisons_uniques]
})
print(f"✅ DIM_RAISON_RETOUR: {len(dim_raison_retour_df)} raisons")

# FAIT_VENTES (F20-F27)
orders_clean = orders_df.copy()
orders_clean['order_ts'] = pd.to_datetime(orders_clean['order_ts'], errors='coerce')
orders_clean = orders_clean[orders_clean['order_ts'].notna() & (orders_clean['order_ts'] <= pd.Timestamp.now())]
orders_clean = orders_clean[orders_clean['customer_id'].isin(dim_client_df['customer_id'])]

items_clean = order_items_df.copy()
items_clean = items_clean[(items_clean['qty'] > 0) & (items_clean['unit_price'] > 0)]
produits_valides_ids = dim_produit_df['product_id'].tolist()
items_clean = items_clean[items_clean['product_id'].isin(produits_valides_ids)]
items_clean = items_clean[items_clean['order_id'].isin(orders_clean['order_id'])]

fait_ventes = items_clean.merge(orders_clean, on='order_id')
client_geo = dim_client_df[['customer_id', 'geo_id']].drop_duplicates()
fait_ventes = fait_ventes.merge(client_geo, on='customer_id', how='left')

fait_ventes['statut'] = fait_ventes['status'].str.upper()
fait_ventes['sales_amount_local'] = fait_ventes['qty'] * fait_ventes['unit_price']
fait_ventes['montant_net_devise'] = fait_ventes['sales_amount_local'] - fait_ventes['discount']

def get_rate(row):
    if row['currency'] == 'EUR':
        return 1.0
    try:
        key = (row['order_ts'].year, row['order_ts'].month)
        if key in historical_exchange_rates and row['currency'] in historical_exchange_rates[key]:
            return 1.0 / historical_exchange_rates[key][row['currency']]
    except:
        pass
    return 1.0 / (1.08 if row['currency'] == 'USD' else 0.85)

fait_ventes['taux_change'] = fait_ventes.apply(get_rate, axis=1)
fait_ventes['sales_amount_eur'] = fait_ventes['sales_amount_local'] * fait_ventes['taux_change']

fait_ventes['is_fraud'] = (fait_ventes['statut'] == 'CANCELLED').astype(int)

returns_clean = returns_df.copy()
returns_clean['return_ts'] = pd.to_datetime(returns_clean['return_ts'], errors='coerce')
returns_clean = returns_clean[
    returns_clean['return_ts'].notna() &
    (returns_clean['return_ts'] <= pd.Timestamp.now()) &
    returns_clean['order_id'].isin(orders_clean['order_id'])
]
orders_retournes = set(returns_clean['order_id'].unique())
fait_ventes['is_returned'] = fait_ventes['order_id'].isin(orders_retournes).astype(int)

fait_ventes['net_sales_amount_eur'] = fait_ventes.apply(
    lambda row: 0 if row['is_fraud'] == 1 or row['is_returned'] == 1
    else row['montant_net_devise'] * row['taux_change'],
    axis=1
)

fait_ventes['date_id'] = fait_ventes['order_ts'].dt.strftime('%Y%m%d').astype(int)
fait_ventes = fait_ventes.reset_index(drop=True)
fait_ventes['vente_id'] = fait_ventes.index + 1

print(f"✅ FAIT_VENTES: {len(fait_ventes)} lignes")
print(f"   is_fraud=1: {fait_ventes['is_fraud'].sum()} lignes")
print(f"   is_returned=1: {fait_ventes['is_returned'].sum()} lignes")
print(f"   CA Brut EUR: {fait_ventes['sales_amount_eur'].sum():,.2f} EUR")
print(f"   CA Net EUR: {fait_ventes['net_sales_amount_eur'].sum():,.2f} EUR")

# FAIT_RETOURS
raison_to_id = {row['libelle']: row['raison_id'] for _, row in dim_raison_retour_df.iterrows()}
fait_retours = returns_clean.copy()

# F29: Identifier les retours associés à des commandes CANCELLED (fraudes)
orders_cancelled = set(orders_clean[orders_clean['status'].str.upper() == 'CANCELLED']['order_id'])
fait_retours['is_fraud_return'] = fait_retours['order_id'].isin(orders_cancelled).astype(int)
nb_retours_fraude = fait_retours['is_fraud_return'].sum()
print(f"⚠️ F29: {nb_retours_fraude} retours associés à des commandes CANCELLED (fraudes)")

# Exclure les retours sur commandes CANCELLED
fait_retours_valides = fait_retours[fait_retours['is_fraud_return'] == 0].copy()
print(f"   → {len(fait_retours_valides)} retours valides conservés")

fait_retours_valides['raison_id'] = fait_retours_valides['reason'].map(raison_to_id)
fait_retours_valides['date_id'] = fait_retours_valides['return_ts'].dt.strftime('%Y%m%d').astype(int)
fait_retours_valides['nb_retours'] = 1
fait_retours_df = fait_retours_valides[['return_id', 'order_id', 'product_id', 'date_id', 'raison_id', 'amount', 'nb_retours']].copy()
fait_retours_df.columns = ['return_id', 'order_id', 'product_id', 'date_id', 'raison_id', 'montant_retour', 'nb_retours']
print(f"✅ FAIT_RETOURS: {len(fait_retours_df)} retours (hors fraudes)")

# Export
fait_ventes_export = fait_ventes[[
    'vente_id', 'order_id', 'customer_id', 'product_id', 'date_id', 'geo_id',
    'channel', 'statut', 'qty', 'unit_price', 'discount', 'currency',
    'sales_amount_local', 'montant_net_devise', 'taux_change',
    'sales_amount_eur', 'net_sales_amount_eur', 'is_fraud', 'is_returned'
]].copy()
fait_ventes_export.columns = [
    'vente_id', 'order_id', 'customer_id', 'product_id', 'date_id', 'geo_id',
    'canal', 'statut', 'quantite', 'prix_unitaire', 'remise', 'devise',
    'sales_amount_local', 'montant_net_devise', 'taux_change',
    'sales_amount_eur', 'net_sales_amount_eur', 'is_fraud', 'is_returned'
]

dim_geographie_df.to_csv(OUTPUT_DIR / 'dim_geographie.csv', index=False)
dim_client_df.to_csv(OUTPUT_DIR / 'dim_client.csv', index=False)
dim_produit_df.to_csv(OUTPUT_DIR / 'dim_produit.csv', index=False)
dim_temps_df.to_csv(OUTPUT_DIR / 'dim_temps.csv', index=False)
dim_raison_retour_df.to_csv(OUTPUT_DIR / 'dim_raison_retour.csv', index=False)
fait_ventes_export.to_csv(OUTPUT_DIR / 'fait_ventes.csv', index=False)
fait_retours_df.to_csv(OUTPUT_DIR / 'fait_retours.csv', index=False)

print('')
print('='*60)
print('EXPORT KIMBALL TERMINÉ')
print('='*60)
print(f"   dim_geographie.csv: {len(dim_geographie_df)} lignes")
print(f"   dim_client.csv: {len(dim_client_df)} lignes")
print(f"   dim_produit.csv: {len(dim_produit_df)} lignes")
print(f"   dim_temps.csv: {len(dim_temps_df)} lignes")
print(f"   dim_raison_retour.csv: {len(dim_raison_retour_df)} lignes")
print(f"   fait_ventes.csv: {len(fait_ventes_export)} lignes")
print(f"   fait_retours.csv: {len(fait_retours_df)} lignes")
