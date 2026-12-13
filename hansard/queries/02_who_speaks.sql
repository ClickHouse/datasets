-- The members who speak most, and the offices that speak more than any member.
--
-- The top of this list is not a person. "Mr Speaker", "The Prime Minister" and "The Chairman"
-- are roles, and Hansard printed the role rather than the name for whoever held them, so they
-- accumulate across decades and across people. That is also why `person_id` matters: it is
-- the only way to count a career rather than a title, and it only exists for the modern era.
--
-- The capitals in the older names are not shouting. Hansard set surnames in capitals until
-- the 1980s, so "Mr. CHURCHILL" and "Mr Churchill" are the same man typeset forty years apart.
SELECT speaker_name,
       count() AS speeches,
       min(toYear(date)) AS first_year,
       max(toYear(date)) AS last_year,
       uniqExactIf(person_id, person_id > 0) AS distinct_people_matched,
       round(avg(length(text))) AS mean_characters
FROM hansard_speeches
WHERE chamber = 'commons' AND speaker_name != ''
GROUP BY speaker_name
ORDER BY speeches DESC
LIMIT 1000;
