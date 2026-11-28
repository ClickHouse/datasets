-- MTA subway station complexes: stations connected by free transfer, with ADA accessibility (data.ny.gov 4ta5-wz5s).
ATTACH TABLE datasets.mta_subway_station_complexes UUID '3f39515b-178b-55d8-bd1d-ab0ac2e5be1e'
(
    complex_id UInt16,
    complex_name String,
    ada UInt8,
    ada_notes String
)
ENGINE = MergeTree
ORDER BY (complex_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
