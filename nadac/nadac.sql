-- What US retail pharmacies pay wholesalers for each drug, every week since November 2013.
--
-- The National Average Drug Acquisition Cost is a monthly survey of retail community pharmacies
-- run for CMS: invoice prices for covered outpatient drugs, averaged per NDC and published as a
-- price per unit (per tablet, per millilitre, per gram). State Medicaid programs use it to set
-- what they reimburse pharmacies. CMS republishes the whole price list every week, and this table
-- keeps every weekly list - one row per drug product per week, identified by `as_of_date`.
--
--     SELECT as_of_date, nadac_per_unit FROM datasets.nadac
--     WHERE ndc = '00093715698' ORDER BY as_of_date
--
-- `effective_date` is when the price last changed; `as_of_date` is the week of the list it
-- appears in. A price that did not move for a year appears in 52 weekly lists with the same
-- effective date, and a few thousand rows announce a price before the date it takes effect.
--
-- These are what pharmacies paid, not what patients pay or what Medicaid reimburses (which adds a
-- dispensing fee), and they exclude rebates and off-invoice discounts.
--
-- CMS / data.medicaid.gov, public domain (US Government Works).
ATTACH TABLE datasets.nadac UUID '2b007e68-d9b9-5438-99e7-f5123ff994ac'
(
    ndc String COMMENT 'National Drug Code, 11 digits with leading zeros (5-4-2, no dashes)',
    as_of_date Date COMMENT 'The weekly list this row belongs to',
    ndc_description String,
    nadac_per_unit Decimal(18, 5) COMMENT 'US dollars per pricing unit',
    pricing_unit LowCardinality(String) COMMENT 'EA (each), ML or GM',
    effective_date Date COMMENT 'When this price took effect',
    pharmacy_type_indicator LowCardinality(String) COMMENT '''C/I'': chain and independent pharmacies together',
    otc Bool COMMENT 'Over the counter',
    explanation_codes Array(UInt8) COMMENT 'How the price was derived; the codes are in the README',
    classification_for_rate_setting LowCardinality(String) COMMENT 'G generic, B brand, B-ANDA brand approved under an ANDA, B-BIO biosimilar',
    corresponding_generic_nadac_per_unit Nullable(Decimal(18, 5)) COMMENT 'For a brand drug, the NADAC of its generic equivalent',
    corresponding_generic_effective_date Nullable(Date),
    source_year UInt16 COMMENT 'Which yearly data.medicaid.gov dataset the row came from'
)
ENGINE = MergeTree
ORDER BY (ndc, as_of_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
