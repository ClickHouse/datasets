#!/usr/bin/env python3
"""Turn Repology's nightly PostgreSQL dump into one TSV per ClickHouse table.

    convert.py <dump.sql.zst> <outdir>

The dump is `pg_dump --clean --if-exists --no-owner` piped through zstd: a schema, then one
`COPY <table> (<columns>) FROM stdin;` block per table, terminated by a `\\.` line. We stream it
once with `zstd -dc`, pick out the fourteen tables worth publishing and ignore the rest - the
updater's own run log, the derived join tables the web application keeps for its own queries, and
the vulnerability feed we already carry in full under `cve`.

PostgreSQL's COPY text format and ClickHouse's TabSeparated agree on escaping (`\\t`, `\\n`, `\\\\`,
and `\\N` for NULL), so a plain text column passes through untouched - which is what makes a 20 GB
dump convertible in a few minutes of Python. Four kinds of value do not pass through:

  timestamps  The dump writes them in the server's zone, `2026-11-10 06:45:04.781167+03`. We emit
              a Unix timestamp, which ClickHouse reads into DateTime without parsing a date.
  arrays      `{a,b,"c,d"}` is not `['a','b','c,d']`. Parsed and rewritten.
  bitmasks    `versionclass`, `flags`, `any_statuses` and the link types are small integers whose
              meaning lives in Repology's source. Decoded here, so that nobody has to look it up.
  links       `packages.links` is a JSON array of `[type, link_id]` pairs into the `links` table.

The two tables keyed by `repository_id` are written with the id and rewritten at the end, because
pg_dump emits them alphabetically and `repo_track_versions` comes before `repositories`.
"""

import io
import json
import os
import subprocess
import sys
from datetime import date

# --------------------------------------------------------------------------------------------
# Repology's enumerations. repology-updater/repology/package.py and repology-rs/repology-common.
# --------------------------------------------------------------------------------------------

STATUS = {
    0: 'unprocessed', 1: 'newest', 2: 'outdated', 3: 'ignored', 4: 'unique', 5: 'devel',
    6: 'legacy', 7: 'incorrect', 8: 'untrusted', 9: 'noscheme', 10: 'rolling',
}

FLAGS = [
    (1 << 0, 'REMOVE'), (1 << 1, 'DEVEL'), (1 << 2, 'IGNORE'), (1 << 3, 'INCORRECT'),
    (1 << 4, 'UNTRUSTED'), (1 << 5, 'NOSCHEME'), (1 << 7, 'ROLLING'), (1 << 8, 'SINK'),
    (1 << 9, 'LEGACY'), (1 << 10, 'P_IS_PATCH'), (1 << 11, 'ANY_IS_PATCH'), (1 << 12, 'TRACE'),
    (1 << 13, 'WEAK_DEVEL'), (1 << 14, 'STABLE'), (1 << 15, 'ALTVER'), (1 << 16, 'VULNERABLE'),
    (1 << 17, 'ALTSCHEME'), (1 << 18, 'NOLEGACY'), (1 << 19, 'OUTDATED'), (1 << 20, 'RECALLED'),
]

LINK_TYPE = {
    0: 'UPSTREAM_HOMEPAGE', 1: 'UPSTREAM_DOWNLOAD', 2: 'UPSTREAM_REPOSITORY',
    3: 'UPSTREAM_ISSUE_TRACKER', 4: 'PROJECT_HOMEPAGE', 5: 'PACKAGE_HOMEPAGE',
    6: 'PACKAGE_DOWNLOAD', 7: 'PACKAGE_SOURCES', 8: 'PACKAGE_ISSUE_TRACKER',
    9: 'PACKAGE_RECIPE', 10: 'PACKAGE_RECIPE_RAW', 11: 'PACKAGE_PATCH', 12: 'PACKAGE_PATCH_RAW',
    13: 'PACKAGE_BUILD_LOG', 14: 'PACKAGE_BUILD_LOG_RAW', 15: 'PACKAGE_NEW_VERSION_CHECKER',
    16: 'UPSTREAM_DOCUMENTATION', 17: 'UPSTREAM_CHANGELOG', 18: 'PROJECT_DOWNLOAD',
    19: 'UPSTREAM_DONATION', 20: 'UPSTREAM_DISCUSSION', 21: 'UPSTREAM_COVERAGE',
    22: 'UPSTREAM_CI', 23: 'UPSTREAM_WIKI', 25: 'PACKAGE_STATISTICS',
    26: 'PACKAGE_BUILD_STATUS', 27: 'PACKAGE_BUILD_LOGS', 28: 'UPSTREAM_DOWNLOAD_PAGE',
    99: 'OTHER',
}

