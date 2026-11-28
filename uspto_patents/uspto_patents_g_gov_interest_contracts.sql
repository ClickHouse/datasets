-- Federal contract and award numbers named in government interest statements.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_gov_interest_contracts UUID '98865dca-f19b-53e0-97cd-78ab88b62c6e'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    contract_award_number String
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Federal contract and award numbers named in government interest statements. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
