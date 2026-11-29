-- MSHA Mine Addresses of Record: the address the operator gave on the Legal Identity form for each
-- mine, kept current by MSHA's district offices - one row per mine, including abandoned ones (but not
-- mines abandoned before 1998 in MSHA's legacy system). MSHA's own caveat: this is a mailing address
-- of record and does not represent the mine's physical location; use msha_mines.latitude/longitude
-- for that. The contact is a job title only ('Quarry Manager'), never a person's name.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/AddressofRecord.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_address_of_record UUID 'd6bf232e-92a8-52f4-8f22-cff45d241e6e'
(
    mine_id        String COMMENT 'Identification number assigned to the operation by MSHA. Use mine_id to join to the Mines table.',
    mine_name      String COMMENT 'Mine name as designated on the Legal Id Form (LID) or Mine Information Form (MIF).',
    contact_title  String COMMENT 'Contact title associated with this address. May contain null values.',
    nearest_town   String COMMENT 'The nearest town to the mine entered on the Mine Information Form (MIF). May contain null values.',
    business_name  String COMMENT 'Optional business name that can be used for this address association to allow a different name than the Legal Entity Name.',
    street         String COMMENT 'The first line of a street address. May contain null values.',
    po_box         String COMMENT 'Post Office box. May contain data null values.',
    city           String COMMENT 'The literal name of a city. May contain null values.',
    state_abbr     LowCardinality(String) COMMENT 'Standard state abbreviation code. May contain null values.',
    fips_state_cd  LowCardinality(String) COMMENT 'Federal Information Processing Standard (FIPS) numeric state code in which the operation is located. May contain null values.',
    state          LowCardinality(String) COMMENT 'Literal name of a state or minor outlying island territory as defined in Federal Information Processing Standard (FIPS) Publication. May contain null values.',
    zip_cd         String COMMENT 'The zip code plus 4. This is only used for U.S. zip codes. It is not used for foreign postal codes. May contain null values.',
    country        LowCardinality(String) COMMENT 'Country is used for foreign addresses. May contain null values.',
    province       LowCardinality(String) COMMENT 'Province is used for foreign addresses. May contain null values.',
    postal_cd      LowCardinality(String) COMMENT 'Used for foreign addresses. May contain null values.',
    mine_type_cd   LowCardinality(String) COMMENT 'From the Legal ID (LID) form. Values are Facility, Surface or Underground.',
    mine_status    LowCardinality(String) COMMENT 'Current status of the mine. Values are Abandoned, AbandonedSealed, Active, Intermittent, NewMine, NonProdActive and TempIdle.',
    mine_status_dt Nullable(Date32) COMMENT 'Date the mine obtained the current status from the Mine Information Form (MIF).',
    primary_sic_cd LowCardinality(String) COMMENT 'Description of the Standard Industrial Classification (SIC) code for the primary commodity at a mine.',
    coal_metal_ind LowCardinality(String) COMMENT 'Identifies if the mine is a Coal or Metal/Non-Metal mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
