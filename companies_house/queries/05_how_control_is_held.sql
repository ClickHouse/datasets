-- How control of UK companies is held. Each PSC record lists the ways its holder controls the
-- company; most are a block of shares and the matching votes, but the rest - the right to
-- appoint the board, control through a trust or a firm, "significant influence" - are where
-- control is held without owning much on paper. Current records, by kind of holder.
SELECT
    nature,
    countIf(kind = 'individual-person-with-significant-control') AS individuals,
    countIf(kind = 'corporate-entity-person-with-significant-control') AS companies,
    countIf(kind = 'legal-person-person-with-significant-control') AS legal_persons,
    countIf(kind LIKE '%beneficial-owner') AS overseas_entity_owners
FROM companies_house_psc
ARRAY JOIN natures_of_control AS nature
WHERE ceased_on IS NULL
GROUP BY nature
ORDER BY individuals + companies + legal_persons + overseas_entity_owners DESC
LIMIT 1000;
