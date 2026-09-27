-- Albums that are versions of one another - a deluxe edition and the album it extends, a single and
-- the album it came from. `baseid` is the one the others hang off.
ATTACH TABLE datasets.omdb_album_relation UUID 'cd7a2a7e-23ff-5598-8d72-51189d2b4626'
(
    relatedid String,
    baseid String
)
ENGINE = MergeTree
ORDER BY (baseid, relatedid)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
