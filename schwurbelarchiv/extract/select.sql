SELECT
    chat_name, chat_type, accurateCast(message_id, 'UInt32') AS message_id,
    accurateCastOrNull(posting_date, 'DateTime(\'UTC\')') AS posting_date,
    toUUID(uuid) AS uuid, toUUID(replied_to) AS replied_to, author, is_conspiracy, is_duplicate,
    ifNull(message_lang, '') AS message_lang, has_message, if(website LIKE '%@%', '', ifNull(website, '')) AS website,
    replaceRegexpOne(ifNull(link_url, ''), '(?is)^\\s*(?:(mailto:|tel:)|(https?://)[^/?#]*@).*', '\\1\\2') AS link_url,
    ifNull(media_file, '') AS media_file, ifNull(media_file_type, '') AS media_file_type,
    audio_length_s, audio_size_mb, ifNull(audio_lang, '') AS audio_lang, has_audio_transcription,
    video_length_s, ifNull(video_lang, '') AS video_lang, has_video_transcription,
    ifNull(fwd_author, '') AS fwd_author, accurateCastOrNull(fwd_posting_date, 'DateTime(\'UTC\')') AS fwd_posting_date,
    has_fwd_message,
    replaceRegexpOne(ifNull(fwd_link_url, ''), '(?is)^\\s*(?:(mailto:|tel:)|(https?://)[^/?#]*@).*', '\\1\\2') AS fwd_link_url,
    ifNull(fwd_media_file, '') AS fwd_media_file, ifNull(fwd_media_file_type, '') AS fwd_media_file_type,
    folder_id
FROM file('__FILE__', Parquet)
