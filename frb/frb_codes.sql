-- The code lists: what every dimension's code means, per release.
--
-- Each release ships an SDMX structure file beside its data, and this is all of them. It is what
-- turns `attrs['MATURITY'] = 'O'` into "Overnight" and `freq = '129'` into "Monthly".
--
--     SELECT code, description FROM datasets.frb_codes
--     WHERE release = 'H15' AND codelist = 'CL_INST' ORDER BY code
--
-- The same code list id means different things in different releases - 'CL_INST' in H.15 is
-- money-market instruments, in Z.1 it is balance-sheet instruments - so join on `release` too.
ATTACH TABLE datasets.frb_codes UUID 'e13f229d-198d-5822-af3d-6dd155dbe332'
(
    release LowCardinality(String),
    codelist LowCardinality(String),            -- 'CL_FREQ', 'CL_OBS_STATUS', 'CL_MATURITY'
    listname String,                            -- what the code list is called
    code String,
    description String
)
ENGINE = MergeTree
ORDER BY (release, codelist, code)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