# --------------------------------------------------------------------------------------------
# Value conversion
# --------------------------------------------------------------------------------------------

_UNESCAPE = {'b': '\b', 'f': '\f', 'n': '\n', 'r': '\r', 't': '\t', 'v': '\v'}


def pg_unescape(s):
    """COPY text escaping -> the actual string."""
    if '\\' not in s:
        return s
    out = []
    i, n = 0, len(s)
    while i < n:
        c = s[i]
        if c == '\\' and i + 1 < n:
            out.append(_UNESCAPE.get(s[i + 1], s[i + 1]))
            i += 2
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def tsv_escape(s):
    return s.replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')


def ch_string(s):
    """A single-quoted ClickHouse string literal, for use inside an array or tuple literal.

    This escaping is the whole escaping, and the field is written raw afterwards. TabSeparated
    hands an Array or Tuple field to that type's own reader, which consumes the literal
    in place - so a field escaped twice, once for the literal and once for TSV, arrives with
    the doubled backslashes intact and fails with "Cannot read array from text". A version
    string of `'89er Version`, which libregamewiki really does publish for Ballerburg, is what
    finds this. The tab and newline escapes are here for the same reason: nothing else will
    put them in.
    """
    return "'" + (s.replace('\\', '\\\\').replace("'", "\\'")
                   .replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')) + "'"


_EPOCH = date(1970, 1, 1).toordinal()
_days = {}


def to_epoch(s):
    """'2026-11-10 06:45:04.781167+03' -> 1762746304. The offset is read, not assumed."""
    d = s[:10]
    base = _days.get(d)
    if base is None:
        base = (date(int(d[0:4]), int(d[5:7]), int(d[8:10])).toordinal() - _EPOCH) * 86400
        _days[d] = base
    t = base + int(s[11:13]) * 3600 + int(s[14:16]) * 60 + int(s[17:19])
    # The sign of the offset, if there is one: never before index 19, which is where the seconds end.
    i = s.rfind('+')
    if i < 19:
        i = s.rfind('-')
    if i >= 19:
        off = int(s[i + 1:i + 3]) * 3600
        if len(s) > i + 3 and s[i + 3] == ':':
            off += int(s[i + 4:i + 6]) * 60
        t -= off if s[i] == '+' else -off
    return t


def pg_array(s):
    """'{a,b,"c,d"}' -> ['a', 'b', 'c,d'], given s already unescaped. NULL elements become ''."""
    if not s or s == '{}':
        return []
    out, cur = [], []
    quoted = False
    i, n = 1, len(s) - 1
    while i < n:
        c = s[i]
        if quoted:
            if c == '\\':
                cur.append(s[i + 1])
                i += 2
                continue
            if c == '"':
                quoted = False
            else:
                cur.append(c)
            i += 1
        else:
            if c == '"':
                quoted = True
            elif c == ',':
                out.append(''.join(cur))
                cur = []
            else:
                cur.append(c)
            i += 1
    out.append(''.join(cur))
    return ['' if v == 'NULL' else v for v in out]


def ch_array(values):
    return '[' + ','.join(ch_string(v) for v in values) + ']'


# Each converter takes the raw COPY field and returns a ready-to-write TSV field.
# A field is '\\N' exactly when PostgreSQL wrote NULL.

def c_text(v):
    return v                                     # NULL stays NULL


def c_text0(v):
    return '' if v == '\\N' else v               # NULL becomes the empty string


def c_int(v):
    return v


def c_int0(v):
    return '0' if v == '\\N' else v


def c_bool(v):
    return v if v == '\\N' else ('true' if v == 't' else 'false')


def c_ts(v):
    return v if v == '\\N' else str(to_epoch(v))


def c_json(v):
    return '' if v == '\\N' else v               # already TSV-compatible text


def c_array(v):
    return '[]' if v == '\\N' else ch_array(pg_array(pg_unescape(v)))


def c_status(v):
    return '' if v == '\\N' else STATUS.get(int(v), v)


def c_flags(v):
    if v == '\\N':
        return '[]'
    n = int(v)
    return ch_array([name for bit, name in FLAGS if n & bit])


def c_statuses(v):
    """any_statuses is a bitmask over the PackageStatus values: bit n means status n was seen."""
    if v == '\\N':
        return '[]'
    n = int(v)
    return ch_array([name for code, name in sorted(STATUS.items()) if n & (1 << code)])


def c_link_types(v):
    if v == '\\N':
        return '[]'
    return ch_array([LINK_TYPE.get(int(x), x) for x in pg_array(pg_unescape(v))])


def c_links(v):
    """[[4, 43782634], [16, 43782499, "readme"]] -> [('PROJECT_HOMEPAGE',43782634,''),...]"""
    if v == '\\N':
        return '[]'
    items = json.loads(pg_unescape(v))
    return '[' + ','.join(
        '(%s,%d,%s)' % (ch_string(LINK_TYPE.get(it[0], str(it[0]))), it[1],
                        ch_string(it[2] if len(it) > 2 else ''))
        for it in items) + ']'


def json_field(key, conv):
    """Pull one key out of a JSON column - the repository definition, an event's payload."""
    def f(v):
        if v == '\\N':
            return conv(None)
        try:
            return conv(json.loads(pg_unescape(v)).get(key))
        except ValueError:
            return conv(None)
    return f


def _as_text(x):
    return '' if x is None else tsv_escape(str(x))


def _as_bool(x):
    return 'true' if x is True else 'false'


def _as_array(x):
    return '[]' if not x else ch_array([str(v) for v in x])


# --------------------------------------------------------------------------------------------
# What we take from the dump. (output column, source column, converter)
# --------------------------------------------------------------------------------------------

SPEC = {
    'packages': ('repology_packages', [
        ('project', 'effname', c_text),
        ('repo', 'repo', c_text), ('family', 'family', c_text),
        ('subrepo', 'subrepo', c_text0),
        ('name', 'name', c_text0), ('srcname', 'srcname', c_text0),
        ('binname', 'binname', c_text0), ('binnames', 'binnames', c_array),
        ('trackname', 'trackname', c_text), ('visiblename', 'visiblename', c_text),
        ('projectname_seed', 'projectname_seed', c_text),
        ('version', 'version', c_text),
        ('origversion', 'origversion', c_text), ('rawversion', 'rawversion', c_text),
        ('status', 'versionclass', c_status), ('flags', 'flags', c_flags),
        ('shadow', 'shadow', c_bool),
        ('arch', 'arch', c_text0),
        ('maintainers', 'maintainers', c_array),
        ('category', 'category', c_text0), ('summary', 'comment', c_text0),
        ('licenses', 'licenses', c_array),
        ('cpe_vendor', 'cpe_vendor', c_text0), ('cpe_product', 'cpe_product', c_text0),
        ('cpe_edition', 'cpe_edition', c_text0), ('cpe_lang', 'cpe_lang', c_text0),
        ('cpe_sw_edition', 'cpe_sw_edition', c_text0),
        ('cpe_target_sw', 'cpe_target_sw', c_text0),
        ('cpe_target_hw', 'cpe_target_hw', c_text0), ('cpe_other', 'cpe_other', c_text0),
        ('links', 'links', c_links),
        ('package_id', 'id', c_int),
    ]),
    'metapackages': ('repology_projects', [
        ('project', 'effname', c_text),
        ('num_repos', 'num_repos', c_int0),
        ('num_repos_nonshadow', 'num_repos_nonshadow', c_int0),
        ('num_families', 'num_families', c_int0),
        ('num_repos_newest', 'num_repos_newest', c_int0),
        ('num_families_newest', 'num_families_newest', c_int0),
        ('has_related', 'has_related', c_bool), ('has_cves', 'has_cves', c_bool),
        ('num_updates', 'num_updates', c_int0), ('num_reports', 'num_reports', c_int0),
        ('first_seen', 'first_seen', c_ts), ('orphaned_at', 'orphaned_at', c_ts),
    ]),
    'repositories': ('repology_repositories', [
        ('repo', 'name', c_text), ('sortname', 'sortname', c_text),
        ('description', 'desc', c_text), ('state', 'state', c_text),
        ('family', 'metadata', json_field('family', _as_text)),
        ('type', 'metadata', json_field('type', _as_text)),
        ('color', 'metadata', json_field('color', _as_text)),
        ('shadow', 'metadata', json_field('shadow', _as_bool)),
        ('ruleset', 'metadata', json_field('ruleset', _as_array)),
        ('num_packages', 'num_packages', c_int0),
        ('num_packages_newest', 'num_packages_newest', c_int0),
        ('num_packages_outdated', 'num_packages_outdated', c_int0),
        ('num_packages_ignored', 'num_packages_ignored', c_int0),
        ('num_packages_unique', 'num_packages_unique', c_int0),
        ('num_packages_devel', 'num_packages_devel', c_int0),
        ('num_packages_legacy', 'num_packages_legacy', c_int0),
        ('num_packages_incorrect', 'num_packages_incorrect', c_int0),
        ('num_packages_untrusted', 'num_packages_untrusted', c_int0),
        ('num_packages_noscheme', 'num_packages_noscheme', c_int0),
        ('num_packages_rolling', 'num_packages_rolling', c_int0),
        ('num_packages_vulnerable', 'num_packages_vulnerable', c_int0),
        ('num_projects', 'num_metapackages', c_int0),
        ('num_projects_unique', 'num_metapackages_unique', c_int0),
        ('num_projects_newest', 'num_metapackages_newest', c_int0),
        ('num_projects_outdated', 'num_metapackages_outdated', c_int0),
        ('num_projects_comparable', 'num_metapackages_comparable', c_int0),
        ('num_projects_problematic', 'num_metapackages_problematic', c_int0),
        ('num_projects_vulnerable', 'num_metapackages_vulnerable', c_int0),
        ('num_problems', 'num_problems', c_int0),
        ('num_maintainers', 'num_maintainers', c_int0),
        ('incomplete', 'incomplete', c_bool),
        ('first_seen', 'first_seen', c_ts), ('last_seen', 'last_seen', c_ts),
        ('last_fetched', 'last_fetched', c_ts), ('last_parsed', 'last_parsed', c_ts),
        ('last_updated', 'last_updated', c_ts),
        ('used_package_fields', 'used_package_fields', c_array),
        ('used_package_link_types', 'used_package_link_types', c_link_types),
        ('metadata', 'metadata', c_json),
    ]),
    'maintainers': ('repology_maintainers', [
        ('maintainer', 'maintainer', c_text),
        ('num_packages', 'num_packages', c_int0),
        ('num_packages_newest', 'num_packages_newest', c_int0),
        ('num_packages_outdated', 'num_packages_outdated', c_int0),
        ('num_packages_ignored', 'num_packages_ignored', c_int0),
        ('num_packages_unique', 'num_packages_unique', c_int0),
        ('num_packages_devel', 'num_packages_devel', c_int0),
        ('num_packages_legacy', 'num_packages_legacy', c_int0),
        ('num_packages_incorrect', 'num_packages_incorrect', c_int0),
        ('num_packages_untrusted', 'num_packages_untrusted', c_int0),
        ('num_packages_noscheme', 'num_packages_noscheme', c_int0),
        ('num_packages_rolling', 'num_packages_rolling', c_int0),
        ('num_packages_vulnerable', 'num_packages_vulnerable', c_int0),
        ('num_projects', 'num_projects', c_int0),
        ('num_projects_newest', 'num_projects_newest', c_int0),
        ('num_projects_outdated', 'num_projects_outdated', c_int0),
        ('num_projects_problematic', 'num_projects_problematic', c_int0),
        ('num_projects_vulnerable', 'num_projects_vulnerable', c_int0),
        ('num_repos', 'num_repos', c_int0),
        ('counts_per_repo', 'counts_per_repo', c_json),
        ('projects_per_category', 'num_projects_per_category', c_json),
        ('first_seen', 'first_seen', c_ts), ('orphaned_at', 'orphaned_at', c_ts),
    ]),
    'links': ('repology_links', [
        ('link_id', 'id', c_int), ('url', 'url', c_text),
        ('refcount', 'refcount', c_int0),
        ('ipv4_status', 'ipv4_status_code', c_int),
        ('ipv6_status', 'ipv6_status_code', c_int),
        ('ipv4_redirect', 'ipv4_permanent_redirect_target', c_text0),
        ('ipv6_redirect', 'ipv6_permanent_redirect_target', c_text0),
        ('first_extracted', 'first_extracted', c_ts),
        ('orphaned_since', 'orphaned_since', c_ts),
        ('last_checked', 'last_checked', c_ts),
        ('next_check', 'next_check', c_ts),
        ('last_success', 'last_success', c_ts), ('last_failure', 'last_failure', c_ts),
        ('failure_streak', 'failure_streak', c_int0),
        ('priority', 'priority', c_bool),
    ]),
    'problems': ('repology_problems', [
        ('project', 'effname', c_text), ('repo', 'repo', c_text),
        ('name', 'name', c_text), ('maintainer', 'maintainer', c_text0),
        ('type', 'type', c_text), ('package_id', 'package_id', c_int),
        ('data', 'data', c_json),
    ]),
    'project_releases': ('repology_project_releases', [
        ('project', 'effname', c_text), ('version', 'version', c_text),
        ('start_ts', 'start_ts', c_ts), ('trusted_start_ts', 'trusted_start_ts', c_ts),
        ('end_ts', 'end_ts', c_ts),
    ]),
    'repo_track_versions': ('repology_repo_versions', [
        ('repo', 'repository_id', c_int),     # rewritten to the name once the map is known
        ('trackname', 'trackname', c_text), ('version', 'version', c_text),
        ('start_ts', 'start_ts', c_ts), ('end_ts', 'end_ts', c_ts),
        ('refcount', 'refcount', c_int0),
        ('statuses', 'any_statuses', c_statuses), ('flags', 'any_flags', c_flags),
    ]),
    'metapackages_events': ('repology_project_events', [
        ('project', 'effname', c_text), ('ts', 'ts', c_ts),
        ('type', 'type', c_text), ('data', 'data', c_json),
    ]),
    'global_version_events': ('repology_version_events', [
        ('ts', 'ts', c_ts), ('project', 'effname', c_text),
        ('type', 'type', c_text), ('spread', 'spread', c_int0),
        ('versions', 'data', json_field('versions', _as_array)),
        ('old_versions', 'data', json_field('old_versions', _as_array)),
        ('repos', 'data', json_field('repos', _as_array)),
    ]),
    'repositories_history': ('repology_repository_history', [
        ('repo', 'repository_id', c_int),     # rewritten, as above
        ('ts', 'ts', c_ts),
        ('num_projects', 'num_projects', c_int),
        ('num_projects_unique', 'num_projects_unique', c_int),
        ('num_projects_newest', 'num_projects_newest', c_int),
        ('num_projects_outdated', 'num_projects_outdated', c_int),
        ('num_projects_comparable', 'num_projects_comparable', c_int),
        ('num_projects_problematic', 'num_projects_problematic', c_int),
        ('num_projects_vulnerable', 'num_projects_vulnerable', c_int),
        ('num_problems', 'num_problems', c_int),
        ('num_maintainers', 'num_maintainers', c_int),
    ]),
    'statistics_history': ('repology_statistics_history', [
        ('ts', 'ts', c_ts),
        ('num_packages', 'num_packages', c_int), ('num_projects', 'num_projects', c_int),
        ('num_problems', 'num_problems', c_int),
        ('num_maintainers', 'num_maintainers', c_int),
        ('num_reports_total', 'num_reports_total', c_int),
        ('num_reports_open', 'num_reports_open', c_int),
        ('num_links_total', 'num_links_total', c_int),
        ('num_links_alive', 'num_links_alive', c_int),
        ('num_links_alive_ipv6', 'num_links_alive_ipv6', c_int),
        ('num_links_checkable', 'num_links_checkable', c_int),
        ('num_links_overdue', 'num_links_overdue', c_int),
        ('num_links_extracted_checkable', 'num_links_extracted_checkable', c_int),
        ('num_links_extracted_alive', 'num_links_extracted_alive', c_int),
        ('num_links_extracted_alive_ipv6', 'num_links_extracted_alive_ipv6', c_int),
    ]),
    'manual_cpes': ('repology_project_cpe', [
        ('project', 'effname', c_text),
        ('cpe_vendor', 'cpe_vendor', c_text0), ('cpe_product', 'cpe_product', c_text0),
        ('cpe_edition', 'cpe_edition', c_text0), ('cpe_lang', 'cpe_lang', c_text0),
        ('cpe_sw_edition', 'cpe_sw_edition', c_text0),
        ('cpe_target_sw', 'cpe_target_sw', c_text0),
        ('cpe_target_hw', 'cpe_target_hw', c_text0), ('cpe_other', 'cpe_other', c_text0),
        ('added_ts', 'added_ts', c_ts),
    ]),
    'vulnerable_cpes': ('repology_vulnerable_cpes', [
        ('cpe_vendor', 'cpe_vendor', c_text0), ('cpe_product', 'cpe_product', c_text0),
        ('cpe_edition', 'cpe_edition', c_text0), ('cpe_lang', 'cpe_lang', c_text0),
        ('cpe_sw_edition', 'cpe_sw_edition', c_text0),
        ('cpe_target_sw', 'cpe_target_sw', c_text0),
        ('cpe_target_hw', 'cpe_target_hw', c_text0), ('cpe_other', 'cpe_other', c_text0),
        ('start_version', 'start_version', c_text0),
        ('end_version', 'end_version', c_text0),
        ('start_version_excluded', 'start_version_excluded', c_bool),
        ('end_version_excluded', 'end_version_excluded', c_bool),
    ]),
}

# Written with repository_id in the first field; the id is swapped for the name afterwards.
BY_REPOSITORY_ID = {'repology_repo_versions', 'repology_repository_history'}


def main():
    dump, outdir = sys.argv[1], sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    proc = subprocess.Popen(['zstd', '-dcq', dump], stdout=subprocess.PIPE)
    # surrogateescape both ways: a package summary that is not valid UTF-8 is a byte string we
    # pass through unchanged rather than a run that dies ten minutes in.
    stream = io.TextIOWrapper(proc.stdout, encoding='utf-8', errors='surrogateescape', newline='\n')

    repo_names = {}          # repository_id -> name, filled when the repositories block is read
    counts = {}
    out = None
    plan = None
    target = None
    rows = 0
    naming = None            # (id column, name column) while reading the repositories block

    for raw in stream:
        if out is None:
            if not raw.startswith('COPY '):
                continue
            table = raw[5:].split(' ', 1)[0].split('.', 1)[1]
            spec = SPEC.get(table)
            if spec is None:
                continue
            target, columns = spec
            source = [c.strip().strip('"') for c in raw.split('(', 1)[1].rsplit(')', 1)[0].split(',')]
            index = {c: i for i, c in enumerate(source)}
            missing = [src for _, src, _ in columns if src not in index]
            if missing:
                sys.exit('%s: the dump no longer has %s' % (table, ', '.join(missing)))
            plan = [(index[src], conv) for _, src, conv in columns]
            naming = (index['id'], index['name']) if table == 'repositories' else None
            out = open(os.path.join(outdir, target + '.tsv'), 'w',
                       encoding='utf-8', errors='surrogateescape', newline='\n')
            rows = 0
            continue

        if raw == '\\.\n':
            out.close()
            counts[target] = rows
            print('%s\t%d' % (target, rows), flush=True)
            out, plan, target, naming = None, None, None, None
            continue

        fields = raw[:-1].split('\t')
        if naming is not None:
            repo_names[fields[naming[0]]] = fields[naming[1]]
        out.write('\t'.join([conv(fields[i]) for i, conv in plan]))
        out.write('\n')
        rows += 1

    if out is not None:
        sys.exit('the dump ended in the middle of %s' % target)
    stream.close()
    if proc.wait() != 0:
        sys.exit('zstd failed on %s' % dump)

    missing = set(t for t, _ in SPEC.values()) - set(counts)
    if missing:
        sys.exit('the dump has no %s' % ', '.join(sorted(missing)))
    if not repo_names:
        sys.exit('the dump has no repositories, so the history tables cannot be named')

    for table in BY_REPOSITORY_ID:
        path = os.path.join(outdir, table + '.tsv')
        tmp = path + '.ids'
        os.rename(path, tmp)
        unknown = 0
        with open(tmp, encoding='utf-8', errors='surrogateescape') as src, \
                open(path, 'w', encoding='utf-8', errors='surrogateescape', newline='\n') as dst:
            for line in src:
                rid, rest = line.split('\t', 1)
                repo = repo_names.get(rid)
                if repo is None:
                    unknown += 1
                    repo = '#' + rid
                dst.write(repo)
                dst.write('\t')
                dst.write(rest)
        os.unlink(tmp)
        if unknown:
            print('%s: %d rows name a repository the dump does not define' % (table, unknown),
                  file=sys.stderr)


if __name__ == '__main__':
    main()
