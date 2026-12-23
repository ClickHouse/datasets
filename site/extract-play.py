#!/usr/bin/env python3
"""Slice the reusable parts of ClickHouse's embedded Play UI out of vendor/play.html.

Play is a single self-contained HTML file with no build system, so there is no module to
import and nothing to depend on: the way to reuse its query editor and its result table is
to take the code. This does that mechanically rather than by hand, so re-vendoring a newer
play.html is a re-run instead of a merge.

What comes out:

  static/play.js   the `<query-progress>` and `<query-result>` custom elements, the WASM SQL
                   lexer and the token -> CSS class highlighter, plus every helper they reach
                   for, pulled in by transitive closure and emitted in source order.
  static/play.css  Play's `:root` / `[data-theme="dark"]` custom properties, scoped to
                   `.play`, plus the rules for the editor backdrop that lives in the light DOM.

The components style themselves entirely from custom properties and carry their own shadow
DOM, so scoping the variables onto a wrapper is enough to reproduce Play's appearance exactly
inside a page that has its own palette.

The handful of places where the components call back into the Play *application* (tab
persistence, re-running a query to re-shape the result) are not extracted; `HOST_SHIMS` below
defines them against a small host interface that site/static/app.js fills in.
"""

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, 'vendor', 'play.html')
OUT_JS = os.path.join(HERE, 'static', 'play.js')
OUT_CSS = os.path.join(HERE, 'static', 'play.css')

# ---------------------------------------------------------------------------------------
# What we ask for. Everything else arrives through the closure below.
# ---------------------------------------------------------------------------------------

# The two custom elements and their immediate helpers are one unbroken run of the file, from
# the first helper to the second customElements.define. Taking it as a span rather than as
# definitions keeps the comments between them, which carry most of the reasoning.
SPAN_START = r"^function freshResourceState\b"
SPAN_END = r"^customElements\.define\('query-result', QueryResultElement\);"

# Named seeds: the lexer and the highlighter, which live further down the file.
SEEDS = [
    'loadLexer', 'tokenize', 'tokenizeSync', 'tokenizeOrNull', 'fallbackTokenize',
    'TT', 'TT_FALLBACK_OTHER', 'SQL_KEYWORDS',
    'OPENING_BRACKETS', 'CLOSING_BRACKETS', 'BRACKET_PAIR', 'RAINBOW_BRACKET_COUNT',
    'computeBracketInfo', 'tokenClass', 'isMatchableIdentifier', 'computeMatchingIdentifiers',
    'digitGroupUnderlines', 'renderNumberContent', 'escapeHTML', 'prettyPrintJSON',
    'formatReadableBytes', 'formatReadableRows', 'formatReadableTimeNs',
    'queryIsShapeable', 'splitAllQueries', 'getQueryUnderCursor',
    # Telling one output format from another, and spotting an image among them: the result
    # element can already render a raw payload (`updateRaw`) or a picture (`renderImage`), but
    # nothing extracted so far could decide which a response is.
    'formatIs', 'imageMimeForFormat', 'imageMimeFromBytes', 'detectExplicitFormatClause',
    # `FORMAT Chart` writes an SVG or a text depending on `chart_output`, so the name of the
    # format no longer decides it: the server says which in `X-ClickHouse-Format-Content-Type`.
    # The chart is drawn at a fixed pixel width, which the page asks for as the result's width.
    'imageMimeOfResponse', 'chartImageWidth',
    # Framing: the server wraps ANY output format in server-sent events, so progress packets
    # arrive even for a query that asked for Pretty or PNG. `base64ToBytes` decodes the payload
    # those events carry.
    'base64ToBytes',
    # Downloading a result the way Play's download button does: a query that sets its own
    # `framing_output_format` would save a packet stream under the chosen extension, and Play
    # refuses it with this check rather than producing a mislabeled file.
    'detectFramingSetting',
]

