-- What is here: contacts by type and by the strength of the tie they went through.
--
-- One row of the table is a pair of accounts, a week and a type of contact. The
-- paper's finding is visible here: retweets and quotes, conspiracy or not, travel almost only over weak
-- ties, and moderate and strong ones matter only for replies.
SELECT
    contact_type,
    tie,
    uniq(account_a, account_b) AS pairs,
    sum(conspiracy_count + other_count) AS contacts,
    sum(conspiracy_count) AS conspiracy,
    round(100 * conspiracy / contacts, 3) AS percent_conspiracy
FROM twitter_conspiracy_ties
GROUP BY contact_type, tie
ORDER BY contact_type, contacts DESC;
