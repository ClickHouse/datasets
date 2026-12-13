-- The AUR's two measures of interest, and what the gap between them means.
--
-- `votes` is cumulative since a package was submitted and never decays, so it rewards age:
-- a package from 2012 with 2,000 votes may have none of them from this decade. `popularity`
-- is a decaying score over recent votes and installs, so it rewards being used NOW.
--
-- Sorting by the ratio separates two populations that a single number hides. High votes with
-- near-zero popularity is a monument - something everybody installed once and nobody runs any
-- more. High popularity against modest votes is something that arrived recently and is being
-- installed today.
SELECT name,
       votes,
       round(popularity, 2) AS popularity,
       round(popularity / votes, 4) AS still_in_use,
       toYear(first_submitted) AS submitted,
       if(maintainer = '', 'ORPHANED', maintainer) AS maintainer,
       substring(description, 1, 40) AS what_it_is
FROM arch_aur
WHERE votes > 300
ORDER BY still_in_use ASC
LIMIT 1000;
