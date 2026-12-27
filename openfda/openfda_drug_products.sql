-- openFDA drug/event: the "openfda" blocks, each once. The source repeats them in every drug of every report.
ATTACH TABLE datasets.openfda_drug_products UUID 'c4443ecc-0a71-5402-bdc8-d6a4c0e2f964'
(
    id UInt64 COMMENT 'openfda_id in openfda_drug_event_drugs: a hash of the other columns',
    application_number Array(String),
    brand_name Array(String),
    generic_name Array(String),
    manufacturer_name Array(String),
    product_ndc Array(String) COMMENT 'product_ndc in openfda_drug_ndc',
    product_type Array(LowCardinality(String)),
    route Array(LowCardinality(String)),
    substance_name Array(String),
    rxcui Array(String) COMMENT 'RxNorm concept identifiers',
    spl_id Array(String) COMMENT 'id in openfda_drug_labels, of the version that was current',
    spl_set_id Array(String) COMMENT 'set_id in openfda_drug_labels',
    package_ndc Array(String),
    nui Array(String) COMMENT 'NDF-RT identifiers of the classes',
    pharm_class_epc Array(LowCardinality(String)) COMMENT 'Established pharmacologic class',
    pharm_class_moa Array(LowCardinality(String)) COMMENT 'Mechanism of action',
    pharm_class_pe Array(LowCardinality(String)) COMMENT 'Physiologic effect',
    pharm_class_cs Array(LowCardinality(String)) COMMENT 'Chemical structure',
    unii Array(String) COMMENT 'unii in openfda_unii and openfda_substances'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
