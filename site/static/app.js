/* The whole front end. No dependencies and no backend: every request goes straight to this
   ClickHouse server, either to a SQL-defined handler for a page or to the plain HTTP interface
   to run a query. Served out of datasets.site_assets. */
'use strict';

const CH = location.origin;          // the server that served this page
const DB = 'datasets';

/* ---------- small helpers ---------- */
const esc = s => String(s === null || s === undefined ? '' : s)
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const $ = (s, r) => (r || document).querySelector(s);
const $$ = (s, r) => Array.from((r || document).querySelectorAll(s));

function human(n) {
  n = Number(n) || 0;
  if (n < 1000) return String(n);
  const u = ['', 'K', 'M', 'B', 'T'];
  let i = 0; while (n >= 1000 && i < u.length - 1) { n /= 1000; i++; }
  return (n < 10 ? n.toFixed(2) : n < 100 ? n.toFixed(1) : Math.round(n)) + ' ' + u[i];
}
function bytes(n) {
  n = Number(n) || 0;
  const u = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
  let i = 0; while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
  return (i === 0 ? n : n < 10 ? n.toFixed(2) : n < 100 ? n.toFixed(1) : Math.round(n)) + ' ' + u[i];
}

/* ---------- running a query ----------
   JSONCompact carries the column names and types alongside the rows, which is what lets the
   result table right-align numbers and show the type in a tooltip the way the Play UI does.
   The query cache is on for everything here: these are example queries over datasets that do
   not change, so the second person to open a page gets the answer without touching the data. */
async function runSQL(sql, limit) {
  const params = new URLSearchParams({
    default_format: 'JSONCompact',
    use_query_cache: '1',
    query_cache_ttl: '300',
    // No result_overflow_mode here, deliberately: ClickHouse rejects use_query_cache together
    // with any overflow_mode other than 'throw'
    // (QUERY_CACHE_USED_WITH_NON_THROW_OVERFLOW_MODE). The cache matters more - these are
    // example queries over datasets that do not change - and everything the page runs on its own
    // is bounded: the examples carry their own LIMIT and the view button adds one. An edited
    // query that returns more than this gets a clear error rather than a silent truncation.
    max_result_rows: String(limit || 10000),
    max_result_bytes: '67108864',
    add_http_cors_header: '1'
  });
  const t0 = performance.now();
  const r = await fetch(CH + '/?' + params, { method: 'POST', body: sql });
  const text = await r.text();
  const ms = performance.now() - t0;
  if (!r.ok) throw new Error(text);
  let j; try { j = JSON.parse(text); } catch (e) { return { raw: text, ms: ms }; }
  return { json: j, ms: ms };
}

function renderResult(el, res) {
  if (res.raw !== undefined) { el.innerHTML = '<pre>' + esc(res.raw) + '</pre>'; return; }
  const j = res.json, meta = j.meta || [], data = j.data || [];
  if (!meta.length) { el.innerHTML = '<div class="stat">no columns</div>'; return; }
  const isNum = meta.map(m => /Int|Float|Decimal/.test(m.type));
  let h = '<table><thead><tr>';
  meta.forEach(m => { h += '<th title="' + esc(m.type) + '">' + esc(m.name) + '</th>'; });
  h += '</tr></thead><tbody>';
  for (const row of data) {
    h += '<tr>';
    row.forEach((v, i) => {
      const s = v === null ? 'NULL' : typeof v === 'object' ? JSON.stringify(v) : String(v);
      h += '<td' + (isNum[i] ? ' class="num"' : '') + '>' +
           esc(s.length > 400 ? s.slice(0, 400) + '...' : s) + '</td>';
    });
    h += '</tr>';
  }
  h += '</tbody></table>';
  const st = j.statistics || {};
  h += '<div class="stat">' + data.length + ' row' + (data.length === 1 ? '' : 's') +
       (j.rows_before_limit_at_least && j.rows_before_limit_at_least > data.length
          ? ' of at least ' + human(j.rows_before_limit_at_least) : '') +
       ' - ' + res.ms.toFixed(0) + ' ms' +
       (st.rows_read ? ' - read ' + human(st.rows_read) + ' rows, ' + bytes(st.bytes_read) : '') + '</div>';
  el.innerHTML = h;
}

