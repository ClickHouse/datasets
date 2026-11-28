-- Country names for the ISO 3166-1 alpha-2 codes in clickpy_pypi.country_code. ClickPy's
-- `pypi.countries`, copied as it is.
ATTACH TABLE datasets.clickpy_countries UUID '26aa59fc-44fe-583a-aad0-29b766e365da'
(
    name String,
    code String
)
ENGINE = MergeTree
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
