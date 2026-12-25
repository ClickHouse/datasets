/* The site's own front end. No dependencies and no backend: every request goes straight to the
   ClickHouse server that served the page.

   Everything to do with *running a query and showing its result* is not here - it is Play's, in
   play.js, extracted from the server's own /play. This file is the chrome around it: the dataset
   list, the markdown, the download menus, the theme, and the glue that drives Play's
   <query-result> from a fetch. See site/README.md for why it is reused rather than reimplemented. */
'use strict';

const CH = location.origin;          // the server that served this page
const DB = 'datasets';

/* The user the visitor's queries run as, filled in by site/install-handlers.sh (SITE_QUERY_USER).
   Empty means none is named, and the server's own default for an anonymous request applies. */
const USER = '__QUERY_USER__';
const AS_USER = USER ? { user: USER } : {};

/* `/static/<content-hash>` - read off this script's own URL rather than templated in, so there
   is one place the version is decided (the page handler) and nothing to keep in step. README
   images are served from under it. */
const ASSETS = (document.currentScript && document.currentScript.src || '')
  .replace(/\/[^/]*$/, '') || '/static';

/* ---------- small helpers ---------- */
const esc = s => String(s === null || s === undefined ? '' : s)
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const $ = (s, r) => (r || document).querySelector(s);
const $$ = (s, r) => Array.from((r || document).querySelectorAll(s));

/* A row count, in full and grouped, as HTML.

   The groups are separated by an empty element rather than by a thin space, which is how the
   ClickHouse Web UI does it: the text of the cell stays a single run of digits, so selecting the
   number or copying the cell yields the digits alone - a real separator character would come
   along with them. `Play.digitGroupsHTML` is Play's own function, and `.num-sep` is its own rule.

   Grouped from five digits up, the same threshold the result table uses: below that the gaps
   cost more than they help. Row counts arrive as decimal strings (they can exceed 2^53), so the
   value is never put through Number. */
function rows(n) {
  const digits = String(n === null || n === undefined ? '' : n).replace(/[^0-9]/g, '');
  if (!digits) return '0';
  const bare = digits.replace(/^0+(?=\d)/, '');
  return bare.length >= 5 ? Play.digitGroupsHTML(bare) : bare;
}
/* The background bar behind a figure, as an inline style.

   The same value is drawn at several scales, each zoomed ten times further than the last, in
   progressively fainter shades - the scheme the ClickBench summary table uses, ported from its
   own `barGradient`. On a single linear scale almost every bar in the dataset list would be an
   invisible sliver: the collection spans 8.6 orders of magnitude, from 3,868 rows to 1.7
   trillion. With the ladder, the strongest shade is the true length and each fainter one is the
   next ten-fold zoom, so a small value still shows something and the number of shades in a bar
   tells you its order of magnitude at a glance.

   HOW MANY RUNGS IS DECIDED BY THE COLUMN, not fixed (see `barScales`). A rung on which every
   row has already reached 100% is the same bar for everybody and says nothing - on a dataset
   whose tables are all within a factor of five, five of the six rungs were that, and the column
   read as a row of solid blocks. Those rungs are dropped, and a shortened ladder starts from the
   middle of the ramp rather than its strongest shade, so that a two-rung bar is not mistaken for
   a six-rung one cut short.

   The colours are mixed between two theme-owned endpoints, so the theme still decides them and
   the ladder can be any length. Percentages go through toFixed, because a value far below its
   maximum stringifies in exponential notation ("2.27e-7%"), which is not valid CSS - and one
   invalid stop voids the whole declaration, leaving exactly the smallest bars missing. */
const BAR_SCALES = 6;

/* How many rungs are worth drawing for a column: enough ten-fold zooms for the smallest value
   in it to reach the full width, and no more. */
function barScales(values, max) {
  const nonZero = values.map(Number).filter(v => v > 0);
  if (!nonZero.length || !(max > 0)) return 1;
  const smallest = Math.min.apply(null, nonZero);
  return Math.max(1, Math.min(BAR_SCALES, Math.ceil(Math.log10(max / smallest))));
}

/* The ramp, as a percentage of --bar-from mixed into --bar-to: one fixed set of shades, evenly
   spaced between these two. A shortened ladder takes the faint END of it rather than a band of
   its own, so the shades mean the same thing in every column and the strong ones appear only
   where there are enough rungs to reach them - one rung is the mildest shade, two are the two
   mildest, and so on. */
const BAR_STRONGEST = 100, BAR_FAINTEST = 15;
const BAR_STEP = (BAR_STRONGEST - BAR_FAINTEST) / (BAR_SCALES - 1);

function bar(value, max, scales) {
  const n = Math.max(1, Math.min(BAR_SCALES, scales || BAR_SCALES));
  const pct = max > 0 ? 100 * Number(value || 0) / max : 0;
  const stop = zoom => Math.min(100, pct * zoom).toFixed(4) + '%';
  const parts = [];
  for (let i = 0; i < n; ++i) {
    /* Counted from the faint end, so the last rung is always the mildest shade. */
    const mix = Math.round(BAR_FAINTEST + BAR_STEP * (n - 1 - i));
    const shade = 'color-mix(in srgb, var(--bar-from) ' + mix + '%, var(--bar-to))';
    /* Rung i spans the previous rung's end to its own: 0 -> x1 -> x10 -> x100 -> ... */
    parts.push(shade + ' ' + (i === 0 ? '0%' : stop(Math.pow(10, i - 1))),
               shade + ' ' + stop(Math.pow(10, i)));
  }
  parts.push('transparent ' + stop(Math.pow(10, n - 1)), 'transparent 100%');
  return ' style="background-image:linear-gradient(to right,' + parts.join(',') + ')"';
}

function bytes(n) {
  n = Number(n);
  if (!isFinite(n) || n === 0) return '0 B';
  const u = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
  let i = 0; while (n >= 1024 && i < u.length - 1) { n /= 1024; ++i; }
  return (n < 10 && i ? n.toFixed(2) : n < 100 && i ? n.toFixed(1) : Math.round(n)) + ' ' + u[i];
}

/* When rows last arrived, from seconds since the epoch (site_tables.last_update; 0 is unknown).

   Said relative to now, because the question is "is this current" and "3 h ago" answers it where
   a timestamp makes the reader do the subtraction - and in their own time zone, which a server
   formatting the string could not know. Past two months the age stops being the interesting part
   and the date is shown instead. The exact time, in UTC, is on hover. */
function updated(ts) {
  ts = Number(ts || 0);
  if (!ts) return '';
  const d = new Date(ts * 1000);
  const exact = d.toISOString().slice(0, 16).replace('T', ' ') + ' UTC';
  const s = Math.max(0, (Date.now() - d.getTime()) / 1000);
  const text =
    s < 120 ? 'just now'
    : s < 3600 ? Math.floor(s / 60) + ' min ago'
    : s < 48 * 3600 ? Math.floor(s / 3600) + ' h ago'
    : s < 60 * 86400 ? Math.floor(s / 86400) + ' days ago'
    : d.toISOString().slice(0, 10);
  return '<span class="updated" title="last updated ' + exact + '">' + text + '</span>';
}

/* ---------- running a query ----------

   Play's result element is a streaming sink: `clear()`, then one `update()` per line of a
   `JSONStringsEachRowWithProgress` response, then the finalize sequence below. The request and
   the finalize order are copied from Play's own `postImpl`, because the element's state machine
   assumes them - totals before colouring, pagination before the passes that measure widths.

   Each runnable card owns one Runner, and the Runner owns a "cell": the small object Play's
   components mutate when the user sorts, filters or pages a result. Those actions do NOT reshape
   the rows in the browser - they re-run the query with `order` / `filter` / `limit` + `page`
   query-construction settings, which the server applies by wrapping the query as a derived table.
   So sorting a result of a billion rows sorts a billion rows. `Play.host.run` below is the hook
   the components call to ask for that re-run. */

const FORMAT = 'JSONStringsEachRowWithProgress';

/* Pretty draws its frame out of box-drawing characters, and the verticals only join if the lines
   nearly touch: at the inherited line-height each row leaves a gap and the frame comes apart
   into dashes. The raw output is a <pre>, so tightening it costs nothing else.

   Added to the component's own shadow root rather than to the extracted stylesheet, because that
   file is regenerated from Play and would lose the edit; and scoped to the raw output, so the
   table above it keeps its own spacing. */
const RESULT_SHADOW_CSS = '#data-unparsed { line-height: 1.2; }';

/* Output formats whose body is not text. Painting one as characters gives mojibake, and often
   megabytes of it, so the browser is handed the bytes as a download instead. The extension is
   what the file-like endpoint uses for the same format, so a result saved from here and a table
   downloaded from the list arrive with matching names. */
const BINARY_FORMATS = {
  native: 'native', parquet: 'parquet', arrow: 'arrow', arrowstream: 'arrow', orc: 'orc',
  avro: 'avro', rowbinary: 'bin', rowbinarywithnames: 'bin', rowbinarywithnamesandtypes: 'bin',
  capnproto: 'capnp', protobuf: 'pb', protobufsingle: 'pb', protobuflist: 'pb',
  msgpack: 'msgpack', bsoneachrow: 'bson',
};

/* A format not on the list is still binary if its first bytes say so: a NUL cannot occur in the
   UTF-8 text formats, so one in the first kilobyte settles it without decoding the whole body. */
function binaryExtension(format, bytes) {
  const known = BINARY_FORMATS[String(format).toLowerCase()];
  if (known) return known;
  const head = bytes.subarray(0, 1024);
  for (let i = 0; i < head.length; ++i) if (head[i] === 0) return String(format).toLowerCase();
  return null;
}

