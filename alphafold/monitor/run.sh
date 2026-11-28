#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# v6 (2025-09): 241,070,489 Google DeepMind structures, per the database's own CHANGELOG.
assert_query "Google DeepMind's 241 M structures are all here" "
    SELECT count() >= 241070489 FROM \`$DB\`.alphafold_models WHERE provider = 'GDM'"
# The table is rebuilt from every file at once, so the newest load of each file must add up to it.
assert_query "the loaded files' row counts add up to the table" "
    SELECT (SELECT sum(models) FROM (SELECT file, argMax(models, loaded_at) AS models
                                     FROM \`$DB\`.alphafold_snapshots FINAL GROUP BY file))
         = (SELECT count() FROM \`$DB\`.alphafold_models)"
assert_unique alphafold_models model_id

# Read positionally per layout; a shifted column would put names in numbers and vice versa.
assert_query "confidence is on the 0-100 scale" "
    SELECT min(mean_plddt) >= 0 AND max(mean_plddt) <= 100 AND avg(mean_plddt) BETWEEN 50 AND 90
    FROM \`$DB\`.alphafold_models"
# Some providers round each fraction to two decimals (VR3D: 0.06 + 0.23 + 0.72 = 1.01), so three of
# them can exceed 1 by up to 0.015.
assert_query "the pLDDT fractions are fractions" "
    SELECT countIf(fraction_plddt_low + fraction_plddt_confident + fraction_plddt_very_high > 1.015) = 0
    FROM \`$DB\`.alphafold_models"
assert_query "the modelled range matches the sequence" "
    SELECT countIf(sequence_end - sequence_start + 1 != length(sequence)) / count() < 0.001
    FROM \`$DB\`.alphafold_models"
assert_query "UniProt models carry their accession" "
    SELECT countIf(uniprot_accession = '') = 0 FROM \`$DB\`.alphafold_models WHERE provider = 'GDM'"
assert_query "other organisms line up with other taxa" "
    SELECT countIf(length(other_tax_ids) != length(other_organisms)) / greatest(1, countIf(notEmpty(other_tax_ids))) < 0.01
    FROM \`$DB\`.alphafold_models WHERE provider = 'ATBC'"
assert_query "human p53 has its model" "
    SELECT count() = 1 AND any(tax_id) = 9606 AND any(length(sequence)) = 393
    FROM \`$DB\`.alphafold_models WHERE provider = 'GDM' AND model_id = 'AF-P04637-F1'"

monitor_finish
