-- Every KEXP show: one DJ's shift on one program, about 68,000 of them since 2000.
--
-- kexp_plays.show_id joins here, and this is where the host and the program of a play are. A show
-- has the program it belonged to ("Variety Mix", "The Morning Show", "Sonarchy") and the host or
-- hosts who ran it, by id and by name as of the show.
--
-- Rebuilt whole every day from https://api.kexp.org/v2/shows/ - the tagline of a show that has just
-- aired is still being edited, and a full read is 69 requests.
ATTACH TABLE datasets.kexp_shows UUID '1b1c5a0f-43f7-5aba-bcf9-04fec225c27a'
(
    id UInt32,
    start_time DateTime64(6, 'America/Los_Angeles') COMMENT 'when the show began; a show ends where the next begins',
    program_id UInt32 COMMENT 'kexp_programs.id',
    program_name LowCardinality(String),
    program_tags String COMMENT 'comma-separated genre tags of the program, e.g. Rock,Eclectic,Variety Mix',
    host_ids Array(UInt32) COMMENT 'kexp_hosts.id',
    host_names Array(String) COMMENT 'parallel to host_ids',
    tagline String COMMENT 'the DJ''s note for the show',
    image_uri String,
    program_image_uri String,
    location UInt16,
    location_name LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (start_time, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