# Definitions we deliberately do not take, because they belong to the Play application rather
# than to the two components: tab bookkeeping, URL/history persistence, and the run pipeline.
# HOST_SHIMS supplies each one against the site's own equivalents.
EXCLUDE = {
    'persistResultShape', 'persistColorModes', 'persistPinnedColumns',
    'activeCell', 'setActiveCell', 'cancelTabRun', 'postOne', 'cellOwnsChrome',
    'activeTabId', 'progressEl', 'resultEl', 'tabs',
    'updateCompletions', 'closeCompletions', 'renderQueryBackdrop',
    'updateRunButtons', 'isMultiQuery', 'highlightInactiveSelection',
}

HOST_SHIMS = r"""
/* ------------------------------------------------------------------------------------
   Host shims.

   The extracted components are written against the Play application: a tab holds cells, a
   cell owns a result element, and sorting or filtering a result re-runs that cell's query
   with the shape appended. None of that bookkeeping is in the components themselves, so it
   is supplied here against `Play.host`, which site/static/app.js fills in.

   A "cell" on this site is a plain object - one per runnable card - carrying the same
   fields the components read: `resultEl`, `progressEl`, `sortColumns`, `filters`,
   `pagination`, `shapeQuery`, `tab`.
   ------------------------------------------------------------------------------------ */

const host = {
    /* Re-run the cell's query. Set by app.js; the components call it through `postOne`
       whenever a sort, filter or page change needs the server to re-shape the result. */
    run: null,
};

/* Play keeps one progress line for the whole page and lends it to whichever cell is on
   screen. Here every card has its own, so `cellOwnsChrome` points the shared binding at the
   cell's element instead of deciding whether the cell is visible - the answer is always yes. */
let progressEl = { showLogsToggle() {}, showMetricsToggle() {} };
function cellOwnsChrome(cell) {
    if (cell && cell.progressEl) { progressEl = cell.progressEl; return true; }
    return false;
}

/* One tab, always active: there is no tab bar on this site. */
const activeTabId = 'site';
function activeCell(tab) { return tab && tab.cell; }
function setActiveCell(tab, id) { return Promise.resolve(true); }

/* `postOne` takes no arguments in Play - it runs whatever the one editor holds - but here the
   cell has to be named, or a sort in one card would re-run another. Every call site in
   `commitResultShape` is immediately preceded by `cancelTabRun(tab)` for the same tab, so the
   tab it hands over is the one to re-run; this records it for the `postOne` that follows. */
let pending_tab = null;
function cancelTabRun(tab) {
    pending_tab = tab;
    if (tab && tab.cancel) tab.cancel();
}
function postOne() { if (host.run) host.run(pending_tab && pending_tab.cell); }

/* The shape and the column colours live only as long as the page does: nothing here writes
   to the URL or to IndexedDB, so the persistence hooks are no-ops. */
function persistResultShape(cell) {}
function persistColorModes(cell) {}
function persistPinnedColumns(cell) {}
"""

PREFIX_JS = """/* ClickHouse Play UI components, extracted from vendor/play.html by site/extract-play.py.
 *
 * DO NOT EDIT. Re-vendor play.html and re-run the extractor instead:
 *
 *     curl -s https://play.clickhouse.com/play > site/vendor/play.html
 *     site/extract-play.py
 *
 * Source: ClickHouse %(version)s, programs/server/play.html (Apache-2.0).
 * Extracted: the <query-progress> and <query-result> custom elements, the embedded WASM SQL
 * lexer, and the highlighter that turns its tokens into Play's own q-* spans.
 */
(function (global) {
'use strict';
"""

