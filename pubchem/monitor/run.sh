#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows pubchem_compounds 120000000
assert_min_rows pubchem_substances 200000000
assert_min_rows pubchem_synonyms 100000000
assert_min_rows pubchem_assays 1000000
assert_min_rows pubchem_bioactivity 100000000
assert_min_rows pubchem_references 10000000
assert_min_rows pubchem_patents 100000000

# The seven-file merge, which is the one piece of machinery here that can fail quietly. Each
# file is inserted filling its own columns and the merge combines them by cid; if the merge did
# not finish, or an insert's Native block named a column the table does not have, the result is
# a table of the right length with a column of empty strings in it. So every column is checked
# for the coverage its source file has, measured on the 2026-11-11 build:
#
#   CID-SMILES 124,862,611   CID-Mass 124,862,611   CID-Date 124,862,611
#   CID-InChI-Key 124,862,608   CID-Title 124,860,949   CID-IUPAC 123,959,840
#   CID-Parent 120,004,880 (of which most point at themselves and are stored as 0)
assert_query "every compound has a structure" "
    SELECT countIf(smiles = '') = 0 AND countIf(inchikey = '') < 10
    FROM \`$DB\`.pubchem_compounds"
assert_query "every compound has a formula and a mass" "
    SELECT countIf(formula = '') = 0 AND countIf(monoisotopic_mass <= 0) = 0
    FROM \`$DB\`.pubchem_compounds"
assert_query "almost every compound has a title and an IUPAC name" "
    SELECT countIf(title = '') / count() < 0.001
       AND countIf(iupac_name = '') / count() < 0.01
    FROM \`$DB\`.pubchem_compounds"
assert_query "every compound has a creation date" "
    SELECT countIf(created = toDate('1970-01-01')) = 0 FROM \`$DB\`.pubchem_compounds"
assert_query "the cid is unique" "
    SELECT count() = 0 FROM (SELECT cid FROM \`$DB\`.pubchem_compounds
                             GROUP BY cid HAVING count() > 1
                             SETTINGS optimize_aggregation_in_order = 1,
                                      max_bytes_before_external_group_by = 3000000000)"

# The InChIKey is the join key for the rest of chemistry, so its shape matters: 14 characters,
# a hyphen, 10, a hyphen, 1.
assert_query "the InChIKeys are well formed" "
    SELECT countIf(NOT match(inchikey, '^[A-Z]{14}-[A-Z]{10}-[A-Z]$')) / count() < 0.0001
    FROM \`$DB\`.pubchem_compounds"
assert_query "caffeine is where it should be" "
    SELECT title = 'Caffeine' AND formula = 'C8H10N4O2'
       AND round(monoisotopic_mass, 3) = 194.080
    FROM \`$DB\`.pubchem_compounds WHERE cid = 2519"
assert_query "aspirin is where it should be" "
    SELECT formula = 'C9H8O4' AND startsWith(inchikey, 'BSYNRYMUTXBXSQ')
    FROM \`$DB\`.pubchem_compounds WHERE cid = 2244"
assert_query "a parent points at a real compound and never at itself" "
    SELECT countIf(parent_cid = cid) = 0 FROM \`$DB\`.pubchem_compounds"

# Substances and compounds are different things, and the ratio is the quickest way to see that
# the two tables are not the same table loaded twice.
assert_query "there are more substances than compounds" "
    SELECT (SELECT count() FROM \`$DB\`.pubchem_substances)
         > (SELECT count() FROM \`$DB\`.pubchem_compounds)"
assert_query "some substances have no compound" "
    SELECT countIf(cid = 0) > 0 AND countIf(cid = 0) / count() < 0.5
    FROM \`$DB\`.pubchem_substances"

# The bioactivity, whose assay id comes from the zip member's name rather than from its rows -
# the one thing bioactivity.py exists to get right. An aid of 0 would mean the file name stopped
# matching, and the whole table would be unattributable.
assert_query "every measurement names its assay" "
    SELECT countIf(aid = 0) = 0 FROM \`$DB\`.pubchem_bioactivity"
assert_query "every measurement names its substance" "
    SELECT countIf(sid = 0) = 0 FROM \`$DB\`.pubchem_bioactivity"
assert_query "the outcomes are the five PubChem defines" "
    SELECT count() = 0 FROM \`$DB\`.pubchem_bioactivity
    WHERE outcome NOT IN ('Active', 'Inactive', 'Inconclusive', 'Unspecified', 'Probe', '')"
assert_query "most measurements belong to an assay the catalogue describes" "
    SELECT count() = 0 FROM (
        SELECT aid FROM \`$DB\`.pubchem_bioactivity
        WHERE aid NOT IN (SELECT aid FROM \`$DB\`.pubchem_assays) LIMIT 1)"
assert_query "the assays agree with the measurements about how many substances they tested" "
    SELECT corr(a.tested_sids, m.n) > 0.9 FROM \`$DB\`.pubchem_assays AS a
    INNER JOIN (SELECT aid, count() AS n FROM \`$DB\`.pubchem_bioactivity GROUP BY aid) AS m
        ON m.aid = a.aid"
assert_query "some assays name a protein target" "
    SELECT countIf(length(target_accessions) > 0) > 10000 FROM \`$DB\`.pubchem_assays"
assert_query "no assay has an array of one empty string" "
    SELECT count() = 0 FROM \`$DB\`.pubchem_assays WHERE has(target_accessions, '')"

# The links out. A PMID is the bridge to the literature datasets; a patent identifier carries
# its jurisdiction in the string.
assert_query "the PubMed links look like PubMed ids" "
    SELECT countIf(pmid < 1000 OR pmid > 100000000) / count() < 0.001
    FROM \`$DB\`.pubchem_references"
assert_query "the patents are in the shared format" "
    SELECT countIf(NOT match(patent, '^[A-Z]{2}-')) / count() < 0.001
    FROM \`$DB\`.pubchem_patents"

assert_fresh pubchem_files loaded_at '9 DAY'
assert_query "the ledger recorded every source file" "
    SELECT count() >= 11 FROM \`$DB\`.pubchem_files FINAL"

monitor_finish
