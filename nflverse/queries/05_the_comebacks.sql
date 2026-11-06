-- Touchdowns scored when the team holding the ball had all but lost: `wp` is that team's win
-- probability before the snap, and these are the plays where it was under 2% in the fourth
-- quarter.
--
-- Read the descriptions before drawing a conclusion. A good many of these are not comebacks at
-- all but the opposite - a strip-sack or an interception returned by the defence, which is
-- exactly the kind of play that happens when a team with no time left has to throw. The
-- touchdown column does not say which side scored it.
SELECT season,
       game_id,
       posteam AS had_the_ball,
       defteam,
       qtr,
       clock,
       round(wp, 4) AS win_prob_before,
       play_desc
FROM nflverse_plays
WHERE wp IS NOT NULL AND wp < 0.02 AND touchdown = 1 AND qtr >= 4
ORDER BY wp ASC, season DESC
LIMIT 50;
