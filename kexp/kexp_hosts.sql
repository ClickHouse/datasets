-- KEXP's DJs: about a hundred, by the on-air name the station publishes. Rebuilt daily from
-- https://api.kexp.org/v2/hosts/.
ATTACH TABLE datasets.kexp_hosts UUID 'efbca540-4e6b-5be4-9b2b-84ce1526bf38'
(
    id UInt32,
    name String COMMENT 'on-air name',
    is_active Bool COMMENT 'still on air, as KEXP marks it',
    image_uri String,
    thumbnail_uri String,
    location UInt16
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
