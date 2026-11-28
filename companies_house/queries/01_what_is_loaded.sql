-- What the PSC snapshot holds, by kind of record: how many are current and how many ceased, and
-- how many companies each kind touches. Nine in ten are individuals; corporate PSCs - one
-- company controlling another - are most of the rest, and the beneficial-owner kinds come from
-- the Register of Overseas Entities, which since 2023 has made foreign companies that own UK
-- property name their owners too.
SELECT
    kind,
    count() AS records,
    countIf(ceased_on IS NULL AND NOT ceased) AS current_records,
    countIf(ceased_on IS NOT NULL OR ceased) AS ceased_records,
    uniqExact(company_number) AS companies,
    min(notified_on) AS earliest,
    max(notified_on) AS latest
FROM companies_house_psc
GROUP BY kind
ORDER BY records DESC;
