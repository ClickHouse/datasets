#!/usr/bin/env bash
# test.sh <crawler binary> <sites.tsv> [work dir]: fetches each site with the crawler and with
# `curl -v`, the old crawl's command line with the same libcurl, and compares the transcripts after
# masking what differs between two fetches anyway (digits, header values, addresses and their order).
# A site whose server answered differently the second time (an Age header, where a chunk ended)
# shows as a near-miss; anything else is a difference in how the crawler writes the log.
set -u
bin="$1"; sites="$2"; d="${3:-$(mktemp -d)}"
rm -rf "$d/cli"; mkdir -p "$d/cli"
UA='User-Agent: Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:84.0) Gecko/20100101 Firefox/84.0'
cut -f2 "$sites" | xargs -P 20 -I{} sh -c "curl -v -s -S --compressed --max-redirs 10 --max-time 10 -H '$UA' -L 'http://{}' -o '$d/cli/{}.out' 2> '$d/cli/{}.log'; true"
# CRAWLER_ARGS: more options for the crawler, e.g. "--doh https://1.1.1.1/dns-query".
# shellcheck disable=SC2086
"$bin" --threads 2 --parallel 20 ${CRAWLER_ARGS:-} < "$sites" > "$d/rows.bin"
structure='date Date, rank UInt32, domain String, log String, content String'
case " ${CRAWLER_ARGS:-} " in *' --legacy-format '*) ;; *) structure="$structure, log_line_us Array(UInt32), metadata String" ;; esac
clickhouse local --input-format RowBinary --structure "$structure" \
    --query "SELECT domain, base64Encode(log) FROM table FORMAT TSV" < "$d/rows.bin" > "$d/crawler.tsv"
python3 -I - "$d" <<'EOF'
import sys, os, re, base64, difflib
d = sys.argv[1]
def norm(text):
    out = []
    for l in text.splitlines():
        l = re.sub(r'^([<>]) ([\w-]+): .*', r'\1 \2: V', l)
        l = re.sub(r'\[\d+ bytes data\]', '[N bytes data]', l)
        l = re.sub(r'\d+', '0', l)
        l = re.sub(r'^(\* IPv0: ).*', r'\1ADDRS', l)
        l = re.sub(r'^(\*   Trying |\* Immediate connect fail for |\* Established connection to |\* Connected to )\S+', r'\1ADDR', l)
        out.append(l)
    return out
same = total = 0; diffs = []
for line in open(f'{d}/crawler.tsv'):
    dom, b64 = line.rstrip('\n').split('\t')
    a = norm(base64.b64decode(b64).decode('utf-8', 'replace'))
    p = f'{d}/cli/{dom}.log'
    b = norm(open(p, encoding='utf-8', errors='replace').read()) if os.path.exists(p) else []
    total += 1
    if a == b:
        same += 1
    else:
        diffs.append((difflib.SequenceMatcher(None, a, b).ratio(), dom,
                      list(difflib.unified_diff(b, a, 'curl', 'crawler', n=0, lineterm=''))[2:12]))
print(f'{same} of {total} transcripts identical after masking')
for ratio, dom, ud in sorted(diffs)[:5]:
    print(f'--- {dom}: similarity {ratio:.3f}')
    print('\n'.join(ud))
EOF
