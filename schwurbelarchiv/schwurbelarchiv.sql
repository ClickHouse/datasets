-- The Schwurbelarchiv: 57.8 million messages of 5,835 German-language Telegram channels and groups
-- where conspiracy theories circulate, 2015-2022. Metadata only: who (hashed), when, links, media,
-- forwards, language, and whether the authors' classifier calls it conspiracy content; the texts are
-- on request from the authors. Zenodo 25108286 (version 2.1), CC BY-SA 4.0.
-- Text columns are empty where the source has NULL.
ATTACH TABLE datasets.schwurbelarchiv UUID '76c11e2b-781e-5f1b-b5f0-7e823a859b55'
(
    chat_name LowCardinality(String),
    chat_type LowCardinality(String) COMMENT 'channel or group',
    message_id UInt32 COMMENT 'Number of the message in its chat',
    posting_date Nullable(DateTime('UTC')),
    uuid UUID COMMENT 'Unique per row',
    replied_to Nullable(UUID) COMMENT 'uuid of the message this one answers',
    author String COMMENT 'Hash of the display name of the sender, or Deleted Account. A name, not a person: equal names share it',
    is_conspiracy Nullable(Bool) COMMENT 'Conspiracy content according to the classifier. NULL where it was not judged: every forward, every message without text of its own, and a quarter of the rest',
    is_duplicate Bool COMMENT 'Another copy of a message exported more than once. Count with is_duplicate = false',
    message_lang LowCardinality(String) COMMENT 'Detected language of the text; unreliable for short ones',
    has_message Bool COMMENT 'The message has text of its own',
    website LowCardinality(String) COMMENT 'Domain of link_url; empty where that was an e-mail address',
    link_url String COMMENT 'Link in the message. #go_to_message<N> points into the chat. Only the scheme is kept of links that are an e-mail address or a phone number',
    media_file String,
    media_file_type LowCardinality(String) COMMENT 'photo, video or voice message',
    audio_length_s Nullable(Float32),
    audio_size_mb Nullable(Float32),
    audio_lang LowCardinality(String),
    has_audio_transcription Bool,
    video_length_s Nullable(Float32),
    video_lang LowCardinality(String),
    has_video_transcription Bool,
    fwd_author String COMMENT 'Hash of the original author of a forwarded message',
    fwd_posting_date Nullable(DateTime('UTC')),
    has_fwd_message Bool,
    fwd_link_url String,
    fwd_media_file String,
    fwd_media_file_type LowCardinality(String),
    folder_id LowCardinality(String) COMMENT 'The export the row comes from; a chat can have several'
)
ENGINE = MergeTree
ORDER BY (chat_name, message_id, uuid)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
