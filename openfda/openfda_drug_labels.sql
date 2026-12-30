-- openFDA drug/label: one row per drug label (package insert), whose text is in openfda_drug_label_sections.
ATTACH TABLE datasets.openfda_drug_labels UUID '9daf177e-cb74-52b7-a2d1-0d1037e21494'
(
    set_id String COMMENT 'The Set ID, A globally unique identifier (GUID) for the labeling, stable across all versions or revisions',
    id String COMMENT 'The document ID, A globally unique identifier (GUID) for the particular revision of a labeling document',
    effective_time Nullable(Date32) COMMENT 'Date reference to the particular version of the labeling document',
    version Nullable(UInt32) COMMENT 'A sequentially increasing number identifying the particular version of a document, starting with `1`',
    openfda Tuple(
        application_number Array(String),
        brand_name Array(String),
        generic_name Array(String),
        manufacturer_name Array(String),
        product_ndc Array(String),
        product_type Array(LowCardinality(String)),
        route Array(LowCardinality(String)),
        substance_name Array(String),
        spl_id Array(String),
        spl_set_id Array(String),
        package_ndc Array(String),
        is_original_packager Array(Bool),
        nui Array(String),
        pharm_class_epc Array(LowCardinality(String)),
        pharm_class_cs Array(LowCardinality(String)),
        pharm_class_moa Array(LowCardinality(String)),
        unii Array(String),
        rxcui Array(String),
        upc Array(String),
        pharm_class_pe Array(LowCardinality(String)),
        original_packager_product_ndc Array(String))
)
ENGINE = MergeTree
ORDER BY set_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
