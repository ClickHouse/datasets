-- Every US TV, FM and AM station with an online public inspection file, as the FCC lists it today:
-- about 19,000 of them, replaced whole every week.
--
-- One row is one facility - the FCC's permanent id for a station, which outlives its call sign,
-- its licensee and its channel. `facility_id` is the same id as in the CDBS tables, so this is the
-- join that carries the frozen 2024 engineering record onto the current directory:
--
--     -- Today's licensee of every FM station, with its CDBS transmitter as of January 2024.
--     SELECT f.callsign, f.licensee, e.latitude, e.longitude, e.horiz_erp
--     FROM datasets.fcc_broadcast_facilities f
--     JOIN datasets.fcc_broadcast_cdbs_fm_eng_data e USING facility_id
--     WHERE f.service = 'fm' AND e.eng_record_type = 'C'
--
-- From publicfiles.fcc.gov, one request per facility. Each record there also carries the
-- station's contacts - the main studio's street address and phone, and the names, titles, e-mail
-- addresses and phone numbers of the people who handle its public file and its cable carriage
-- elections. None of it is here, and the harvester never writes it to disk.
--
-- The licensee's name is kept when it plainly names an organisation and withheld when it may
-- name a person (`licensee_withheld`); about a quarter of broadcast licensees in CDBS are
-- individuals. The rule is in lib.sh and the monitor checks it against this table.
ATTACH TABLE datasets.fcc_broadcast_facilities UUID 'd4f3a7ff-8e9c-564b-a386-0a1451886e22'
(
    facility_id UInt32,                         -- the FCC facility id, shared with CDBS
    service LowCardinality(String),             -- tv, fm or am: which directory list it is in
    callsign String,
    -- The FCC's own description: 'Digital TV', 'Low Power Digital TV', 'Digital Class A TV',
    -- 'FM Station', 'AM Station', ...
    service_name LowCardinality(String),
    -- CDT commercial, EDT non-commercial educational; empty for many low-power stations.
    facility_type LowCardinality(String),
    -- LICENSED, LICENSED AND SILENT, CP OFF AIR, ...
    status LowCardinality(String),
    status_date Nullable(Date32),
    license_expiration_date Nullable(Date32),
    -- MHz for FM, kHz for AM; for TV the lower edge of the channel in MHz, empty for many
    -- low-power stations.
    frequency Nullable(Float64),
    rf_channel Nullable(UInt16),                -- the physical channel; 0 for AM
    virtual_channel String,                     -- TV only: the channel number viewers see
    band LowCardinality(String),                -- TV only: Low V, High V, UHF
    community_city String,                      -- the community of license
    community_state LowCardinality(String),
    licensee String,                            -- '' when withheld, see above
    licensee_withheld UInt8,                    -- 1 when the source has a name that is not shown
    licensee_city String,                       -- the licensee's mailing city and state
    licensee_state LowCardinality(String),
    nielsen_dma String,                         -- TV only: the Nielsen market
    network_affiliation String,                 -- TV only, as the station reports it
    active UInt8,                               -- the directory's own active flag
    lms_authorization_id String,                -- LMS application id of the current authorisation
    lms_renewal_id String,                      -- LMS application id of the latest renewal
    snapshot_date Date                          -- the day the directory was harvested
)
ENGINE = MergeTree
-- No PARTITION BY: replaced whole every week, and nineteen thousand rows.
ORDER BY (service, facility_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
