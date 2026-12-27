-- openFDA drug/ndc: the National Drug Code directory, one row per drug product.
ATTACH TABLE datasets.openfda_drug_ndc UUID '6efb5f10-5f0a-51fa-a75a-8088d16378fb'
(
    product_ndc String COMMENT 'The labeler manufacturer code and product code segments of the NDC number, separated by a hyphen',
    generic_name String COMMENT 'Generic name(s) of the drug product',
    labeler_name String,
    brand_name String COMMENT 'Brand or trade name of the drug product',
    active_ingredients Array(Tuple(
        name LowCardinality(String),
        strength String)),
    finished Bool COMMENT 'Details whether the product is finished or not',
    packaging Array(Tuple(
        package_ndc String,
        description String,
        marketing_start_date String,
        sample Bool,
        marketing_end_date String)),
    listing_expiration_date Nullable(Date32) COMMENT 'This is the date when the listing record will expire if not updated or certified by the firm',
    openfda Tuple(
        manufacturer_name Array(LowCardinality(String)),
        rxcui Array(String),
        spl_set_id Array(String),
        is_original_packager Array(Bool),
        upc Array(String),
        nui Array(LowCardinality(String)),
        pharm_class_epc Array(LowCardinality(String)),
        unii Array(LowCardinality(String)),
        pharm_class_moa Array(LowCardinality(String)),
        pharm_class_pe Array(LowCardinality(String)),
        pharm_class_cs Array(LowCardinality(String))),
    marketing_category LowCardinality(String) COMMENT 'Product types are broken down into several potential Marketing Categories, such as NDA/ANDA/BLA, OTC Monograph, or Unapproved Drug',
    dosage_form LowCardinality(String) COMMENT 'The drug’s dosage form',
    spl_id String COMMENT 'Unique identifier for a particular version of a Structured Product Label for a product',
    product_type LowCardinality(String) COMMENT 'Type of drug product',
    route Array(LowCardinality(String)) COMMENT 'The route of administation of the drug product',
    marketing_start_date Nullable(Date32) COMMENT 'This is the date that the labeler indicates was the start of its marketing of the drug product',
    product_id String COMMENT 'ProductID is a concatenation of the NDC product code and SPL documentID',
    application_number String COMMENT 'This corresponds to the NDA, ANDA, or BLA number reported by the labeler for products which have the corresponding Marketing Category designated',
    brand_name_base String COMMENT 'The base of the brand name excluding its suffix',
    pharm_class Array(LowCardinality(String)) COMMENT 'These are the reported pharmacological class categories corresponding to the SubstanceNames listed above',
    dea_schedule LowCardinality(String) COMMENT 'This is the assigned DEA Schedule number as reported by the labeler',
    brand_name_suffix String COMMENT 'A suffix to the proprietary name, a value here should be appended to the ProprietaryName field to obtain the complete name of the product',
    marketing_end_date Nullable(Date32) COMMENT 'This is the date the product will no longer be available on the market'
)
ENGINE = MergeTree
ORDER BY product_ndc
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
