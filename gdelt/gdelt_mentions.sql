-- Every individual article that mentioned a GDELT 2.0 event, from February 2015.
--
-- gdelt_events has one row per event with a mention count; this has one row per mention, so it is
-- how you ask which outlets covered something, how quickly, in what language, and with what tone -
-- the same event seen through different newsrooms. Join on global_event_id.
--
-- 2.0 only: GDELT 1.0 published no mentions table.
ATTACH TABLE datasets.gdelt_mentions UUID 'd837907b-83ec-51b8-bdd8-d9ea4c1fc8e5'
(
    global_event_id UInt64,
    event_time_date DateTime,                 -- when the event happened
    mention_time_date DateTime,               -- when this article mentioned it
    mention_type UInt8,                       -- 1 web, 2 citation-only, 3 core RSS, ...
    mention_source_name String,               -- the outlet's domain
    mention_identifier String,                -- the article URL
    sentence_id UInt32,                       -- which sentence of the article
    actor1_char_offset Int32,
    actor2_char_offset Int32,
    action_char_offset Int32,
    in_raw_text Bool,                         -- found in the body rather than inferred
    confidence UInt8,                         -- GDELT's confidence percentage in the extraction
    mention_doc_len UInt32,
    mention_doc_tone Nullable(Float32),
    mention_doc_translation_info String,      -- source language and translation engine, if translated
    extras String,
    retrieved_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(retrieved_at)
-- One article can mention one event in several sentences, so the sentence and the offsets are
-- part of a mention's identity, not decoration.
ORDER BY (event_time_date, global_event_id, mention_identifier, sentence_id, action_char_offset)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
