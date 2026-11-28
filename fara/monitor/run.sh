#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 2026-11-28: 7,114 registrants, 17,804 foreign principals, 44,817 short forms, 155,067 documents.
# The register is cumulative - terminated registrations stay in it - so it never shrinks.
assert_min_rows fara_registrants 7000
assert_min_rows fara_foreign_principals 17500
assert_min_rows fara_short_forms 44000
assert_min_rows fara_registrant_docs 150000

# The source's own count is the number of records in its file, which the loader parsed and
# recorded beside what the insert wrote. Each table is replaced whole, so the newest build's
# numbers must be exactly the tables' counts.
for pair in Registrants:fara_registrants ForeignPrincipals:fara_foreign_principals \
            ShortForms:fara_short_forms RegistrantDocs:fara_registrant_docs; do
    file="${pair%%:*}"; table="${pair#*:}"
    assert_query "$table holds exactly the records of the newest $file file" "
        SELECT (SELECT records = rows FROM \`$DB\`.fara_files FINAL
                WHERE file = '$file' AND loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.fara_files))
           AND (SELECT rows FROM \`$DB\`.fara_files FINAL
                WHERE file = '$file' AND loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.fara_files))
             = (SELECT count() FROM \`$DB\`.\`$table\`)"
done
assert_query "the newest build read all four files" "
    SELECT count() = 4 FROM \`$DB\`.fara_files FINAL
    WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.fara_files)"

# The files are regenerated daily; three days covers a weekend outage of the FARA site.
assert_query "the newest build is recent" "
    SELECT max(loaded_at) >= now() - INTERVAL 3 DAY FROM \`$DB\`.fara_files"
assert_query "the files the newest build read were recent" "
    SELECT min(last_modified) >= now() - INTERVAL 4 DAY FROM \`$DB\`.fara_files FINAL
    WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.fara_files)"

# New registrations arrive every week (93 in 2026 to late November).
assert_query "a registration in the last 60 days" "
    SELECT max(registration_date) >= today() - 60 FROM \`$DB\`.fara_registrants"
assert_query "the register starts in the 1940s" "
    SELECT min(registration_date) BETWEEN '1938-01-01' AND '1945-12-31' FROM \`$DB\`.fara_registrants"
assert_query "active registrants are a few hundred, not none and not all" "
    SELECT countIf(termination_date IS NULL) BETWEEN 200 AND 2000 FROM \`$DB\`.fara_registrants"

# Positional reading: a shifted column would put names into dates (which fails the load) or
# countries into names (which does not). These catch the second kind.
assert_query "every foreign principal, short form and document names a known registrant" "
    SELECT (SELECT countIf(registration_number NOT IN (SELECT registration_number FROM \`$DB\`.fara_registrants)) FROM \`$DB\`.fara_foreign_principals)
         + (SELECT countIf(registration_number NOT IN (SELECT registration_number FROM \`$DB\`.fara_registrants)) FROM \`$DB\`.fara_short_forms)
         + (SELECT countIf(registration_number NOT IN (SELECT registration_number FROM \`$DB\`.fara_registrants)) FROM \`$DB\`.fara_registrant_docs) = 0"
assert_query "countries look like countries" "
    SELECT countIf(country = '') = 0 AND uniqExact(country) BETWEEN 150 AND 400 FROM \`$DB\`.fara_foreign_principals"
assert_query "document URLs are PDFs on efile.fara.gov or the reading-room marker" "
    SELECT countIf(NOT startsWith(url, 'https://efile.fara.gov/docs/') AND url != 'Available-FARA-Public-Office') = 0
    FROM \`$DB\`.fara_registrant_docs"
assert_query "document types are the ten known ones" "
    SELECT countIf(document_type NOT IN ('Short-Form', 'Supplemental Statement', 'Informational Materials',
        'Exhibit AB', 'Amendment', 'Dissemination Report', 'Registration Statement', 'Exhibit C',
        'Exhibit D', 'Conflict Provision')) = 0 FROM \`$DB\`.fara_registrant_docs"
# The cp1252 decoding: a file read as Latin-1 would leave C1 control characters (U+0091-U+0097)
# where the curly quotes are, and a right single quote should then exist somewhere.
assert_query "no C1 control characters survived the decoding" "
    SELECT countIf(arrayExists(c -> position(foreign_principal, unhex(c)) > 0,
                               ['C291', 'C292', 'C293', 'C294', 'C296', 'C297'])) = 0
       AND countIf(position(foreign_principal, '’') > 0) > 0
    FROM \`$DB\`.fara_foreign_principals"

monitor_finish
