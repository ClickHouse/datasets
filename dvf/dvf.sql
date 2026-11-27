-- Every property sale in France for the last five years, geolocated: 20.1 million rows describing 7.3 million sales.
--
-- DVF (Demandes de valeurs foncières) is the French tax administration's register of property
-- transfers - sales, off-plan sales, auctions, exchanges, expropriations - with the price, the
-- address, the cadastral parcel and a description of what changed hands. This is Etalab's
-- geolocated edition (geo-dvf), which normalises the DGFiP files and adds a coordinate per parcel.
--
-- One row is NOT one sale. A sale (`id_mutation`) is split into a row per parcel and per
-- building or flat on it, and **`valeur_fonciere` is the price of the whole sale, repeated on
-- every row** - a flat with a cellar and a parking space is three rows carrying the same price.
-- Summing it over rows counts a sale several times over (the median sale has 2 rows, one in a
-- hundred has 14 or more, the largest 19,482). Collapse to sales first:
--
--     SELECT id_mutation, any(date_mutation) AS date, any(valeur_fonciere) AS price,
--            sumIf(surface_reelle_bati, code_type_local IN (1, 2)) AS living_m2,
--            countIf(code_type_local IN (1, 2)) AS dwellings
--     FROM datasets.dvf WHERE nature_mutation = 'Vente'
--     GROUP BY id_mutation
--     HAVING dwellings = 1
--
-- and keep to sales of a single dwelling when computing a price per square metre.
--
-- Coverage is the rolling window the law sets: mutations of the last five years, currently
-- July 2021 to June 2026, refreshed each April and October. Alsace-Moselle (departments 57, 67,
-- 68) and Mayotte are absent - their land registers are kept differently - so there are 97
-- departments. 185,287 rows carry no price and 571,938 no coordinate.
--
-- Column names are geo-dvf's own, documented at https://github.com/etalab/dvf; the values are
-- typed. DGFiP, via data.gouv.fr, Licence Ouverte / Open Licence 2.0, with the DGFiP's terms of
-- use: reuse must not re-identify anyone and must not let search engines index the rows.
ATTACH TABLE datasets.dvf UUID '28b33ae2-cc80-573b-a154-c2525c0c8b97'
(
    id_mutation String COMMENT 'The sale; every row of one sale shares it',
    date_mutation Date,
    numero_disposition UInt16 COMMENT 'A sale can have several dispositions; almost always 1',
    nature_mutation LowCardinality(String) COMMENT 'Vente, Vente en l''état futur d''achèvement (off-plan), Vente terrain à bâtir, Adjudication (auction), Echange, Expropriation',
    valeur_fonciere Nullable(Decimal64(2)) COMMENT 'Euros, for the WHOLE sale, repeated on each of its rows',
    adresse_numero Nullable(UInt32),
    adresse_suffixe LowCardinality(String) COMMENT 'B for bis, T for ter, and so on',
    adresse_nom_voie String,
    adresse_code_voie LowCardinality(String),
    code_postal LowCardinality(String),
    code_commune LowCardinality(String) COMMENT 'INSEE commune code',
    nom_commune LowCardinality(String),
    code_departement LowCardinality(String),
    ancien_code_commune LowCardinality(String) COMMENT 'For communes merged since the sale',
    ancien_nom_commune LowCardinality(String),
    id_parcelle String COMMENT 'Cadastral parcel, 14 characters',
    ancien_id_parcelle String,
    numero_volume String,
    lot1_numero String COMMENT 'Co-ownership lot number; up to five lots are listed per row',
    lot1_surface_carrez Nullable(Decimal32(2)) COMMENT 'Square metres under the Carrez law (co-ownership floor area)',
    lot2_numero String,
    lot2_surface_carrez Nullable(Decimal32(2)),
    lot3_numero String,
    lot3_surface_carrez Nullable(Decimal32(2)),
    lot4_numero String,
    lot4_surface_carrez Nullable(Decimal32(2)),
    lot5_numero String,
    lot5_surface_carrez Nullable(Decimal32(2)),
    nombre_lots UInt16 COMMENT 'Total lots in the row, which can exceed the five listed',
    code_type_local Nullable(UInt8) COMMENT '1 Maison (house), 2 Appartement, 3 Dépendance (outbuilding), 4 commercial or industrial; NULL for land',
    type_local LowCardinality(String),
    surface_reelle_bati Nullable(UInt32) COMMENT 'Built floor area, square metres',
    nombre_pieces_principales Nullable(UInt16) COMMENT 'Main rooms',
    code_nature_culture LowCardinality(String) COMMENT 'Land use of the parcel: S sols (built land), J jardins, T terres, B bois...',
    nature_culture LowCardinality(String),
    code_nature_culture_speciale LowCardinality(String),
    nature_culture_speciale LowCardinality(String),
    surface_terrain Nullable(UInt32) COMMENT 'Land area, square metres',
    longitude Nullable(Float64) COMMENT 'Of the parcel, geocoded by Etalab',
    latitude Nullable(Float64),
    source_file LowCardinality(String) COMMENT 'The geo-dvf file the row came from, e.g. full-2025.csv.gz'
)
ENGINE = MergeTree
ORDER BY (code_departement, code_commune, date_mutation, id_mutation)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