/* Hand a response body to the browser as a file. */
function downloadBody(buffer, filename) {
  const url = URL.createObjectURL(new Blob([buffer], { type: 'application/octet-stream' }));
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  /* Long enough for the download to have started; the blob is held in memory until then. */
  setTimeout(() => URL.revokeObjectURL(url), 30000);
}

/* ---------- popup menus ----------
   A small panel under the button that opened it, right-aligned to it, appended to <body> so no
   card clips it. One at a time: opening one closes any other. It goes away on a click outside it
   or on Escape. Returns the panel, already in the document. */
function openMenu(btn, html) {
  $$('.menu').forEach(m => m.remove());
  const m = document.createElement('div');
  m.className = 'menu';
  m.innerHTML = html;
  document.body.appendChild(m);
  const r = btn.getBoundingClientRect();
  m.style.top = (window.scrollY + r.bottom + 4) + 'px';
  m.style.left = Math.max(8, window.scrollX + r.right - m.offsetWidth) + 'px';
  const close = () => {
    m.remove();
    document.removeEventListener('click', outside);
    document.removeEventListener('keydown', key);
  };
  const outside = ev => { if (!m.contains(ev.target)) close(); };
  const key = ev => { if (ev.key === 'Escape') { close(); btn.focus(); } };
  /* Deferred, or the click that opened the menu would reach this listener and close it again. */
  setTimeout(() => {
    document.addEventListener('click', outside);
    document.addEventListener('keydown', key);
  }, 0);
  m.close = close;
  return m;
}

/* ---------- downloading a result ----------
   What Play's download button does, for the result of a card: choose a format, and the query
   that produced the result is sent again with `default_format` set to it and a
   Content-Disposition naming the file, so the browser saves the answer instead of rendering it.
   The format list, its default (JSON lines) and the extensions are Play's own.

   The download is the WHOLE result, with the sort and the column filters the reader applied to
   it, but without the page. Play sends the page too, but Play only pages when the reader asks
   it to; this site pages every result by default (`ROWS_PER_PAGE`) so the browser is not handed
   a billion rows to draw. Downloading the 25 rows on screen is not what anyone pressing download
   wants, and the same query in Play would have downloaded all of it. */
const RESULT_FORMATS = [
  ['CSV', 'CSV'], ['CSVWithNames', 'CSVWithNames'], ['TSV', 'TSV'], ['JSON', 'JSON'],
  ['NDJSON', 'JSONLines'], ['Parquet', 'Parquet'], ['Markdown', 'Markdown'],
];
const RESULT_DEFAULT_FORMAT = 'NDJSON';
const RESULT_EXTENSIONS = { CSVWithNames: 'csv', NDJSON: 'jsonl', JSONEachRow: 'jsonl', Markdown: 'md' };

/* The file extension for a format. A format typed in under "Other" lands here as written, and
   the extension goes inside a quoted header value inside a quoted map literal, so anything but
   letters, digits and underscores is dropped rather than escaped. */
function resultExtension(format) {
  const ext = RESULT_EXTENSIONS[format] || BINARY_FORMATS[format.toLowerCase()] || format.toLowerCase();
  return ext.replace(/[^a-z0-9_]/g, '') || 'out';
}

/* The form is submitted into a hidden frame rather than into the page, which is the one place
   this differs from Play. A successful download never loads anything into the frame - the
   browser hands an attachment to its download manager, and no `load` fires - but a query that
   fails before its first byte answers with the error and no Content-Disposition, and submitted
   into the page that would replace the dataset page with a bare error message.

   So a `load` in the frame IS the failure. Its text usually cannot be read from there: the
   server labels the error with the content type of the format asked for (application/x-ndjson,
   text/csv...), which the browser will not render, and the frame gets the browser's own error
   page, which is cross-origin. The request is therefore made once more with fetch to read what
   the server said. That second answer is an error too, small and immediate; if it is not - the
   failure was transient - it is dropped the moment its status arrives, so a result is never
   pulled into memory. A failure in the middle of a long result arrives inside the file, as it
   does in Play: the status line has been sent by then. */
let downloadFrame = null;

/* The limits and quotas a server puts on one visitor, by the name ClickHouse ends its error
   message with, and what to say about each. A query that runs into one is not wrong: it is too
   heavy for this server, and would run on the reader's own. */
const LIMIT_ERRORS = {
  TOO_MANY_ROWS: 'it reads more rows than this server allows one query to',
  TOO_MANY_BYTES: 'it reads more data than this server allows one query to',
  TOO_MANY_ROWS_OR_BYTES: 'its result is larger than this server allows',
  TIMEOUT_EXCEEDED: 'it takes longer than this server allows',
  TOO_SLOW: 'it would take longer than this server allows',
  MEMORY_LIMIT_EXCEEDED: 'it needs more memory than this server allows',
  QUOTA_EXCEEDED: 'you have used up what this server allows one visitor for now',
  TOO_MANY_SIMULTANEOUS_QUERIES: 'this server is running too many queries at the moment',
};

/* Why the query hit a limit, or null for any other error. The last name in parentheses that is
   an error's: a message may quote others before it. */
function limitReason(message) {
  const names = String(message).match(/\([A-Z][A-Z_]+\)/g) || [];
  for (let i = names.length - 1; i >= 0; --i) {
    const name = names[i].slice(1, -1);
    if (Object.prototype.hasOwnProperty.call(LIMIT_ERRORS, name)) return LIMIT_ERRORS[name];
  }
  return null;
}

/* Marks an error of the request itself: no connection, or one that broke while the answer was
   arriving. It is a TypeError like any mistake in this code, and its text is up to the browser
   ("network error", "Failed to fetch", "Load failed"), so it is told apart by where it came from. */
async function fromServer(promise) {
  try { return await promise; }
  catch (e) {
    if (e.name !== 'AbortError') e.connectionLost = true;
    throw e;
  }
}

/* The page may set `DS.onLimit(reason, sql)` to offer something better than the error, which is
   the server's message or a lost connection from `fromServer`. */
function offerOnLimit(error, sql) {
  const reason = error.connectionLost ? 'the connection to the server was lost' : limitReason(error);
  if (reason === null || !window.DS.onLimit) return false;
  window.DS.onLimit(reason, sql);
  return true;
}

async function reportDownloadFailure(action, query) {
  const ctl = new AbortController();
  const body = new FormData();
  body.append('query', query);
  let error;
  try {
    const r = await fromServer(fetch(action, { method: 'POST', body, signal: ctl.signal }));
    if (r.ok) { ctl.abort(); error = 'The server did not send the file. Try the download again.'; }
    else error = (await fromServer(r.text())).trim();
  } catch (e) {
    error = e;
  }
  if (!offerOnLimit(error, query)) alert('The download failed:\n\n' + error);
}

async function downloadResult(runner, format) {
  const sql = runner.sql;
  if (!sql) return;

  /* Play refuses a query that sets its own framing: the server would stream framing packets in
     place of the chosen format and the file would be saved under the wrong extension. */
  let framing = null;
  try { framing = await Play.detectFramingSetting(sql); } catch (e) { /* lexer unavailable */ }
  if (framing && (framing.user_framing || framing.user_sets_session_framing)) {
    alert('This query chooses its own framing_output_format, which overrides the download ' +
          'format, so the file would contain framing packets instead of ' + format + '. Remove ' +
          'the framing_output_format setting from the query to download the result as ' + format + '.');
    return;
  }
  /* A trailing FORMAT clause would win over `default_format`, so it is cut out - found with the
     lexer, so a 'FORMAT TSV' inside a string is left alone. */
  let clause = null;
  try { clause = await Play.detectExplicitFormatClause(sql); } catch (e) { /* see above */ }
  const query = clause ? sql.slice(0, clause.start) + sql.slice(clause.end) : sql;

  const ext = resultExtension(format);
  const params = new URLSearchParams({
    ...AS_USER,
    database: DB,
    enable_http_compression: '1',
    /* Read from the query cache - the run that put the result on screen usually left it there -
       but do not write a whole result into it. */
    use_query_cache: '1', enable_reads_from_query_cache: '1', enable_writes_to_query_cache: '0',
    query_cache_nondeterministic_function_handling: 'save',
    framing_output_format: 'None',
    default_format: format,
    http_response_headers: "{'Content-Disposition':'attachment; filename=\"result." + ext + "\"'}",
  });
  const shape = Play.shapeUrlParams({
    sortColumns: runner.cell.sortColumns, filters: runner.cell.filters,
    pagination: { page: 0, size: 0 },
  });

  if (!downloadFrame) {
    downloadFrame = document.createElement('iframe');
    downloadFrame.name = 'ds-download';
    downloadFrame.hidden = true;
    document.body.appendChild(downloadFrame);
  }
  const action = CH + '/?' + params + shape;
  downloadFrame.onload = () => {
    /* The frame's own empty document, loaded when it was created, is not a failure. */
    let doc = null;
    try { doc = downloadFrame.contentDocument; } catch (e) { /* cross-origin: an error page */ }
    if (doc && doc.URL === 'about:blank') return;
    reportDownloadFailure(action, query);
  };

  const form = document.createElement('form');
  form.method = 'POST';
  form.action = action;
  form.enctype = 'multipart/form-data';
  form.target = downloadFrame.name;
  form.hidden = true;
  const input = document.createElement('input');
  input.type = 'hidden';
  input.name = 'query';
  input.value = query;
  form.appendChild(input);
  document.body.appendChild(form);
  form.submit();
  form.remove();
}

