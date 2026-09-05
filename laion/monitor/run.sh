#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows laion_400m 400000000
assert_query "embeddings have 512 dimensions" "SELECT length(image_embedding) = 512 AND length(text_embedding) = 512 FROM \`$DB\`.laion_400m LIMIT 1"
monitor_finish
