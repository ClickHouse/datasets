-- The biggest upsets on record: the widest ranking gulf a winner ever crossed, with the qualifiers
-- and wildcards among them. Unranked players are excluded - a rank of zero here means the source
-- had none, not that the player was worse than everyone.
SELECT
    tourney_date,
    tourney_name,
    round,
    winner_name,
    winner_rank,
    winner_entry,
    loser_name,
    loser_rank,
    winner_rank - loser_rank AS gap,
    score
FROM tennis_matches
WHERE winner_rank > 0 AND loser_rank > 0 AND loser_rank <= 10
ORDER BY gap DESC
LIMIT 1000;
