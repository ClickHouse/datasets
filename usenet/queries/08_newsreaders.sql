-- Twenty years of newsreaders, from the User-Agent (or X-Newsreader, or X-Mailer) header.
-- Watch the Forte Agent and Outlook Express share drain away and Mozilla's take over.
SELECT toYear(date) AS year,
       multiIf(user_agent ILIKE '%thunderbird%', 'Thunderbird',
               user_agent ILIKE '%forte agent%' OR user_agent ILIKE '%agent %', 'Forte Agent',
               user_agent ILIKE '%outlook express%' OR user_agent ILIKE '%microsoft%', 'Outlook Express',
               user_agent ILIKE '%mozilla%' OR user_agent ILIKE '%netscape%', 'Mozilla/Netscape',
               user_agent ILIKE '%slrn%', 'slrn',
               user_agent ILIKE '%tin%', 'tin',
               user_agent ILIKE '%pan%', 'Pan',
               user_agent ILIKE '%knode%', 'KNode',
               user_agent ILIKE '%gnus%' OR user_agent ILIKE '%emacs%', 'Gnus',
               user_agent ILIKE '%xnews%', 'Xnews',
               user_agent = '', '(none given)',
               'other') AS reader,
       count() AS articles
FROM usenet_text_articles
WHERE date > '2002-01-01'
GROUP BY year, reader
ORDER BY year, articles DESC;