/* The format picker: Play's select, with "Other..." opening a field for any format name. */
function showResultDownload(btn, runner) {
  const m = openMenu(btn,
    '<div class="lbl">Download result</div>' +
    '<div class="dlform">' +
      '<label>Format <select class="fmt">' +
        RESULT_FORMATS.map(f => '<option value="' + f[0] + '"' +
          (f[0] === RESULT_DEFAULT_FORMAT ? ' selected' : '') + '>' + f[1] + '</option>').join('') +
        '<option value="other">Other…</option></select></label>' +
      '<input class="other" type="text" hidden placeholder="Format name, e.g. Arrow, Avro">' +
      '<button type="button" class="go">Download</button>' +
    '</div>');
  const select = $('.fmt', m), other = $('.other', m);
  select.focus();
  select.addEventListener('change', () => {
    other.hidden = select.value !== 'other';
    if (!other.hidden) other.focus();
  });
  const go = () => {
    const format = select.value === 'other' ? other.value.trim() : select.value;
    if (!format) { other.focus(); return; }
    m.close();
    downloadResult(runner, format);
  };
  $('.go', m).addEventListener('click', go);
  other.addEventListener('keydown', e => { if (e.key === 'Enter') go(); });
}

function styleResultShadow(el) {
  try {
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(RESULT_SHADOW_CSS);
    el.shadowRoot.adoptedStyleSheets = el.shadowRoot.adoptedStyleSheets.concat(sheet);
  } catch (e) {
    /* An engine without constructable stylesheets: append a <style> instead. */
    const style = document.createElement('style');
    style.textContent = RESULT_SHADOW_CSS;
    el.shadowRoot.appendChild(style);
  }
}

/* Rows shown at once, and so the size of a page. Play defaults to 1000, which suits a tool you
   drive all day on one big result; on a page of worked examples it is a wall of rows you have
   to scroll past to reach the next one. The rest is not lost - anything longer is paged, and
   the pages are cut by the server (see `shapeUrlParams`), so this is fewer rows at a time
   rather than less data.

   Applied as the cell's pagination, NOT as the element's `_max_rows`. Both bound the first
   page, and `_max_rows` looks like the simpler of the two, but it is also the ceiling Play
   clamps "Per page" against - `_pageSize()` is `min(_max_rows, ...)` and `_setPageSize` caps
   what is typed at it. Pinning it to 25 left the control inert: every number above 25 snapped
   silently back. Play's own 1,000 is the real limit of what the element can render at once,
   and that is what the control should offer. */
const ROWS_PER_PAGE = 25;

/* The identity a result shape belongs to: the text of the query whose rows it describes, up to
   the whitespace around it and a trailing delimiter, so that re-indenting a query or adding the
   `;` that a copy from a terminal brings along is not a different query.

   This is Play's own `shapeQueryKey`, which lives in play.js but is not one of the names it
   exports, and is a line rather than a reason to widen that interface. */
function shapeKey(sql) {
  return String(sql === undefined || sql === null ? '' : sql).trim().replace(/;+\s*$/, '').trim();
}

class Runner {
  /* `host` is the empty div inside a card where the result belongs. */
  constructor(host) {
    host.classList.add('play');
    host.innerHTML = '<query-progress></query-progress><query-result tabindex="0"></query-result>';
    this.progress = $('query-progress', host);
    this.result = $('query-result', host);
    styleResultShadow(this.result);
    this.cell = Play.newCell(this.result, this.progress);
    this.cell.tab.cancel = () => this.cancel();
    /* The page size in force, which survives what `resetPagination` clears. A sort or a filter
       zeroes the cell's pagination - the rows and their order are different, so the page the
       reader was on no longer denotes the same slice - and the default is re-applied on the
       next run. Without remembering it here, that default would be 25 again and a reader who
       had asked for 200 would be put back to 25 by their next click on a column. */
    this.pageSize = ROWS_PER_PAGE;
    /* The query the shape now in the cell - the page, the sort, the filters - was made on, as
       `shapeKey` spells it. Null until the first run; see `bindShape`. */
    this.shapedFor = null;
    this.sql = '';
    this.ctl = null;
    /* The id the server knows the in-flight query by, so that stopping can name it. Null
       between runs, which is also what "nothing to stop" is tested by. */
    this.queryId = null;
    /* The buttons that start this card's query, and so also the buttons that stop it. Held by
       the runner rather than by the caller because a run can begin without a click: sorting,
       filtering or paging a result re-runs the query through `Play.host.run`, and the button
       has to say `stop` for those too - it already acts as stop, and a button that stops a
       query while reading `run` is worse than one that does nothing. */
    this.buttons = [];
    /* The card's `download`, if it has one: offered only while the result on screen is the
       complete answer of a query that succeeded, since what it downloads is that query again.
       Hidden for the length of a run - a sort or a page change included - and shown again by
       `ended(true)`. */
    this.downloadButton = null;
    /* The element reports server progress packets as an event rather than touching the progress
       line itself, so one result can be shown with or without one.

       BOTH calls are needed, as Play's own handleResultProgress makes them. updateProgress sets
       the --progress stop that the bar's gradient is drawn from; updateText sets the elapsed
       text, and that is what reveals the element carrying the gradient - `#progress` ships
       `display: none` and is shown from JS only once there is a line to put in it. With only
       the first call the bar was painted on a hidden element for the whole query, and appeared
       just as it ended, when the final updateText arrived. */
    this.result.addEventListener('query-progress', e => {
      this.progress.updateProgress(e.detail);
      this.progress.updateText(this.result.rowCount, +e.detail.elapsed_ns || 0,
                               this.result.hasMoreRows);
    });
  }

  /* The run buttons of the card this runner belongs to, and what they say. */
  useButtons(buttons) { this.buttons = [].concat(buttons || []).filter(Boolean); }
  setRunning(running) {
    if (running && this.downloadButton) this.downloadButton.hidden = true;
    for (const b of this.buttons) {
      b.textContent = running ? 'stop' : 'run';
      b.classList.toggle('stopping', running);
    }
  }

  /* Stop the query in flight, as Play's Stop does: drop the request, and then tell the server to
     drop the query.

     Dropping the request alone is NOT enough, whatever the obvious reading of "ClickHouse
     cancels a query whose client has gone away" suggests. The server learns that the socket is
     dead when it next writes to it, and a query that is still reading has nothing to write yet -
     which is exactly the sort of query someone presses stop on. Measured against this reader:
     a `SELECT count() FROM numbers(2e11) WHERE sipHash64(number) % 3 = 0` whose client was
     killed outright was still in `system.processes`, still accumulating elapsed time, eighteen
     seconds later, and went on until it had read all two hundred billion rows.

     So every run carries a `query_id` of its own and stopping kills that id by name. The id goes
     over as a query parameter rather than being pasted into the text, so nothing about its
     contents can change what the statement means. ASYNC because the button must answer at once:
     the server acknowledges the signal and the query unwinds on its own. The response is
     ignored - there is nowhere to show it, and the one failure it has is the happy one: a query
     that ended between the click and the kill leaves nothing to match, and the server answers
     `NOTHING_TO_KILL`. */
  cancel() {
    if (!this.ctl) return;
    this.ctl.abort();
    this.ctl = null;
    const id = this.queryId;
    this.queryId = null;
    this.ended(false);
    this.setRunning(false);
    if (id) {
      fetch(CH + '/?' + new URLSearchParams({ ...AS_USER, param_id: id }),
            { method: 'POST', body: 'KILL QUERY WHERE query_id = {id:String} ASYNC' })
        .catch(() => {});
    }
  }

  /* The error goes under the query whatever it is; one about a limit, or a lost connection, also
     brings up the page's instructions for running the query elsewhere. */
  showError(el, error) {
    el.renderError(String(error));
    offerOnLimit(error, this.sql);
  }

  /* Every path out of a run goes through here. The gradient means "this much of the query is
     done", so it belongs to a query that is still running: once one has ended - finished,
     failed or cancelled - it is cleared, and what remains is the check mark and the counters.
     `clearBar` is Play's own method for it. */
  ended(ok) {
    if (ok) this.progress.finish(); else this.progress.stop();
    this.progress.clearBar();
    if (this.downloadButton) this.downloadButton.hidden = !ok;
    const out = this.result.parentNode;
    if (out) out.style.minHeight = '';
  }

  /* Re-run whatever is on screen, with the cell's current shape applied. */
  rerun() { return this.run(this.sql); }

  /* Bind the cell's result shape to the query about to run, and drop it if it was made on
     another one.

     The shape - the selected page, the sort keys, the per-column filters - lives in the cell and
     deliberately outlives a run: that is what paging IS here, since `_goToPage` sets the page and
     re-runs the very same text to fetch it. But the result on this site sits under an editor, and
     the next run may be a different query, and then the shape describes rows that will not exist.
     Page 7 of the old answer is not page 7 of the new one; it is 150 rows into something else, or
     past the end of it, which comes back empty and looks like a query that found nothing. The
     sort and the filters are worse than meaningless: `ORDER BY `white_elo`` wrapped around a
     query that does not select white_elo is an error, not a no-op, and it is an error with no way
     out - a failed run renders no table, so the header arrows that would clear the sort are not
     on screen, and every later run of every later query carries the same ORDER BY until the page
     is reloaded.

     Play does exactly this in `resolveShapeForRun`: a shape is bound to one statement and dropped
     when another is run. Only the statement half of it is needed here - the other half is the run
     context (database, connection, query parameters), all three of which are fixed on this site.

     "Edited" is the text differing from the text that was last RUN, not a keystroke. A character
     typed and taken back has changed nothing, and more importantly the page belongs to the result
     that is on screen for as long as it is on screen: clearing it on the keystroke would renumber
     a visible page 7 as page 1 while rows 151-175 are still in the table and the pager under them
     still offers page 8 (the row numbers come from the same `_pagination` through
     `_rowNumberOffset`). Pressing run without touching the text keeps the page, which is what a
     re-run of the thing you are looking at should do.

     All three are emptied IN PLACE, as Play's `clearResultShape` does: the objects are shared by
     reference with the result element (see `Play.newCell`), and replacing one would leave the
     element sorting and paging an object that nothing reads any more.

     `pageSize` is not part of this. "Per page" is a reader's preference about how much to look at
     rather than a statement about a particular result, so it survives here exactly as it survives
     the `resetPagination` a sort does, and the next run re-applies it. */
  bindShape(sql) {
    const key = shapeKey(sql);
    if (key === this.shapedFor) return;
    this.shapedFor = key;
    this.cell.sortColumns.length = 0;
    for (const name of Object.keys(this.cell.filters)) delete this.cell.filters[name];
    Play.resetPagination(this.cell.pagination);
  }