SUFFIX_JS = """
/* ------------------------------------------------------------------------------------
   The facade the site uses. Everything above is Play's code, unmodified.
   ------------------------------------------------------------------------------------ */

/* Highlight `text` as Play's editor backdrop does: the same lexer, the same token classes,
   rainbow brackets by nesting depth, per-digit-group underlines on numbers, and - when a
   cursor is given - the matched bracket pair and every occurrence of the identifier under it.
   This is `renderQueryBackdrop`'s loop with Play's editor globals passed in as arguments, so
   one page can highlight many independent editors. */
function highlightTokensHTML(text, tokens, cursor, focused) {
    const { depth: bracketDepth, bold: bracketBold } = computeBracketInfo(tokens, cursor, focused);
    const matchingIdentifiers = computeMatchingIdentifiers(tokens, cursor, focused);

    let html = '';
    let offset = 0;

    for (let i = 0; i < tokens.length; ++i) {
        const elem = tokens[i];
        offset += elem.token.length;

        /* Brackets are coloured by nesting depth rather than by the generic token class; the
           matched pair around the cursor is additionally emboldened. */
        let cls;
        if (bracketDepth[i] >= 0) {
            cls = 'q-br' + (bracketDepth[i] % RAINBOW_BRACKET_COUNT);
        } else {
            cls = tokenClass(tokens, i);
        }
        if (bracketBold.has(i)) { cls = cls ? cls + ' q-br-match' : 'q-br-match'; }
        if (matchingIdentifiers.has(i)) { cls = cls ? cls + ' q-underline' : 'q-underline'; }

        const content = elem.type === TT.Number ? renderNumberContent(elem.token) : escapeHTML(elem.token);
        html += cls ? '<span class="' + cls + '">' + content + '</span>' : content;
    }

    /* Any tail the lexer did not cover (it stopped on an error) is shown with the error style. */
    if (offset < text.length) {
        html += '<span class="q-err">' + escapeHTML(text.substring(offset)) + '</span>';
    }
    /* Browsers collapse a trailing newline in a div, which would misalign the backdrop. */
    if (html.endsWith('\\n')) html += ' ';
    return html;
}

/* Tokenize without throwing: a query the WASM lexer cannot handle (or a browser without
   WebAssembly) highlights as plain text rather than failing the page. */
async function highlight(text, cursor = -1, focused = false) {
    const tokens = await tokenizeOrNull(text);
    if (!tokens || !tokens.length) return escapeHTML(text);
    try {
        return highlightTokensHTML(text, tokens, cursor, focused);
    } catch (e) {
        return escapeHTML(text);
    }
}

global.Play = {
    host,
    highlight,
    highlightTokensHTML,
    tokenize, tokenizeOrNull, loadLexer,
    escapeHTML, prettyPrintJSON,
    formatIs, imageMimeForFormat, imageMimeFromBytes, imageMimeOfResponse, chartImageWidth,
    detectExplicitFormatClause,
    detectFramingSetting,
    base64ToBytes,
    formatReadableBytes, formatReadableRows,
    digitGroupsHTML,
    queryIsShapeable,
    /* The cell a result element belongs to, in the form the components expect.

       The three shape objects are shared BY REFERENCE with the element, exactly as Play's own
       `getOrCreateCellDom` shares them: the element mutates them in place when a column is
       sorted, filtered or paged (`applySortToggle`, `_applyFilterInput`, `_goToPage`), and
       `shapeUrlParams` then reads them off the cell to build the next request. Giving the cell
       its own copies would silently produce an unshaped re-run. */
    newCell(resultEl, progressEl) {
        const cell = {
            id: 'cell', resultEl, progressEl,
            sortColumns: resultEl._sortColumns,
            filters: resultEl._filters,
            pagination: resultEl._pagination,
            shapeQuery: null, shapeContext: null,
        };
        cell.tab = { id: activeTabId, cell, cancel: null };
        resultEl._ownerCell = cell;
        return cell;
    },
    shapeUrlParams,
    resetPagination,
};
})(window);
"""

# ---------------------------------------------------------------------------------------


def script_region(lines):
    """The one <script> that holds the whole application."""
    start = end = None
    for i, line in enumerate(lines):
        if start is None and line.startswith('<script type="text/javascript">'):
            start = i + 1
        elif start is not None and line.rstrip() == '</script>':
            end = i
            break
    if start is None or end is None:
        sys.exit('extract-play: could not find the application <script> in ' + SRC)
    return start, end


