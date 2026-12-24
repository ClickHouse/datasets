-- openFDA other/unii: Unique Ingredient Identifiers and the preferred name of each substance.
ATTACH TABLE datasets.openfda_unii UUID '53ad12eb-a2a1-5304-bbe2-829ae527aff0'
(
    unii String,
    substance_name String
)
ENGINE = MergeTree
ORDER BY unii
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
