-- What keeping the grid stable costs the transmission system operators, in EUR per month, from SMARD.
-- Published months late. A revision is a newer row: read with FINAL.
ATTACH TABLE datasets.smard_costs UUID '56f14e6f-11be-5baf-a5ad-fe3f81fcc542'
(
    region LowCardinality(String),              -- as in smard
    scope LowCardinality(String),               -- regions overlap: never sum over more than one scope
    -- balancing_services, network_security (redispatch, curtailment and reserve plants),
    -- countertrading, and balancing_energy_net_income, which is an income rather than a cost
    series LowCardinality(String),
    month Date,                                 -- the first day of the month
    value Float64,                              -- EUR
    updated_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY (region, series, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
