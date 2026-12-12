-- Governing by executive order.
--
-- An executive order is not a law; it directs the executive branch, and it takes effect when
-- the Federal Register prints it. Counting them by year gives the clearest signal in this
-- dataset of how a president chose to govern.
--
-- The first year of a term is always the busiest — 67 in 2001, 44 in 2009, 63 in 2017, 93 in
-- 2021 — because a new administration arrives with a list and because undoing a predecessor's
-- orders takes orders. And then there is 2025, at 240: more than the previous four
-- first-years put together, and more than any year since the Register began publishing in
-- this form.
--
-- Proclamations are the opposite kind of instrument. They are mostly ceremonial — national
-- weeks, observances, flag displays — and they run at about 150 a year whoever is in office.
SELECT toYear(date) AS year,
       countIf(doc_subtype = 'executive_order') AS executive_orders,
       countIf(doc_subtype = 'proclamation') AS proclamations,
       countIf(doc_subtype = 'presidential_memorandum') AS memoranda,
       sum(greatest(page_end - page_start, 0) + 1) AS pages
FROM govinfo_fr_documents
WHERE doc_type = 'presidential'
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'executive_orders, proclamations, memoranda';