DEF_RE = re.compile(
    r'^(?:(?:async\s+)?function\s+|class\s+|(?:const|let|var)\s+)([A-Za-z_$][\w$]*)')
# A top-level definition ends at the first line that closes it at column zero. Play puts every
# such closer at column zero and indents everything inside, so this is exact rather than a guess.
CLOSE_RE = re.compile(r'^[}\])]')


def index_definitions(lines, lo, hi):
    """name -> (first_line, last_line), covering the leading comment block too."""
    index = {}
    for i in range(lo, hi):
        m = DEF_RE.match(lines[i])
        if not m:
            continue
        name = m.group(1)
        # A one-line definition: `let x;`, `const A = new Set([...]);`
        if lines[i].rstrip().endswith(';') and lines[i].count('{') == lines[i].count('}') \
                and lines[i].count('[') == lines[i].count(']'):
            end = i
        else:
            end = None
            for j in range(i + 1, hi):
                if CLOSE_RE.match(lines[j]):
                    end = j
                    break
            if end is None:
                continue
        # Absorb the comment block immediately above, which is where Play explains itself.
        start = i
        while start > lo and (lines[start - 1].startswith('///')
                              or lines[start - 1].startswith('/*')
                              or lines[start - 1].startswith(' *')
                              or lines[start - 1].startswith('*/')):
            start -= 1
        index.setdefault(name, (start, end))
    return index


# Identifiers must not be harvested out of comments or string literals, or the closure chases
# words from the prose (Play's comments are long and name things freely).
def code_only(text):
    text = re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)
    text = re.sub(r'(?m)///?.*$', ' ', text)
    text = re.sub(r'`(?:\\.|[^`\\])*`', ' ', text)
    text = re.sub(r"'(?:\\.|[^'\\\n])*'", ' ', text)
    text = re.sub(r'"(?:\\.|[^"\\\n])*"', ' ', text)
    return text


IDENT_RE = re.compile(r'(?<![.\w$])([A-Za-z_$][\w$]*)')


def main():
    with open(SRC, encoding='utf-8') as fh:
        lines = fh.read().split('\n')
    lo, hi = script_region(lines)

    version = 'unknown'
    for line in lines[:60]:
        pass
    m = re.search(r'ClickHouse server version ([\d.]+)', os.environ.get('PLAY_VERSION', ''))
    version = os.environ.get('PLAY_VERSION', 'unknown')

    index = index_definitions(lines, lo, hi)

    span_start = span_end = None
    for i in range(lo, hi):
        if span_start is None and re.match(SPAN_START, lines[i]):
            span_start = i
        if re.match(SPAN_END, lines[i]):
            span_end = i
            break
    if span_start is None or span_end is None:
        sys.exit('extract-play: the component span markers are not in this play.html')
    # Keep the comment above the first helper.
    while span_start > lo and lines[span_start - 1].startswith('///'):
        span_start -= 1

    included = [(span_start, span_end)]
    taken = set()
    # Everything the span defines counts as already present.
    for name, (a, b) in index.items():
        if a >= span_start and b <= span_end:
            taken.add(name)

    def add(name):
        if name in taken or name in EXCLUDE or name not in index:
            return False
        taken.add(name)
        included.append(index[name])
        return True

    for name in SEEDS:
        if name not in index and name not in EXCLUDE:
            print('extract-play: seed not found, skipping: ' + name, file=sys.stderr)
        add(name)

    # Transitive closure: keep pulling definitions referenced by what is already in.
    frontier = list(included)
    while frontier:
        nxt = []
        for a, b in frontier:
            body = code_only('\n'.join(lines[a:b + 1]))
            for ident in set(IDENT_RE.findall(body)):
                if add(ident):
                    nxt.append(index[ident])
        frontier = nxt

    # Spans can overlap: a definition's end is found by scanning for the first closer at column
    # zero, and where that scan runs past a neighbour, the neighbour is also pulled in on its own
    # and the same lines come out twice - which is a redeclaration, and a SyntaxError that takes
    # the whole file with it. Merging overlaps guarantees each source line is emitted once.
    included.sort()
    merged = []
    for a, b in included:
        if merged and a <= merged[-1][1]:
            merged[-1][1] = max(merged[-1][1], b)
        else:
            merged.append([a, b])
    included = [tuple(x) for x in merged]

    out = [PREFIX_JS % {'version': version}, HOST_SHIMS]
    for a, b in included:
        out.append('\n' + '\n'.join(lines[a:b + 1]) + '\n')
    out.append(SUFFIX_JS)
    with open(OUT_JS, 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(out))

    write_css(lines, version)

    js_lines = sum(b - a + 1 for a, b in included)
    print('extract-play: %s  (%d definitions, %d lines of Play)'
          % (os.path.relpath(OUT_JS, HERE), len(taken), js_lines))