  /* Whether the query names its own output format. Everything the page adds to a request is for
     the TABLE renderer and has to be withheld from a query that asked for something else:

       - `extremes=1` puts the minimum and maximum in the result, which the table shows as two
         extra rows and a TSV shows as two unexplained lines after the data;
       - the `limit` / `page` construction settings wrap the query as a derived table, which for
         `FORMAT PNG` means a 600x600 canvas receiving 25 pixels - a black square.

     Deciding it needs the SQL lexer, so it is async, and it falls back to "yes, explicit", the
     direction that adds nothing to a request it cannot reason about. The answer is the name of
     the format, or '' when the query names one that could not be read, or null. */
  async ownFormat() {
    try { const clause = await Play.detectExplicitFormatClause(this.sql); return clause ? clause.name : null; }
    catch (e) { return ''; }
  }

  url(plain, format) {
    /* `framing_output_format=None` is pinned rather than omitted, as Play does: a framing default
       set server-side would otherwise wrap the response and the line parser below would not
       recognise it. The query cache makes the second visitor's page load free; it cannot be
       combined with a result-row cap, so there is none - pagination keeps responses small. */
    const params = new URLSearchParams({
      ...AS_USER,
      /* The example queries in each dataset's README name their tables unqualified, the way
         someone would write them after attaching the collection, so the request carries the
         default database rather than the page rewriting the SQL. */
      database: DB,
      /* Named by us rather than by the server, which is what makes the query stoppable: see
         `cancel`. Fresh for every run, so no request can collide with another's id. */
      query_id: this.queryId,
      add_http_cors_header: '1',
      framing_output_format: 'None',
      default_format: FORMAT,
      use_query_cache: '1',
      query_cache_ttl: '300',
      /* Plenty of these examples call now(), rand() or generateUUIDv4, and by default the server
         refuses to cache such a result and raises QUERY_CACHE_USED_WITH_NONDETERMINISTIC_FUNCTIONS
         rather than answering. 'save' caches it anyway, which is what a page of examples wants:
         the entry expires in five minutes, and nothing here depends on now() being to the second. */
      query_cache_nondeterministic_function_handling: 'save',
    });
    if (!plain) {
      params.set('extremes', '1');
      return CH + '/?' + params + Play.shapeUrlParams(this.cell);
    }
    /* A query with its own format is read through FRAMING: the server wraps whatever it is
       producing in server-sent events, so progress packets arrive alongside the payload. Read
       plainly, a Pretty table or a PNG is an opaque body that reports nothing until it ends. */
    params.set('framing_output_format', 'EventStream');
    /* `FORMAT Chart` draws an SVG of a fixed size in pixels, 800 wide unless asked otherwise.
       Ask for the width of the result, as Play does, so that the text in the picture is drawn at
       the size of the page's text rather than scaled. A query that sets `chart_image_width` in
       its own SETTINGS overrides this. */
    if (format && Play.formatIs(format, 'Chart'))
      params.set('chart_image_width', Play.chartImageWidth(this.result));
    return CH + '/?' + params;
  }

  /* Read a framed (EventStream) response: the payload arrives as `data` events carrying base64,
     and the server's progress reports arrive beside them as `progress` events - which is the
     whole point, because a Pretty table or a PNG tells you nothing until it is finished.

     Returns the concatenated payload, or null if the query failed or was cancelled (both of
     which are reported here, since the caller only knows how to render a success). */
  async readFramed(response, el) {
    const reader = response.body.getReader();
    const decoder = new TextDecoder();
    const chunks = [];
    let buffer = '';
    let failure = null;

    const event = (name, data) => {
      if (name === 'data') {
        chunks.push(Play.base64ToBytes(data));
      } else if (name === 'progress') {
        /* Handed to the result element, as Play's `makeEventStreamHandler` does, rather than to the
           progress line directly: the element records `elapsedNs` and re-emits the packet as the
           `query-progress` event the constructor already listens to. Drawing the line from here
           left `elapsedNs` at 0, so the final "N sec." in `run` came out empty for every query
           with its own format. The server sends a last packet with the total even on a
           query-cache hit, so the time is always there to show. */
        try { el.update({ progress: JSON.parse(data) }); }
        catch (e) { /* a partial packet is not worth failing a render for */ }
      } else if (name === 'exception') {
        try { failure = JSON.parse(data).exception; } catch (e) { failure = data; }
      }
      /* `profile_events` and `log` are also offered; the resource meters and the log view are
         not wired up on this site, so they are let through. */
    };

    for (;;) {
      let done, value;
      /* The server may cut the connection after an exception. The exception is the better answer. */
      try { ({ done, value } = await fromServer(reader.read())); }
      catch (e) { if (failure === null) throw e; break; }
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      /* Events are separated by a blank line; a field is "name: value". */
      let sep;
      while ((sep = buffer.indexOf('\n\n')) >= 0) {
        const block = buffer.slice(0, sep);
        buffer = buffer.slice(sep + 2);
        let name = 'message', data = '';
        for (const line of block.split('\n')) {
          const colon = line.indexOf(':');
          if (colon < 0) continue;
          const field = line.slice(0, colon), rest = line.slice(colon + 1).replace(/^ /, '');
          if (field === 'event') name = rest;
          else if (field === 'data') data += rest;
        }
        if (name !== 'message' || data) event(name, data);
      }
    }

    if (failure !== null) {
      this.showError(el, failure);
      this.ended(false);
      return null;
    }
    const total = chunks.reduce((n, c) => n + c.length, 0);
    const out = new Uint8Array(total);
    let at = 0;
    for (const c of chunks) { out.set(c, at); at += c.length; }
    return out;
  }

