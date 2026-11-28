-- MTA subway turnstile audits May 2010 - May 2023: cumulative entry and exit registers of every turnstile, every four hours, from the weekly files at web.mta.info.
ATTACH TABLE datasets.mta_subway_turnstiles UUID '8ff4522c-38ed-504e-88b0-c94068272a98'
(
    control_area LowCardinality(String) COMMENT 'C/A, the booth or control area, e.g. A002',
    unit LowCardinality(String) COMMENT 'Remote unit, one per station, e.g. R051',
    scp LowCardinality(String) COMMENT 'Subunit channel position: the turnstile within the control area',
    station LowCardinality(String) COMMENT 'Empty before 2014-10-18: the old file format had no station names',
    line_name LowCardinality(String) COMMENT 'Lines stopping at the station; empty before 2014-10-18',
    division LowCardinality(String) COMMENT 'BMT, IND, IRT, PTH (PATH) or RIT (Roosevelt Island Tramway); empty before 2014-10-18',
    time DateTime('America/New_York') COMMENT 'Time of the audit',
    description LowCardinality(String) COMMENT 'REGULAR for the scheduled four-hourly audit, RECOVR AUD for a recovered one, others for door openings and the like',
    entries Int64 COMMENT 'Cumulative entry register; subtract the previous reading of the same turnstile for a count. Registers reset, run backwards and a few are negative',
    exits Int64 COMMENT 'Cumulative exit register',
    file_date Date COMMENT 'Week of the file the reading came from (turnstile_YYMMDD.txt)'
)
ENGINE = MergeTree
ORDER BY (unit, control_area, scp, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
