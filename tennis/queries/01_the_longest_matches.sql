-- The matches that would not end. Minutes are only recorded for the modern tour, so this is
-- effectively the Open era onwards - and the top of it is the 2010 Isner-Mahut first round, which
-- ran to 11 hours 5 minutes over three days and is the reason Wimbledon has a final-set tiebreak.
SELECT
    tourney_date,
    tourney_name,
    round,
    winner_name,
    loser_name,
    score,
    minutes,
    concat(toString(intDiv(minutes, 60)), 'h ', toString(minutes % 60), 'm') AS duration
FROM tennis_matches
WHERE minutes > 0
ORDER BY minutes DESC
LIMIT 1000;