  async run(sql) {
    if (sql !== undefined) this.sql = sql;
    /* A run supersedes the one before it, and superseding it means stopping it - on the server
       as well, or a reader who re-runs an expensive query while it is still going has left two
       of them going. Play ends a tab's previous run through the same `cancelTabRun`. */
    this.cancel();
    const el = this.result;
    const ctl = new AbortController();
    this.ctl = ctl;
    this.queryId = newQueryId();
    this.setRunning(true);

    /* Hold the space the last run took while this one is fetched. Clearing the table collapses
       the card, the page jumps up under the pointer, and it jumps back when the rows arrive -
       all for a re-run that usually returns a result the same size. Released in `ended()`, by
       which point the new rows are already laid out.

       The measurement is of the WHOLE container, not of the result alone: the progress line
       lives in here too and `progress.clear()` hides it at the start of a run (Play shows it
       again on the first packet), so holding only the table's height still let the page move by
       a line. Measured before anything is cleared. */
    const out = this.result.parentNode;
    const held = out ? out.getBoundingClientRect().height : 0;
    if (held > 0) out.style.minHeight = held + 'px';

    /* Ask the server for a page, not for everything. Without this a `SELECT *` over a couple of
       billion rows streams the whole table at the browser: the element stops BUILDING rows at
       its cap, but the bytes keep arriving. The `limit` and `page` construction settings make
       the server stop instead, and they are also what the pager then drives.

       Set per run rather than once, because `resetPagination` clears the page on every sort and
       filter - without this a sorted billion-row table would go back to streaming in full. Not
       set at all for a query that named its own format: there the rows ARE the output. */
    const own = await this.ownFormat();
    const plain = own !== null;
    /* A size already set is the reader's own choice - "Per page" sets it and re-runs - so it is
       taken as the new default rather than overwritten. Read BEFORE the shape is dropped below,
       so that an edited query changes WHICH rows are shown and not how many of them. */
    if (this.cell.pagination.size >= 1) { this.pageSize = this.cell.pagination.size; }

    /* A query that is not the one the rows on screen came from leaves their page, their sort and
       their filters behind, before any of it can be put into this request. See `bindShape`. */
    this.bindShape(this.sql);

    if (!plain && !(this.cell.pagination.size >= 1)) {
      this.cell.pagination.page = 1;
      this.cell.pagination.size = this.pageSize;
    }

    el.queryText = this.sql;
    el.clear();
    this.progress.clear();
    this.progress.start();

    try {
      const response = await fromServer(fetch(this.url(plain, own),
                                              { method: 'POST', body: this.sql, signal: ctl.signal }));

      /* A query that fails before producing output has a non-200 status. Its body is plain text,
         except for a query read through framing: the server keeps to the framing for the error
         too, so the body is an event stream with the message in an `exception` event, after a
         `profile_events` one. Shown as text, the reader got the whole stream instead of the
         message. `readFramed` takes the message out and renders it; a stream with no exception
         event in it falls back to whatever payload it did carry. */
      if (!response.ok) {
        if (/event-stream/i.test(response.headers.get('Content-Type') || '')) {
          const bytes = await this.readFramed(response, el);
          if (bytes === null) return;                     // rendered and ended there
          this.showError(el, new TextDecoder().decode(bytes).trim() || 'HTTP ' + response.status);
        } else {
          this.showError(el, await fromServer(response.text()));
        }
        this.ended(false);
        return;
      }

      /* A query may name its own output format - `FORMAT Pretty`, `FORMAT PNG` - and the server
         honours that over the `default_format` asked for. It says which it used in a header
         (CORS-exposed, so the browser can read it), which decides how to render the body: a
         picture as a picture, and anything else as the text it is. Both renderers are the
         result element's own; only the choice between them is here. */
      const format = response.headers.get('X-ClickHouse-Format') || FORMAT;
      if (!Play.formatIs(format, FORMAT)) {
        const bytes = await this.readFramed(response, el);
        if (bytes === null) return;                       // cancelled, or the query failed
        /* The content type of the output format, not its name: `FORMAT Chart` is an SVG, or a
           text with `chart_output = 'unicode'`, and the server says which. */
        const mime = Play.imageMimeOfResponse(format, response.headers.get('X-ClickHouse-Format-Content-Type'))
                     || Play.imageMimeFromBytes(bytes.subarray(0, 16));
        const ext = mime ? null : binaryExtension(format, bytes);
        if (mime) {
          /* The bytes, not a Blob: the element builds the SVG of `FORMAT Chart` out of elements of
             the page, which is what gives it the balloons and the legend that toggles series. */
          el.renderImage(bytes, mime);
        } else if (ext) {
          const name = 'result.' + ext;
          downloadBody(bytes, name);
          /* Something has to be said, or a Parquet query looks as though it did nothing. */
          el.updateRaw(format + ', ' + bytes.length.toLocaleString() + ' bytes \u2014 downloaded as ' + name);
        } else {
          el.updateRaw(new TextDecoder().decode(bytes));
        }
        this.progress.updateText(0, el.elapsedNs, false);
        this.ended(true);
        return;
      }

      /* A query can also fail *after* its body has started, by which time the status is already
         committed to 200; the failure then arrives as a terminal `{"exception": ...}` line. Keep
         the rows that did arrive and render the error underneath them, as Play does. */
      let exception = null;
      let full = false;
      /* The failure of a query that has been running for a while comes in another form: the server
         writes the message as text between two `__exception__` lines, with a tag (it is in the
         header) after the first and before the second, and then breaks the connection. These are
         the lines from the first one on. A row is never such a line, because it is JSON. */
      let trailer = null;
      const tag = response.headers.get('X-ClickHouse-Exception-Tag');
      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = '';
      const fragment = document.createDocumentFragment();
      let pending = 0;

      const flush = () => {
        if (!pending) return;
        /* Captured before `flushFragment` empties the fragment; the node references stay valid
           after the move, and the pinned-column layout needs them. */
        const streamed = fragment.querySelectorAll('tr');
        el.flushFragment(fragment);
        el._pinStreamedRows(streamed);
        pending = 0;
      };

      for (;;) {
        let done, value;
        /* The exception is a better answer than the connection that was broken after it. */
        try { ({ done, value } = await fromServer(reader.read())); }
        catch (e) { if (trailer === null) throw e; done = true; }
        if (done) break;
        buffer += decoder.decode(value, { stream: true });

        let nl;
        while ((nl = buffer.indexOf('\n')) >= 0) {
          const line = buffer.slice(0, nl);
          buffer = buffer.slice(nl + 1);
          if (!line.trim()) continue;
          if (trailer !== null || line.trim() === '__exception__') {
            (trailer = trailer || []).push(line.trim());
            continue;
          }
          let packet;
          try { packet = JSON.parse(line); } catch (e) { continue; }
          if (packet.exception) { exception = packet.exception; break; }
          /* `update` answers false once the element has all the rows it will show. Play stops
             reading there and drops the request; a statement the construction settings cannot
             shape (SHOW, DESCRIBE, a write) is unbounded otherwise. */
          if (el.update(packet, fragment) === false) { full = true; break; }
          ++pending;
        }
        /* Flush once per network chunk rather than once per row: rows appear as they stream, but
           the table is touched a few times a second instead of thousands. */
        flush();
        if (exception !== null || full) break;
      }
      flush();
      if (trailer !== null)
        exception = trailer.filter(l => l !== '__exception__' && !(tag && l.endsWith(tag))).join('\n')
                    || 'The query failed, and the reason did not arrive.';
      /* Nothing more will be read, so let the server stop producing it. */
      if (full) { try { await reader.cancel(); } catch (e) {} }

      if (exception !== null) {
        el.finalizeFailedTable(true);
        this.showError(el, exception);
        this.ended(false);
        return;
      }

      /* A first page that came back short is the whole result: there is no second page, and no
         first one to speak of either. Dropping the pagination before the pager is built is what
         keeps it off a two-row answer - the pager is drawn whenever a page is set, and this page
         sets one on every run. The next run re-applies the default, so the bound is not lost,
         and a page the reader navigated to is left alone. */
      if (this.cell.pagination.page === 1 && el.rowCount < this.cell.pagination.size) {
        Play.resetPagination(this.cell.pagination);
      }

      /* Play's finalize order, which the element's state machine depends on: totals first, so the
         totals row is coloured on the first paint, then pagination, then the measuring passes. */
      el.renderTotals();
      el.applyColumnColors();
      el.renderPagination();
      el.transposeIfNeeded();
      el.expandSingleValueIfNeeded();

      this.progress.updateText(el.rowCount, el.elapsedNs, el.hasMoreRows);
      this.ended(true);
    } catch (e) {
      if (e.name === 'AbortError') return;
      this.showError(el, e);
      this.ended(false);
    } finally {
      /* Only if this run is still the current one. A superseded run returns here after the run
         that superseded it has already started, and must not take that one's id, its button or
         its abort handle with it. */
      if (this.ctl === ctl) { this.ctl = null; this.queryId = null; this.setRunning(false); }
    }
  }
}

/* A name for one run, for the server to know it by and for `KILL QUERY` to find it again.

   `crypto.randomUUID` is the obvious source and is not always there: it is gated on a secure
   context, so a page served over plain http from anything but localhost does not have it, and
   this site is served over plain http. `getRandomValues` is not gated, and sixteen random bytes
   are the same thing in a different spelling. The last resort is for an engine with no `crypto`
   at all: the id only has to be unique among the handful of queries one browser has in flight. */
function newQueryId() {
  const c = typeof crypto !== 'undefined' ? crypto : null;
  if (c && c.randomUUID) return c.randomUUID();
  if (c && c.getRandomValues) {
    return Array.from(c.getRandomValues(new Uint8Array(16)),
                      b => b.toString(16).padStart(2, '0')).join('');
  }
  return 'site-' + Date.now().toString(16) + '-' + Math.random().toString(16).slice(2);
}

/* The components call `postOne()` (through `Play.host.run`) when a sort, filter or page change
   needs the server to re-shape the result. They hand the cell over on the way, through the
   `cancelTabRun` that always immediately precedes it, so the right card re-runs. */
Play.host.run = (cell) => { if (cell && cell.runner) cell.runner.rerun(); };

/* Attach a runner to a container, once. */
function runnerFor(host) {
  if (!host._runner) {
    host._runner = new Runner(host);
    host._runner.cell.runner = host._runner;
    host._runner.downloadButton = host._downloadButton || null;
  }
  return host._runner;
}

/* Run `sql`, showing the result inside `host`. While it is in flight the button becomes the way
   to stop it, rather than a disabled label: a query against a few hundred billion rows can take
   a while, and someone who mistyped one should not have to wait it out or reload the page. The
   same affordance Play gives its own Run button, which reads `Stop` for as long as a query is
   running, and the same mechanism behind it (`Runner.cancel`).

   The labelling is the runner's, not this function's, because a run can start without going
   through here - a sort, a filter or a page change re-runs the query from inside Play's result
   component - and the button has to follow those too. */
async function runInto(sql, host, buttons) {
  const runner = runnerFor(host);
  /* A card has more than one way to start the same query - the one in its header and the one in
     the corner of the editor - and they have to say the same thing while it is in flight. */
  runner.useButtons(buttons);
  return runner.run(sql);
}

/* ---------- the editor ----------

   Play's editor is a textarea with a highlighted copy of its text behind it: the textarea's own
   glyphs are made transparent, so what the reader sees is the backdrop, in colour, while the
   caret, selection, wrapping and scrolling stay the browser's. Reproducing that layering is the
   only way to get the real lexer's highlighting in something that is still editable.

   Highlighting is async - the WASM lexer instantiates once, on first use - so a render that
   lands after a newer keystroke is dropped rather than painted over newer text. */