# ---------------------------------------------------------------------------------------
# CSS
# ---------------------------------------------------------------------------------------

CSS_PREFIX = """/* ClickHouse Play UI styling, extracted from vendor/play.html by site/extract-play.py.
 * DO NOT EDIT - re-run the extractor. Source: ClickHouse %(version)s (Apache-2.0).
 *
 * The components carry their own shadow DOM and take every colour from a custom property, so
 * reproducing Play's appearance is a matter of putting Play's variables in scope. They are
 * scoped to `.play` rather than `:root` so that the surrounding page keeps its own palette:
 * the query editor and the result table look exactly like Play, inside a site that does not.
 */
"""


def css_blocks(lines):
    """The one <style> in <head>: its first two rules are the light and dark variable sets."""
    start = end = None
    for i, line in enumerate(lines):
        if line.strip() == '<style>':
            start = i + 1
        elif start is not None and line.strip() == '</style>':
            end = i
            break
    return start, end


def extract_rule(lines, lo, hi, selector):
    for i in range(lo, hi):
        if lines[i].strip() == selector + ' {' or lines[i].strip() == selector:
            # Find the opening brace line, then the matching close at the same indent.
            j = i if lines[i].strip().endswith('{') else i + 1
            indent = len(lines[i]) - len(lines[i].lstrip())
            for k in range(j + 1, hi):
                if lines[k].strip() == '}' and (len(lines[k]) - len(lines[k].lstrip())) == indent:
                    return i, k
    return None


# The editor is not a component: Play builds it from a textarea with a highlighted div behind
# it, both in the light DOM, so its rules have to come across too. They are id-based there and
# this site has many editors on a page, so the ids are rewritten to classes on the way out. The
# typography of the two MUST stay identical or the backdrop drifts out of register with the
# text the user is typing, which is why these are copied rather than rewritten by hand.
EDITOR_SELECTORS = ['#query_div', '#query', '#query.has-backdrop', '#query-backdrop',
                    '#query-backdrop::highlight(query-selection)',
                    'input, textarea', 'input:focus, textarea:focus', '.monospace']
# A couple of Play's rules live inside a component's shadow DOM but are needed in the light DOM
# too, because this site renders the same markup outside the component - `.num-sep` is the empty
# element `digitGroupsHTML` puts between digit groups, which the dataset lists use for their row
# counts. Searched across the whole file rather than the head stylesheet.
SHADOW_RULES = ['.num-sep']

EDITOR_REWRITE = [
    ('#query-backdrop', '.play-backdrop'),
    ('#query_div', '.play-editor'),
    ('#query.has-backdrop', '.play-input.has-backdrop'),
    ('#query', '.play-input'),
    ('input, textarea', '.play-input'),
    ('input:focus, textarea:focus', '.play-input:focus'),
    ('.monospace', '.play .monospace, .play-input, .play-backdrop'),
    ('#query-backdrop::highlight(query-selection)', '.play-backdrop::highlight(query-selection)'),
]