async function runInto(sql, outEl, btn) {
  outEl.innerHTML = '<div class="stat">running...</div>';
  if (btn) btn.disabled = true;
  try { renderResult(outEl, await runSQL(sql)); }
  catch (e) { outEl.innerHTML = '<div class="err">' + esc(e.message) + '</div>'; }
  finally { if (btn) btn.disabled = false; }
}

/* ---------- SQL highlighting ----------
   The token classes, the palette and the monospace stack are the ClickHouse Web UI's, lifted out
   of /play's own stylesheet so a query reads identically in both places: q-kw (bold), q-id,
   q-fn, q-num, q-str, q-qid, q-com (italic), q-op.

   A tokenizer rather than a chain of regex replaces, because these queries are full of keywords
   inside strings and comments and a replace-based highlighter corrupts them. */
const KW = new Set(('SELECT FROM WHERE GROUP ORDER BY LIMIT OFFSET JOIN LEFT RIGHT INNER OUTER FULL ' +
  'CROSS ON AS AND OR NOT IN IS NULL LIKE ILIKE BETWEEN CASE WHEN THEN ELSE END WITH UNION ALL ' +
  'DISTINCT HAVING ASC DESC INTERVAL SETTINGS FORMAT ARRAY USING PREWHERE QUALIFY WINDOW OVER ' +
  'PARTITION SAMPLE FINAL GLOBAL ANY ANTI SEMI ASOF INTO VALUES EXPLAIN DESCRIBE SHOW EXISTS IF ' +
  'ATTACH CREATE TABLE DATABASE ENGINE PRIMARY KEY TTL CODEC MATERIALIZED DEFAULT ALIAS INDEX TYPE'
  ).split(' '));

function highlight(sql) {
  const out = [];
  const push = (cls, text) => out.push('<span class="' + cls + '">' + esc(text) + '</span>');
  let i = 0;
  while (i < sql.length) {
    const c = sql[i];
    if (c === '-' && sql[i + 1] === '-') {
      let j = sql.indexOf('\n', i); if (j < 0) j = sql.length;
      push('q-com', sql.slice(i, j)); i = j; continue;
    }
    if (c === '/' && sql[i + 1] === '*') {
      let j = sql.indexOf('*/', i); j = j < 0 ? sql.length : j + 2;
      push('q-com', sql.slice(i, j)); i = j; continue;
    }
    if (c === "'") {                                   // a string literal
      let j = i + 1;
      while (j < sql.length) { if (sql[j] === '\\') j += 2; else if (sql[j] === "'") { j++; break; } else j++; }
      push('q-str', sql.slice(i, j)); i = j; continue;
    }
    if (c === '`' || c === '"') {                      // a quoted identifier
      const q = c; let j = i + 1;
      while (j < sql.length) { if (sql[j] === '\\') j += 2; else if (sql[j] === q) { j++; break; } else j++; }
      push('q-qid', sql.slice(i, j)); i = j; continue;
    }
    if (/[0-9]/.test(c) && !/[A-Za-z0-9_]/.test(sql[i - 1] || ' ')) {
      let j = i; while (j < sql.length && /[0-9._eE]/.test(sql[j])) j++;
      push('q-num', sql.slice(i, j)); i = j; continue;
    }
    if (/[A-Za-z_]/.test(c)) {
      let j = i; while (j < sql.length && /[A-Za-z0-9_]/.test(sql[j])) j++;
      const w = sql.slice(i, j);
      let k = j; while (k < sql.length && sql[k] === ' ') k++;
      push(KW.has(w.toUpperCase()) ? 'q-kw' : sql[k] === '(' ? 'q-fn' : 'q-id', w);
      i = j; continue;
    }
    if (/\s/.test(c)) { out.push(esc(c)); i++; continue; }
    push('q-op', c); i++;                              // operators and punctuation
  }
  return out.join('');
}

/* ---------- markdown ----------
   Enough of it for these READMEs: headings, fenced code, tables, lists, quotes, links and the
   inline marks. Code spans and fences are lifted out first and put back at the end, so an
   underscore or a pipe inside them is never mistaken for formatting. */
