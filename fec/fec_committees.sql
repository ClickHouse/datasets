-- Every committee registered with the FEC: campaign committees, PACs, party committees,
-- super PACs and the rest.
--
-- One row a committee a cycle. `cmte_id` is what every transaction table joins on.
ATTACH TABLE datasets.fec_committees UUID '61f42e9f-da52-52bd-9beb-6fdfb310e3c6'
(
    cycle UInt16,
    cmte_id LowCardinality(String),
    name String,
    treasurer String,
    street1 String, street2 String, city String, state LowCardinality(String), zip String,
    designation LowCardinality(String) COMMENT 'A authorised, P principal, J joint fundraiser, U unauthorised, B lobbyist/registrant PAC, D leadership PAC',
    committee_type LowCardinality(String) COMMENT 'H House, S Senate, P presidential, Q qualified PAC, O super PAC, I independent-expenditure-only, and others',
    party LowCardinality(String),
    filing_frequency LowCardinality(String) COMMENT 'A administratively terminated, D debt, M monthly, Q quarterly, T terminated, W waived',
    organisation_type LowCardinality(String) COMMENT 'C corporation, L labour, M membership, T trade, V co-operative, W corporation without stock',
    connected_org String COMMENT 'The sponsor, where the committee has one',
    cand_id LowCardinality(String) COMMENT 'Set for a candidate committee; joins to fec_candidates'
)
ENGINE = MergeTree
ORDER BY (cmte_id, cycle)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
