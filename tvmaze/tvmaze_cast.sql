-- Main cast of every show: who plays which character. One row per credit, in TVmaze's billing
-- order (position 1 first).
--
-- This is the show-level cast, the people TVmaze lists on the show's page; one-off guest roles are
-- credited per episode in the API, a request per episode, and are not loaded. A person playing
-- two characters has two rows. self = true is a person appearing as themselves (a host, a
-- contestant), voice = true a voice role. The people are in tvmaze_people.
ATTACH TABLE datasets.tvmaze_cast UUID '03ccfd42-a9be-52cb-a66f-5c9e4b7e006d'
(
    show_id UInt32,
    position UInt16 COMMENT 'Billing order, from 1',
    person_id UInt32 COMMENT 'See tvmaze_people',
    person_name String,
    character_id Nullable(UInt32) COMMENT 'TVmaze character id: https://www.tvmaze.com/characters/<id>',
    character_name String,
    character_image_original String,
    self Bool,
    voice Bool
)
ENGINE = MergeTree
ORDER BY (show_id, position)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
