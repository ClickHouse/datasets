#!/usr/bin/env bash
# runner: inline
# mode: once
# Deletes from github_events every row a deletion request covers.
#
#     lib/run.sh github_events purge --local
#
# Run it after adding an entry to deleted_actors.tsv or deleted_repos.tsv. The loaders already
# filter new inserts against the lists (see "Deletion requests" in lib.sh), so this is only about
# what was loaded before the entry existed; it is idempotent, and with nothing to delete it
# costs one scan and stops.
#
# ALTER TABLE ... DELETE and not DELETE FROM. The lightweight form only masks the rows: the bytes
# stay in the parts, and the parts are what the bucket serves to anyone who reads the dataset, so
# masked is not deleted. The mutation rewrites the parts that hold matching rows. The parts it
# replaces are removed from the bucket after old_parts_lifetime. Readers need no publish: their
# refresh (refresh_parts_interval, 60 s) adds each rewritten part, which covers and so retires the
# one it replaces - checked 2026-12-29, a reader up 31 hours held none of the parts the writer
# had merged or mutated away in that time.
#
# The scan reads actor_login, member_login and repo_name in full - about six minutes over 1.3
# billion rows on 2026-12-15. None of them leads the sort key, so the primary index cannot help.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
ghe_check_deletion_lists
ghe_sync_deletions

match="$(ghe_deleted_match literal)"
count_matching() { ch_query "SELECT count() FROM \`$DB\`.github_events WHERE $match"; }

log "deleting events of $(ghe_deletion_list actors | paste -sd' ' -) and repositories $(ghe_deletion_list repos | paste -sd' ' -)"
before="$(count_matching)"
if [ "${before:-0}" = 0 ]; then
    log "nothing to delete"
    exit 0
fi
log "$(printf "%'d" "$before") row(s) to delete"

# THE MUTATION WOULD NEVER START WITHOUT THIS. The writer's merge pool is nearly always busy, and
# at the default of 20 free slots a mutation is never scheduled - it sits in system.mutations with
# no error, and mutations_sync = 2 waits on it forever (govinfo's crons hung eight days that way).
# 0 on this table only, for as long as the mutation runs, as lib/text-index-pfor.sh does.
SETTING=number_of_free_entries_in_pool_to_execute_mutation
touched=0
if ! ch_query "SHOW CREATE TABLE \`$DB\`.github_events" | grep -q "$SETTING"; then
    ch_query "ALTER TABLE \`$DB\`.github_events MODIFY SETTING $SETTING = 0"
    touched=1
fi
reset_setting() {
    [ "$touched" = 1 ] || return 0
    ch_query "ALTER TABLE \`$DB\`.github_events RESET SETTING $SETTING" \
        || warn "could not reset $SETTING on github_events; reset it by hand"
    touched=0
}
trap 'reset_setting' EXIT

# mutations_sync = 2 so that the check below sees the result, not the submission.
ch_query "ALTER TABLE \`$DB\`.github_events DELETE WHERE $match SETTINGS mutations_sync = 2" \
    || die "the delete failed; see system.mutations for github_events"
reset_setting

after="$(count_matching)"
[ "${after:-1}" = 0 ] || die "$after matching row(s) remain after the delete"
log "deleted $(printf "%'d" "$before") row(s); none remain. Readers move onto the rewritten parts on their next refresh."
