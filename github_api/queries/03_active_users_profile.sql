-- Where do the most active GitHub users say they are, and who they work for.
SELECT company, count() AS users, round(avg(followers)) AS avg_followers FROM github_users WHERE time >= now() - INTERVAL 7 DAY AND company != '' GROUP BY company ORDER BY users DESC LIMIT 1000;
