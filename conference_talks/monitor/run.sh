#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
D="\`$DB\`"
assert_min_rows conference_talks 27000
assert_unique conference_talks talk_id
assert_query "both sources are there" "SELECT countIf(source = 'ccc') > 17000 AND countIf(source = 'fosdem') > 9500 FROM $D.conference_talks"
assert_query "every sentence belongs to a talk, and each talk has the number it states" "
    SELECT (SELECT sum(sentences) FROM $D.conference_talks) = (SELECT count() FROM $D.conference_talks_speech)
       AND (SELECT count() FROM $D.conference_talks_speech WHERE talk_id NOT IN (SELECT talk_id FROM $D.conference_talks)) = 0"
assert_query "the same for the slides" "
    SELECT (SELECT sum(slides) FROM $D.conference_talks) = (SELECT count() FROM $D.conference_talks_slides)
       AND (SELECT count() FROM $D.conference_talks_slides WHERE talk_id NOT IN (SELECT talk_id FROM $D.conference_talks)) = 0"
assert_query "times are in order, and the word arrays have one length" "
    SELECT countIf(end < start OR length(words) != length(word_start) OR length(words) != length(word_end) OR length(words) != length(probability)) = 0
    FROM $D.conference_talks_speech"
assert_query "no transcript of a talk whose license forbids it" "
    SELECT count() = 0 FROM $D.conference_talks_speech WHERE talk_id IN (SELECT talk_id FROM $D.conference_talks WHERE withheld)"
assert_query "at least 95% of the talks have speech" "SELECT countIf(sentences > 0 OR withheld) >= 0.95 * count() FROM $D.conference_talks"
monitor_finish