function makeEditor(host, sql) {
  host.classList.add('play', 'play-editor');
  host.innerHTML = '<div class="play-backdrop q-syntax"></div>' +
                   '<textarea class="play-input monospace" spellcheck="false" autocorrect="off" ' +
                   'autocapitalize="off" autocomplete="off" data-gramm="false"></textarea>';
  const backdrop = $('.play-backdrop', host);
  const input = $('.play-input', host);
  input.value = sql;

  let generation = 0;
  async function render() {
    const mine = ++generation;
    const text = input.value;
    const html = await Play.highlight(text, input.selectionStart,
                                      document.activeElement === input);
    if (mine !== generation) return;           // a newer keystroke won
    if (!text) {
      backdrop.style.display = 'none';
      input.classList.remove('has-backdrop');
      return;
    }
    backdrop.innerHTML = html;
    backdrop.style.display = 'block';
    input.classList.add('has-backdrop');
    /* Reserve the width of the textarea's own scrollbar on the backdrop, as Play does: without
       it the two have different usable widths and wrap at different columns, so a long line
       diverges from its highlighting. clientWidth excludes the scrollbar and the borders, and
       offsetWidth includes the borders - hence the 2. */
    const scrollbar = input.offsetWidth - input.clientWidth - 2;
    backdrop.style.paddingRight = scrollbar > 0 ? 'calc(16px + ' + scrollbar + 'px)' : '';
    /* The two layers must scroll together or the colours slide off the text. */
    backdrop.scrollTop = input.scrollTop;
    backdrop.scrollLeft = input.scrollLeft;
  }

  /* The cursor position moves the bracket match and the identifier underline, so the events that
     only move it re-render too, not just the ones that change the text. */
  ['input', 'click', 'keyup', 'select', 'focus', 'blur'].forEach(ev =>
    input.addEventListener(ev, render));
  input.addEventListener('scroll', () => {
    backdrop.scrollTop = input.scrollTop;
    backdrop.scrollLeft = input.scrollLeft;
  });

  /* Fit the box to the query, so a three-line example is not framed by empty space.

     Measured from the content rather than computed from a line count: the height depends on the
     line height, the padding and the border as well, and the arithmetic that guessed at those
     started clipping the last line the moment the padding changed. `rows` is set first so the
     box is about right before any of this runs, and is what remains if the measurement cannot
     be taken (no layout yet). Re-measured on every edit, so the editor grows as it is typed in. */
  const MAX_LINES = 24;
  const MIN_LINES = 2;
  input.rows = Math.min(MAX_LINES, Math.max(3, sql.split('\n').length));

  /* Set by the drag handle below. Once a reader has chosen a height, that height is theirs:
     fit() stops touching it, or the next keystroke would snap the box back and the drag would
     look broken. Double-clicking the handle hands it back. */
  let manual = false;

  function fit() {
    if (manual) return;
    const cs = getComputedStyle(input);
    /* `line-height` comes back in pixels from a browser that has laid the element out, but as
       `normal` or as a bare multiplier otherwise - and parseFloat('1.45') is 1.45, which would
       put the 24-line cap at 61px and collapse every editor to a sliver. Anything too small to
       be a pixel height is treated as the multiplier it is. */
    const fontSize = parseFloat(cs.fontSize) || 14;
    let lh = parseFloat(cs.lineHeight);
    if (!(lh > 4)) lh = fontSize * (lh > 0 ? lh : 1.2);
    /* box-sizing is border-box throughout, so `height` has to cover the padding AND the
       borders - but scrollHeight covers the padding only. Leaving the borders out left every
       editor two pixels short of its own text, which is enough to raise a scrollbar; and a
       scrollbar inside a textarea swallows the page's scroll whenever the pointer is over it. */
    const border = (parseFloat(cs.borderTopWidth) || 0) + (parseFloat(cs.borderBottomWidth) || 0);
    const pad = (parseFloat(cs.paddingTop) || 0) + (parseFloat(cs.paddingBottom) || 0);
    input.style.height = 'auto';
    const needed = input.scrollHeight;
    if (!needed) return;
    /* The cap is MAX_LINES of text, so it carries the padding and borders as well. */
    const max = Math.round(lh * MAX_LINES + pad + border);
    let h = Math.min(needed + border, max);
    input.style.height = h + 'px';
    /* `scrollHeight` is an integer and the laid-out text is not: eight lines at a line-height
       of 20.3px is 162.4, reported as 162. Measuring what is still overflowing catches the
       cases where the rounding is big enough to show up in `scrollHeight` itself -
       `clientHeight` excludes the borders and `scrollHeight` includes the padding, so the
       difference between them is the shortfall - but it cannot catch the last fraction,
       because both numbers have already been rounded to the same integer. The box is then a
       fraction of a pixel short of its own text, which is enough to raise a scrollbar; and a
       scrollbar inside a textarea swallows the page's scroll whenever the pointer is over it.
       So: round up by one pixel as well. That was resisted as a blind fudge and it is not one -
       it is the ceiling of a height that was floored twice on the way here, and a box one pixel
       taller than its text is invisible where a scrollbar is not. */
    if (h < max) {
      const short = input.scrollHeight - input.clientHeight;
      if (short > 0) h = Math.min(h + short, max);
      input.style.height = Math.min(h + 1, max) + 'px';
    }
  }
  input.addEventListener('input', fit);
  fit();
  /* A turned phone or a resized window wraps the query differently. Only a change of width
     counts: a phone also reports a resize each time its address bar slides away. */
  let width = window.innerWidth;
  window.addEventListener('resize', () => {
    if (window.innerWidth === width) return;
    width = window.innerWidth;
    fit();
  });

  /* ---------- the drag handle ----------

     The editor fits itself to its query, which is right for reading and wrong for writing: a
     query being worked on wants whatever height the reader wants, and the 24-line cap is in the
     way as soon as the query is longer than that.

     So: a grab strip along the bottom edge, as the Play UI has. Not the browser's own
     `resize: vertical` grip, for two reasons - play.css turns it off for every .play-input, and
     it would land in the same bottom-right corner as this editor's run button.

     Pointer events rather than mouse events, so it works under a finger; `setPointerCapture`
     so a fast drag that leaves the strip keeps resizing rather than stopping dead. */
  const grip = document.createElement('div');
  grip.className = 'editor-grip';
  grip.title = 'Drag to resize \u2022 double-click to fit the query';
  host.appendChild(grip);

  function lineHeightPx() {
    const cs = getComputedStyle(input);
    const fontSize = parseFloat(cs.fontSize) || 14;
    let lh = parseFloat(cs.lineHeight);
    if (!(lh > 4)) lh = fontSize * (lh > 0 ? lh : 1.2);
    return lh;
  }

  grip.addEventListener('pointerdown', e => {
    e.preventDefault();                        // or the drag selects text in the page
    const startY = e.clientY;
    const startH = input.getBoundingClientRect().height;
    const min = Math.round(lineHeightPx() * MIN_LINES);
    grip.setPointerCapture(e.pointerId);
    host.classList.add('resizing');
    const move = ev => {
      manual = true;
      input.style.height = Math.max(min, Math.round(startH + ev.clientY - startY)) + 'px';
      /* The backdrop scrolls with the textarea; a resize changes what is scrolled into view. */
      backdrop.scrollTop = input.scrollTop;
    };
    const up = () => {
      host.classList.remove('resizing');
      grip.removeEventListener('pointermove', move);
      grip.removeEventListener('pointerup', up);
      grip.removeEventListener('pointercancel', up);
    };
    grip.addEventListener('pointermove', move);
    grip.addEventListener('pointerup', up);
    grip.addEventListener('pointercancel', up);
  });
  grip.addEventListener('dblclick', () => { manual = false; fit(); render(); });

  render();
  return input;
}

/* ---------- the query in the URL ----------

   Each runnable box on a page has an anchor; the last one run is written into the fragment, as
   Play does with its `#<base64>`. A fragment, not a query parameter: ClickHouse reads an unknown
   parameter as a setting and refuses the request. replaceState rather than a hash assignment, so
   running five queries does not leave five entries for the back button - and does not fire
   `hashchange` or jump the page to the card. */
function toBase64(str) {
  const bytes = new TextEncoder().encode(str);
  let bin = '';
  for (let i = 0; i < bytes.length; ++i) bin += String.fromCharCode(bytes[i]);
  return btoa(bin);
}

function fromBase64(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; ++i) bytes[i] = bin.charCodeAt(i);
  return new TextDecoder().decode(bytes);
}

/* `anchor` is used as is, so it has to be URL-safe already and must not contain a colon - the
   colon is what separates it from the SQL, and base64 never contains one. */
function setAnchor(anchor, sql) {
  const hash = '#' + anchor + (sql === null || sql === undefined ? '' : ':' + toBase64(sql));
  history.replaceState(history.state, '', location.pathname + location.search + hash);
}

/* The current fragment, taken apart: `{ anchor, sql }`, with `sql` null when the link names the
   box but not an edit. A fragment whose SQL does not decode is treated as naming the box alone,
   rather than opening an editor full of garbage. */
function getAnchor() {
  const h = (location.hash || '').slice(1);
  if (!h) return null;
  const i = h.indexOf(':');
  if (i < 0) return { anchor: h, sql: null };
  let sql = null;
  try { sql = fromBase64(decodeURIComponent(h.slice(i + 1))); } catch (e) { /* see above */ }
  return { anchor: h.slice(0, i), sql };
}

/* The address of a query on Play. The examples name their tables without the database, so the link
   carries it. No `run`: as with the links of this site, opening one shows the query, and running
   it is the reader's call. */
const PLAY_URL = 'https://play.clickhouse.com/play';

function playUrl(sql) {
  return PLAY_URL + '?' + new URLSearchParams({ user: 'play', database: DB }) + '#' + toBase64(sql);
}

const EXTERNAL_ICON =
  '<svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><path fill="none" ' +
  'stroke="currentColor" stroke-width="1.5" d="M6.5 3H2.75v10.25H13V9.5M9.5 2.75h3.75V6.5M13 3L7 9"/></svg>';

/* A runnable query: Play's editor over Play's result, with a run button and Ctrl/Cmd+Enter.

   Both a dataset's example queries and the `view` of a table go through this, so the two are the
   same thing - viewing a table opens its `SELECT *` in an editor that can be edited and re-run,
   rather than a result with no query behind it.

   `opts.anchor` names the box in the URL. Running it writes `#<anchor>` into the address bar, or
   `#<anchor>:<base64 of the SQL>` once the text differs from `sql` - the encoding Play's own
   `#<base64>` uses - so the link reproduces what was run, edits included. `opts.text` is what the
   editor opens with instead of `sql`: an edited query restored from such a link. */
