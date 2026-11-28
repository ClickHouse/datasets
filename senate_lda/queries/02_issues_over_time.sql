-- What Washington lobbies about, year by year: the number of quarterly-report activities under
-- each general issue code, for the five biggest codes. Health (HCR), budget (BUD) and tax (TAX)
-- lead every year; the shape of the rest follows the legislative agenda.
SELECT
    filing_year,
    general_issue_code,
    count() AS activities
FROM datasets.senate_lda_activities FINAL
WHERE filing_type IN ('Q1', 'Q2', 'Q3', 'Q4', 'MM', 'YY')
GROUP BY filing_year, general_issue_code
ORDER BY filing_year, activities DESC
LIMIT 5 BY filing_year
