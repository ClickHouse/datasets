# Have I Been Pwned's Pwned Passwords, over its k-anonymity API. https://haveibeenpwned.com/Passwords
#
# The corpus is addressed by the first five hex characters of the SHA-1, so it is 16^5 = 1,048,576
# requests and no password is ever sent anywhere. The loader walks it a sixteenth at a time, keyed on
# the first character, which is also how it resumes.
PWNED_CHUNK_PREFIXES=65536      # 16^4: one sixteenth of the space
PWNED_THREADS="${PWNED_THREADS:-48}"

# pwned_load_chunk <table> <first hex digit 0-F>
pwned_load_chunk() {
    local t="$1" digit="$2" start
    start="$(printf '%X0000' "$((16#$digit))")"
    python3 "$DATASET_DIR/populate/pwned_fetch.py" "$start" "$PWNED_CHUNK_PREFIXES" "$PWNED_THREADS" \
        | ch --query "INSERT INTO \`$DB\`.\`$t\` FORMAT TSV" --max_insert_block_size 1048576
}

pwned_chunk_loaded() {
    [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.pwned_passwords WHERE hash LIKE '$1%'")" = 1 ]
}