function md(src) {
  const keep = [];
  const stash = s => '\u0000' + (keep.push(s) - 1) + '\u0000';
  src = String(src).replace(/\r/g, '');
  src = src.replace(/```(\w*)\n([\s\S]*?)```/g, function (_, lang, code) {
    const body = code.replace(/\n$/, '');
    return stash('<pre>' + (lang === 'sql' ? highlight(body) : esc(body)) + '</pre>');
  });
  src = src.replace(/`([^`\n]+)`/g, (_, c) => stash('<code>' + esc(c) + '</code>'));

  const inline = s => esc(s)
    .replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, t, u) => '<a href="' + esc(u) + '">' + t + '</a>')
    .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
    .replace(/(^|[\s(])\*([^*\n]+)\*/g, '$1<em>$2</em>');

  const lines = src.split('\n'), out = [];
  let i = 0, list = null;
  const closeList = () => { if (list) { out.push('</' + list + '>'); list = null; } };
  while (i < lines.length) {
    const l = lines[i];
    const h = /^(#{1,6})\s+(.*)$/.exec(l);
    if (h) { closeList(); out.push('<h' + h[1].length + '>' + inline(h[2]) + '</h' + h[1].length + '>'); i++; continue; }
    if (/^\s*\|.*\|\s*$/.test(l) && /^\s*\|[\s:|-]+\|\s*$/.test(lines[i + 1] || '')) {
      closeList();
      const cells = r => r.trim().replace(/^\||\|$/g, '').split('|').map(c => c.trim());
      out.push('<table><thead><tr>' + cells(l).map(c => '<th>' + inline(c) + '</th>').join('') + '</tr></thead><tbody>');
      i += 2;
      while (i < lines.length && /^\s*\|.*\|\s*$/.test(lines[i])) {
        out.push('<tr>' + cells(lines[i]).map(c => '<td>' + inline(c) + '</td>').join('') + '</tr>'); i++;
      }
      out.push('</tbody></table>'); continue;
    }
    const li = /^\s*([-*]|\d+\.)\s+(.*)$/.exec(l);
    if (li) {
      const want = /\d/.test(li[1]) ? 'ol' : 'ul';
      if (list !== want) { closeList(); out.push('<' + want + '>'); list = want; }
      out.push('<li>' + inline(li[2]) + '</li>'); i++; continue;
    }
    if (/^>\s?/.test(l)) { closeList(); out.push('<blockquote>' + inline(l.replace(/^>\s?/, '')) + '</blockquote>'); i++; continue; }
    if (!l.trim()) { closeList(); i++; continue; }
    closeList();
    const para = [];
    while (i < lines.length && lines[i].trim() &&
           !/^(#{1,6}\s|>|\s*([-*]|\d+\.)\s|\s*\|)/.test(lines[i])) { para.push(lines[i]); i++; }
    out.push('<p>' + inline(para.join(' ')) + '</p>');
  }
  closeList();
  return out.join('\n').replace(/\u0000(\d+)\u0000/g, (_, n) => keep[n]);
}

/* ---------- theme ----------
   Explicit, remembered, and defaulting to whatever the system asks for. Applied to <html> by an
   inline snippet in the template before anything renders, so there is no flash of the wrong
   theme; this only wires up the button. */
function initTheme() {
  const btn = $('#theme');
  const cur = () => document.documentElement.getAttribute('data-theme');
  const label = () => { if (btn) btn.textContent = cur() === 'dark' ? 'light' : 'dark'; };
  label();
  if (btn) btn.addEventListener('click', () => {
    const next = cur() === 'dark' ? 'light' : 'dark';
    document.documentElement.setAttribute('data-theme', next);
    try { localStorage.setItem('theme', next); } catch (e) { /* private mode */ }
    label();
  });
}

window.DS = { esc: esc, initTheme: initTheme, $: $, $$: $$, human: human, bytes: bytes, md: md, highlight: highlight,
              runSQL: runSQL, runInto: runInto, renderResult: renderResult, CH: CH, DB: DB };
