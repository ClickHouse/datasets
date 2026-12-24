-- Which websites are linked most, and how often the message around the link is conspiracy content.
--
-- Mainstream newspapers are high on the list: they are quoted to be argued with.
SELECT
    website,
    count() AS links,
    uniq(chat_name) AS chats,
    countIf(is_conspiracy IS NOT NULL) AS classified,
    round(100 * countIf(is_conspiracy) / classified, 1) AS percent_conspiracy
FROM schwurbelarchiv
WHERE NOT is_duplicate AND website != ''
GROUP BY website
ORDER BY links DESC
LIMIT 1000;