function queryBox(host, sql, button, opts) {
  opts = opts || {};
  const editor = document.createElement('div');
  editor.className = 'editor';
  const out = document.createElement('div');
  out.className = 'out';
  host.appendChild(editor);
  host.appendChild(out);

  const input = makeEditor(editor, opts.text === undefined ? sql : opts.text);

  /* A second way to start it, in the corner of the editor itself - where the eye already is
     after typing a query, rather than back up at the card's header. */
  const inEditor = document.createElement('button');
  inEditor.type = 'button';
  inEditor.className = 'ico run editor-run';
  inEditor.textContent = 'run';
  editor.appendChild(inEditor);

  const buttons = [button, inEditor].filter(Boolean);

  /* Download the result, beside the header's run button - hidden until there is a result. */
  if (button && button.parentNode) {
    const dl = document.createElement('button');
    dl.type = 'button';
    dl.className = 'ico dl-result';
    dl.textContent = 'download';
    dl.title = 'Download the result';
    dl.hidden = true;
    button.parentNode.insertBefore(dl, button);
    /* Picked up by `runnerFor` when the first run creates the runner: creating it here would
       put an empty result element into every card before anything has been run. */
    out._downloadButton = dl;
    dl.addEventListener('click', () => showResultDownload(dl, runnerFor(out)));

    /* A real link, so that it can be copied or opened with the middle button; it follows the text
       of the editor. Between the two, so that it stays in place when `download` appears. */
    const play = document.createElement('a');
    play.className = 'ico open-play';
    play.target = '_blank';
    play.rel = 'noopener';
    play.title = 'Open in ClickHouse Play';
    play.setAttribute('aria-label', play.title);
    play.innerHTML = EXTERNAL_ICON;
    const link = () => { play.href = playUrl(input.value); };
    link();
    input.addEventListener('input', link);
    button.parentNode.insertBefore(play, button);
  }

  const run = () => {
    if (opts.anchor) setAnchor(opts.anchor, input.value === sql ? null : input.value);
    return runInto(input.value, out, buttons);
  };
  /* Either button runs or stops, depending on whether one is in flight. The keyboard always
     runs: Ctrl/Cmd+Enter on a running query means "never mind, run this instead", and
     `Runner.run` already drops the previous request before starting. */
  buttons.forEach(b => b.addEventListener('click', () => {
    const r = runnerFor(out);
    if (r.ctl) r.cancel(); else run();
  }));
  input.addEventListener('keydown', e => {
    if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) { e.preventDefault(); run(); }
  });
  return { input, out, run };
}

/* How often a dataset is updated, in words. The header carries a cron expression, which says
   exactly when but reads as noise - "10 * * * *" is "every hour", and the ten past is an
   arbitrary slot chosen to spread the load, not something a reader needs.

   Which field is a wildcard tells you the unit, and a step or a list tells you how many times
   within it; everything the collection's 80 schedules actually use is covered, and anything
   unexpected falls back to the honest "on a schedule". */
function cadence(spec) {
  const f = String(spec || '').trim().split(/\s+/);
  if (f.length < 5) return 'on a schedule';
  const [min, hour, dom, mon, dow] = f;
  const step = x => { const m = /^\*\/(\d+)$/.exec(x); return m ? +m[1] : 0; };
  const list = x => x === '*' ? 0 : x.split(',').length;
  const every = (n, unit) => n === 1 ? 'every ' + unit : 'every ' + n + ' ' + unit + 's';
  const times = (n, unit) => (n === 2 ? 'twice' : n + ' times') + ' ' + unit;

  if (hour === '*' && dom === '*' && dow === '*' && mon === '*') {
    if (min === '*') return 'every minute';
    if (step(min)) return every(step(min), 'minute');
    return list(min) > 1 ? times(list(min), 'an hour') : 'every hour';
  }
  if (dom === '*' && dow === '*' && mon === '*') {
    if (step(hour)) return every(step(hour), 'hour');
    return list(hour) > 1 ? times(list(hour), 'a day') : 'every day';
  }
  if (dow !== '*') return list(dow) > 1 ? times(list(dow), 'a week') : 'every week';
  if (mon === '*') return list(dom) > 1 ? times(list(dom), 'a month') : 'every month';
  if (step(mon)) return every(step(mon), 'month');
  if (list(mon) === 4) return 'every quarter';
  return list(mon) > 1 ? times(list(mon), 'a year') : 'every year';
}

/* ---------- markdown ----------
   A tokenizer rather than a chain of replaces: these READMEs are full of pipes inside code spans
   and keywords inside strings, which a replace-based renderer corrupts. Fenced blocks and code
   spans are lifted out first and put back at the end, keyed by index. The key uses a private-use
   code point, which cannot occur in a README. */
/* Where a relative link in a README points.

   The prose is written to be read in the repository, so its links are relative to the dataset's
   own directory: `../cve/` is a sibling dataset, `queries/01_x.sql` is a file. Left alone they
   resolve against /dataset/<name> and 404. Resolved here against the repository layout: a path
   that names another dataset becomes that dataset's page, anything else becomes the file on
   GitHub. Absolute URLs, protocol-relative ones, bare anchors and site-absolute paths are left
   exactly as written. */
const REPO_URL = 'https://github.com/ClickHouse/datasets';

function resolveLink(href, base, names) {
  if (/^[a-z][a-z0-9+.-]*:/i.test(href) || href.startsWith('//') ||
      href.startsWith('#') || href.startsWith('/') || !base) {
    return href;
  }
  const hash = href.indexOf('#');
  const path = hash < 0 ? href : href.slice(0, hash);
  const frag = hash < 0 ? '' : href.slice(hash);

  /* Resolve `.` and `..` against the dataset's directory, as a filesystem would. */
  const out = [];
  for (const part of (base + '/' + path).split('/')) {
    if (!part || part === '.') continue;
    if (part === '..') out.pop();
    else out.push(part);
  }
  const resolved = out.join('/');
  if (names && names.has(resolved)) return '/dataset/' + encodeURIComponent(resolved) + frag;
  /* A trailing slash in the source meant a directory; GitHub spells those differently. */
  return REPO_URL + (path.endsWith('/') ? '/tree/main/' : '/blob/main/') + resolved + frag;
}

/* A README's image, which the installer stored as `images/<dataset>/<file>`. An absolute URL is
   left alone; anything else is taken as relative to the dataset's own directory, which is how it
   is written to be read in the repository. */
function resolveImage(src, base) {
  if (/^[a-z][a-z0-9+.-]*:/i.test(src) || src.startsWith('//') || src.startsWith('/')) return src;
  const file = src.replace(/^.*\//, '');
  return base ? ASSETS + '/images/' + encodeURIComponent(base) + '/' + encodeURIComponent(file) : src;
}

/* `opts` carries the context a relative link needs: `base`, the dataset the prose belongs to,
   and `names`, the set of every dataset in the collection. Without them links are left as
   written, so the renderer still works on its own. */
/* The inline half of the markdown renderer, shared by md() below and by mdInline().
   `stash` hands a finished fragment back to the caller to keep out of the way of whatever it
   does next; md() needs that because its block pass must not walk into a <code> or an <img>. */
function inlineInto(s, stash, base, names) {
  return esc(s)
    .replace(/`([^`]+)`/g, (_, c) => stash('<code>' + c + '</code>'))
    /* Images before links: the syntax differs by one leading `!`, so the link rule would
       otherwise claim them and leave a stray exclamation mark in front. A README's images live
       beside it in the repository, and the installer uploads them alongside the stylesheet, so
       they are served from the same versioned asset path. */
    .replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g,
             (_, alt, src) => stash('<img src="' + esc(resolveImage(src, base)) + '" alt="' + alt + '" loading="lazy">'))
    .replace(/\[([^\]]+)\]\(([^)\s]+)\)/g,
             (_, text, href) => '<a href="' + esc(resolveLink(href, base, names)) + '">' + text + '</a>')
    /* An autolink, `<https://...>`. By now esc() has turned its brackets into entities, and the
       URL inside is already escaped, so it goes into the attribute as it is. Stashed, so the
       emphasis rules below cannot reach an underscore or asterisk in the address. */
    .replace(/&lt;((?:https?|mailto):[^\s<>]+?)&gt;/g,
             (_, url) => stash('<a href="' + url + '">' + url + '</a>'))
    .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
    .replace(/(^|\W)\*([^*\n]+)\*/g, '$1<em>$2</em>');
}

/* Markdown for somewhere a block element cannot go - a heading, a card title, a table cell.
   Same rules as the prose, no <p> around the result.

   A query's title is written in the SQL file's first comment line and reads like the prose
   around it: "Why `segments = ''` is not optional". Escaping it as plain text left the
   backticks showing. */
function mdInline(src, opts) {
  const keep = [];
  const MARK = '\uE000';
  const stash = x => MARK + (keep.push(x) - 1) + MARK;
  const html = inlineInto(String(src || ''), stash,
                          (opts && opts.base) || '', (opts && opts.names) || null);
  return html.replace(new RegExp(MARK + '(\\d+)' + MARK, 'g'), (_, i) => keep[+i]);
}

