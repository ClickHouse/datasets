-- What is here, by month: messages, active chats and senders.
--
-- The archive grows with the pandemic: from a few thousand messages a month to over four million. It
-- ends in 2022, when the chats were exported.
SELECT
    toStartOfMonth(posting_date) AS month,
    count() AS messages,
    uniq(chat_name) AS chats,
    uniq(author) AS senders,
    countIf(fwd_author != '') AS forwarded,
    countIf(is_conspiracy) AS conspiracy
FROM schwurbelarchiv
WHERE NOT is_duplicate AND posting_date IS NOT NULL
GROUP BY month
ORDER BY month;