# Play writes `selector` and `{` on separate lines; the body starts after the brace. Dedent by
# the rule's own indentation, which differs between the head stylesheet and the rules that live
# inside a component's shadow-DOM template.
def rule_body(lines, a, b):
    start = a + 1
    if lines[start].strip() == '{':
        start += 1
    pad = len(lines[a]) - len(lines[a].lstrip())
    return '\n'.join(l[pad:] if l[:pad].strip() == '' else l.lstrip() for l in lines[start:b])


def write_css(lines, version):
    lo, hi = css_blocks(lines)
    out = [CSS_PREFIX % {'version': version}]

    # `.play-dark` carries the dark variable set unconditionally: the static code snippets on the
    # dataset page are dark in both page themes, and taking Play's dark palette for them keeps the
    # SQL in a snippet the same colours as the SQL in the editor next to it.
    for selector, scope in ((':root', '.play'),
                            ('[data-theme="dark"]', 'html[data-theme="dark"] .play,\n.play-dark')):
        span = extract_rule(lines, lo, hi, selector)
        if not span:
            sys.exit('extract-play: could not find the ' + selector + ' variable block')
        a, b = span
        out.append('\n%s\n{\n%s\n}\n' % (scope, rule_body(lines, a, b)))

    # Everything in Play's stylesheet that paints a syntax token, verbatim. These match the
    # classes `highlightTokensHTML` emits, so the editor is coloured by Play's own rules.
    syntax = []
    i = lo
    while i < hi:
        stripped = lines[i].strip()
        if re.match(r'^\.q-[\w-]+[\s,{]|^\.q-syntax\b', stripped) or stripped.startswith('.num-sep'):
            j = i
            while j < hi and '}' not in lines[j]:
                j += 1
            syntax.append('\n'.join(l[8:] if l.startswith('        ') else l
                                    for l in lines[i:j + 1]))
            i = j + 1
            continue
        i += 1
    if syntax:
        out.append('\n/* Token classes, as Play paints them. */\n' + '\n'.join(syntax) + '\n')

    shadow = []
    for selector in SHADOW_RULES:
        span = extract_rule(lines, 0, len(lines), selector)
        if not span:
            print('extract-play: shadow rule not found, skipping: ' + selector, file=sys.stderr)
            continue
        a, b = span
        shadow.append('%s\n{\n%s\n}' % (selector, rule_body(lines, a, b)))
    if shadow:
        out.append("\n/* Lifted out of a component's shadow DOM, because this site renders the same\n"
                   '   markup in the light DOM as well. */\n' + '\n\n'.join(shadow) + '\n')

    # The editor's own rules, with Play's ids rewritten to this site's classes.
    # In SOURCE order, not in the order they are listed: rewriting `#query` to `.play-input`
    # drops an id's worth of specificity, so `#query.has-backdrop` no longer outranks
    # `input:focus` and only the cascade decides between them. Emitting them out of order made a
    # focused editor paint its own text opaque over the highlighted backdrop.
    found = []
    for selector in EDITOR_SELECTORS:
        span = extract_rule(lines, lo, hi, selector)
        if not span:
            print('extract-play: editor rule not found, skipping: ' + selector, file=sys.stderr)
            continue
        found.append((span, selector))
    editor = []
    for (a, b), selector in sorted(found):
        out_selector = dict(EDITOR_REWRITE).get(selector, selector)
        editor.append('%s\n{\n%s\n}' % (out_selector, rule_body(lines, a, b)))
    if editor:
        out.append('\n/* The editor, with Play\'s ids rewritten to classes so a page can hold\n'
                   '   more than one. The typography of .play-input and .play-backdrop must stay\n'
                   '   identical or the highlighted layer drifts out of register with the text. */\n'
                   + '\n\n'.join(editor) + '\n')

    with open(OUT_CSS, 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(out))
    print('extract-play: %s' % os.path.relpath(OUT_CSS, HERE))


if __name__ == '__main__':
    main()