function md(src, opts) {
  const keep = [];
  const MARK = '\uE000';
  const stash = s => MARK + (keep.push(s) - 1) + MARK;

  /* The fence's info string is kept as a class, because highlightCode() below needs to know
     which blocks are SQL and which are shell. */
  src = String(src || '').replace(/```([^\n]*)\n([\s\S]*?)```/g, (_, lang, code) => {
    const body = code.replace(/\n$/, '');
    const cls = /^[a-z0-9+#-]+$/i.test(lang.trim()) ? ' class="lang-' + esc(lang.trim().toLowerCase()) + '"' : '';
    return stash('<pre' + cls + '><code>' + esc(body) + '</code></pre>');
  });

  const base = (opts && opts.base) || '';
  const names = (opts && opts.names) || null;
  const inline = s => inlineInto(s, stash, base, names);

  const lines = src.split('\n'), out = [];
  let list = null, para = [];
  const closeList = () => { if (list) { out.push('</' + list + '>'); list = null; } };
  const closePara = () => { if (para.length) { out.push('<p>' + inline(para.join(' ')) + '</p>'); para = []; } };

  for (let i = 0; i < lines.length; ++i) {
    const l = lines[i];
    const h = /^(#{1,6})\s+(.*)$/.exec(l);
    const ul = /^\s*[-*]\s+(.*)$/.exec(l);
    const ol = /^\s*\d+[.)]\s+(.*)$/.exec(l);

    /* A stashed fenced block sits on a line of its own. */
    if (new RegExp('^' + MARK + '\\d+' + MARK + '$').test(l.trim())) {
      closePara(); closeList(); out.push(l.trim()); continue;
    }
    if (h) { closePara(); closeList(); out.push('<h' + h[1].length + '>' + inline(h[2]) + '</h' + h[1].length + '>'); continue; }
    if (/^\s*([-*_]\s*){3,}$/.test(l)) { closePara(); closeList(); out.push('<hr>'); continue; }
    /* A blockquote is hard-wrapped over several lines in the source, and they are ONE quote:
       emitting a <blockquote> per line stacked them, each with its own margin, which opened a
       gap between every pair of lines far larger than the line height around them. */
    if (/^\s*>\s?/.test(l)) {
      closePara(); closeList();
      const quote = [];
      while (i < lines.length && /^\s*>\s?/.test(lines[i])) { quote.push(lines[i].replace(/^\s*>\s?/, '')); ++i; }
      --i;
      out.push('<blockquote>' + inline(quote.join(' ')) + '</blockquote>');
      continue;
    }

    /* A table: a header row, a delimiter row of dashes, then the body. */
    if (l.includes('|') && i + 1 < lines.length && /^\s*\|?[\s:|-]+\|[\s:|-]*$/.test(lines[i + 1])) {
      closePara(); closeList();
      const cells = r => r.replace(/^\s*\|/, '').replace(/\|\s*$/, '').split('|').map(c => c.trim());
      let html = '<table><thead><tr>' + cells(l).map(c => '<th>' + inline(c) + '</th>').join('') + '</tr></thead><tbody>';
      i += 2;
      for (; i < lines.length && lines[i].includes('|'); ++i) {
        html += '<tr>' + cells(lines[i]).map(c => '<td>' + inline(c) + '</td>').join('') + '</tr>';
      }
      --i;
      out.push(html + '</tbody></table>');
      continue;
    }

    if (ul || ol) {
      closePara();
      const want = ul ? 'ul' : 'ol';
      if (list !== want) { closeList(); out.push('<' + want + '>'); list = want; }
      /* Gather the item's hard-wrapped continuation lines BEFORE rendering it, and render the
         whole thing once. Inline markup spans the wrap all the time in these READMEs - a bold
         phrase that opens on one line and closes on the next - and rendering each line on its
         own leaves the asterisks showing, because neither half contains a matching pair.
         A paragraph has always been joined before `inline`; a list item was not. */
      const item = [(ul || ol)[1]];
      while (i + 1 < lines.length) {
        const nxt = lines[i + 1];
        if (!nxt.trim()) break;                                   // the item ends at a blank line
        if (/^\s*[-*]\s+/.test(nxt) || /^\s*\d+[.)]\s+/.test(nxt)) break;   // the next item
        if (/^#{1,6}\s+/.test(nxt) || /^\s*>\s?/.test(nxt)) break;          // a heading, a quote
        if (/^\s*([-*_]\s*){3,}$/.test(nxt)) break;                         // a rule
        /* A table starting on the next line, which is a header row followed by dashes. Testing
           for the pipe alone would swallow any continuation that happens to contain one. */
        if (nxt.includes('|') && i + 2 < lines.length
            && /^\s*\|?[\s:|-]+\|[\s:|-]*$/.test(lines[i + 2])) break;
        item.push(nxt.trim());
        ++i;
      }
      out.push('<li>' + inline(item.join(' ')) + '</li>');
      continue;
    }
    /* A continuation the gathering above did not take - after a blank line, say. The
       continuation belongs to the item above; treating it as a new paragraph put a <p> inside
       the <ul>, which the browser spaced with paragraph margins - so one wrapped bullet sat
       further from its neighbours than any two whole items did. */
    if (list && l.trim() && out.length && out[out.length - 1].endsWith('</li>')) {
      out[out.length - 1] = out[out.length - 1].slice(0, -5) + ' ' + inline(l.trim()) + '</li>';
      continue;
    }
    if (!l.trim()) { closePara(); closeList(); continue; }
    para.push(l.trim());
  }
  closePara(); closeList();

  return out.join('\n').replace(new RegExp(MARK + '(\\d+)' + MARK, 'g'), (_, i) => keep[+i]);
}

/* ---------- highlighting the SQL in prose ----------

   The example queries get the server's own lexer through the editor; the snippets inside a
   README did not, and a page where the examples are in colour and the identical query three
   paragraphs above is in grey reads as two different things.

   Only SQL goes through the SQL lexer. A fence that declares its language is believed; a bare
   fence - which is most of them in this repository - is taken as SQL when its first
   non-comment, non-blank line starts a statement. Shell pipelines, output tables and JSON are
   left alone, which is what the test is for.

   A highlighted block carries `.play .play-dark .q-syntax`, which is exactly what the static
   `.sql` snippets beside it already carry - see the note on `.sql` in style.css.
   `.play-dark` is the important one and is not a style choice: a code block's surface is
   `--code-bg`, #0e0e0e in *both* page themes, so on the light theme plain `.play` would resolve
   to the light palette - dark cyan and dark green picked to be read on white - and paint it
   onto near-black. play.css keeps a theme-independent dark palette under `.play-dark` for
   precisely this. All three are nothing but custom properties and token colours, so they bring
   the colours and change nothing else. */
const SQL_START = /^(select|with|insert|create|attach|alter|explain|describe|desc|show|optimize|system|set|use|drop|truncate|grant|watch)\b/i;

function looksLikeSQL(text) {
  for (const line of text.split('\n')) {
    const t = line.trim();
    if (!t || t.startsWith('--') || t.startsWith('/*')) continue;
    return SQL_START.test(t);
  }
  return false;
}

/* Fire-and-forget: the lexer is WASM and instantiates on first use, so this resolves after the
   page has already painted the plain text. That is the right order - the prose is readable
   immediately and gains colour a moment later - and a failure leaves the plain text alone. */
async function highlightCode(root) {
  const blocks = $$('pre', root || document).filter(pre => {
    if (pre.classList.contains('q-syntax')) return false;          // already done
    const lang = (pre.className.match(/lang-([a-z0-9+#-]+)/) || [])[1];
    if (lang) return lang === 'sql';
    return looksLikeSQL(pre.textContent);
  });
  for (const pre of blocks) {
    try {
      const html = await Play.highlight(pre.textContent);
      pre.innerHTML = '<code>' + html + '</code>';
      pre.classList.add('play', 'play-dark', 'q-syntax');
    } catch (e) { /* leave it as plain text */ }
  }
}

/* ---------- theme ----------
   The theme is set before first paint by an inline script in the page head, so there is no flash;
   this only wires the switcher. Play's components read the same `data-theme`, through the
   variables play.css scopes onto `.play`. */
function initTheme() {
  const btn = $('#theme');
  const sync = () => {
    if (btn) btn.textContent = document.documentElement.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
  };
  sync();
  if (btn) btn.addEventListener('click', () => {
    const next = document.documentElement.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
    document.documentElement.setAttribute('data-theme', next);
    /* A chart has the dark colors in a style sheet of its own, which does not follow the page. */
    for (const el of $$('query-result')) el.applyThemeToImage();
    try { localStorage.setItem('theme', next); } catch (e) {}
    sync();
  });
}

/* ---------- GitHub stars ----------
   Fetched anonymously from the GitHub API, which allows 60 requests an hour per visitor IP, so the
   answer is kept in localStorage for an hour. Any failure - rate limit, a private repository, no
   network - leaves the bare star in place; the link works regardless. */
function initStars() {
  const el = $('#stars .n');
  if (!el) return;
  const KEY = 'gh-stars', TTL = 3600e3;
  const show = (n) => {
    el.textContent = '\u2605 ' + (n >= 10000 ? (n / 1000).toFixed(1).replace(/\.0$/, '') + 'k' : n.toLocaleString('en-US'));
  };
  try {
    const c = JSON.parse(localStorage.getItem(KEY) || 'null');
    if (c && Date.now() - c.t < TTL) { show(c.n); return; }
  } catch (e) {}
  fetch('https://api.github.com/repos/ClickHouse/datasets')
    .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
    .then((d) => {
      if (typeof d.stargazers_count !== 'number') return;
      show(d.stargazers_count);
      try { localStorage.setItem(KEY, JSON.stringify({ n: d.stargazers_count, t: Date.now() })); } catch (e) {}
    })
    .catch(() => {});
}

window.DS = {
  esc, $, $$, rows, bytes, updated, bar,barScales, md, mdInline, resolveLink, resolveImage, REPO_URL, cadence, initTheme, initStars,
  runInto, runnerFor, Runner, makeEditor, queryBox, highlightCode, getAnchor, openMenu,
  highlight: Play.highlight,
  CH, DB, USER, AS_USER,
};
