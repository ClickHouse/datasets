-- How concentrated the forwarding is: the sources forwarded most, and how far they reach.
--
-- `cumulative_percent` is the share of all forwards that come from this source and those above it.
-- Names are hashed; what can be seen is how few sources feed how many chats.
SELECT
    row_number() OVER (ORDER BY forwards DESC) AS rank,
    fwd_author,
    count() AS forwards,
    uniq(chat_name) AS chats_reached,
    toDate(min(posting_date)) AS first_forward,
    toDate(max(posting_date)) AS last_forward,
    round(100 * sum(forwards) OVER (ORDER BY forwards DESC ROWS UNBOUNDED PRECEDING)
        / (SELECT count() FROM schwurbelarchiv WHERE NOT is_duplicate AND fwd_author != ''), 1) AS cumulative_percent
FROM schwurbelarchiv
WHERE NOT is_duplicate AND fwd_author NOT IN ('', 'Deleted Account')
GROUP BY fwd_author
ORDER BY forwards DESC
LIMIT 1000;
