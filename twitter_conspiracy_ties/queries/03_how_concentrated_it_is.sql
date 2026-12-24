-- How few accounts it takes: accounts grouped by how many conspiracy contacts they had.
--
-- An account counts for both ends of a contact, so the contacts add up to twice the number there are.
SELECT
    multiIf(n = 0, '0', n = 1, '1', n < 10, '2-9', n < 100, '10-99', n < 1000, '100-999', '1000 and more') AS conspiracy_contacts,
    count() AS accounts,
    round(100 * accounts / sum(accounts) OVER (), 2) AS percent_of_accounts,
    sum(n) AS contacts,
    round(100 * contacts / sum(contacts) OVER (), 1) AS percent_of_contacts
FROM
(
    SELECT account, sum(conspiracy_count) AS n
    FROM twitter_conspiracy_ties
    ARRAY JOIN [account_a, account_b] AS account
    GROUP BY account
)
GROUP BY conspiracy_contacts
ORDER BY min(n);
