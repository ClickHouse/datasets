/* ClickHouse Play UI components, extracted from vendor/play.html by site/extract-play.py.
 *
 * DO NOT EDIT. Re-vendor play.html and re-run the extractor instead:
 *
 *     curl -s http://localhost:8223/play > site/vendor/play.html
 *     site/extract-play.py
 *
 * Source: ClickHouse unknown, programs/server/play.html (Apache-2.0).
 * Extracted: the <query-progress> and <query-result> custom elements, the embedded WASM SQL
 * lexer, and the highlighter that turns its tokens into Play's own q-* spans.
 */
(function (global) {
'use strict';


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


/// Trusted Types (see the `Content-Security-Policy` at the top of the head). They are enforced, so
/// the HTML sinks (`innerHTML`) take only values made by this policy, `<script src>` takes only the
/// scripts that ship with the server (see `_loadJS`), and the sinks that turn a string into code
/// (`eval`, `new Function`, `setTimeout` with a string) are blocked. The policy does not sanitize:
/// every caller of `trustedHTML` builds its HTML from static markup and escaped text (`escapeHTML`,
/// `escapeAttr`). What it gives is that all the places writing HTML are calls of `trustedHTML` that
/// can be found and reviewed, while any other write - a new one, or one in a third-party library -
/// throws instead of injecting markup.
/// A browser without Trusted Types gets a pass-through stand-in with the same interface.
const play_policy = (window.trustedTypes ?? { createPolicy: (name, rules) => rules }).createPolicy('play', {
    createHTML: html => html,
    createScriptURL: url =>
    {
        if (['uplot.js', 'viz-standalone.js'].some(name => url === QueryResultElement._assetURL(name)))
        {
            return url;
        }
        throw new Error('The script URL is not allowed by the Trusted Types policy: ' + url);
    },
});


function trustedHTML(html)
{
    return play_policy.createHTML(html);
}


/// A fresh state object for the realtime resource meters (CPU/memory/disk). The state is owned by
/// the tab whose query produced it (see `readEventStream`), NOT by the shared progress line: the
/// CPU counters in the `profile_events` packets are per-packet increments, so a batch from a
/// query running in a background tab must still be accumulated (dropping it would lose those
/// increments for good), and reopening the tab must continue the meter from its live values.
function freshResourceState()
{
    return {
        cpu: 0,          /// Smoothed CPU usage, in cores.
        cpu_ns: 0,       /// Cumulative CPU time (user + system), in nanoseconds.
        cpu_at_ns: 0,    /// Elapsed time at which CPU was last sampled, in nanoseconds.
        cpu_sampled_ns: 0, /// Value of `cpu_ns` at the last sample, so packets arriving between samples are not lost.
        /// Cumulative IO (disk + object storage + network) bytes, sampled like CPU for the live rate.
        io_bytes: 0,
        io_at_ns: 0,
        io_sampled: 0,
        io: 0, /// Smoothed IO rate, in bytes/second.
        /// Per-host memory/disk gauges, keyed by host name: { memory, peak, disk } in bytes.
        /// The display shows the total across hosts and, for a distributed query (many hosts),
        /// the maximum over hosts as "max/host" - like `clickhouse-client`.
        hosts: {},
        has: false,
    };
}

/// Fold a batch of profile-event objects (from a framing `profile_events` packet) into a resource
/// state. Only the per-query aggregate (`thread_id == 0`) is considered; memory and disk are
/// tracked per host (by `host_name`) so a distributed query can show both the total across hosts
/// and the maximum over hosts. Pure accumulation - no CPU-rate sampling and no rendering - so it
/// is safe to call for a background tab's stream too.
function accumulateResourceEvents(state, events)
{
    for (const e of events)
    {
        if (e.thread_id !== '0') continue;
        const value = +e.value;
        if (value < 0) continue;

        if (e.name === 'UserTimeMicroseconds' || e.name === 'SystemTimeMicroseconds')
        {
            state.cpu_ns += value * 1000; /// The value is a per-packet increment in microseconds.
            continue;
        }

        /// The same events as in `clickhouse-client`. Streaming exchanges of a distributed plan are not
        /// counted by the `Network*Bytes` events.
        if (e.name === 'OSReadBytes' || e.name === 'OSWriteBytes' || e.name === 'ReadBufferFromS3Bytes'
            || e.name === 'WriteBufferFromS3Bytes' || e.name === 'ReadBufferFromAzureBytes' || e.name === 'WriteBufferFromAzureBytes'
            || e.name === 'ReadWriteBufferFromHTTPBytes' || e.name === 'WriteBufferFromHTTPBytes'
            || e.name === 'NetworkSendBytes' || e.name === 'NetworkReceiveBytes'
            || e.name === 'StreamingExchangeSendBytes' || e.name === 'StreamingExchangeReceiveBytes')
        {
            state.io_bytes += value;
            continue;
        }

        /// Memory/disk gauges are absolute per host; keep the latest value for each host.
        let host = state.hosts[e.host_name];
        if (!host) host = state.hosts[e.host_name] = { memory: 0, peak: 0, disk: 0 };
        if (e.name === 'MemoryTrackerUsage')
            host.memory = value;
        else if (e.name === 'MemoryTrackerPeakUsage')
            /// The peak gauge is per query: within one stream it only grows, but the state is the
            /// whole run's aggregate shared by all statements of a `Run all` (see
            /// `readEventStream`), so keep the maximum - a sibling statement's smaller peak must
            /// not erase a larger one already observed by another statement.
            host.peak = Math.max(host.peak, value);
        else if (e.name === 'TemporaryDataOnDiskUsage')
            host.disk = value;
    }
    state.has = true;
}

/// Sample the IO rate like the CPU one: the bytes since the previous sample over its interval, in
/// bytes/second. `elapsed_ns` is the query clock: the live elapsed time, or the clock of a replayed
/// stream (see `renderEventStreamText`).
function sampleIoRate(state, elapsed_ns)
{
    const dt = elapsed_ns - state.io_at_ns;
    if (dt <= 0) return;
    const instant = (state.io_bytes - state.io_sampled) / dt * 1e9;
    state.io = state.io ? (state.io * 0.5 + instant * 0.5) : instant;
    state.io_at_ns = elapsed_ns;
    state.io_sampled = state.io_bytes;
}

class QueryProgressElement extends HTMLElement
{
    constructor()
    {
        super();
        this.attachShadow({ mode: 'open' });
        this.shadowRoot.innerHTML = trustedHTML(`
            <style>
                :host
                {
                    /* A single row: the spinner, the Logs toggle, then one progress area that holds
                       everything else - the rows-in-result/elapsed time and realtime resource usage
                       on the left and the read stats on the right - so the progress-bar gradient
                       renders behind all of them. A flex row (not grid) so the Logs toggle, hidden
                       until a framing query has logs, leaves no gap when absent (a display:none flex
                       item is skipped, along with its gap). */
                    display: flex;
                    align-items: center;
                    gap: 1rem;
                }

                /* The view toggles sit at the front of the line (just before the progress area) and
                   switch the result element(s) between the query result and one of the streamed
                   extras: the server logs (Logs) or the extended profile-event metrics (Metrics,
                   like the clickhouse-client progress table shown on Space). Dotted underline; a
                   yellow background while that view is active. Each is hidden until the query
                   provides the corresponding data (see showLogsToggle / showMetricsToggle). */
                .progress-toggle
                {
                    display: none;
                    flex: none;
                    user-select: none;
                    cursor: pointer;
                    font-size: 10pt;
                    padding: 0 0.25rem;
                    color: var(--misc-text-color);
                    text-decoration: underline dotted;
                    text-underline-offset: 0.2em;
                }

                .progress-toggle.active
                {
                    color: var(--button-active-text-color);
                    background-color: var(--button-color);
                }

                /* Keep the two toggles close together, tightening the :host row gap between them. */
                #logs-toggle + #metrics-toggle { margin-left: -0.75rem; }

                #hourglass
                {
                    display: none;
                    font-size: 110%;
                    color: #888;
                    animation: hourglass-animation 2s linear infinite;
                }

                #check-mark
                {
                    display: none;
                    font-size: 110%;
                    color: #080;
                }

                /* The progress area: the --progress gradient fills left-to-right as the query runs,
                   behind everything on this line - the rows-in-result/elapsed text and realtime
                   resource usage (left) and the read stats (right). Two columns: the left column
                   fits the elapsed/metrics text (never clipped), the read stats take all the
                   remaining width in the right column and wrap there when long.

                   Two background layers, both keyed to the same --progress stop over the full width
                   so they correspond exactly:
                     1) the text mask - gray -> peak color -> black -> gray - clipped to text, so
                        every glyph (left metrics and right read stats alike) is tinted by where it
                        sits over the fill: readable on the bright bar, the usual gray off it;
                     2) the visible bar - the colored fill - clipped to the box, drawn only one text
                        line tall (background-size height 1lh, not repeated), so when the read stats
                        wrap and grow the area the fill stays a single-line strip on the first line
                        rather than a tall block.
                   The gradients are declared here (not in a custom property) so that var(--progress)
                   is substituted against this element's live value, not baked at the theme's :root.
                   The peak color/fraction vary by theme: light uses black at fraction 1 (a plain
                   gray -> black), dark uses white at fraction 0.25 (gray -> white over the first
                   quarter, then a jump to black). The children inherit the transparent text fill, so
                   their glyphs reveal the masked gradient. Shown as grid from JS. */
                #progress
                {
                    display: none;
                    flex: 1;
                    min-width: 0;
                    grid-template-columns: auto minmax(0, 1fr);
                    column-gap: 0.75rem;
                    align-items: baseline;
                    overflow: hidden;
                    white-space: nowrap;
                    font-size: 10pt;
                    background:
                        linear-gradient(to right,
                            var(--misc-text-color) 0%,
                            var(--progress-text-peak-color) calc(var(--progress, 0%) * var(--progress-text-peak-fraction)),
                            #000 calc(var(--progress, 0%) * var(--progress-text-peak-fraction)),
                            #000 var(--progress, 0%),
                            var(--misc-text-color) var(--progress, 0%)),
                        linear-gradient(to right,
                            transparent 0%,
                            var(--progress-color) var(--progress, 0%),
                            transparent var(--progress, 0%));
                    -webkit-background-clip: text, border-box;
                    background-clip: text, border-box;
                    background-repeat: no-repeat;
                    background-size: 100% 100%, 100% 1lh;
                    color: transparent;
                    -webkit-text-fill-color: transparent;
                    /* Equal-width digits so numbers do not shift as their digits change; combined
                       with the figure-space padding in _padMetric (a figure space is one digit wide)
                       this keeps the metrics from bouncing even in a proportional font. */
                    font-variant-numeric: tabular-nums;
                }

                #stats
                {
                    /* The right column of the progress area, right-aligned, so the read stats sit at
                       the right end over the bar. Takes all the remaining width and is allowed to wrap
                       (overriding the area's nowrap), so a long read-stats string wraps within that
                       width - growing the area's height - instead of crowding the elapsed/metrics
                       text. Its glyphs are tinted by the container's text mask (see #progress). */
                    grid-row: 1;
                    grid-column: 2;
                    white-space: normal;
                    text-align: right;
                }

                /* The elapsed time and the realtime metrics (CPU, memory, disk - shown like
                   clickhouse-client does) share this one element in the left column of the progress
                   area, over the bar. Its glyphs are tinted by the container's text mask (see
                   #progress) just like the read stats. */
                #progress-text
                {
                    grid-row: 1;
                    grid-column: 1;
                }

                /* The view toggles, elapsed time, realtime metrics, and rows/bytes progress use a
                   monospace font, so the numbers line up and stay steady as they change. */
                .progress-toggle, #progress-text, #stats
                {
                    font-family: DejaVu Sans Mono, Liberation Mono, MonoLisa, Consolas, monospace;
                }

                @keyframes hourglass-animation
                {
                    0% { transform: none; }
                    25% { transform: rotate(180deg); }
                    50% { transform: rotate(180deg); }
                    75% { transform: rotate(360deg); }
                    100% { transform: rotate(360deg); }
                }
            </style>
            <span id="hourglass">&#10711;</span>
            <span id="check-mark">&#10004;</span>
            <span id="logs-toggle" class="progress-toggle">Logs</span>
            <span id="metrics-toggle" class="progress-toggle">Metrics</span>
            <div id="progress"><span id="progress-text"></span><span id="stats"></span></div>
        `);
        this._hourglass = this.shadowRoot.getElementById('hourglass');
        this._checkMark = this.shadowRoot.getElementById('check-mark');
        this._progress = this.shadowRoot.getElementById('progress');
        /// The elapsed time and the realtime metrics share this one element (see `_renderProgressLine`).
        this._progressText = this.shadowRoot.getElementById('progress-text');
        this._stats = this.shadowRoot.getElementById('stats');

        /// The Logs and Metrics toggles switch the result view between the query result and one of
        /// the streamed extras (server logs, or the extended profile-event metrics). The progress
        /// element only tracks which view is selected and announces changes via a `set-view` event;
        /// the page listener applies the view to the result element(s).
        this._logsToggle = this.shadowRoot.getElementById('logs-toggle');
        this._metricsToggle = this.shadowRoot.getElementById('metrics-toggle');
        this._view = 'result';
        this._logsToggle.addEventListener('click', () => this._toggleView('logs'));
        this._metricsToggle.addEventListener('click', () => this._toggleView('metrics'));

        this.resetResources();
    }

    /// Toggle the given view: activate it (deactivating the other toggle), or return to the result
    /// view if it is already active. Announces the new view via a `set-view` event.
    _toggleView(target)
    {
        this._view = (this._view === target) ? 'result' : target;
        this._logsToggle.classList.toggle('active', this._view === 'logs');
        this._metricsToggle.classList.toggle('active', this._view === 'metrics');
        this.dispatchEvent(new CustomEvent('set-view', { detail: { view: this._view } }));
    }

    /// Reveal the Logs toggle. Called once the query has produced at least one log line, so it is
    /// shown only when there are logs to switch to. Idempotent (reset by `resetViewToggles`).
    showLogsToggle()
    {
        this._logsToggle.style.display = 'inline-block';
    }

    /// Reveal the Metrics toggle. Called once the query has produced profile-event metrics, so it is
    /// shown only when there are metrics to show. Idempotent (reset by `resetViewToggles`).
    showMetricsToggle()
    {
        this._metricsToggle.style.display = 'inline-block';
    }

    /// Hide both view toggles and return to the result view (used when a new query starts).
    resetViewToggles()
    {
        this._view = 'result';
        for (const t of [this._logsToggle, this._metricsToggle])
        {
            t.classList.remove('active');
            t.style.display = 'none';
        }
    }

    /// Restore the shared view toggles from a tab's own state (see `syncActiveTabChrome`): reveal
    /// each toggle only if that tab produced logs / metrics, and mark the tab's selected view active.
    /// The view and toggle visibility are tab-owned, so switching tabs does not carry one tab's
    /// selection or toggle visibility onto another (see the `set-view` handler and `_markLogsAvailable`).
    setViewState(view, logsAvailable, metricsAvailable)
    {
        this._view = view;
        this._logsToggle.style.display = logsAvailable ? 'inline-block' : 'none';
        this._metricsToggle.style.display = metricsAvailable ? 'inline-block' : 'none';
        this._logsToggle.classList.toggle('active', view === 'logs');
        this._metricsToggle.classList.toggle('active', view === 'metrics');
    }

    clear()
    {
        this._hourglass.style.display = 'none';
        this._checkMark.style.display = 'none';
        this._stats.innerText = '';
        this._progress.style.display = 'none';
        this._progressText.innerText = '';
        this.clearBar();
        this.resetResources();
    }

    /// Remove the progress-bar fill, leaving the line as plain gray text. Used once the query has
    /// finished, when the bar no longer carries information but its final stats stay on screen.
    /// The value must carry the `%` unit: `--progress` is substituted into the color stops and into
    /// a `calc` of both gradients of `#progress`, and a unitless `0` is a `<number>` there, which
    /// makes the gradients - and with them the whole `background` - invalid. That drops the text
    /// mask which colors the line, and as the text itself is transparent and only shows through
    /// that mask, the entire line, final stats included, would be rendered invisible.
    clearBar()
    {
        this.style.setProperty('--progress', '0%');
    }

    /// Reset the realtime resource meters (CPU/memory/disk). CPU usage is derived from the
    /// cumulative `UserTimeMicroseconds`/`SystemTimeMicroseconds` increments in the profile-events
    /// packets, divided by the elapsed time from progress packets, like `clickhouse-client` does.
    resetResources()
    {
        this._resources_state = freshResourceState();
        /// The maximum rendered width (in characters) seen for each metric, so a value that becomes
        /// shorter is left-padded to keep its width and the text does not bounce (see `_padMetric`).
        /// The font is monospace, so one padding character equals one digit.
        this._resources_widths = {};
        this._last_elapsed_ns = 0;
        /// While the query runs the CPU/memory/disk are shown live; once it finishes only the peak
        /// memory usage is kept (the last CPU and current memory are transient).
        this._resources_final = false;
        /// Set once the query finishes; used to drop the leading "NN.N%, " from the read stats (the
        /// percentage is only meaningful while the query is still progressing towards 100%).
        this._finished = false;
        /// The elapsed time and the metrics are rendered into the single `#progress-text` element;
        /// each half is kept here and combined by `_renderProgressLine`.
        this._progress_elapsed = '';
        this._resources_text = '';
        if (this._progressText)
            this._renderProgressLine();
    }

    /// Consume a batch of profile-event objects (from a framing `profile_events` packet) and
    /// update the resource meters (see `accumulateResourceEvents` for the semantics).
    feedProfileEvents(events)
    {
        accumulateResourceEvents(this._resources_state, events);
        this.renderResourcesFrom(this._resources_state);
    }

    /// Show a (tab-owned) resource state in the shared progress line, sampling the CPU rate from
    /// its cumulative counters. Adopts the state, so subsequent renders continue from it.
    renderResourcesFrom(r)
    {
        this._resources_state = r;
        const elapsed_ns = this._last_elapsed_ns;
        const dt = elapsed_ns - r.cpu_at_ns;
        if (dt > 0)
        {
            /// Use the cumulative time/bytes consumed since the previous sample, not only the last
            /// packet's increment: a packet can arrive before a newer elapsed timestamp (dt == 0,
            /// no sample is taken), and its increment must still count towards the next sample.
            const instant = (r.cpu_ns - r.cpu_sampled_ns) / dt; /// Cores used during this interval.
            /// Light smoothing to reduce jitter, similar to the client's event-rate meter.
            r.cpu = r.cpu ? (r.cpu * 0.5 + instant * 0.5) : instant;
            r.cpu_at_ns = elapsed_ns;
            r.cpu_sampled_ns = r.cpu_ns;
        }

        this._sampleIo(r);
        this._renderResources();
    }

    /// Show a (tab-owned) resource state after a `progress` packet: samples only the IO rate, since
    /// the CPU time arrives only with `profile_events` batches and sampling it in between would see
    /// idle intervals.
    renderPayloadFrom(r)
    {
        this._resources_state = r;
        this._sampleIo(r);
        this._renderResources();
    }

    _sampleIo(r)
    {
        sampleIoRate(r, this._last_elapsed_ns);
    }

    /// Adopt a tab-owned resource state into the shared progress line on tab activation (see
    /// `syncActiveTabChrome`) and repaint the meters from it, without sampling the CPU rate: the
    /// next profile-events batch resumes sampling from the state's own cumulative counters, so a
    /// still-running background query's meter continues instead of restarting near zero.
    adoptResourceState(state)
    {
        this._resources_state = state;
        if (state.has)
            this._renderResources();
    }

    _renderResources()
    {
        const r = this._resources_state;
        if (!r.has) return;

        /// Aggregate the per-host gauges into totals and per-host maxima.
        let mem_total = 0, mem_max = 0, peak_max = 0, disk_total = 0, disk_max = 0;
        for (const name in r.hosts)
        {
            const host = r.hosts[name];
            mem_total += host.memory; mem_max = Math.max(mem_max, host.memory);
            peak_max = Math.max(peak_max, host.peak);
            disk_total += host.disk; disk_max = Math.max(disk_max, host.disk);
        }

        /// Once the query has finished, keep only the peak memory usage (like the final line of
        /// clickhouse-client) - the last CPU and current memory readings are no longer meaningful.
        if (this._resources_final)
        {
            this._resources_text = peak_max > 0 ? `${formatReadableBytes(peak_max)} RAM` : '';
            this._renderProgressLine();
            return;
        }

        /// While the query runs, show only momentary values (CPU, current memory, disk on disk);
        /// the peak is shown only after the query finishes (in the branch above). For a distributed
        /// query (many hosts), also show the maximum over hosts as "max/host", like the client.
        /// Each metric is padded to the widest it has been so the text does not bounce as values
        /// grow and shrink (e.g. CPU going from "12.3" to "9.1").
        const parts = [this._padMetric('cpu', `${Math.max(0, r.cpu).toFixed(1)} CPU`)];
        if (mem_total > 0) parts.push(this._padMetric('ram', `${formatReadableBytes(mem_total)} RAM`));
        if (mem_max < mem_total) parts.push(this._padMetric('ram_max', `${formatReadableBytes(mem_max)} max/host`));
        if (disk_total > 0) parts.push(this._padMetric('disk', `${formatReadableBytes(disk_total)} disk`));
        if (disk_max < disk_total) parts.push(this._padMetric('disk_max', `${formatReadableBytes(disk_max)} max/host`));
        /// Live IO rate. A small rate is mostly the progress packets themselves, so it is not shown.
        if (r.io >= 1e6) parts.push(this._padMetric('io', `${formatReadableBytes(r.io)}/s IO`));

        this._resources_text = parts.join(', ');
        this._renderProgressLine();
    }

    /// Render the single progress-bar line combining the elapsed time and the realtime metrics
    /// (two figure spaces apart), and reveal the progress bar when there is anything to show.
    _renderProgressLine()
    {
        const elapsed = this._progress_elapsed || '';
        const metrics = this._resources_text || '';
        const separator = (elapsed && metrics) ? '\u2007' : ''; /// a single figure space (does not collapse); metric padding adds any extra
        this._progressText.textContent = elapsed + separator + metrics;
        if (elapsed || metrics)
            this._progress.style.display = 'grid';
    }

    /// Left-pad a metric string with non-breaking spaces so its width never shrinks below the widest
    /// it has been (per `key`). This stops the realtime metrics from bouncing left/right as numbers
    /// change width; the monospace font makes a padding space exactly one digit wide.
    _padMetric(key, str)
    {
        const widths = this._resources_widths;
        const width = Math.max(widths[key] || 0, str.length);
        widths[key] = width;
        return '\u2007'.repeat(width - str.length) + str; /// pad with figure spaces (one digit wide, non-collapsing)
    }

    start()
    {
        this._checkMark.style.display = 'none';
        this._hourglass.style.display = 'inline-block';
        this.resetViewToggles();
        /// Reset the metric-width debouncing (see _padMetric) for every new query, so a new query's
        /// CPU/RAM numbers are laid out fresh and not left-padded to the previous query's widths.
        this._resources_widths = {};
    }

    finish()
    {
        this._hourglass.style.display = 'none';
        this._checkMark.style.display = 'inline-block';
        /// Collapse the resource line to the peak memory usage now that the query is done.
        this._resources_final = true;
        /// Drop the now-meaningless leading "NN.N%, " from the read stats (the query reached 100%).
        this._finished = true;
        this._stats.innerHTML = trustedHTML(this._stats.innerHTML.replace(/^\d+(\.\d+)?%,\s*/, ''));
        this._renderResources();
    }

    /// The query was cancelled (Stop): stop the spinner without showing the success check mark,
    /// and collapse the resource line to the peak memory usage, keeping whatever was shown so far.
    stop()
    {
        this._hourglass.style.display = 'none';
        this._checkMark.style.display = 'none';
        this._resources_final = true;
        this._renderResources();
    }

    updateProgress(progress)
    {
        /// The framing format's progress packet omits zero fields, so a missing field must read as 0
        /// (not NaN) - otherwise "Read NaN rows, NaN" is shown before the first rows are processed.
        const rows = +progress.read_rows || 0;
        const bytes = +progress.read_bytes || 0;
        const total_rows = +progress.total_rows_to_read || 0;
        const elapsed_ns = +progress.elapsed_ns || 0;

        /// Remembered for CPU-usage computation from the profile-events packets.
        if (elapsed_ns) this._last_elapsed_ns = elapsed_ns;

        let formatted_rows = formatReadableRows(rows);
        let formatted_bytes = formatReadableBytes(bytes);

        const rps = rows * 1e9 / elapsed_ns;
        const bps = bytes * 1e9 / elapsed_ns;

        let formatted_rps = formatReadableRows(rps) + '/sec';
        let formatted_bps = formatReadableBytes(bps) + '/sec';

        if (rows >= 1e11) { formatted_rows = `<b>${formatted_rows}<\/b>`; }
        if (bytes >= 1e12) { formatted_bytes = `<b>${formatted_bytes}<\/b>`; }
        if (rps >= 1e10) { formatted_rps = `<b>${formatted_rps}<\/b>`; }
        if (bps >= 1e10) { formatted_bps = `<b>${formatted_bps}<\/b>`; }

        let text = '';

        /// Don't show the read progress until something has actually been read (avoids a useless
        /// "Read 0 rows, 0.00 B" before the query starts producing progress).
        if (rows || bytes)
        {
            if (total_rows && !this._finished) { text += (100 * Math.min(1.0, rows / total_rows)).toFixed(1) + '%, '; }

            text += `Read ${formatted_rows} rows, ${formatted_bytes}`;

            if (rps > 1e6) { text += ` (${formatted_rps}, ${formatted_bps})`; }
        }

        this._stats.innerHTML = trustedHTML(text);

        this.style.setProperty('--progress',
            rows && total_rows ? (100 * rows / total_rows) + '%' : '0%');
    }

    updateText(rowCount, elapsedNs, incomplete)
    {
        let progress_text = '';
        if (rowCount)
        {
            progress_text += `${rowCount}${incomplete ? '+' : ''} rows in result`;
            if (elapsedNs) progress_text += ', ';
        }
        if (elapsedNs) { progress_text += `${(elapsedNs / 1e9).toFixed(2)} sec.`; }
        this._progress_elapsed = progress_text;
        this._renderProgressLine();
    }
}
customElements.define('query-progress', QueryProgressElement);


/// Per-column color coding modes chosen by the user, keyed by column name. Only columns with
/// an explicit (non-default) choice are stored. These modes are PER NOTEBOOK CELL: each cell keeps
/// its own `colorModes` object (see `makeQueryCell`), and its result element(s) hold the same
/// object via `_colorModes`, so a toggle in one cell (or tab) never repaints another cell's
/// columns, while the several tables of one cell's "Run all" stay in sync. They are persisted with
/// the cell's result snapshot and mirrored into the URL / history for the active cell.
///
/// Names of the columns the user pinned are kept the same way, as a set (`{name: true}`) in each
/// cell's `pinnedColumns`. A pinned column sticks to the left/right edge of the result while it is
/// scrolled horizontally instead of scrolling away; several pinned columns stack against the edge.

/// ----- Result shape (sorting, filtering, pagination) --------------------------------------------
/// The sort, the per-column filters and the page a result is shown in are the RESULT SHAPE. Unlike
/// the color modes and the pinned columns above, this is not display state: it is sent as the
/// query-construction settings (`order`, `filter`, `limit` + `page`), which the server materializes
/// by wrapping the query as a derived table with an outer `ORDER BY` / `WHERE` / `LIMIT`, so the rows
/// themselves come back shaped and every change re-runs the query. Like them it belongs to ONE
/// notebook cell - the one whose result it shapes (see `makeQueryCell`):
///
///   `cell.sortColumns` - ORDERED array of `{name, desc}`, one per sort key, in `ORDER BY` order;
///   `cell.filters`     - column name -> filter SUFFIX, the predicate text that follows the quoted
///                       column name (`> 100`, `IS NULL`, `LIKE '%a%'`), so one representation serves
///                       the header input, the cell menus, the header display and the URL;
///   `cell.pagination`  - `{page, size}`; `page` 0 means pagination is not active.
///
/// All three are shared by reference with that cell's result element(s) (`_sortColumns` / `_filters`
/// / `_pagination`) and are therefore always mutated IN PLACE, and all three are persisted with the
/// cell's result snapshot; the active cell's are mirrored into the URL / history. They are bound to
/// ONE statement (`cell.shapeQuery`, see `shapeQueryKey`) run in ONE context (`cell.shapeContext`, see
/// `shapeContextKey`), because they name the columns of that statement's result - which the selected
/// database, the connection and the query parameters take part in deciding.

/// Validate a `sort_columns` payload read back from a URL, a history entry, or a stored snapshot
/// into the in-memory shape. Anything malformed is dropped rather than trusted: the value ends up in
/// an `ORDER BY` of the next request. Duplicate columns are dropped too - a repeated `ORDER BY` key
/// is a no-op for the server, but the header arrows assume one entry per column.
function sanitizeSortColumns(value) {
    if (!Array.isArray(value)) { return []; }
    const out = [];
    const seen = new Set();
    for (const entry of value) {
        if (!entry || typeof entry.name !== 'string' || entry.name === '' || seen.has(entry.name)) { continue; }
        seen.add(entry.name);
        out.push({ name: entry.name, desc: !!entry.desc });
    }
    return out;
}

/// Validate a `filters` payload the same way: a plain object of column name -> non-empty suffix
/// string. The suffixes are user-authored SQL, passed to the server as written (a bad one is reported
/// by the server like any other syntax error), but the SHAPE of the payload is checked here so a
/// malformed URL cannot make the header controls or the request builder throw.
function sanitizeFilters(value) {
    const out = {};
    if (!value || typeof value !== 'object' || Array.isArray(value)) { return out; }
    for (const [name, suffix] of Object.entries(value)) {
        if (name === '' || typeof suffix !== 'string' || suffix.trim() === '') { continue; }
        out[name] = suffix;
    }
    return out;
}

/// Validate a `{page, size}` pagination payload. `page` 0 (the default) means pagination is not
/// active; an active page needs a positive size, since the page is translated into `limit` + `page`
/// and the server rejects `page` without `limit`. Anything else resolves to "not active" rather than
/// to a request that cannot run.
/// Both values are required to be FINITE integers: a URL or a history entry can carry `Infinity` or
/// an overflowing literal like `1e309`, and `Number` turns both into `Infinity`, which no comparison
/// against a lower bound rejects. An infinite page would make `renderPagination` loop forever, and an
/// infinite size would be sent as `limit=Infinity`.
function sanitizePagination(value) {
    const page = Math.floor(Number(value && value.page));
    const size = Math.floor(Number(value && value.size));
    if (!Number.isFinite(page) || !Number.isFinite(size) || page < 1 || size < 1) { return { page: 0, size: 0 }; }
    return { page, size };
}

/// Quote a column name as a ClickHouse identifier. Back-quoting (with the `\` escapes the lexer
/// accepts inside back-quotes) is what makes an arbitrary result column name - `count()`, `a + b`,
/// a name with a space - usable as a sort or filter key: `order` and `filter` take full expressions,
/// so the name is passed as a quoted identifier rather than through the simpler `sort` setting, which
/// accepts bare identifiers only.
function backQuoteIdentifier(name) {
    return '`' + name.replace(/\\/g, '\\\\').replace(/`/g, '\\`') + '`';
}

/// Quote a value as a ClickHouse string literal.
function quoteStringLiteral(value) {
    return "'" + String(value).replace(/\\/g, '\\\\').replace(/'/g, "\\'") + "'";
}

/// Escape the `LIKE` pattern metacharacters in a value, so a substring filter built from a cell
/// matches that value literally: a `%` or `_` inside it must not act as a wildcard. The
/// escape character of the pattern language is `\`, which therefore has to be escaped too; the result
/// is then quoted as an ordinary string literal (which escapes those backslashes again).
function escapeLikePattern(value) {
    return String(value).replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
}

/// The `ORDER BY` expression list for a sort, as the `order` setting takes it, or '' for no sort.
function sortOrderExpression(sortColumns) {
    if (!Array.isArray(sortColumns) || sortColumns.length === 0) { return ''; }
    return sortColumns.map(entry => backQuoteIdentifier(entry.name) + (entry.desc ? ' DESC' : ' ASC')).join(', ');
}

/// The `WHERE` expression for the per-column filters, as the `filter` setting takes it, or '' for no
/// filter. Each column contributes its quoted name followed by its suffix, parenthesized so a suffix
/// containing `OR` cannot swallow the neighbouring columns, and the columns are combined with `AND`.
function filterExpression(filters) {
    const parts = [];
    for (const [name, suffix] of Object.entries(filters || {})) {
        if (typeof suffix !== 'string' || suffix.trim() === '') { continue; }
        parts.push('(' + backQuoteIdentifier(name) + ' ' + suffix.trim() + ')');
    }
    return parts.join(' AND ');
}

/// The identity the result shape is bound to: the producing statement, up to the trailing delimiter
/// and surrounding whitespace. A shape names the columns of one specific result, so it must not leak
/// onto a different statement - an `ORDER BY` or `WHERE` on a column that statement does not have is
/// an error, not a no-op - and `resolveShapeForRun` drops it whenever the statement about to run is
/// not the one the shape was made on.
///
/// The normalization is needed because the two launch paths spell the same statement differently:
/// `getQueryUnderCursor` returns it with its trailing `;` and whitespace, `splitAllQueries` returns
/// it trimmed, and a run started from the result view goes through the latter (the previous run left
/// the statement selected in the editor). A trailing `;` after trimming is always the statement
/// delimiter: a `;` inside a string literal or a comment cannot be the last character of a
/// syntactically complete statement.
function shapeQueryKey(query) {
    return String(query === undefined || query === null ? '' : query).trim().replace(/;+\s*$/, '').trim();
}

/// The rest of the identity a shape is bound to: the statement TEXT alone does not determine the
/// columns of its result. `SELECT * FROM events` names a different table after the database selection
/// changes, `SELECT * FROM {tbl:Identifier}` after a parameter is edited, and either can name a
/// different table on a different server or under a different user. A shape carried across such a
/// change would put an `ORDER BY` or a `WHERE` on a column the new result may not have - or, worse,
/// silently shape a different table - so the run context is part of what the shape is bound to and a
/// change of it drops the shape exactly like a change of the statement.
///
/// Built from the values a run is launched with (`postSingle`'s snapshotted database, connection and
/// parameters), never from the live inputs, so it describes the run that produced the result. The
/// parameters are sorted so an unordered rebuild of the same bindings is the same context.
function shapeContextKey(database, url, user, params) {
    const entries = Object.entries(params || {}).map(([name, value]) => [String(name), String(value)]);
    entries.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
    return JSON.stringify([database ?? null, url ?? null, user ?? null, entries]);
}

/// Apply a click on one of a column's sort arrows to a sort list, IN PLACE (the list is the owning
/// cell's `sortColumns`, aliased by its result element(s), so it must not be replaced).
///
///  - the arrow of the already active direction deactivates it, dropping only this column: the other
///    keys of a multi-column sort are kept, since the click says nothing about them;
///  - the arrow of the other direction replaces the active one on this column;
///  - without Shift the column becomes the only sort key, so activating a sort on one column
///    deactivates every other one; with Shift the column is appended after the keys already in effect,
///    or keeps its position when only its direction changes.
function applySortToggle(list, name, desc, shift) {
    const index = list.findIndex(entry => entry.name === name);
    if (index >= 0 && list[index].desc === desc) {
        list.splice(index, 1);
    } else if (index >= 0 && shift) {
        list[index].desc = desc;
    } else {
        if (!shift) { list.length = 0; }
        list.push({ name, desc });
    }
}

/// Stop paginating, IN PLACE (the object is aliased - see the note above). Changing the sort or a
/// filter changes WHICH rows the result has and in what order, so the page the user was on no longer
/// denotes the same slice of it: the result goes back to its first (unpaginated) page rather than to
/// an arbitrary offset into different rows.
function resetPagination(pagination) {
    pagination.page = 0;
    pagination.size = 0;
}

/// Clear a cell's whole result shape, IN PLACE (see the aliasing note above).
function clearResultShape(cell) {
    cell.sortColumns.length = 0;
    for (const name of Object.keys(cell.filters)) { delete cell.filters[name]; }
    resetPagination(cell.pagination);
}

/// The query-construction URL parameters that give a run its result shape: the sort as `order`, the
/// per-column filters as `filter`, and the selected page as `limit` + `page` (`page` is sugar over
/// `offset`, which the server computes as `limit * (page - 1)`; it rejects `page` without `limit`,
/// which `sanitizePagination` guarantees). Empty when the cell has no shape, so an unshaped run sends
/// nothing extra.
function shapeUrlParams(cell) {
    let params = '';
    const order = sortOrderExpression(cell.sortColumns);
    if (order) { params += '&order=' + encodeURIComponent(order); }
    const filter = filterExpression(cell.filters);
    if (filter) { params += '&filter=' + encodeURIComponent(filter); }
    if (cell.pagination.page >= 1 && cell.pagination.size >= 1) {
        params += '&limit=' + encodeURIComponent(cell.pagination.size);
        params += '&page=' + encodeURIComponent(cell.pagination.page);
    }
    return params;
}

/// The shape parameters for a run of `query` in `cell`, dropping a shape that belongs to a different
/// statement (see `shapeQueryKey`) and re-binding the cell's shape to the statement now being run.
/// `context` is the run's `shapeContextKey`; a shape whose recorded context is a DIFFERENT one belongs
/// to another database/connection/parameter binding and is dropped too. A `null` recorded context
/// means the shape was restored from a URL, which carries no context of its own: it adopts the context
/// of the run that re-applies it, and only a change AFTER that drops it. (A shape restored from a
/// stored snapshot is NOT unbound: the snapshot records the context that produced its rows, and the
/// restore re-binds the shape to it - see `snapshotShapeContext`.)
function resolveShapeForRun(cell, query, context = null) {
    const bound_context = cell.shapeContext ?? null;
    if (shapeQueryKey(cell.shapeQuery) !== shapeQueryKey(query)
        || (bound_context !== null && bound_context !== context)) {
        clearResultShape(cell);
        cell.shapeQuery = query;
    }
    cell.shapeContext = context;
    return shapeUrlParams(cell);
}

/// The run context a result snapshot's shape is re-bound to when the snapshot is restored (a reload,
/// a tab reopened from IndexedDB, Back/Forward). The snapshot records the database, the connection
/// and the parameters its rows were produced with, and the restored shape names the columns of THAT
/// result: binding it to the recorded context - rather than leaving it unbound to adopt the next
/// run's - makes a run after a database/connection/parameter change drop it, exactly as it would have
/// before the reload, instead of shaping a different result (`SELECT * FROM {tbl:Identifier}` sorted
/// on a column of `hits` must not send that `ORDER BY` into `visits` after the parameter is edited).
/// The unbound `null` context, which adopts the run that re-applies the shape, remains only for a
/// shape restored from a URL, which records no context of its own; a snapshot that never recorded a
/// producing query stays unbound too, but such a snapshot carries no shape either.
function snapshotShapeContext(result) {
    if (!result || result.query == null) { return null; }
    return shapeContextKey(result.database ?? null, result.url ?? null, result.user ?? null, result.params || {});
}

/// The names a result header carries more than once. A result can legitimately repeat a name -
/// `SELECT 1 AS x, 2 AS x`, a join of tables sharing column names, a `SELECT *` expansion - but
/// sorting and filtering identify a column by its output NAME (the `order` / `filter` settings name
/// the columns of the wrapped result), so two columns sharing a name cannot be told apart by the
/// request: a click on either header could only shape "the" column of that name, which either acts
/// on an ambiguous key or on the wrong column. The sort and filter controls are therefore not
/// offered on such columns at all (fail closed), while the uniquely named columns keep theirs.
function duplicateColumnNames(header) {
    const seen = new Set();
    const duplicates = new Set();
    for (const elem of header || []) {
        if (seen.has(elem.name)) { duplicates.add(elem.name); } else { seen.add(elem.name); }
    }
    return duplicates;
}

/// Whether the sort and filter controls are worth offering on a result at all. A result of at most
/// one row on its first page has nothing to sort and nothing to filter: any order of a single row is
/// the same order, and a filter on it can only keep it or drop it, so the controls could do nothing
/// but re-run the query for the same rows - and an empty result has not even a row to drop. They are
/// therefore not offered there, for the same reason the colorize toggles are not (see
/// `_updateColorizeToggleVisibility`): with no more than one row there is nothing to compare either.
///
/// Two single-row results are exempted, because there the controls are the only way back:
///  - one the user has already shaped (`has_shape`), whose sort must stay reversible and whose
///    filter must stay clearable - a filter matching a single row is exactly how a long result
///    becomes a short one, and taking the controls away with it would strand the user with it on;
///  - one CUT OFF at the display limit (`incomplete`), which is the first page of a longer result:
///    the page size is capped by the cell budget, so a very wide result can be cut to a single row,
///    and the rows past it are precisely what sorting and paging are there to reach.
function resultIsWorthShaping(row_count, incomplete, has_shape) {
    return !!has_shape || !!incomplete || row_count > 1;
}

/// Commit a result-shape change made in `el`'s result view - a sort, a filter, a page - by persisting
/// it and re-running the query so the server returns the newly shaped result.
///
/// The re-run goes through the ordinary launch path (`postOne`, exactly as Ctrl+Enter does) rather
/// than resubmitting the recorded producing query, so it is bound to the editor, the history and the
/// parameters the same way every other run is - there is no second, differently-behaving way to
/// execute a query. The statement that path picks is the one that produced this result whenever the
/// editor still holds it (the previous run left it selected), which is the case for a click in the
/// result view; if the editor has been edited since, the edit is what runs, and `resolveShapeForRun`
/// then drops the shape as belonging to a statement that is no longer there.
function commitResultShape(el) {
    const cell = el._ownerCell;
    const tab = cell && cell.tab;
    if (!tab) { return; }
    /// Bind the shape to the exact statement whose result was acted on, so the launch below applies it.
    cell.shapeQuery = el._queryText;
    /// Only the active tab's panel is visible, so a click can only ever come from it; the launch acts
    /// on the active tab, so refuse to launch anything for a background tab rather than run the wrong
    /// one. Nothing runs then, so the chosen shape is persisted here instead, and applies to that
    /// cell's next run.
    if (tab.id !== activeTabId) { persistResultShape(cell); return; }
    /// Every cell's result is on screen in notebook mode, so the click can come from a cell the
    /// editor is not docked in - and it is THAT cell's result that is being shaped. Hand it the
    /// editor first (exactly what its header's run action does) and launch there; one run at a time
    /// per tab, so an in-flight run of another cell is ended first.
    if (activeCell(tab) !== cell) {
        setActiveCell(tab, cell.id).then(activated => {
            if (!activated) return;
            cancelTabRun(tab);
            postOne();
        });
        return;
    }
    cancelTabRun(tab);
    /// The launched run persists the shape once it has resolved WHICH shape applies to the statement
    /// it actually runs (see `resolveShapeForRun` in `postSingle`), so a shape the run drops is never
    /// stamped into the URL or the history entry: a `Stop` or a reload in between would otherwise
    /// leave it there, to be rebound to an unrelated query on the next load.
    postOne();
}

/// How many streamed server log lines a result retains, and how many of them are built into the DOM
/// per animation frame. The retention budget covers the rendered lines AND the ones still queued for
/// the next frame (see `appendLog` and `_flushLogs`), so a high-volume stream cannot hold two full
/// budgets at once; the per-frame chunk is also the queue's floor, so the newest lines always get
/// through and displace the oldest rendered ones.
const MAX_LOG_DOM_LINES = 100000;
const MAX_LOG_LINES_PER_FRAME = 1000;

/// The inner HTML of a long integer, with its digits split into groups of three by an empty element
/// (see `.num-sep`) instead of a separator character, so the grouping is only a gap in the painted
/// number and the text of the cell is still nothing but the digits. Mirrors `clickhouse-client` in
/// grouping from the right; the caller decides what is long enough to group, and passes digits only
/// (nothing here is escaped).
function digitGroupsHTML(digits)
{
    /// The leading group is the short one: 1 234 567, not 123 456 7.
    const head = digits.length % 3 || 3;
    const groups = [digits.slice(0, head)];
    for (let i = head; i < digits.length; i += 3) { groups.push(digits.slice(i, i + 3)); }
    return groups.join('<span class="num-sep"></span>');
}

class QueryResultElement extends HTMLElement
{
    static _loadVizPromise = null;
    static _vizInstance = null;
    static _loadUplotPromise = null;

    /// The glyph used to render SQL NULL values (superscript "NULL").
    static _NULL_TEXT = 'ᴺᵁᴸᴸ';

    /// The header and cell icons, as inline SVG in one weight and one 24x24 grid, so they render at
    /// the same size and stroke themselves in the surrounding text color. Emoji (a pushpin and a
    /// rainbow) used to stand in for the first two: they sat visibly larger than the line-art icons
    /// beside them, and being colour glyphs they could take no text color, so marking them as active or
    /// muted needed a filter of their own rather than the color every other control uses.
    static _PIN_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="12" y1="17" x2="12" y2="22"/><path d="M5 17h14v-1.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V6h1a2 2 0 0 0 0-4H8a2 2 0 0 0 0 4h1v4.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24Z"/></svg>';
    static _PALETTE_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.93 0 1.65-.75 1.65-1.69 0-.44-.18-.83-.44-1.12a1.6 1.6 0 0 1-.44-1.13c0-.92.75-1.66 1.67-1.66h2c3.05 0 5.56-2.51 5.56-5.56C22 6.01 17.46 2 12 2Z"/><circle cx="6.5" cy="12.5" r="1.5" fill="currentColor" stroke="none"/><circle cx="9.5" cy="7.5" r="1.5" fill="currentColor" stroke="none"/><circle cx="14.5" cy="7.5" r="1.5" fill="currentColor" stroke="none"/><circle cx="17.5" cy="12" r="1.5" fill="currentColor" stroke="none"/></svg>';
    static _FUNNEL_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="22 3 2 3 10 12.46 10 19 14 21 14 12.46 22 3"/></svg>';
    static _PLAY_ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor" stroke="none"><polygon points="5 3 19 12 5 21 5 3"/></svg>';

    /// The comparisons a cell menu offers for an ordered value - a number, a date or a time.
    static _COMPARISON_OPERATORS = ['=', '!=', '>', '<', '>=', '<='];

    /// A cell whose value is longer than this offers no filter menu: a filter on a whole paragraph is
    /// not something anyone means to click, and the operator labels would sit under an unreadable
    /// tooltip. The header input still accepts any expression for such a column.
    static _MAX_CELL_FILTER_LENGTH = 100;

    /// How close to the edge of the window the cell comparison menu may come before it is nudged back
    /// on screen (see `_positionCellFilterMenu`).
    static _MENU_VIEWPORT_MARGIN = 4;

    /// How many pages before the current one the pager lists. The number of pages is unknown (counting
    /// the rows would mean a second query), so the pager shows a window ending one page after the
    /// current one, plus an ellipsis for everything beyond it.
    static _PAGER_PREVIOUS_PAGES = 10;

    constructor()
    {
        super();
        this.attachShadow({ mode: 'open' });
        this.shadowRoot.innerHTML = trustedHTML(`
            <style>
                *
                {
                    box-sizing: border-box;
                }

                :host
                {
                    display: block;
                    outline: none;
                }

                /* Show a focus ring only for keyboard focus (Tab), not when a cell
                   click programmatically focuses the table. */
                :host(:focus-visible)
                {
                    outline: 2px solid var(--link-color);
                    outline-offset: -2px;
                }

                .monospace
                {
                    font-family: DejaVu Sans Mono, Liberation Mono, MonoLisa, Consolas, monospace;
                }

                .shadow
                {
                    box-shadow: 0 0 1rem var(--shadow-color);
                }

                ::selection
                {
                    color: var(--selection-color);
                    background-color: var(--selection-background-color);
                }

                a, a:visited
                {
                    color: var(--link-color);
                    text-decoration: none;
                }

                #data_div
                {
                    /* Notebook cells tighten this gap by setting --result-top-margin, because
                       there the result sits right under its own cell editor. */
                    margin-top: var(--result-top-margin, 1rem);
                    background-color: var(--element-background-color);
                    /* Normally the PAGE scrolls the table. A notebook cell instead bounds the
                       table itself (--result-max-height) and scrolls inside it, so the scrollbar
                       belongs to the table rather than to a wrapper around it, and the sticky
                       header sticks to the table's own top edge. */
                    max-height: var(--result-max-height, none);
                    /* A table wider than its cell is capped here rather than widening the page, so
                       a bounded table scrolls on BOTH axes inside itself. #data_div.fixed sizes to
                       the table (width: fit-content), which without this cap makes the whole page
                       scroll sideways for one wide result. */
                    max-width: var(--result-max-width, none);
                    overflow: var(--result-overflow, visible);
                    /* Thin scrollbars, matching the database panel and the expanded-cell view: a
                       result pane is a quarter of the viewport tall, so a full-width scrollbar would
                       take a noticeable bite out of it. No-op unless the table is bounded, which is
                       the only case where it scrolls at all. */
                    scrollbar-width: thin;
                    scrollbar-color: var(--border-color) transparent;
                }

                #data_div.fixed
                {
                    width: fit-content;
                }

                #data-table
                {
                    width: 100%;
                    border-spacing: 0;
                    background-color: var(--element-background-color);
                    border-collapse: collapse;
                }

                #data-table.fixed
                {
                    table-layout: fixed;
                    width: var(--table-width);
                }

                #data-unparsed
                {
                    width: fit-content;
                    background-color: var(--element-background-color);
                    margin-top: 0rem;
                    padding: 0.25em 0.5em;   /* scales with the font; see .cell-content */
                    display: none;
                    /* Bounded and scrolled inside itself in a notebook cell, exactly like a table
                       (see #data_div), so a cell's height applies whatever the result's format is. */
                    max-height: var(--result-max-height, none);
                    max-width: var(--result-max-width, none);
                    overflow: var(--result-overflow, visible);
                    scrollbar-width: thin;
                    scrollbar-color: var(--border-color) transparent;
                }

                #image
                {
                    display: none;
                    margin-top: 1rem;
                    max-width: 100%;
                    background-color: var(--element-background-color);
                }

                /* A vector image (the SVG of the Chart format) takes the whole width of the result
                   and keeps its proportions, so it is resized along with the window.
                   (No backticks here: this style sheet is inside a template literal.) */
                #image.vector
                {
                    width: 100%;
                    height: auto;
                }

                td
                {
                    background-color: var(--element-background-color);
                    max-width: 40vw;
                    padding: 0; /* Padding is on .cell-content instead */
                    border: 1px solid var(--border-color);
                    white-space: pre;
                    vertical-align: top;
                }

                /* The selected cell receives keyboard focus; selection is shown by
                   the .td-selected class, so suppress the default focus outline. */
                td:focus
                {
                    outline: none;
                }

                /* Inner div limits cell height to 3 lines; expands on selection */
                .cell-content
                {
                    /* em, not rem: the padding scales with the table's font, so a result shown at a
                       smaller size (a notebook cell) tightens instead of keeping the padding of a
                       full-size table. Identical to the old 0.25rem/0.5rem at the default size. */
                    padding: 0.25em 0.5em;
                    max-height: 3lh;
                    overflow: hidden;
                }

                /* A single-value result (one row, one column, e.g. SHOW CREATE TABLE) is shown
                   with its full height, so the whole value is visible without selecting the cell.
                   The rule is scoped to unselected cells: once the cell is selected it falls back
                   to the .td-selected behavior below, which keeps it bounded to 50vh and scrolling
                   internally instead of expanding into an unbounded absolutely-positioned overlay.
                   Only the vertical clamp is dropped (max-height: none): the base "overflow: hidden"
                   is kept so that with "white-space: pre" a long single line (e.g. SELECT repeat('x', 100000))
                   is still clipped horizontally at the 40vw cell cap instead of painting across the page.
                   With no max-height the box grows to the full content height, so nothing is clipped vertically.
                   No backticks in this comment: this style block lives inside a JS template literal. */
                #data-table.single-value td:not(.td-selected) .cell-content
                {
                    max-height: none;
                }

                /* An empty element inserted between the digit groups of a long number: a gap a
                   quarter of a digit wide, so that a long number reads as 1 234 567 while remaining
                   a single run of digits - selecting the number, or copying the cell, yields the
                   digits alone, which a real separator character (a thin space) would not.
                   Inline-block, because a width does not apply to an inline box, and in ch units,
                   which in this monospace font is exactly the width of one digit.
                   No backticks in this comment: this style block lives inside a JS template literal. */
                .num-sep
                {
                    display: inline-block;
                    width: 0.25ch;
                }

                .right
                {
                    text-align: right;
                }

                /* With border-collapse the TABLE paints the cell borders, and a stuck (sticky)
                   header does not carry them along: its top border stays behind with the table and
                   the row scrolling underneath shows through that one-pixel line. Draw the top
                   border on the cell itself, so it travels with the header and covers the line —
                   the same reason td.pinned-column draws its side edges with a shadow. Only a
                   bounded table needs it (its header sticks to the table's own top edge, with
                   nothing above); elsewhere this strip is transparent and the table's own border
                   shows as usual. */
                th::before
                {
                    content: '';
                    position: absolute;
                    top: -1px;
                    /* Reaches 1px to the left to cover the vertical border shared with the previous
                       cell, so the strips of adjacent headers tile into one line. It must NOT reach
                       past the right edge: that pixel lands outside the table and a bounded table
                       counts it as scrollable overflow, offering a one-pixel horizontal scroll on a
                       table that otherwise fits exactly. */
                    left: -1px;
                    right: 0;
                    height: 1px;
                    background-color: var(--result-header-border, transparent);
                }

                th
                {
                    position: sticky;
                    /* Slightly above the scrollport by default, so the table's top border does not
                       leave a seam against the page. A bounded table sets this to 0 instead: it
                       sticks flush with its own top edge and carries its border along (th::before),
                       so there is nothing to hide. */
                    top: var(--result-header-top, -0.5rem);
                    padding: 0.25em 0.5em;   /* scales with the font; see .cell-content */
                    text-align: center;
                    /* Top, not the middle a table cell aligns to by default: one column carrying a
                       filter makes the whole header row taller, and centring would then push every
                       other column's name down into the middle of it, away from the icons (which are
                       positioned against the first line) and out of line with the names beside it. */
                    vertical-align: top;
                    background-color: var(--table-header-color);
                    border: 1px solid var(--border-color);
                    /* The height of a header cell showing nothing but the column name: the line box the
                       name occupies plus the padding above and below. A header grows past this when its
                       column carries a filter, shown - or edited - on a second line under the name, and
                       the two things anchored to the FIRST line stay where they are when it does: the
                       icons, centred on it, and the resizer, which covers exactly it. Both would
                       otherwise slide down into the filter's line. In rem, so they track the header's
                       inherited font size.
                       No backticks in this comment: this style block lives inside a JS template literal. */
                    --header-first-line: 1.75rem;
                    --header-icon-top: calc(var(--header-first-line) / 2);
                }

                th .name
                {
                    display: block;
                    overflow: hidden;
                    text-overflow: ellipsis;
                }

                .type-hint
                {
                    display: none;
                    position: absolute;
                    user-select: none;
                    left: 0;
                    top: -1px;
                    font-size: 75%;
                    font-weight: normal;
                    color: var(--misc-text-color);
                    background: var(--element-background-color);
                    max-height: 5em;
                    white-space: pre;
                }

                /* By default the hint hangs above the header, over whatever is on the page there.
                   A bounded table (see --result-max-height) scrolls inside itself, so its sticky
                   header sits at the very top of the scroller and there is nothing above it but the
                   clipping edge. Such a table hangs the hint the other way instead — just below the
                   header, over the first rows, which it covers with its opaque background — so the
                   header keeps its ordinary height: --result-hint-shift drops the upward shift and
                   --result-hint-top moves the hint under the header cell. */
                thead .type-hint
                {
                    top: var(--result-hint-top, -1px);
                    transform: var(--result-hint-shift, translateY(-100%));
                }

                th:hover .type-hint
                {
                    display: inline-block;
                }

                /* The column-width grab strip, down the right edge of the header. Only as tall as the
                   name line, not the whole cell: a header grown for a filter would otherwise lay this
                   strip over the filter input, which overflows the cell to the right in a narrow column
                   - hovering the input would light the resizer up, and the input's right end (the apply
                   button) would sit underneath it. */
                .resizer
                {
                    position: absolute;
                    top: 0;
                    right: -0.3rem;
                    width: 0.5rem;
                    cursor: col-resize;
                    user-select: none;
                    height: var(--header-first-line);
                }

                /* The grip straddles the column boundary, so the LAST column's grip sticks out past
                   the table's right edge. Harmless while the page scrolls the table, but a bounded
                   table (see --result-max-height) counts it as scrollable overflow and would offer a
                   few pixels of horizontal scroll on a table that otherwise fits exactly. Such a
                   table pulls the last grip inside; it stays the same width, just not overhanging. */
                th:last-child .resizer
                {
                    right: var(--result-last-resizer-right, -0.3rem);
                }

                .resizer:hover, .resizer-dragging
                {
                    border-radius: 0.25rem;
                    background-color: var(--border-color-selected);
                }

                /* Icon in a column header to switch the color coding mode. On devices with a hovering
                   pointer it appears only while the header is hovered, so it stays out of the way
                   otherwise - except on a column that carries an explicit color mode, which keeps it
                   shown as the indicator of that mode. Sits at the left, right next to the pin toggle:
                   both of these only change how the result is DISPLAYED, so they form the left cluster,
                   while the two that re-run the query - the filter and the sort - form the right one. */
                .colorize-toggle
                {
                    display: none;
                    position: absolute;
                    top: var(--header-icon-top);
                    /* Right next to the pin: its own offset, plus the width of its icon, plus the gap
                       the icons of the right-hand cluster keep between themselves. */
                    left: calc(0.35rem + 0.85em + 0.3rem);
                    transform: translateY(-50%);
                    cursor: pointer;
                    line-height: 1;
                    user-select: none;
                }

                th:hover .colorize-toggle,
                th.keep-colorize-toggle .colorize-toggle
                {
                    display: inline-block;
                }

                /* A table that does not scroll horizontally has no pin toggle - pinning is meaningless
                   there - so the colorize icon takes the left edge itself instead of leaving a hole
                   where the pin would have been. */
                #data-table:not(.has-hscroll) .colorize-toggle
                {
                    left: 0.35rem;
                }

                /* Touch / coarse-pointer devices have no hover, and a hidden (display: none) icon is
                   not hit-testable: a tap would land on the th, never reaching the icon's click
                   handler, so the color switch could not be activated at all. Keep the icon always
                   visible there, which makes it directly tappable. */
                @media (hover: none), (pointer: coarse)
                {
                    .colorize-toggle
                    {
                        display: inline-block;
                    }
                }


                /* Icon at the left side of a column header to pin/unpin the column. Pinning is only
                   meaningful when the table is wider than the viewport (i.e. it can be scrolled
                   horizontally), so the toggle is disabled (in JS, via _updatePinAvailability) and
                   thus excluded from the tab order whenever the table does not scroll. Within a
                   scrollable table it stays out of the way like the colorize toggle - invisible
                   until the header is hovered - but, unlike the colorize toggle, it is a real
                   <button> that must stay in the tab order even while invisible so keyboard users
                   can reach it, so hiding it here uses opacity/pointer-events rather than display,
                   and it reappears on keyboard focus (:focus-visible) as well as on hover; an
                   already-pinned column keeps it visible as the pinned indicator. Sits at the left
                   so it does not crowd the colorize icon. */
                .pin-toggle
                {
                    display: inline-block;
                    position: absolute;
                    top: var(--header-icon-top);
                    left: 0.35rem;
                    transform: translateY(-50%);
                    cursor: pointer;
                    line-height: 1;
                    user-select: none;
                    opacity: 0;
                    pointer-events: none;
                    /* Reset the <button> chrome so it reads as a plain icon; the focus outline itself
                       is left to the browser default. Inheriting the font matters beyond the family: a
                       button otherwise keeps the browser's form-control font size, and the icon inside
                       is sized in em. The background is not cleared here: every header icon is given
                       one further down, and clearing it after that rule is what used to leave the
                       funnel - whose own rule comes last - as the one icon without a backdrop. */
                    font: inherit;
                    border: none;
                    padding: 0;
                    margin: 0;
                }

                /* Reveal the icon only when the table can scroll horizontally: on header hover, on
                   keyboard focus of the toggle itself, or - whatever the pointer is doing - on a column
                   that is pinned, whose icon is the indicator of that. Whether it then reads as active
                   is carried by the muting below, not by how visible it is. */
                #data-table.has-hscroll th:hover .pin-toggle,
                #data-table.has-hscroll th .pin-toggle:focus-visible,
                #data-table.has-hscroll th.pinned-column .pin-toggle
                {
                    opacity: 1;
                    pointer-events: auto;
                }

                /* Touch / coarse-pointer devices have no hover, so keep the pin icon tappable -
                   still only when the table actually scrolls horizontally. */
                @media (hover: none), (pointer: coarse)
                {
                    #data-table.has-hscroll .pin-toggle
                    {
                        opacity: 1;
                        pointer-events: auto;
                    }
                }

                /* A disabled toggle (table not scrollable) is excluded from the tab order by the
                   browser; also make it fully transparent and non-interactive defensively. */
                .pin-toggle:disabled
                {
                    opacity: 0;
                    pointer-events: none;
                }

                /* The pair of arrows at the right side of a column header that sort the result by
                   that column, ascending or descending. Unlike pinning and color coding - which are
                   pure display state - sorting reshapes the result, so it re-runs the query with an
                   "order" query-construction setting; it is therefore offered only for the queries
                   the server can wrap that way (see queryIsShapeable), which the "shapeable" class on
                   the table marks. Where it is not offered the arrows are removed outright
                   (display: none also takes them out of the tab order), rather than merely dimmed.

                   The group is laid out as a flex row of fixed size, so the two arrows keep their
                   places whether or not they are visible and the header does not reflow when a sort
                   is activated. It sits at the right edge, with the funnel immediately to its left:
                   the two controls that re-run the query are next to each other, apart from the pin and
                   the colorize toggle, which only change how the result is displayed.
                   No backticks in this comment: this style block lives inside a JS template literal. */
                .sort-toggles
                {
                    display: inline-flex;
                    position: absolute;
                    top: var(--header-icon-top);
                    right: 0.3rem;
                    transform: translateY(-50%);
                    gap: 0.1rem;
                    line-height: 1;
                    user-select: none;
                }

                /* A result the query-construction settings cannot shape - a statement they do not apply
                   to, or one table of a multi-query run, where a shape naming one result's columns
                   cannot be sent - carries none of their controls. Not merely dimmed: they would do
                   nothing at all there, and the sort arrows going while the funnel stayed would leave
                   the funnel with their empty space beside it. Hiding them outright also takes the
                   buttons out of the tab order, which is right for a control that is not on offer. */
                #data-table:not(.shapeable) .sort-toggles,
                #data-table:not(.shapeable) .filter-toggle,
                #data-table:not(.shapeable) .filter-state,
                #data-table:not(.shapeable) .filter-popover
                {
                    display: none;
                }

                /* The same for a result there is nothing to sort or filter in: at most one row, and
                   no more of it beyond the page (see resultIsWorthShaping), which the
                   "hide-shape-controls" class marks. Any order of a single row is the same order and
                   a filter on it can only keep it or drop it, so the controls would do nothing but
                   re-run the query - just as the colorize toggles, which compare values across rows,
                   are hidden there (see hide-colorize-toggle above). Removed outright, exactly as
                   above, so the header looks the same whichever of the two reasons keeps the controls
                   away. */
                #data-table.hide-shape-controls .sort-toggles,
                #data-table.hide-shape-controls .filter-toggle,
                #data-table.hide-shape-controls .filter-state,
                #data-table.hide-shape-controls .filter-popover
                {
                    display: none;
                }

                /* An arrow of a direction that is not in effect stays invisible - but, being a real
                   <button>, in the tab order - until its header is hovered or the arrow itself takes
                   keyboard focus, exactly like the pin toggle. The pointer events follow the visibility
                   so an invisible arrow is not clickable. */
                .sort-toggle
                {
                    opacity: 0;
                    pointer-events: none;
                    cursor: pointer;
                    font-size: 0.8em;
                    line-height: 1;
                    /* Reset the <button> chrome so the arrow reads as a plain glyph; the focus
                       outline itself is left to the browser default, and the background to the shared
                       backdrop rule below (see the pin toggle). */
                    border: none;
                    padding: 0;
                    margin: 0;
                    font-family: inherit;
                }

                th:hover .sort-toggle,
                th .sort-toggle:focus-visible,
                /* A sorted column shows both of its arrows without hovering: the one in effect so the
                   sort is visible, the other because reversing it is the likeliest next action. */
                th.sorted-column .sort-toggle
                {
                    opacity: 1;
                    pointer-events: auto;
                }

                /* Touch / coarse-pointer devices have no hover, and an invisible arrow is not
                   usefully tappable, so keep both arrows visible there (as for the other header
                   icons). Multi-column sorting needs a Shift key and is unavailable on such a
                   device; a single-column sort is fully usable. */
                @media (hover: none), (pointer: coarse)
                {
                    .sort-toggle
                    {
                        opacity: 1;
                        pointer-events: auto;
                    }
                }

                /* Every header icon reads the same way: MUTED while the feature it controls is not in
                   effect on this column, at FULL strength once it is - and at full strength while the
                   pointer or the keyboard focus is on the icon itself, as a preview of turning it on.

                   The difference is hue, never strength: both states are drawn at full contrast against
                   the header, one in the text colour and one in the accent. A dimmed icon is hard to
                   make out at this size - these are thin strokes a few pixels across - and how dim it
                   looks depends on whatever happens to be behind it. Opacity is used only to hide an
                   icon outright, which is a different thing, and only because it keeps these buttons in
                   the tab order while they are invisible - display: none would not.

                   All four are line art of the same weight - the arrows are text glyphs, the other three
                   inline SVG stroking itself in the current colour - so one colour drives the lot. */
                .pin-toggle,
                .colorize-toggle,
                .sort-toggle,
                .filter-toggle
                {
                    color: var(--text-color);
                }

                /* Pointing at an icon shows the colour it will take once its feature is on. */
                th .pin-toggle:hover,
                th .colorize-toggle:hover,
                th .sort-toggle:hover,
                th .filter-toggle:hover,
                th .pin-toggle:focus-visible,
                th .sort-toggle:focus-visible,
                th .filter-toggle:focus-visible
                {
                    color: var(--active-control-color);
                }

                /* Placed after the hover rules, so a column already pinned, colorized, sorted or
                   filtered keeps saying so while the pointer passes over it. */
                #data-table.has-hscroll th.pinned-column .pin-toggle,
                th.keep-colorize-toggle .colorize-toggle,
                .sort-toggle.sort-active,
                th.filtered-column .filter-toggle
                {
                    color: var(--active-control-color);
                }

                /* Every header icon is absolutely positioned over the column name, which the name of a
                   narrow column runs under. Each lays the header's own colour behind itself so the two
                   do not muddle each other, extended a couple of pixels past the glyph by a box-shadow
                   spread (rather than by padding, which would move the icons: they are positioned
                   against the cell's edges). Being the header colour it is invisible on a plain header,
                   and being not quite opaque it dims the letters it covers instead of punching a hole
                   in the name. */
                .pin-toggle,
                .colorize-toggle,
                .sort-toggle,
                .filter-toggle
                {
                    background: var(--icon-backdrop);
                    box-shadow: 0 0 0 3px var(--icon-backdrop);
                }

                /* The funnel is an outline shape, so a halo alone would still leave the letter behind it
                   showing through its hollow middle. Fill the interior with the header background too. */
                .filter-toggle svg polygon
                {
                    fill: var(--table-header-color);
                }

                /* Funnel icon in a column header that opens the filter input for that column. Sits
                   immediately left of the sort arrows - the other control that re-runs the query - and
                   behaves like them: revealed on header hover or its own keyboard focus, always visible
                   on a coarse pointer, and removed outright (which also takes it out of the tab order)
                   where the query-construction settings do not apply. */
                .filter-toggle
                {
                    position: absolute;
                    top: var(--header-icon-top);
                    right: 1.8rem;
                    transform: translateY(-50%);
                    opacity: 0;
                    pointer-events: none;
                    cursor: pointer;
                    line-height: 1;
                    /* See the pin toggle: a button does not inherit the surrounding font size, and the
                       background is left to the shared backdrop rule. */
                    font: inherit;
                    border: none;
                    padding: 0;
                    margin: 0;
                }

                /* One size for every drawn header icon, in em of the header's own font, so the three
                   sit at the same weight as each other and as the sort arrows (0.8em text glyphs) next
                   to them. */
                .pin-toggle svg,
                .colorize-toggle svg,
                .filter-toggle svg
                {
                    display: block;
                    width: 0.85em;
                    height: 0.85em;
                }

                th:hover .filter-toggle,
                th .filter-toggle:focus-visible,
                /* A filtered column keeps its funnel shown, as the control that edits the filter the
                   header displays underneath. */
                th.filtered-column .filter-toggle
                {
                    opacity: 1;
                    pointer-events: auto;
                }

                @media (hover: none), (pointer: coarse)
                {
                    .filter-toggle
                    {
                        opacity: 1;
                        pointer-events: auto;
                    }
                }

                /* A filtered column moves its funnel down to the bottom left corner, onto the very line
                   the filter is shown on. On the name's line the sort arrows sit immediately to its
                   right, so it cannot be beside the filter it belongs to there, and that leaves the
                   filter's line starting with a gap where its icon should be. */
                th.filtered-column .filter-toggle
                {
                    top: auto;
                    bottom: 0.25rem;
                    left: 0.35rem;
                    right: auto;
                    transform: none;
                }

                /* The filter text is centred in the cell, so hold it clear of that corner. */
                th.filtered-column .filter-state
                {
                    padding-left: 1.4rem;
                }

                /* ...unless the input is open, which takes that line for itself; the funnel then goes
                   back up beside the other icons. */
                th.filtered-column.filter-open .filter-toggle
                {
                    top: var(--header-icon-top);
                    bottom: auto;
                    left: auto;
                    right: 1.8rem;
                    transform: translateY(-50%);
                }

                /* The filter in effect on a column, shown under its name for as long as it is set:
                   the rows on screen are a subset of the result, and that must never be invisible.
                   The text reopens the input on it, the cross removes it; both re-run the query. */
                .filter-state
                {
                    display: none;
                    align-items: baseline;
                    justify-content: center;
                    gap: 0.2rem;
                    max-width: 100%;
                    font-size: 85%;
                    font-weight: normal;
                    color: var(--active-control-color);
                }

                th.filtered-column .filter-state
                {
                    display: flex;
                }

                .filter-text
                {
                    overflow: hidden;
                    text-overflow: ellipsis;
                    white-space: nowrap;
                    cursor: pointer;
                    background: none;
                    border: none;
                    padding: 0;
                    margin: 0;
                    font: inherit;
                    color: inherit;
                }

                .filter-reset
                {
                    flex: none;
                    cursor: pointer;
                    background: none;
                    border: none;
                    padding: 0;
                    margin: 0;
                    font: inherit;
                    /* Muted by colour, like the header icons: removing the filter is the secondary
                       action next to reading it, and transparency is not how this page says "quieter". */
                    color: var(--misc-text-color);
                }

                .filter-reset:hover
                {
                    color: var(--active-control-color);
                }

                /* The filter input takes exactly the place the filter itself occupies once it is set: a
                   second line inside the header cell, which grows to make room for it the moment the
                   funnel is clicked, and shrinks back when the input goes away. Editing a filter
                   therefore happens where that filter is going to be read, rather than in a panel
                   hanging over the rows. Built once with the header and only shown and hidden, so what
                   the user typed survives a click elsewhere in the header.

                   In flow rather than absolutely positioned, so the header cell reserves the room
                   instead of the input covering the first rows of the result; it takes the width of the
                   cell, down to a floor that keeps it usable in a narrow column, where it overflows onto
                   the neighbouring header (the frozen table layout keeps the column widths, and a header
                   cell paints over the one to its right). The apply button is glued to the input: one
                   box, no gap, a single outer border, so it reads as "type here, then press this". */
                .filter-popover
                {
                    display: none;
                    min-width: 8rem;
                    margin-top: 0.15rem;
                    font-weight: normal;
                    border: 1px solid var(--border-color-selected);
                    background: var(--element-background-color);
                }

                th.filter-open .filter-popover
                {
                    display: flex;
                }

                /* One line at a time: while the input is open it stands in for the filter it edits. */
                th.filter-open .filter-state
                {
                    display: none;
                }

                .filter-input
                {
                    flex: 1;
                    min-width: 0;
                    padding: 0.15rem 0.3rem;
                    border: none;
                    outline: none;
                    font: inherit;
                    font-size: 90%;
                    text-align: left;
                    color: var(--text-color);
                    background: var(--element-background-color);
                }

                .filter-apply
                {
                    flex: none;
                    display: flex;
                    align-items: center;
                    cursor: pointer;
                    padding: 0 0.3rem;
                    margin: 0;
                    border: none;
                    border-left: 1px solid var(--border-color);
                    font: inherit;
                    color: inherit;
                    background: var(--table-header-color);
                }

                .filter-apply svg
                {
                    display: block;
                    width: 0.9em;
                    height: 0.9em;
                }

                .filter-apply:hover
                {
                    background: var(--border-color);
                }

                /* Nothing to apply: muted and inert, like an inactive icon, and placed after the hover
                   rule so pointing at it promises nothing. */
                .filter-apply:disabled
                {
                    cursor: default;
                    color: var(--misc-text-color);
                    background: var(--element-background-color);
                }

                /* Funnel icon on the selected cell, next to the copy icon, that offers the comparisons
                   that filter by this cell's value. Created only for the selected cell (see
                   _appendCellFilterButton) rather than for every cell, so a large result does not
                   carry a hundred thousand unused buttons. Sits above the cell, next to the copy icon.
                   No backticks in this comment: this style block lives inside a JS template literal. */
                /* The comparisons offered for the selected cell's value, opened by the funnel above and
                   hanging under it. A row of small buttons rather than a dropdown: there are at most six
                   and every one is a single click away. It grows leftwards from the same edge, over
                   whatever is beside the cell - the selected cell stacks above its neighbours. */
                .cell-filter-menu
                {
                    display: flex;
                    position: absolute;
                    /* Directly under the chips: one chip height below them (see .cell-copy). */
                    top: calc(var(--cell-controls-top, 100%) + 1em + 0.5rem);
                    right: -1px;
                    z-index: 2;
                    border: 1px solid var(--border-color-selected);
                    background: var(--element-background-color);
                    white-space: nowrap;
                }

                .cell-filter-op
                {
                    cursor: pointer;
                    padding: 0.15rem 0.35rem;
                    margin: 0;
                    border: none;
                    border-left: 1px solid var(--border-color);
                    font: inherit;
                    font-size: 90%;
                    color: inherit;
                    background: var(--element-background-color);
                }

                .cell-filter-op:first-child
                {
                    border-left: none;
                }

                .cell-filter-op:hover
                {
                    background: var(--table-header-color);
                }

                /* The pager under the table. Hidden (and empty) unless the result is paginated or was
                   cut off at the display limit - see renderPagination, which is what makes it
                   visible; there is nothing to page through otherwise. */
                #pagination
                {
                    display: none;
                    align-items: baseline;
                    flex-wrap: wrap;
                    gap: 0.3rem;
                    /* The same padding all round, so the row of pages is inset from the table edge by
                       as much as it is from the table above it. */
                    padding: 0.35rem;
                    color: var(--misc-text-color);
                }

                .page-btn
                {
                    cursor: pointer;
                    padding: 0.1rem 0.35rem;
                    margin: 0;
                    border: 1px solid var(--border-color);
                    font: inherit;
                    color: var(--link-color);
                    background: var(--element-background-color);
                }

                .page-btn:hover
                {
                    background: var(--table-header-color);
                }

                /* The page being shown is not a link to anywhere: it reads as the current position. */
                .page-btn.current
                {
                    cursor: default;
                    font-weight: bold;
                    color: var(--text-color);
                    background: var(--table-header-color);
                }

                /* Set off from the page numbers, so the two controls of the pager read as two. */
                .page-size-label
                {
                    margin-left: 0.6rem;
                }

                .page-input
                {
                    width: 5rem;
                    padding: 0.1rem 0.3rem;
                    font: inherit;
                    color: var(--text-color);
                    background: var(--element-background-color);
                    border: 1px solid var(--border-color-selected);
                }

                /* Per-column color coding compares values across rows; with no more than a single
                   row there is nothing to compare, so hide the toggles. A column already colorized
                   with a non-default mode is exempted (its header carries the keep-colorize-toggle
                   class), so that mode stays clearable. The exemption is per column: one colorized
                   column must not reveal every other column's toggle. The extra selector specificity
                   overrides the hover and coarse-pointer rules above. */
                .hide-colorize-toggle th:not(.keep-colorize-toggle) .colorize-toggle,
                .hide-colorize-toggle th:not(.keep-colorize-toggle):hover .colorize-toggle
                {
                    display: none;
                }

                /* Apply hover/selection filter per-cell, excluding the active cell,
                   because filter on tr would create a stacking context trapping it. */
                tr:hover td:not(.td-selected)
                {
                    filter: var(--table-hover-filter);
                }

                .tr-selected
                {
                    position: relative;
                    z-index: 1; /* Above hovered rows */
                }

                .tr-selected td:not(.td-selected)
                {
                    filter: var(--table-hover-filter);
                }

                #error
                {
                    background: var(--error-color);
                    white-space: pre-wrap;
                    padding: 0.5rem 1rem;
                    display: none;
                }

                /* The copy button, and the filter funnel beside it, hang off the right edge of the
                   selected cell, just under it - unconditionally, wherever the cell is, so they are
                   always in the same place relative to the selection.
                   Below rather than above: above the cell they land inside the sticky header's band for
                   the FIRST body row, where the header paints over them and they become invisible and
                   unclickable, and no z-index fixes that. They sit inside the selected cell's stacking
                   context, whose whole band has to stay below the headers (the order is selected cell <
                   pinned cell < header < pinned header, so that a pinned column stays visible over a
                   selected cell scrolling past it and every body cell scrolls under the headers), so
                   lifting them over a header would mean lifting the selected cell over pinned columns.
                   Outside the cell rather than within it, so they never cover the value they act on -
                   which, in a right-aligned numeric column, is exactly where they would sit. */
                .cell-copy,
                .cell-filter
                {
                    position: absolute;
                    /* Below the cell - or below its expanded content, which is taller. The expanded
                       content is an absolutely positioned overlay, so the cell itself keeps the row
                       height and a plain 100% would land the chips inside the overlay. CSS cannot see
                       that height (the overlay is a sibling of these chips, not their container), so
                       _positionCellControls measures it and hands it over here. */
                    top: var(--cell-controls-top, 100%);
                    padding: 0.25rem;
                    width: fit-content;
                    cursor: pointer;
                    filter: invert(1);
                    background-color: var(--element-background-color);
                    z-index: 1;
                }

                /* A block-level icon, so the chip is exactly its padding plus the icon: an inline one
                   would add the leading of a line box on top, which is what used to make the copy chip
                   taller than the filter chip beside it. */
                .cell-copy svg,
                .cell-filter svg
                {
                    display: block;
                    width: 1em;
                    height: 1em;
                }

                /* Both chips are flush with the cell's right edge, the filter chip giving way to the
                   copy chip when there is one. A cell has no copy chip when there is nothing worth
                   copying (an empty value, a zero, a NULL - see _appendCopyButton), and then the filter
                   chip takes the edge itself rather than leaving a chip-sized hole beside it. The copy
                   chip is rendered with the cell and the filter chip is added when the cell is selected,
                   so the latter always follows the former and a sibling selector can tell them apart.
                   Both chips are the same size, so the same expression - the icon plus its padding on
                   both sides - is both their width and that offset, and they stay touching whatever the
                   font size is. */
                .cell-copy,
                .cell-filter
                {
                    right: -1px;
                }

                .cell-copy
                {
                    display: none;
                }

                .cell-copy ~ .cell-filter
                {
                    right: calc(1em + 0.5rem - 1px);
                }

                .td-selected .cell-copy
                {
                    display: block;
                }

                /* Selected cell stacks above the ordinary cells around it. A pinned column stacks
                   higher still (see below), so a pinned column stays visible even when a selected
                   cell in a scrolling column slides underneath it. */
                .td-selected
                {
                    position: relative;
                    z-index: 10;
                }

                /* A pinned column sticks to the left/right edge of the scroll area during
                   horizontal scrolling instead of scrolling away. The per-cell left/right
                   offsets are assigned inline (they depend on the widths of the other pinned
                   columns, so several pinned columns stack against the edge). Both offsets are
                   set, so a pinned column stays within view: it slides with the content until it
                   would leave the viewport, then sticks to the near edge.
                   Body cells already carry an opaque background (the td rule) and header cells
                   the header color, which is what lets a pinned cell paint over the cells
                   scrolling underneath it. Header cells are already position: sticky (for the
                   vertical header), so the class only needs to raise the body cells; the z-index
                   here keeps a pinned body cell above the cells it covers, including a selected
                   cell (z-index 10) that scrolls underneath it - the pinned column must stay
                   visible even when the ordinary selected cell would otherwise paint over it. */
                td.pinned-column
                {
                    position: sticky;
                    z-index: 11;
                }

                /* Delimit a pinned column from the content scrolling underneath it with a border
                   on its left and right edges. A collapsed-border table paints cell borders at the
                   table level, which a stuck (sticky) cell does not carry along, so the edges are
                   drawn with an inset box-shadow that paints on the cell itself and stays visible
                   while the column is stuck. */
                td.pinned-column, th.pinned-column
                {
                    box-shadow: inset 1px 0 0 0 var(--border-color),
                                inset -1px 0 0 0 var(--border-color);
                }

                /* A selected cell in a pinned column must keep sticking (position: sticky) while
                   stacking one step above the pinned layer (z-index: 12), so its expanded content
                   paints over the neighbouring pinned cells. Without this more specific rule, the
                   .td-selected position: relative would win and the selected cell would scroll away
                   with the rest of the row. */
                td.pinned-column.td-selected
                {
                    position: sticky;
                    z-index: 12;
                }

                /* Expand the inner div on top of the table without reflowing it */
                .td-selected .cell-content
                {
                    position: absolute;
                    top: -1px;
                    left: -1px;
                    width: calc(100% + 2px); /* Compensate for collapsed border (1px each side) */
                    min-height: calc(100% + 2px);
                    max-height: 50vh;
                    white-space: pre-wrap;
                    word-break: break-all;
                    overflow-y: auto;
                    scrollbar-width: thin;
                    filter: invert(1);
                    background-color: var(--element-background-color);
                }

                /* The pretty-printed value of a JSON column, built by prettyPrintJSON when its cell is
                   selected. The overlay above inverts everything in it, which would flip the hues of
                   the highlighting too, so this block inverts itself back and takes its colors from
                   the --json-* variables, which the two themes define for an inverted background.
                   Text nodes carry the layout: the overlay's white-space: pre-wrap keeps the line
                   breaks and the two-space indentation. */
                .json-pretty
                {
                    filter: invert(1);
                    color: var(--json-default);
                }

                .json-pretty .json-key { color: var(--json-key); }
                .json-pretty .json-string { color: var(--json-string); }
                .json-pretty .json-number { color: var(--json-number); }
                .json-pretty .json-literal { font-weight: bold; }

                td.empty-result
                {
                    text-align: center;
                    vertical-align: middle;
                }

                .row-number
                {
                    width: 1%;
                    text-align: right;
                    padding: 0.25em 0.5em;   /* scales with the font; see .cell-content */
                    background-color: var(--table-header-color);
                    color: var(--misc-text-color);
                }

                tfoot td
                {
                    font-weight: bold;
                    background-color: var(--table-header-color);
                    position: sticky;
                    bottom: -0.5rem;
                    border: 1px solid var(--border-color);
                }

                div.empty-result
                {
                    opacity: 10%;
                    font-size: 7vw;
                    font-family: Liberation Sans, DejaVu Sans, sans-serif;
                }

                #graph
                {
                    display: none;
                    margin: auto;
                    overflow: auto;
                    background: var(--element-background-color);
                    color: var(--text-color);
                    padding: 0.5rem;
                    border-radius: 3px;
                    filter: drop-shadow(.2rem .2rem .2rem var(--shadow-color));
                }

                #graph svg
                {
                    display: block;
                    margin: auto;
                }

                /* Theme the Graphviz output. Graphviz writes its colors as presentation
                   attributes, which the cascade ranks below any stylesheet rule, so these
                   selectors override them without touching the rendered SVG. Only the default
                   colors Graphviz emits for an EXPLAIN graph are matched, so a graph that asks
                   for a color of its own still gets it. */
                #graph svg [fill="black"] { fill: var(--text-color); }
                #graph svg [stroke="black"] { stroke: var(--text-color); }
                #graph svg [fill="white"] { fill: var(--graph-node-color); }
                #graph svg [stroke="white"] { stroke: var(--graph-node-color); }
                #graph svg [fill="lightgrey"] { fill: var(--graph-cluster-color); }
                #graph svg [stroke="lightgrey"] { stroke: var(--graph-cluster-color); }

                /* Labels carry no fill attribute unless the graph sets fontcolor: they default
                   to black. */
                #graph svg text:not([fill]) { fill: var(--text-color); }

                #chart
                {
                    border: 1px solid var(--border-color);
                    background-color: var(--element-background-color);
                    filter: drop-shadow(.2rem .2rem .2rem var(--shadow-color));
                    display: none;
                    height: 70vh;
                }

                .u-wrap {position: relative;user-select: none;}
                .u-over, .u-under, .u-axis {position: absolute;}
                .u-under {overflow: hidden;}
                .uplot canvas {display: block;position: relative;width: 100%;height: 100%;}
                .u-legend {font-family: Liberation Mono, DejaVu Sans Mono, MonoLisa, Consolas, monospace; border-spacing: 0; border-collapse: collapse;}
                .u-inline {display: block;}
                .u-inline * {display: inline-block;}
                .u-legend th {font-weight: 600;}
                .u-legend th > * {vertical-align: middle;display: inline-block;}
                .u-legend td { min-width: 13em; }
                .u-legend .u-marker {width: 1em;height: 1em;margin-right: 4px;background-clip: padding-box !important;}
                .u-inline.u-live th::after {content: ":";vertical-align: middle;}
                .u-inline:not(.u-live) .u-value {display: none;}
                .u-series > * {padding: 4px;}
                .u-series th {cursor: pointer;}
                .u-legend .u-off > * {opacity: 0.3;}
                .u-select {background: rgba(0,0,0,0.07);position: absolute;pointer-events: none;}
                .u-cursor-x, .u-cursor-y {position: absolute;left: 0;top: 0;pointer-events: none;will-change: transform;z-index: 100;}
                .u-hz .u-cursor-x, .u-vt .u-cursor-y {height: 100%;border-right: 1px dashed #607D8B;}
                .u-hz .u-cursor-y, .u-vt .u-cursor-x {width: 100%;border-bottom: 1px dashed #607D8B;}
                .u-cursor-pt {position: absolute;top: 0;left: 0;border-radius: 50%;border: 0 solid;pointer-events: none;will-change: transform;z-index: 100;background-clip: padding-box !important;}
                .u-axis.u-off, .u-select.u-off, .u-cursor-x.u-off, .u-cursor-y.u-off, .u-cursor-pt.u-off {display: none;}

                /* Tab bar to switch between the result and the server logs streamed via the
                   framing format. Hidden until a framing query starts. */
                #view-toggle
                {
                    display: none;
                    margin-top: 1rem;
                    gap: 0.5rem;
                }

                .view-btn
                {
                    user-select: none;
                    cursor: pointer;
                    padding: 0.2rem 0.75rem;
                    font-family: inherit;
                    font-size: 100%;
                    color: var(--text-color);
                    background-color: var(--table-header-color);
                    border: 1px solid var(--border-color);
                }

                .view-btn.active
                {
                    color: var(--button-active-text-color);
                    background-color: var(--button-color);
                    font-weight: bold;
                }

                /* The logs grow to fit their content (no inner scroll bar); the page scrolls. */
                #logs_div
                {
                    display: none;
                    margin-top: 1rem;
                    padding: 0.5rem;
                    background-color: var(--element-background-color);
                    filter: drop-shadow(.2rem .2rem .2rem var(--shadow-color));
                }

                #logs-content
                {
                    white-space: pre-wrap;
                    /* Break long log lines at any character rather than only at word boundaries. */
                    word-break: break-all;
                    font-size: 90%;
                    line-height: 1.35;
                    color: var(--text-color);
                }

                .log-line
                {
                    color: var(--text-color);
                    /* Keep every line in the DOM (so native find-in-page / Ctrl+F searches all of
                       them, and the browser reveals matches) but skip layout and paint for the lines
                       scrolled out of view, so the logs view stays fast with very many lines.
                       contain-intrinsic-size gives an estimated height for the skipped lines. */
                    content-visibility: auto;
                    contain-intrinsic-size: auto 1.5em;
                }

                /* Priority-token colors, mirroring the ANSI palette clickhouse-client uses
                   (see setColorForLogPriority in base/base/terminalColors.cpp). Only the
                   priority token is styled; the other fields are hash-colored inline. */
                .log-prio-Fatal { color: #fff; background-color: #e5484d; font-weight: bold; }
                .log-prio-Critical { color: #fff; background-color: #e5484d; }
                .log-prio-Error { color: #e5484d; font-weight: bold; }
                .log-prio-Warning { color: #e5484d; }
                .log-prio-Notice { color: #b58900; }
                .log-prio-Information { font-weight: bold; }
                .log-prio-Debug { }
                .log-prio-Trace { opacity: 0.6; }
                .log-prio-Test { opacity: 0.5; }

                /* The extended profile-event metrics table (the Metrics toggle), mirroring the
                   clickhouse-client progress table shown on Space. Grows to fit; the page scrolls. */
                #metrics_div
                {
                    display: none;
                    margin-top: 1rem;
                    background-color: var(--element-background-color);
                    filter: drop-shadow(.2rem .2rem .2rem var(--shadow-color));
                }

                #metrics-table
                {
                    border-collapse: collapse;
                    width: 100%;
                    font-size: 90%;
                    color: var(--text-color);
                }

                /* Rows are separated by horizontal lines only - no vertical cell borders. */
                #metrics-table td
                {
                    /* Reset the generic td border (used by the data table) to a horizontal line
                       only - no vertical cell borders. */
                    border: none;
                    border-bottom: 1px solid var(--border-color);
                    background-color: transparent;
                    padding: 0.05rem 0.25rem;
                    white-space: nowrap;
                }

                /* Flush the outer edges: no padding on the far-left and far-right columns. */
                #metrics-table td:first-child { padding-left: 0; }
                #metrics-table td:last-child { padding-right: 0; }

                #metrics-table tr { cursor: pointer; }

                /* Highlight the row under the pointer. */
                #metrics-table tbody tr:hover td { background-color: var(--table-header-color); }

                /* A clicked row is selected and pinned in place (see renderMetricsTable). */
                #metrics-table tr.selected td { background-color: var(--table-header-color); }

                /* Hovering a word in a metric name highlights every row whose name shares that word. */
                #metrics-table td span { cursor: pointer; }
                #metrics-table tr.word-hover td { background-color: var(--table-header-color); }

                /* The Value and Per-second columns are numeric: right-aligned, tabular figures. */
                #metrics-table td.metric-value,
                #metrics-table td.metric-rate
                {
                    text-align: right;
                    font-variant-numeric: tabular-nums;
                }

                /* The per-second rate (and its sparkline) is tinted by magnitude, mirroring the
                   clickhouse-client progress table: an escalating palette from dim through
                   green/yellow/orange to red (top two tiers bold), the tier chosen per value type. */
                #metrics-table td.metric-c0 { color: var(--metric-c0); }
                #metrics-table td.metric-c1 { color: var(--metric-c1); }
                #metrics-table td.metric-c2 { color: var(--metric-c2); }
                #metrics-table td.metric-c3 { color: var(--metric-c3); }
                #metrics-table td.metric-c4 { color: var(--metric-c4); }
                #metrics-table td.metric-c5 { color: var(--metric-c5); font-weight: bold; }
                #metrics-table td.metric-c6 { color: var(--metric-c6); font-weight: bold; }

                /* The sparkline column fills the remaining page width. The trace is drawn at natural
                   resolution (one sample per pixel) and grows left-to-right; while it fits, the whole
                   history is shown from the left edge. Once it overflows the cell (the scroll state,
                   set in renderMetricsTable), it is pinned to the right - direction: rtl + overflow:
                   hidden clip the older (left) part - so the cell shows the latest window and scrolls.
                   In fit mode (a finished query whose history overflowed) the SVG instead stretches
                   to the cell so the whole history fits at once. */
                #metrics-table td.metric-spark { width: 100%; overflow: hidden; }
                #metrics-table td.metric-spark svg { display: inline-block; vertical-align: middle; }
                #metrics-table.scroll td.metric-spark { direction: rtl; }
                #metrics-table.scroll td.metric-spark svg { direction: ltr; }
                #metrics-table.fit td.metric-spark svg { width: 100%; }
            </style>
            <div id="view-toggle">
                <button type="button" class="view-btn active" id="view-result">Result</button>
                <button type="button" class="view-btn" id="view-logs">Logs</button>
            </div>
            <div id="result-group">
                <div id="data_div">
                    <table class="monospace shadow" id="data-table"></table>
                    <pre class="monospace shadow" id="data-unparsed"></pre>
                    <div class="monospace" id="pagination"></div>
                </div>
                <img id="image" class="shadow" alt="Query result image">
                <div id="chart"></div>
                <div id="graph"></div>
                <p id="error" class="monospace shadow"></p>
            </div>
            <div id="logs_div"><div id="logs-content" class="monospace"></div></div>
            <div id="metrics_div"><table id="metrics-table" class="monospace"><tbody id="metrics-body"></tbody></table></div>
        `);

        this._resultGroup = this.shadowRoot.getElementById('result-group');
        this._viewToggle = this.shadowRoot.getElementById('view-toggle');
        this._btnResult = this.shadowRoot.getElementById('view-result');
        this._btnLogs = this.shadowRoot.getElementById('view-logs');
        this._logsDiv = this.shadowRoot.getElementById('logs_div');
        this._logsContent = this.shadowRoot.getElementById('logs-content');
        this._metricsDiv = this.shadowRoot.getElementById('metrics_div');
        this._metricsTable = this.shadowRoot.getElementById('metrics-table');
        this._metricsBody = this.shadowRoot.getElementById('metrics-body');
        /// The extended profile-event metrics model (the Metrics view). Each metric name maps to
        /// its per-host aggregation; `_metrics_final` switches the rate column from the recent rate
        /// to the query-average once the query finishes. See `updateMetrics`/`renderMetricsTable`.
        this._metrics = new Map();
        this._metrics_t0 = 0;
        this._metrics_last_sec = 0;
        this._metrics_final = false;
        /// Number of sampling steps taken (one per profile-events packet). Every metric's sparkline
        /// history has exactly this many points - a new metric is back-filled with leading zeros -
        /// so all sparklines advance in lock-step and stay time-aligned even if a metric appears late
        /// or stops receiving data. When the trace outgrows its cell, renderMetricsTable puts the
        /// table into the scroll state (running: show the latest window) or fit state (finished:
        /// compress the whole history).
        this._metrics_ticks = 0;
        /// Names of the metric rows the user pinned by clicking them, and the row index each was
        /// pinned at, so a pinned row keeps its position while the others reorder (see
        /// renderMetricsTable). Clicking a row toggles its selection.
        this._metrics_selected = new Set();
        this._metrics_pinned_index = new Map();
        this._metricsBody.addEventListener('click', (e) =>
        {
            /// Ignore the click that ends a text selection, so the user can select/copy a metric
            /// name instead of the click toggling (and re-rendering away) the selection.
            if (this._hasMetricsSelection()) return;
            const tr = e.target.closest('tr');
            if (!tr || !tr.dataset.metric) return;
            const name = tr.dataset.metric;
            if (this._metrics_selected.has(name))
            {
                this._metrics_selected.delete(name);
                this._metrics_pinned_index.delete(name);
            }
            else
            {
                this._metrics_selected.add(name);
                /// Freeze the row at its current visual position.
                this._metrics_pinned_index.set(name, Array.prototype.indexOf.call(this._metricsBody.children, tr));
            }
            this.renderMetricsTable();
        });
        /// Hovering a word in a metric name highlights every row whose name shares that word. The
        /// hovered word is remembered so the highlight survives the live re-renders. The row under
        /// the pointer is also pinned in place (like a selected row) so it does not slide away from
        /// the cursor as the others reorder - see renderMetricsTable.
        this._hovered_word = null;
        this._metrics_hover_name = null;
        this._metrics_hover_index = -1;
        this._metricsBody.addEventListener('mouseover', (e) =>
        {
            const span = e.target.closest('span[data-word]');
            this._setHoveredWord(span ? span.dataset.word : null);
            const tr = e.target.closest('tr');
            this._setHoveredRow(tr && tr.dataset.metric ? tr.dataset.metric : null, tr);
        });
        this._metricsBody.addEventListener('mouseleave', () =>
        {
            this._setHoveredWord(null);
            this._setHoveredRow(null, null);
        });
        this._log_count = 0;
        /// Incoming log lines are buffered and appended to the DOM in batches (see `appendLog`),
        /// at most `MAX_LOG_LINES_PER_FRAME` per animation frame, so a burst of many lines does not
        /// block. The most recent `MAX_LOG_DOM_LINES` lines stay in the DOM (for native find-in-page);
        /// `content-visibility` keeps the off-screen ones cheap; the oldest beyond the limit are
        /// dropped (see `_flushLogs`). `_log_flush_raf` is the pending frame request (0 when none).
        this._log_buffer = [];
        this._log_flush_raf = 0;
        this._log_dropped = 0;
        this._log_dropped_marker = null;
        this._view = 'result';
        this._btnResult.addEventListener('click', () => this.showView('result'));
        this._btnLogs.addEventListener('click', () => this.showView('logs'));

        this._dataDiv = this.shadowRoot.getElementById('data_div');
        this._dataTable = this.shadowRoot.getElementById('data-table');
        this._pager = this.shadowRoot.getElementById('pagination');
        this._dataUnparsed = this.shadowRoot.getElementById('data-unparsed');
        this._image = this.shadowRoot.getElementById('image');
        this._chart = this.shadowRoot.getElementById('chart');
        this._graph = this.shadowRoot.getElementById('graph');
        this._error = this.shadowRoot.getElementById('error');

        this._row_idx = 0;
        this._skipped_rows = 0;
        this._elapsed_ns = 0;
        this._incomplete_result = false;
        this._is_explain_graph = false;
        this._explain_graph = '';
        this._column_is_number = {};
        /// Date/DateTime columns are colorable by their numeric (time) value, but are kept
        /// separate from `_column_is_number` so they stay left-aligned and unformatted.
        this._column_is_date = {};
        /// Whether a column holds plain text, i.e. whether a filter on it takes a string literal and a
        /// substring/prefix/suffix filter (a `LIKE` pattern) is meaningful. Deliberately only the true
        /// string types: a `Date`, a `UUID` or an `Enum` also arrives as text, but `LIKE` rejects those
        /// types outright, so a cell menu offering `contains` there would only produce a failing query.
        this._column_is_string = {};
        /// Whether a column holds one of a closed set of named values. Comparable against a string
        /// literal (the name), like a string column, but only for equality: a substring or prefix match
        /// over a fixed list of names is not something anyone means, so its cell menu offers only the
        /// two comparisons that are.
        this._column_is_enum = {};
        /// Whether a column holds a boolean. Only two values exist, so its cell menu offers them
        /// directly instead of comparing against the one in the cell.
        this._column_is_bool = {};
        /// Whether a column can hold NULL. Needed to tell a real NULL from data on the page's own
        /// default format: `JSONCompactStrings…` renders a NULL as the same superscript glyph the page
        /// displays it with (the server's plain-text NULL representation) rather than as a JSON null,
        /// so the value alone cannot say which it is - but that glyph in a non-nullable column always
        /// is data. See `_cellIsNull`.
        this._column_is_nullable = {};
        /// Whether a column holds a `JSON` value. Its cells render the compact one-line form like any
        /// other object value, but a selected one is pretty-printed and highlighted instead (see
        /// `_expandJSON`), since that is the form a nested document can actually be read in.
        this._column_is_json = {};
        /// The column names the current header carries more than once. Such columns cannot be told
        /// apart by the name-keyed `order` / `filter` settings, so they get no sort or filter
        /// controls (see `duplicateColumnNames`).
        this._duplicate_columns = new Set();
        this._extremes = {};
        this._totals = null;
        this._header = {};
        this._current_selected_cell = null;
        /// State of the categorical same-value emphasis, cached to avoid recomputing it when the
        /// active cell moves but its value (and column) is unchanged.
        this._emphasized_col_idx = null;
        this._emphasized_value = null;
        this._emphasized_active_cell = null;
        /// Debounce timer for the categorical emphasis, so rapid selection changes recompute once.
        this._emphasis_timer = null;
        this._uplot = null;
        /// Per-column color coding modes for THIS result, keyed by column name. Each tab's
        /// result element holds its own object (shared by all statements of a multi-query run
        /// within the same tab), so toggling a color in one tab never repaints another tab's
        /// identically-named columns. Points at the owning tab's `colorModes` object.
        this._colorModes = {};
        /// Pinned columns for THIS result, keyed by column name (`{name: true}`). Like `_colorModes`,
        /// each tab's result element holds its own object (shared by all statements of a multi-query
        /// run within the same tab, and pointing at the owning tab's `pinnedColumns`), so pinning a
        /// column in one tab never re-lays-out another tab's identically-named columns.
        this._pinnedColumns = {};
        /// The RESULT SHAPE this result is (re)produced with - the sort, the per-column filters and
        /// the page (see the result-shape helpers above). Unlike `_colorModes` / `_pinnedColumns` this
        /// is not display state: it becomes the `order` / `filter` / `limit` + `page`
        /// query-construction settings of the request, so changing any of it re-runs the query. Each
        /// points at the owning cell's own object, which is why all three are always mutated IN PLACE.
        this._sortColumns = [];
        this._filters = {};
        this._pagination = { page: 0, size: 0 };
        /// Whether this result's producing query is one the query-construction settings can shape (a
        /// `SELECT` / `UNION`, see `queryIsShapeable`) AND this element is its cell's single result
        /// element. Resolved asynchronously from `_queryText` by `_refreshShapeAvailability`, which
        /// mirrors it into the `shapeable` class of the table; the sort arrows, the filter controls and
        /// the pager exist only while it holds.
        this._shapeable = false;
        /// Generation counter for the asynchronous `_refreshShapeAvailability` above, so a resolution
        /// for a superseded query text cannot overwrite a newer one.
        this._shape_availability_token = 0;
        /// The column whose header filter input is open, or null. Only one is open at a time.
        this._open_filter_column = null;
        /// Set when a result finished rendering into this element while its tab was hidden: the
        /// width/height-measuring layout passes (`transposeIfNeeded` / `_changeTableLayout`) read
        /// `offsetWidth`/`offsetHeight`, which are 0 for a `display:none` panel and would freeze
        /// every column to minimal width. They are deferred and run by `applyDeferredLayout` once
        /// the tab is shown. The streamed rows are already in the DOM; only measurement waits.
        this._pendingTranspose = false;
        this._pendingChangeLayout = false;
        this._queryText = '';
        /// Object URL backing the displayed image, kept so it can be revoked when the result is cleared.
        this._imageObjectURL = null;

        this._max_rows = 1_000;
        this._max_cells = 100_000;

        this.addEventListener('keydown', (e) => this._handleKeyDown(e));

        /* Clicking on non-data areas (e.g. table header) deactivates the selected cell */
        this.shadowRoot.addEventListener('click', (e) => {
            if (!e.target.closest('td') || e.target.closest('.row-number')) this.clearSelection();
        });

        /// Dismiss the floating image preview when a result surface inside this shadow tree
        /// scrolls (see `attachImagePreview`). An expanded `.td-selected .cell-content` is
        /// scrollable (max-height + overflow-y:auto), so a long image URL can scroll out from
        /// under a stationary cursor without firing `mouseleave`. Its `scroll` event does not
        /// compose out of the shadow root, so the global `document` scroll handler never sees
        /// it; catch it here in the capture phase (scroll events do not bubble).
        this.shadowRoot.addEventListener('scroll', () => hideImagePreview(), true);

        new ResizeObserver(() => this._resizeChart()).observe(this._chart);
    }

    connectedCallback()
    {
        /// Make the result table part of the Tab navigation sequence: the user can
        /// Tab to it, navigate cells with the arrow keys, then Tab on to the next
        /// element. The focus ring is handled via `:host(:focus-visible)` in the CSS.
        if (!this.hasAttribute('tabindex')) this.setAttribute('tabindex', '0');
    }

    disconnectedCallback()
    {
        /// Multi-query results are transient elements that get removed from the DOM
        /// (e.g. via `multiQueryContainer.replaceChildren()`) without going through `clear`,
        /// so revoke the image object URL here to avoid leaking the response blob.
        this._clearImage();
        /// Removing this result from the DOM (tab close, multi-query re-render) also removes
        /// the hovered link that owns the preview, without any `mouseleave`; dismiss it here.
        hideImagePreviewOwnedBy(this);
    }

    get rowCount() { return this._row_idx; }
    get elapsedNs() { return this._elapsed_ns; }
    set elapsedNs(v) { this._elapsed_ns = v; }
    get incompleteResult() { return this._incomplete_result; }
    get isExplainGraph() { return this._is_explain_graph; }
    get explainGraph() { return this._explain_graph; }
    /// Every path that shows a result in this element - a live run and both restore paths (the tab's
    /// own snapshot and a history entry) - stamps the producing query here, so this is also the one
    /// place from which the sort availability can be (re)resolved for whatever is displayed.
    set queryText(v) { this._queryText = v; this._refreshShapeAvailability(); }
    get rawText() { return this._dataUnparsed.textContent; }

    _clearElement(elem)
    {
        while (elem.firstChild)
        {
            elem.removeChild(elem.lastChild);
        }
        elem.style.display = 'none';
    }

    clear()
    {
        /// This result's rows (and any hovered image link in them) are about to go away. This
        /// is the production teardown path for a rerun: `clearCell` -> `resultEl.clear()` from
        /// `postSingle`/`postMulti`/`materializeResult`/`beginFlight`. Dismiss the floating
        /// preview iff it is anchored to THIS result, so a background tab's clear cannot dismiss
        /// a preview owned by the active, still-hovered result (see `hideImagePreviewOwnedBy`).
        hideImagePreviewOwnedBy(this);

        this._clearElement(this._dataTable);
        this._clearElement(this._graph);
        this._clearElement(this._chart);
        this._clearElement(this._dataUnparsed);
        this._clearElement(this._error);
        this._clearImage();

        this._dataTable.classList.remove('fixed');
        this._dataTable.classList.remove('single-value');
        this._dataDiv.classList.remove('fixed');
        /// Drop the stale single-row marker: it is recomputed in `applyColumnColors` once the new
        /// result finishes rendering. Clearing it here means that while rows are still streaming in,
        /// the toggles follow the default hover behavior instead of staying hidden because the
        /// previous result had at most a single row.
        this._dataTable.classList.remove('hide-colorize-toggle');
        /// Drop the stale "nothing to shape" marker for the same reason: it is recomputed once the new
        /// result has finished rendering (see `_updateShapeControlsVisibility`), and until then the
        /// header controls follow the default hover behavior instead of staying hidden because the
        /// PREVIOUS result had at most a single row.
        this._dataTable.classList.remove('hide-shape-controls');
        /// The pager describes the result that is going away; `renderPagination` puts back the one the
        /// new result needs. The open filter input goes with the header it lived in.
        this._clearElement(this._pager);
        this._open_filter_column = null;

        this._extremes = {};
        this._totals = null;
        this._header = {};
        this._row_idx = 0;
        this._skipped_rows = 0;
        this._elapsed_ns = 0;
        this._incomplete_result = false;
        this._is_explain_graph = false;
        this._explain_graph = '';
        this._table_layout_pending = false;
        this._current_selected_cell = null;
        this._emphasized_col_idx = null;
        this._emphasized_value = null;
        this._emphasized_active_cell = null;
        clearTimeout(this._emphasis_timer);

        /// Reset the logs view (streamed via the framing format).
        if (this._log_flush_raf) { cancelAnimationFrame(this._log_flush_raf); this._log_flush_raf = 0; }
        this._log_buffer = [];
        this._clearElement(this._logsContent);
        this._logsContent.style.display = 'block';
        this._log_count = 0;
        this._log_dropped = 0;
        this._log_dropped_marker = null;

        /// Reset the extended metrics view (streamed via the framing format).
        this._metrics = new Map();
        this._metrics_t0 = 0;
        this._metrics_last_sec = 0;
        this._metrics_final = false;
        this._metrics_ticks = 0;
        this._metricsTable.classList.remove('fit', 'scroll');
        this._metrics_selected = new Set();
        this._metrics_pinned_index = new Map();
        this._hovered_word = null;
        this._metrics_hover_name = null;
        this._metrics_hover_index = -1;
        /// Empty the table body without hiding it (see renderMetricsTable) so a later render shows.
        this._metricsBody.replaceChildren();

        this._view = 'result';
        this._resultGroup.style.display = '';
        this._logsDiv.style.display = 'none';
        this._metricsDiv.style.display = 'none';
        this._viewToggle.style.display = 'none';
        this._btnLogs.textContent = 'Logs';
        this._btnResult.classList.add('active');
        this._btnLogs.classList.remove('active');
    }

    /// Select a cell and move keyboard focus to it. We focus the cell itself rather than
    /// the whole result element: the browser scrolls the focused element into view both on
    /// `focus` and when the tab is re-focused (e.g. after opening a link in a new tab). The
    /// result element spans the full width starting at the left edge, so focusing it would
    /// scroll the horizontal position back to the start; focusing the cell keeps the current
    /// scroll position because the cell is already in view. `preventScroll` avoids an extra
    /// jump here since we scroll the cell into view explicitly with `block: 'nearest'`.
    _selectCell(td)
    {
        if (this._current_selected_cell)
        {
            this._current_selected_cell.classList.remove('td-selected');
            this._current_selected_cell.parentElement.classList.remove('tr-selected');
            this._removeCellFilterControls(this._current_selected_cell);
            this._collapseJSON(this._current_selected_cell);
        }
        this._current_selected_cell = td;
        td.classList.add('td-selected');
        td.parentElement.classList.add('tr-selected');
        /// Before the chips are positioned below: the pretty-printed form is what sets the height.
        this._expandJSON(td);
        /// The filter funnel belongs to the selected cell only, so it is built here and taken away
        /// again above (and in `clearSelection`) when the selection moves on.
        this._appendCellFilterButton(td);
        /// After the class above, so the measurement sees the cell in its expanded layout.
        this._positionCellControls(td);
        (td.querySelector('.cell-content') || td).scrollIntoView({ block: 'nearest' });
        td.tabIndex = -1;
        td.focus({ preventScroll: true });
        this._scheduleCategoricalEmphasis();
    }

    clearSelection()
    {
        if (this._current_selected_cell)
        {
            this._current_selected_cell.classList.remove('td-selected');
            this._current_selected_cell.parentElement.classList.remove('tr-selected');
            this._current_selected_cell.removeAttribute('tabindex');
            this._removeCellFilterControls(this._current_selected_cell);
            this._collapseJSON(this._current_selected_cell);
            this._current_selected_cell.style.removeProperty('--cell-controls-top');
        }
        this._current_selected_cell = null;
        this._scheduleCategoricalEmphasis();
    }

    /// Show the value of a selected `JSON` cell pretty-printed and highlighted (see `prettyPrintJSON`)
    /// in place of the compact single line the row was rendered with. Built here, for the one cell
    /// being selected, rather than for every cell up front: the pretty form is many times the DOM of
    /// the compact one, and a result can hold thousands of cells of which at most one is expanded.
    /// The compact text stays the cell's value for copying and filtering (`_filterText`).
    _expandJSON(td)
    {
        if (td._jsonText === undefined) { return; }
        const pretty = document.createElement('div');
        pretty.className = 'json-pretty';
        pretty.appendChild(prettyPrintJSON(td._jsonText));
        td.querySelector('.cell-content').replaceChildren(pretty);
    }

    /// Undo `_expandJSON` when the selection leaves the cell: back to the compact one-line form the
    /// rest of the column shows.
    _collapseJSON(td)
    {
        if (td._jsonText === undefined) { return; }
        td.querySelector('.cell-content').replaceChildren(document.createTextNode(td._filterText));
    }

    /// Put the selected cell's chips (copy, filter, and the filter menu under them) below whatever the
    /// cell actually occupies on screen. Selecting a cell expands its content into an absolutely
    /// positioned overlay that can be far taller than the row - a multi-line value, up to 50vh - while
    /// the cell itself keeps the row height, so the CSS `top: 100%` fallback would put the chips inside
    /// that overlay. The overlay's height is only knowable by measuring it, hence this pass; it is
    /// handed to the CSS as a custom property rather than as a `top` on each chip, so the stylesheet
    /// keeps deciding the layout and this only supplies the one number it cannot compute.
    _positionCellControls(td)
    {
        const content = td.querySelector('.cell-content');
        if (!content) { td.style.removeProperty('--cell-controls-top'); return; }
        /// `offsetTop` is relative to the cell (its offset parent while selected) and is negative: the
        /// overlay starts a border-width above the cell, to cover the collapsed border.
        const bottom = content.offsetTop + content.offsetHeight;
        td.style.setProperty('--cell-controls-top', Math.max(bottom, td.offsetHeight) + 'px');
    }

    /// Re-measure the selected cell's chip position (see `_positionCellControls`). Called when the
    /// viewport changes, because an expanded value long enough to be clamped at 50vh changes height
    /// with it.
    refreshCellControls()
    {
        if (this._current_selected_cell) { this._positionCellControls(this._current_selected_cell); }
    }

    clearError()
    {
        this._clearElement(this._error);
    }

    _renderCell(name, value)
    {
        let td = document.createElement('td');
        let div = document.createElement('div');
        div.className = 'cell-content'; /* Height-limited container; expands absolutely when selected */

        let is_null = (value === null);
        let is_link = false;

        /// Mark the cell from the original value, so categorical coloring can skip real NULLs
        /// without relying on the rendered glyph (a string value equal to `_NULL_TEXT` is data).
        if (is_null) { td.dataset.isNull = ''; }

        let text;
        if (is_null)
        {
            text = QueryResultElement._NULL_TEXT;
        }
        else if (typeof(value) === 'object')
        {
            text = JSON.stringify(value);
        }
        else
        {
            text = value;
            if (typeof(value) == 'string' && value.match(/^https?:\/\/\S+$/))
            {
                is_link = true;
            }
        }

        /// The cell's value as text, kept on the element (a plain property, so nothing is serialized
        /// into the DOM) for the filter menu the cell offers while it is selected: `innerText` would
        /// have to be read back through the rendering, which the digit grouping of a long number and
        /// the `white-space` handling of a multi-line value both distort.
        td._filterText = text;

        /// A cell of a `JSON` column also keeps its compact text for `_expandJSON` to pretty-print when
        /// the cell is selected. On the page's default format (`JSONCompactStrings…`) the value arrives
        /// as the JSON text itself; on the `JSON` format, as the parsed object, stringified above - the
        /// text is the form both share. A NULL is not JSON and is left alone.
        if (this._column_is_json[name] && !this._cellIsNull(td, name, text)) { td._jsonText = text; }

        let node = document.createTextNode(text);
        if (is_link)
        {
            let link = document.createElement('a');
            link.appendChild(node);
            link.href = text;
            link.setAttribute('target', '_blank');
            /// If the URL points to an image, preview it on hover (see `attachImagePreview`).
            /// Test the extension against the parsed pathname only: a query string or
            /// fragment ending in an image extension (e.g. `https://host/endpoint#x.png`)
            /// must not qualify, because the browser strips the fragment and requests
            /// the non-image path.
            let image_url_path = null;
            try { image_url_path = new URL(text).pathname; } catch (e) { /* unparsable URL */ }
            if (image_url_path !== null && image_url_path.match(/\.(jpe?g|png|gif|webp)$/i))
            {
                attachImagePreview(link, text, this);
            }
            node = link;
        }

        td.className = this._column_is_number[name] ? 'right' : 'left';

        /// A long number is grouped for readability. At least five digits, as in `clickhouse-client`:
        /// a four-digit number is as often a year, which nobody groups.
        if (this._column_is_number[name] && text.match(/^\d{5,}$/))
        {
            div.innerHTML = trustedHTML(digitGroupsHTML(text));
            td.appendChild(div);
            this._appendCopyButton(td, text, value);
            return td;
        }

        div.appendChild(node);
        td.appendChild(div);
        this._appendCopyButton(td, text, value);
        return td;
    }

    _appendCopyButton(td, text, value)
    {
        if (value === null || value === '' || value === 0 || value === '0') return;

        const copyIcon = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>';
        const copiedIcon = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>';

        let btn = document.createElement('span');
        btn.className = 'cell-copy';
        btn.title = 'Copy to clipboard';
        btn.innerHTML = trustedHTML(copyIcon);
        let revertTimer = null;
        btn.onclick = async (e) => {
            e.stopPropagation();
            if (navigator.clipboard && navigator.clipboard.writeText)
            {
                try
                {
                    await navigator.clipboard.writeText(text);
                    btn.innerHTML = trustedHTML(copiedIcon);
                    btn.title = 'Copied';
                    if (revertTimer)
                        clearTimeout(revertTimer);
                    revertTimer = setTimeout(() => {
                        btn.innerHTML = trustedHTML(copyIcon);
                        btn.title = 'Copy to clipboard';
                        revertTimer = null;
                    }, 1000);
                }
                catch (_) {}
            }
        };
        td.appendChild(btn);
    }

    /// Peel transparent scalar wrappers down to the underlying value type, so that columns such as
    /// `LowCardinality(Nullable(BFloat16))` or `SimpleAggregateFunction(sum, Float64)` are still
    /// recognized as numeric/date. `AggregateFunction(...)` is intentionally left alone: its values
    /// are opaque serialized states, not scalars, so they should stay left-aligned and uncolorized.
    _unwrapScalarType(type)
    {
        let prev;
        do
        {
            prev = type;
            type = type
                .replace(/^(?:Nullable|LowCardinality)\(([\s\S]*)\)$/, '$1')
                .replace(/^SimpleAggregateFunction\([^,]+,\s*([\s\S]*)\)$/, '$1');
        }
        while (type !== prev);
        return type;
    }

    appendHeader(meta)
    {
        if (meta.length == 0) { return; }
        this._header = meta;
        this._duplicate_columns = duplicateColumnNames(meta);

        let thead = document.createElement('thead');

        let th = document.createElement('th');
        th.className = 'row-number';
        th.appendChild(document.createTextNode('\u2116'));
        thead.appendChild(th);

        let zIndex = meta.length;

        meta.forEach(elem => {
            let th = document.createElement('th');
            /// Full name and type in the tooltip, so a truncated header can be read in full on hover.
            th.title = `${elem.name}\n${elem.type}`;
            const name = document.createTextNode(elem.name);
            const nameSpan = document.createElement('span');
            nameSpan.className = 'name';
            nameSpan.appendChild(name);
            th.appendChild(nameSpan);
            let type_hint = document.createElement('span');
            type_hint.className = 'type-hint';
            type_hint.appendChild(document.createTextNode(elem.type));
            th.appendChild(type_hint);

            const unwrapped_type = this._unwrapScalarType(elem.type);
            this._column_is_number[elem.name] = !!unwrapped_type.match(/^(U?Int|Decimal|Float|BFloat)/);
            this._column_is_date[elem.name] = !!unwrapped_type.match(/^Date/);
            this._column_is_string[elem.name] = !!unwrapped_type.match(/^(String|FixedString)/);
            this._column_is_enum[elem.name] = !!unwrapped_type.match(/^Enum/);
            this._column_is_bool[elem.name] = !!unwrapped_type.match(/^Bool/);
            /// Never for a name the header carries more than once: the cells are keyed by name too
            /// (`appendRow`, `_renderCell`), so a `JSON` namesake would tag a non-`JSON` column's cells,
            /// whose text is then no JSON for `_expandJSON` to pretty-print. Withheld like sort and filter
            /// (`duplicateColumnNames`): fail closed, and the compact form stays.
            this._column_is_json[elem.name] = !this._duplicate_columns.has(elem.name) && !!unwrapped_type.match(/^JSON\b/);
            this._column_is_nullable[elem.name] = !!elem.type.match(/^(?:LowCardinality\()?Nullable\(/);
            this._appendPinToggle(th, elem.name);
            this._appendColorizeToggle(th, elem.name);
            /// A column whose name the header carries more than once gets no sort or filter
            /// controls: the request could not tell it from its namesakes (see
            /// `duplicateColumnNames`). Pinning and color coding stay: they are display state,
            /// where the name collapse can at worst paint the namesakes alike, while a shape
            /// would act on the data of the wrong column.
            if (!this._duplicate_columns.has(elem.name))
            {
                this._appendSortToggles(th, elem.name);
                this._appendFilterControls(th, elem.name);
            }

            this._appendHeaderResizer(th);
            /// Base header z-index: left columns are highest so a column's type-hint tooltip
            /// overlaps its right neighbour. The `100 +` base keeps every header above the body
            /// cells (including a pinned body cell, z-index 11, that scrolls up under the header);
            /// pinned headers are raised further, into a separate band, by `applyPinnedColumns`.
            th.style.zIndex = 100 + zIndex;
            --zIndex;
            thead.appendChild(th);
        });

        let table = this._dataTable;
        while (table.firstChild)
        {
            table.removeChild(table.lastChild);
        }
        let tbody = document.createElement('tbody');
        tbody.id = 'tbody';
        table.appendChild(thead);
        table.appendChild(tbody);
        table.style.display = 'table';

        this._row_idx = 0;
    }

    appendRow(row, fragment)
    {
        if (this._row_idx >= this._max_rows || (1 + this._row_idx) * Object.keys(this._header).length > this._max_cells)
        {
            this._incomplete_result = true;
            return false;
        }

        ++this._row_idx;
        let tr = document.createElement('tr');

        let td = document.createElement('td');
        td.className = 'row-number';
        /// Numbered within the whole result, not within the page (see `_rowNumberOffset`).
        const row_number = String(this._rowNumberOffset() + this._row_idx);
        if (row_number.length >= 5) { td.innerHTML = trustedHTML(digitGroupsHTML(row_number)); }
        else { td.appendChild(document.createTextNode(row_number)); }
        tr.appendChild(td);

        for (const column of this._header)
        {
            const td = this._renderCell(column.name, row[column.name]);

            td.onclick = () => {
                this._selectCell(td);
            };

            tr.appendChild(td);
        }

        fragment.appendChild(tr);
        this._incomplete_result = false;
        return true;
    }

    flushFragment(fragment)
    {
        let tbody = this.shadowRoot.getElementById('tbody');
        if (tbody && fragment.hasChildNodes())
        {
            tbody.appendChild(fragment);
        }
    }

    /// Add the icon at the left of a column header that pins/unpins the column. A real <button>,
    /// so it is keyboard-reachable (Tab) and keyboard-activatable (Enter/Space) for free, unlike
    /// the plain <span> icons used elsewhere on the header; see the .pin-toggle CSS for why. It
    /// starts disabled - and so out of the tab order - until _updatePinAvailability finds the
    /// table actually scrolls horizontally, since pinning is meaningless otherwise.
    _appendPinToggle(th, name)
    {
        const toggle = document.createElement('button');
        toggle.type = 'button';
        toggle.className = 'pin-toggle';
        toggle.disabled = true;
        toggle.innerHTML = trustedHTML(QueryResultElement._PIN_ICON);
        this._updatePinToggle(toggle, name);
        toggle.addEventListener('click', (e) => {
            e.stopPropagation();
            this._togglePin(name);
        });
        /// Do not let pressing the icon start a column-resize drag or a text selection.
        toggle.addEventListener('mousedown', (e) => e.stopPropagation());
        th.appendChild(toggle);
    }

    /// The result elements a color-mode / pin toggle of this result must repaint: the ones sharing
    /// its state objects, which are the results of the owning notebook cell (a single result, or
    /// one per statement of a "Run all"). A result with no owning cell - none is created outside
    /// the notebook paths - falls back to the tab's panel, and one outside a tab to itself.
    _sharedColorScope()
    {
        const cell = this._ownerCell;
        const scope = (cell && cell.el) ? cell.el : this.closest('.tab-panel');
        return scope ? scope.querySelectorAll('query-result') : [this];
    }

    /// Toggle whether a column is pinned. The pinned set is shared by column name WITHIN one
    /// notebook cell (mirroring `_cycleColorMode`), so re-lay-out every result table of that cell
    /// which has this column - other cells and tabs keep their own independent pins - then persist
    /// the change onto the cell that owns this result.
    _togglePin(name)
    {
        if (this._pinnedColumns[name])
        {
            delete this._pinnedColumns[name];
        }
        else
        {
            this._pinnedColumns[name] = true;
        }
        for (const el of this._sharedColorScope())
        {
            el.applyPinnedColumns();
        }
        persistPinnedColumns(this._ownerCell);
    }

    _updatePinToggle(toggle, name)
    {
        const label = this._pinnedColumns[name]
            ? 'Unpin column (currently kept visible during horizontal scroll)'
            : 'Pin column (keep it visible during horizontal scroll)';
        toggle.title = label;
        /// aria-label instead of relying on the title attribute, which screen readers announce
        /// inconsistently; aria-pressed exposes the toggle's own state, since a screen reader
        /// cannot see the pinned-column styling that conveys it visually.
        toggle.setAttribute('aria-label', label);
        toggle.setAttribute('aria-pressed', this._pinnedColumns[name] ? 'true' : 'false');
    }

    /// The rows whose data cells participate in pinning: the body rows and the totals row, but
    /// not the header (its cells are handled separately, keeping their own sticky top position).
    _pinnableRows()
    {
        let rows = [];
        for (const tbody of this._dataTable.tBodies)
        {
            for (const row of tbody.rows) { rows.push(row); }
        }
        if (this._dataTable.tFoot)
        {
            for (const row of this._dataTable.tFoot.rows) { rows.push(row); }
        }
        return rows;
    }

    /// Lay out the pinned columns of this table for the current (shared) `pinned_columns` set:
    /// mark each column's header and body/totals cells as pinned (or clear them), and assign the
    /// per-cell sticky offsets so that several pinned columns stack against the edge instead of
    /// overlapping. A no-op for non-tabular or vertical (transposed) results, which have no
    /// horizontally scrolling column layout.
    ///
    /// The `left` offset of a pinned column is the total width of the pinned columns before it,
    /// and the `right` offset is the total width of the pinned columns after it; both are set so
    /// the column sticks to whichever edge it reaches. Widths are read from the header cells,
    /// which match the column widths in this collapsed-border table.
    applyPinnedColumns()
    {
        if (!Array.isArray(this._header) || !this._dataTable.tHead) { return; }
        if (this._willTranspose()) { return; }

        /// Fast path for the common case where nothing is pinned in this table and there is no
        /// stale pinned layout left over from a previous pass to clear: the full sweep below would
        /// be a no-op except for horizontal-scroll availability, so just refresh that and return.
        /// Both `applyColumnColors` and `_changeTableLayout` call this on every render, so without
        /// this guard every ordinary result would pay two O(rows x columns) DOM passes before the
        /// user has pinned anything - a real regression on large results. `_hasPinnedColumns` is
        /// O(columns); the `querySelector` is a native read-only lookup that also catches cells
        /// left `pinned-column` by a just-unpinned column (a pinned column always marks its header
        /// cell too, so no stale layout escapes), for which the full clearing pass must still run.
        if (!this._hasPinnedColumns() && !this._dataTable.querySelector('.pinned-column'))
        {
            this._updatePinAvailability();
            return;
        }

        this._layoutPinnedColumns(this._pinnableRows());
    }

    /// Compute the per-column sticky offsets for the currently pinned columns from the current
    /// header widths. `left_offset[j]` is the total width of the pinned columns before column `j`
    /// and `right_offset[j]` the total width of those after it (both zero for unpinned columns), so
    /// each pinned column sticks to whichever edge it reaches while the rest stack against it. Reads
    /// the header cell widths, which match the column widths in this collapsed-border table.
    /// O(columns) - no per-row work.
    _computePinnedOffsets()
    {
        const thead = this._dataTable.tHead;
        const header_len = this._header.length;
        /// Cell index in a row for data column `j` (the leading row-number cell is at index 0).
        const cellIndex = (j) => j + 1;

        const pinned = this._header.map(col => !!this._pinnedColumns[col.name]);

        /// Cumulative widths give the stacking offsets: left grows left-to-right, right grows
        /// right-to-left, over the pinned columns only.
        const left_offset = new Array(header_len).fill(0);
        const right_offset = new Array(header_len).fill(0);
        let acc = 0;
        for (let j = 0; j < header_len; ++j)
        {
            if (!pinned[j]) { continue; }
            left_offset[j] = acc;
            acc += thead.children[cellIndex(j)].offsetWidth;
        }
        acc = 0;
        for (let j = header_len - 1; j >= 0; --j)
        {
            if (!pinned[j]) { continue; }
            right_offset[j] = acc;
            acc += thead.children[cellIndex(j)].offsetWidth;
        }
        return { pinned, left_offset, right_offset };
    }

    /// A compact signature of a pinned-offset vector, used to detect when the offsets last applied
    /// to the rendered rows have shifted (a pinned column changed width) and the earlier rows must
    /// be re-laid-out. See `_layoutPinnedColumns` (which stores it) and `_pinStreamedRows`.
    _pinnedOffsetsKey(left_offset, right_offset)
    {
        return left_offset.join(',') + '|' + right_offset.join(',');
    }

    /// Shared core of the pinned-column layout: recompute the per-column sticky offsets from the
    /// current header widths, then mark (or clear) the pinned state on the header cells and on the
    /// given data rows, and refresh horizontal-scroll availability. `applyPinnedColumns` passes
    /// every body/totals row for a full (re)layout; `_pinStreamedRows` passes only the rows a
    /// streaming chunk just appended, so the per-chunk work stays proportional to the new rows.
    _layoutPinnedColumns(rows)
    {
        const thead = this._dataTable.tHead;
        const header_len = this._header.length;
        /// Cell index in a row for data column `j` (the leading row-number cell is at index 0).
        const cellIndex = (j) => j + 1;

        const { pinned, left_offset, right_offset } = this._computePinnedOffsets();

        /// Remember the offsets just applied so `_pinStreamedRows` can tell when a later chunk shifts
        /// them (a pinned column widened) and the rows already rendered with the old offsets need a
        /// full re-layout rather than only the new rows.
        this._pinnedLayoutKey = this._pinnedOffsetsKey(left_offset, right_offset);

        for (let j = 0; j < header_len; ++j)
        {
            const idx = cellIndex(j);
            const th = thead.children[idx];
            const cells = [th];
            for (const row of rows)
            {
                if (row.cells[idx]) { cells.push(row.cells[idx]); }
            }

            for (const cell of cells)
            {
                if (pinned[j])
                {
                    cell.classList.add('pinned-column');
                    cell.style.left = `${left_offset[j]}px`;
                    cell.style.right = `${right_offset[j]}px`;
                }
                else
                {
                    cell.classList.remove('pinned-column');
                    cell.style.left = '';
                    cell.style.right = '';
                }
            }

            /// Raise pinned headers into a band above every other header, so a pinned header cell
            /// paints over the ordinary headers scrolling behind it; unpinned headers keep the
            /// base band assigned in `appendHeader`.
            th.style.zIndex = (pinned[j] ? 2000 : 100) + (header_len - j);

            const toggle = th.querySelector('.pin-toggle');
            if (toggle) { this._updatePinToggle(toggle, this._header[j].name); }
        }

        this._updatePinAvailability();
    }

    /// Keep the pinned-column feature responsive while a table result is still streaming, called
    /// after each `flushFragment`. Two cases, both cheap in the common path:
    ///   - Some column is pinned (e.g. a wide `?pinned_columns=...&run=1` link was opened): keep the
    ///     pinned columns sticky throughout streaming instead of snapping into the pinned state only
    ///     when `applyColumnColors` runs at EOF. If the pinned-column offsets are unchanged since the
    ///     last layout, only the rows this chunk appended need them (plus the header, which is cheap),
    ///     so the per-chunk cost stays proportional to the new rows. If a pinned column widened in
    ///     this chunk, the offsets of the pinned columns after it shift, so every row already rendered
    ///     with the old offsets must be re-laid-out too, or those earlier rows would drift out of
    ///     alignment (overlap or leave gaps) until EOF; that full pass runs only on the chunks that
    ///     actually change a width. (`_layoutPinnedColumns` refreshes availability itself at the end.)
    ///   - Nothing pinned yet: there are no offsets to lay out, but the table may have just grown
    ///     wide enough to scroll horizontally, which is what reveals and enables the pin toggles.
    ///     Refresh only that availability (O(columns), no per-row reflow) so a user can pin a column
    ///     on a long-running wide query without waiting for it to finish - the earlier behaviour
    ///     kept the toggles disabled/hidden until EOF.
    _pinStreamedRows(newRows)
    {
        if (!Array.isArray(this._header) || !this._dataTable.tHead) { return; }
        if (this._willTranspose()) { return; }
        if (this._hasPinnedColumns())
        {
            const { left_offset, right_offset } = this._computePinnedOffsets();
            const changed = this._pinnedOffsetsKey(left_offset, right_offset) !== this._pinnedLayoutKey;
            this._layoutPinnedColumns(changed ? this._pinnableRows() : newRows);
        }
        else
        {
            this._updatePinAvailability();
        }
    }

    /// Reflect whether this table can be scrolled horizontally onto the `has-hscroll` class, which
    /// gates the visibility of the pin toggles: pinning only makes sense when the table is wider
    /// than the space available to it. Also enables/disables the toggle buttons themselves to
    /// match: a disabled <button> is excluded from the tab order, so pinning stays unreachable by
    /// keyboard too while it is meaningless. Called from `applyPinnedColumns` (every layout pass)
    /// and on window resize. The table overflows when its rendered width exceeds the host
    /// element's width (the host is a block box constrained to the scroll container, so a wider
    /// table overflows it and produces the horizontal scrollbar rather than stretching the host).
    _updatePinAvailability()
    {
        if (!this._dataTable) { return; }
        const overflows = this._dataTable.offsetWidth > this.clientWidth + 1;
        this._dataTable.classList.toggle('has-hscroll', overflows);
        if (this._dataTable.tHead)
        {
            for (const toggle of this._dataTable.tHead.querySelectorAll('.pin-toggle'))
            {
                toggle.disabled = !overflows;
            }
        }
    }

    /// Whether any column of this table is currently pinned. On resize this decides whether the
    /// full pinned layout must be recomputed - the sticky `left`/`right` offsets are baked from
    /// the header widths, which are viewport-dependent - or the cheaper availability refresh is
    /// enough (nothing pinned means no offsets to update).
    _hasPinnedColumns()
    {
        return Array.isArray(this._header) && this._header.some(col => this._pinnedColumns[col.name]);
    }

    /// Add the icon at the right of a column header that cycles the column's color coding mode.
    _appendColorizeToggle(th, name)
    {
        const toggle = document.createElement('span');
        toggle.className = 'colorize-toggle';
        toggle.innerHTML = trustedHTML(QueryResultElement._PALETTE_ICON);
        this._updateColorizeToggleTitle(toggle, name);
        toggle.addEventListener('click', (e) => {
            e.stopPropagation();
            this._cycleColorMode(name);
        });
        /// Do not let pressing the icon start a column-resize drag or a text selection.
        toggle.addEventListener('mousedown', (e) => e.stopPropagation());
        th.appendChild(toggle);
    }

    _updateColorizeToggleTitle(toggle, name)
    {
        toggle.title = 'Color coding: ' + this._effectiveColorMode(name) + ' (click to change)';
    }

    /// Add the pair of arrows at the right of a column header that sort the result by that column.
    /// Real <button>s, so they are keyboard-reachable (Tab) and keyboard-activatable (Enter/Space)
    /// for free, like the pin toggle. Whether they are offered at all is decided by the `shapeable`
    /// class of the table (see `_refreshShapeAvailability`), not per button, so a header rendered
    /// before the asynchronous availability check resolves does not need to be revisited.
    _appendSortToggles(th, name)
    {
        const group = document.createElement('span');
        group.className = 'sort-toggles';
        for (const desc of [false, true])
        {
            const button = document.createElement('button');
            button.type = 'button';
            button.className = 'sort-toggle ' + (desc ? 'sort-desc' : 'sort-asc');
            button.addEventListener('click', (e) => {
                e.stopPropagation();
                /// Shift extends the current sort with this column instead of replacing it, which is
                /// the conventional gesture for a multi-column sort. A `click` event carries the
                /// modifier state of the activating gesture, including for a keyboard activation
                /// (Shift+Enter), so this works without a separate key handler.
                this._toggleSort(name, desc, e.shiftKey);
            });
            /// Do not let pressing an arrow start a column-resize drag or a text selection.
            button.addEventListener('mousedown', (e) => e.stopPropagation());
            group.appendChild(button);
        }
        th.appendChild(group);
        this._updateSortToggles(th, name);
    }

    /// Paint one column header's arrows for the current sort: the arrow of the active direction (if
    /// any) is highlighted, and in a multi-column sort it also carries the column's 1-based position
    /// in the `ORDER BY` as a superscript, since the order of the keys is what distinguishes e.g.
    /// "by country, then by city" from the reverse. `aria-sort` on the header conveys the same to a
    /// screen reader, which cannot see the highlighting.
    _updateSortToggles(th, name)
    {
        /// A duplicate-named column has no arrows to paint (see `appendHeader`), and must not
        /// advertise a sort state (`aria-sort`, the always-shown arrows) it offers no control over.
        if (this._duplicate_columns.has(name)) { return; }
        const index = this._sortColumns.findIndex(entry => entry.name === name);
        const entry = index < 0 ? null : this._sortColumns[index];
        const rank = (index >= 0 && this._sortColumns.length > 1) ? QueryResultElement._superscript(index + 1) : '';
        th.setAttribute('aria-sort', entry ? (entry.desc ? 'descending' : 'ascending') : 'none');
        /// A sorted column shows BOTH its arrows without hovering, not only the active one: the other
        /// direction is the one thing the user is most likely to want next, and having to find the
        /// header again to reveal it would hide the obvious move.
        th.classList.toggle('sorted-column', !!entry);
        for (const button of th.querySelectorAll('.sort-toggle'))
        {
            const desc = button.classList.contains('sort-desc');
            const active = !!entry && entry.desc === desc;
            button.classList.toggle('sort-active', active);
            /// A solid triangle rather than an arrow glyph: it stays legible at this size, and it is
            /// the conventional sort indicator.
            button.textContent = (desc ? '▼' : '▲') + (active ? rank : '');
            const label = active
                ? 'Stop sorting by this column (re-runs the query)'
                : 'Sort ' + (desc ? 'descending' : 'ascending') + ' by this column (re-runs the query; hold Shift to sort by it after the columns already sorted)';
            button.title = label;
            /// aria-label instead of relying on the title attribute, which screen readers announce
            /// inconsistently; aria-pressed exposes the direction's own state.
            button.setAttribute('aria-label', label);
            button.setAttribute('aria-pressed', active ? 'true' : 'false');
        }
    }

    /// Repaint every column header's sort arrows. Cheap (O(columns)) and idempotent.
    refreshSortIndicators()
    {
        if (!Array.isArray(this._header) || !this._dataTable.tHead) { return; }
        /// The header cells are direct <th> children of <thead> (not wrapped in a <tr>), with the
        /// row-number header at index 0, so column `j` sits at `children[j + 1]`.
        for (let j = 0; j < this._header.length; ++j)
        {
            const th = this._dataTable.tHead.children[j + 1];
            if (th) { this._updateSortToggles(th, this._header[j].name); }
        }
    }

    /// A small integer as superscript digits, for the sort position badge on an arrow.
    static _superscript(n)
    {
        const digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';
        return String(n).replace(/[0-9]/g, d => digits[+d]);
    }

    /// Apply a click on one of a column's sort arrows (see `applySortToggle` for the semantics) and
    /// re-run the query with the new sort.
    _toggleSort(name, desc, shift)
    {
        /// The arrows are hidden (and out of the tab order) unless shaping applies, but guard anyway:
        /// a stale header from the previous, shapeable result can still be on screen while the current
        /// query text is not. A duplicate-named column has no arrows at all, but guard it here too.
        if (!this._shapingOffered() || this._duplicate_columns.has(name)) { return; }
        /// `this._sortColumns` IS the owning cell's array (see the constructor), and `applySortToggle`
        /// mutates it in place, so every element of the tab sees the new sort.
        applySortToggle(this._sortColumns, name, desc, shift);
        /// A different order is a different first page (see `resetPagination`).
        resetPagination(this._pagination);
        this.refreshSortIndicators();
        commitResultShape(this);
    }

    /// Resolve whether the result shape (sorting, filtering, pagination) applies to what this element
    /// currently shows, and mirror the answer into the `shapeable` class that gates its controls.
    ///
    /// Shaping re-runs the query with the `order` / `filter` / `limit` + `page` query-construction
    /// settings, which the server materializes by wrapping the query as a derived table. That only
    /// happens for a result-producing `SELECT` / `UNION`: for anything else (`SHOW`, `DESCRIBE`,
    /// `EXPLAIN`, a write) the settings are silently ignored, so offering the controls there would
    /// produce an unshaped result under an active sort/filter indicator. Shaping is also restricted to
    /// the tab's single result element: a multi-query ("Run all") run sends one request per statement
    /// while a shape names the columns of ONE result, so applying it to the whole run would push an
    /// `ORDER BY` / `WHERE` onto the statements that have no such column and fail them.
    async _refreshShapeAvailability()
    {
        const query = this._queryText;
        const token = ++this._shape_availability_token;
        const single_result = !!this._ownerCell && this._ownerCell.resultEl === this;
        const shapeable = !!query && single_result && await queryIsShapeable(query);
        /// A newer query text was stamped while the lexer was awaited; its own resolution wins.
        if (token !== this._shape_availability_token) { return; }
        this._shapeable = shapeable;
        this._dataTable.classList.toggle('shapeable', shapeable);
        /// The header controls are revealed by that class alone, but the pager is BUILT only when
        /// shaping applies, and this resolution can land after the result has finished rendering (the
        /// lexer is awaited, so the answer always arrives a microtask late at best). Re-render it, which
        /// is idempotent and a no-op until there is a table to page.
        this.renderPagination();
    }

    /// Whether the sort and filter controls are offered on what is displayed: the statement must be
    /// one the query-construction settings can shape (`_shapeable`, see `_refreshShapeAvailability`)
    /// AND the result must be one they have something to do to (see `resultIsWorthShaping`).
    ///
    /// The pager is gated by `_shapeable` alone: it is built only for a result that is longer than the
    /// page it is shown on, or that is already paged - and both of those are results the second
    /// condition keeps, so the two gates never disagree about it.
    _shapingOffered()
    {
        return this._shapeable
            && resultIsWorthShaping(this.rowCount, this._incomplete_result, this._hasResultShape());
    }

    /// Mirror `_shapingOffered` into the `hide-shape-controls` class of the table, which takes the
    /// sort arrows and the filter controls out of every column header (`display: none`, so out of the
    /// tab order too) for a result there is nothing to sort or filter in.
    ///
    /// Recomputed whenever the pager is (re)rendered: that is the pass every render path ends with,
    /// and the one the asynchronous availability check triggers when it resolves, so the class is
    /// evaluated exactly when the row count and `_shapeable` are final - never per row.
    ///
    /// The row count is taken from `rowCount` (the rows the result received) rather than from the
    /// rendered `<tbody>`, whose row count means something else in the two layouts a single-row result
    /// can end up in: the vertical one turns one row into one row per COLUMN, and a shaped empty
    /// result carries the `empty result` marker as a row (see `transposeIfNeeded`).
    _updateShapeControlsVisibility()
    {
        this._dataTable.classList.toggle('hide-shape-controls', !this._shapingOffered());
    }

    /// The hint shown in a column's empty filter input: the shape of a predicate that fits the
    /// column's type. Nothing for the other types, where neither a comparison against a number nor a
    /// `LIKE` pattern is the obvious first thing to write - the input still accepts any expression.
    _filterHint(name)
    {
        if (this._column_is_number[name]) { return '> 10'; }
        if (this._column_is_string[name]) { return "LIKE '%test%'"; }
        return '';
    }

    /// Add a column header's filter controls: the funnel that opens the input, the input itself (with
    /// its glued apply button), and the display of the filter in effect. All three are built with the
    /// header and only shown or hidden afterwards, so what the user typed survives a click elsewhere
    /// and the filter in effect never has to be re-derived from the DOM.
    _appendFilterControls(th, name)
    {
        const toggle = document.createElement('button');
        toggle.type = 'button';
        toggle.className = 'filter-toggle';
        toggle.innerHTML = trustedHTML(QueryResultElement._FUNNEL_ICON);
        const toggle_label = 'Filter by this column (re-runs the query)';
        toggle.title = toggle_label;
        toggle.setAttribute('aria-label', toggle_label);
        toggle.addEventListener('click', (e) => {
            e.stopPropagation();
            this._toggleFilterInput(th, name);
        });
        /// Do not let pressing the icon start a column-resize drag or a text selection, and do not let
        /// it take the focus: an open input closes when it loses focus (see the popover below), so a
        /// focus-stealing press would close the input a moment before its own click could toggle it -
        /// which for this button would then reopen what the user meant to close.
        toggle.addEventListener('mousedown', (e) => { e.stopPropagation(); e.preventDefault(); });
        th.appendChild(toggle);

        const state = document.createElement('span');
        state.className = 'filter-state';
        const text = document.createElement('button');
        text.type = 'button';
        text.className = 'filter-text';
        text.addEventListener('click', (e) => {
            e.stopPropagation();
            this._openFilterInput(th, name);
        });
        text.addEventListener('mousedown', (e) => { e.stopPropagation(); e.preventDefault(); });
        const reset = document.createElement('button');
        reset.type = 'button';
        reset.className = 'filter-reset';
        reset.textContent = '✕';
        const reset_label = 'Remove this filter (re-runs the query)';
        reset.title = reset_label;
        reset.setAttribute('aria-label', reset_label);
        reset.addEventListener('click', (e) => {
            e.stopPropagation();
            this.setColumnFilter(name, '');
        });
        reset.addEventListener('mousedown', (e) => { e.stopPropagation(); e.preventDefault(); });
        state.appendChild(text);
        state.appendChild(reset);
        th.appendChild(state);

        const popover = document.createElement('span');
        popover.className = 'filter-popover';
        /// Clicking or tabbing away abandons the edit and puts the input away again, so a stray click
        /// does not leave an input standing open over the result. `focusout` (which bubbles, unlike
        /// `blur`) with the focus landing outside the popover is exactly "the user went elsewhere":
        /// moving to the apply button inside it is not. The guard on the open column matters because
        /// hiding an already-open input to open another one also fires this, and that late event must
        /// not close the input that has just replaced it.
        popover.addEventListener('focusout', (e) => {
            if (this._open_filter_column !== name) { return; }
            if (e.relatedTarget && popover.contains(e.relatedTarget)) { return; }
            this._closeFilterInput();
        });
        const input = document.createElement('input');
        input.type = 'text';
        input.className = 'filter-input';
        input.placeholder = this._filterHint(name);
        input.setAttribute('aria-label', 'Filter expression for the column ' + name);
        /// Every key pressed in the input stays in the input: the page binds global shortcuts
        /// (Ctrl+Enter to run, `~` for the terminal, ...) on the document, and typing a filter must
        /// not fire them. Enter applies, Escape abandons the edit.
        input.addEventListener('keydown', (e) => {
            e.stopPropagation();
            if (e.key === 'Enter') { this._applyFilterInput(th, name); }
            else if (e.key === 'Escape') { this._closeFilterInput(); }
        });
        input.addEventListener('keyup', (e) => e.stopPropagation());
        /// Keep the apply button's active state in step with what is in the box.
        input.addEventListener('input', () => this._updateFilterApplyState(th, name));
        input.addEventListener('click', (e) => e.stopPropagation());
        input.addEventListener('mousedown', (e) => e.stopPropagation());
        const apply = document.createElement('button');
        apply.type = 'button';
        apply.className = 'filter-apply';
        apply.innerHTML = trustedHTML(QueryResultElement._PLAY_ICON);
        const apply_label = 'Apply this filter (re-runs the query)';
        apply.title = apply_label;
        apply.setAttribute('aria-label', apply_label);
        apply.addEventListener('click', (e) => {
            e.stopPropagation();
            this._applyFilterInput(th, name);
        });
        /// Leave the focus in the input (see the toggle above): pressing this must apply the filter, not
        /// first close the input the filter is being read from.
        apply.addEventListener('mousedown', (e) => { e.stopPropagation(); e.preventDefault(); });
        popover.appendChild(input);
        popover.appendChild(apply);
        th.appendChild(popover);

        this._updateFilterControls(th, name);
    }

    /// Paint one column header's filter controls for the filter currently in effect on it.
    _updateFilterControls(th, name)
    {
        /// A duplicate-named column has no filter controls to paint (see `appendHeader`), and must
        /// not advertise a filter state it offers no control over.
        if (this._duplicate_columns.has(name)) { return; }
        const suffix = this._filters[name] || '';
        th.classList.toggle('filtered-column', suffix !== '');
        const text = th.querySelector('.filter-text');
        if (text)
        {
            text.textContent = suffix;
            const label = 'Filter on this column: ' + name + ' ' + suffix + ' (click to edit)';
            text.title = label;
            text.setAttribute('aria-label', label);
        }
        const input = th.querySelector('.filter-input');
        /// Leave the input alone while it is open - the user may be part-way through editing it - and
        /// otherwise keep it showing the filter in effect, so reopening it edits instead of retypes.
        if (input && this._open_filter_column !== name) { input.value = suffix; }
        this._updateFilterApplyState(th, name);
    }

    /// Whether the apply button has anything to do. An empty box on a column that carries no filter
    /// would neither set one nor remove one, so the button is inactive there - which is the state it is
    /// in the moment the input opens on an unfiltered column. An empty box on a column that IS filtered
    /// keeps it active: emptying the box and applying is how a filter is removed from the input (the
    /// cross beside the filter does the same once the input is closed).
    _updateFilterApplyState(th, name)
    {
        const input = th.querySelector('.filter-input');
        const apply = th.querySelector('.filter-apply');
        if (!input || !apply) { return; }
        apply.disabled = input.value.trim() === '' && !this._filters[name];
    }

    /// Apply what the input holds, from the button or from Enter - both refuse when the button is
    /// inactive, so the key cannot do what the button will not.
    _applyFilterInput(th, name)
    {
        const input = th.querySelector('.filter-input');
        const apply = th.querySelector('.filter-apply');
        if (!input || (apply && apply.disabled)) { return; }
        this.setColumnFilter(name, input.value);
    }

    /// Repaint every column header's filter controls. Cheap (O(columns)) and idempotent.
    refreshFilterIndicators()
    {
        if (!Array.isArray(this._header) || !this._dataTable.tHead) { return; }
        for (let j = 0; j < this._header.length; ++j)
        {
            const th = this._dataTable.tHead.children[j + 1];
            if (th) { this._updateFilterControls(th, this._header[j].name); }
        }
    }

    _toggleFilterInput(th, name)
    {
        if (this._open_filter_column === name) { this._closeFilterInput(); }
        else { this._openFilterInput(th, name); }
    }

    /// Reveal one column's filter input, seeded with the filter in effect on it, and put the caret in
    /// it. Only one input is open at a time, so opening one closes the previous.
    _openFilterInput(th, name)
    {
        this._closeFilterInput();
        this._open_filter_column = name;
        th.classList.add('filter-open');
        const input = th.querySelector('.filter-input');
        if (input)
        {
            input.value = this._filters[name] || '';
            input.focus();
            input.select();
        }
        this._updateFilterApplyState(th, name);
    }

    _closeFilterInput()
    {
        if (this._open_filter_column === null) { return; }
        this._open_filter_column = null;
        if (!this._dataTable.tHead) { return; }
        for (const th of this._dataTable.tHead.children) { th.classList.remove('filter-open'); }
    }

    /// Set (or, for an empty expression, remove) the filter on one column and re-run the query with
    /// it. `suffix` is the predicate text that follows the column name, which is what the header input
    /// takes and what the cell menus produce, so a filter set from a cell and one typed in the header
    /// are the same thing - and one replaces the other on that column.
    setColumnFilter(name, suffix)
    {
        /// No filtering on a duplicate-named column (see `appendHeader`): the filter is keyed by
        /// the name and could not tell it from its namesakes.
        if (!this._shapingOffered() || this._duplicate_columns.has(name)) { return; }
        const value = String(suffix === undefined || suffix === null ? '' : suffix).trim();
        this._closeFilterInput();
        /// In place: `_filters` is the owning cell's object, aliased by every element of that cell.
        if (value === '') { delete this._filters[name]; }
        else { this._filters[name] = value; }
        /// A different set of rows is a different first page (see `resetPagination`).
        resetPagination(this._pagination);
        this.refreshFilterIndicators();
        commitResultShape(this);
    }

    /// The comparisons offered for the selected cell's value, or an empty list when filtering by this
    /// value is not something a menu can offer: an array/tuple/map (whose rendered JSON is not a value
    /// the column can be compared against), a long string (a whole paragraph is not a useful filter),
    /// or a type where the operators below would not type-check.
    ///
    /// Every value arrives as text (the page requests a `JSONStrings…` format), so a numeric column's
    /// literal is the text itself - a column the server typed as a number cannot spell anything that
    /// is not a number - while a date's, an enum's and a string's are quoted, and the substring option
    /// becomes a `LIKE` pattern with the value's own `%` and `_` escaped so it matches literally.
    _cellFilterOptions(name, is_null, text)
    {
        /// A NULL is filterable whatever the column's type is, and only with the null predicates:
        /// `= NULL` is never true.
        if (is_null)
        {
            return [{ label: 'IS NULL', suffix: 'IS NULL' }, { label: 'IS NOT NULL', suffix: 'IS NOT NULL' }];
        }
        /// A boolean has two values and nothing between them, so the menu names them rather than
        /// offering a comparison against the one in this cell: the choice is which of the two to keep,
        /// which is as often the other one as it is this one.
        if (this._column_is_bool[name])
        {
            return [{ label: 'true', suffix: '= true' }, { label: 'false', suffix: '= false' }];
        }
        if (this._column_is_number[name])
        {
            return QueryResultElement._COMPARISON_OPERATORS.map(op => ({ label: op, suffix: op + ' ' + text }));
        }
        /// A `Date` / `DateTime` is ordered like a number, and is compared against the very text the
        /// server rendered it as: a string literal on the other side of the comparison is parsed as the
        /// column's own type, so no formatting or timezone handling is needed on this side.
        if (this._column_is_date[name])
        {
            const literal = quoteStringLiteral(text);
            return QueryResultElement._COMPARISON_OPERATORS.map(op => ({ label: op, suffix: op + ' ' + literal }));
        }
        /// An enum arrives as the NAME of its value, and compares against that name as a string
        /// literal, so equality reads exactly as it looks on screen.
        if (this._column_is_enum[name] && text.length <= QueryResultElement._MAX_CELL_FILTER_LENGTH)
        {
            const literal = quoteStringLiteral(text);
            return [{ label: '=', suffix: '= ' + literal }, { label: '!=', suffix: '!= ' + literal }];
        }
        if (this._column_is_string[name] && text.length <= QueryResultElement._MAX_CELL_FILTER_LENGTH)
        {
            const literal = quoteStringLiteral(text);
            const options = [
                { label: '=', suffix: '= ' + literal },
                { label: '!=', suffix: '!= ' + literal },
            ];
            /// Every string contains the empty one, so that option would be a filter on nothing.
            /// Being equal to it is still a question worth asking.
            if (text === '') { return options; }
            const pattern = escapeLikePattern(text);
            return options.concat([
                { label: 'contains', suffix: 'LIKE ' + quoteStringLiteral('%' + pattern + '%') },
            ]);
        }
        return [];
    }

    /// Add the funnel button to the cell that has just become the selected one, next to its copy icon.
    /// Built here rather than with the cell so that a result of a hundred thousand cells does not
    /// carry a hundred thousand buttons that only one of them can ever show; `_removeCellFilterControls`
    /// takes it away again when the selection moves on.
    _appendCellFilterButton(td)
    {
        if (!this._shapingOffered()) { return; }
        if (!Array.isArray(this._header) || !this._dataTable.tHead) { return; }
        /// The leading row-number cell is at index 0, so data column `j` is at cell index `j + 1`.
        const column = this._header[td.cellIndex - 1];
        if (!column) { return; }
        /// No cell filters on a duplicate-named column either (see `appendHeader`) - and its
        /// per-type maps are unreliable anyway, each namesake having overwritten the other's.
        if (this._duplicate_columns.has(column.name)) { return; }
        const text = td._filterText || '';
        const options = this._cellFilterOptions(column.name, this._cellIsNull(td, column.name, text), text);
        if (options.length === 0) { return; }

        const button = document.createElement('span');
        button.className = 'cell-filter';
        button.innerHTML = trustedHTML(QueryResultElement._FUNNEL_ICON);
        const label = 'Filter by this value';
        button.title = label;
        button.setAttribute('aria-label', label);
        button.onclick = (e) => {
            e.stopPropagation();
            this._toggleCellFilterMenu(td, column.name, options);
        };
        td.appendChild(button);
    }

    /// Whether a cell holds SQL NULL. `data-is-null` is set from the original value when the row
    /// arrives as JSON (`_renderCell`), but the page's own default format is a `JSONCompactStrings…`
    /// one, where the server writes a NULL as its plain-text representation - the very glyph this page
    /// displays NULLs with - inside an ordinary JSON string, so nothing marks the cell. Fall back to
    /// that glyph, which can only be data in a column that cannot hold NULL at all.
    _cellIsNull(td, name, text)
    {
        if ('isNull' in td.dataset) { return true; }
        return !!this._column_is_nullable[name] && text === QueryResultElement._NULL_TEXT;
    }

    _removeCellFilterControls(td)
    {
        for (const el of td.querySelectorAll('.cell-filter, .cell-filter-menu')) { el.remove(); }
    }

    /// Open (or close again) the comparison menu for the selected cell. Built on demand and thrown
    /// away with the selection, like the funnel that opens it.
    _toggleCellFilterMenu(td, name, options)
    {
        const open = td.querySelector('.cell-filter-menu');
        if (open) { open.remove(); return; }
        const menu = document.createElement('span');
        menu.className = 'cell-filter-menu';
        for (const option of options)
        {
            const item = document.createElement('button');
            item.type = 'button';
            item.className = 'cell-filter-op';
            item.textContent = option.label;
            const label = 'Keep only the rows where ' + name + ' ' + option.suffix + ' (re-runs the query)';
            item.title = label;
            item.setAttribute('aria-label', label);
            item.addEventListener('click', (e) => {
                e.stopPropagation();
                this.setColumnFilter(name, option.suffix);
            });
            item.addEventListener('mousedown', (e) => e.stopPropagation());
            menu.appendChild(item);
        }
        td.appendChild(menu);
        this._positionCellFilterMenu(menu);
    }

    /// Keep the comparison menu on screen. It hangs from the cell's right edge and grows leftwards -
    /// which is where the room is for most cells - so for one near the left of the page its first
    /// options would run off the side and be neither readable nor clickable. Nudge it back right by
    /// however far it overhangs, leaving it as close to the cell as it can be. Measured rather than
    /// decided from the column index: what matters is where the cell has ended up on screen, which the
    /// column widths, the horizontal scroll and the window size all have a say in.
    ///
    /// The line it may not cross is the table's left edge, or the window's when the table is scrolled
    /// out past it - the menu should not hang off into the page around the result, and must not leave
    /// the window at all.
    _positionCellFilterMenu(menu)
    {
        const bound = Math.max(QueryResultElement._MENU_VIEWPORT_MARGIN,
                               this._dataTable.getBoundingClientRect().left);
        const overhang = bound - menu.getBoundingClientRect().left;
        if (overhang > 0) { menu.style.right = (-1 - overhang) + 'px'; }
    }

    /// How many rows one page holds: exactly as many as this result can display before it truncates
    /// (`_max_rows`, or fewer for a wide result capped by `_max_cells`). Deriving the page size from
    /// the display limit is what makes the first page of a truncated result the page the user is
    /// already looking at, so paging on from it is continuous. It depends only on the column count, so
    /// it is the same for every page of the same query.
    _pageSize()
    {
        const columns = Array.isArray(this._header) ? this._header.length : 0;
        if (columns <= 0) { return 0; }
        return Math.max(1, Math.min(this._max_rows, Math.floor(this._max_cells / columns)));
    }

    /// How many rows of the result come before the page being shown: the offset the server skipped for
    /// it, `size * (page - 1)` (see `shapeUrlParams`). The row-number column counts from it, so the
    /// numbers name the rows' positions in the whole result and stay the same rows' numbers on whatever
    /// page they are shown - rather than restarting at 1 on every page. Zero while no page is selected,
    /// which is the unpaginated first page.
    ///
    /// While no page is selected the offset is `_skipped_rows` instead, which is zero except when a
    /// failed run's snapshot is replayed: the failure path drops the tab's shape (see `postSingle`), so
    /// the restored element has no page to compute the offset from, and the snapshot carries the count
    /// the rows were numbered from live (`skipped_rows`) so they restore with the same numbers.
    _rowNumberOffset()
    {
        const { page, size } = this._pagination;
        if (!(page >= 1) || !(size >= 1)) { return this._skipped_rows; }
        return size * (page - 1);
    }

    /// (Re)render the pager under the table.
    ///
    /// It appears when there is something to page through: the result was cut off at the display limit
    /// (so there are more rows than are shown), or the result is already paginated (in which case each
    /// page is exactly full, so nothing is "cut off" any more and only this keeps the pager). The total
    /// number of pages is unknown - the server is not asked to count the rows - so the pager offers the
    /// ten previous pages, the current one, the next one, and an ellipsis that takes a page number.
    ///
    /// The next page is offered only while the current one is FULL. A page that came back short is the
    /// end of the result: there is nothing on the page after it, so offering it would only lead to an
    /// empty one. (A page that is exactly the last full one still offers a next page - telling those
    /// apart would mean counting the rows of the whole result.)
    renderPagination()
    {
        /// The header controls rest on the same facts as the pager - `_shapeable`, the row count, the
        /// shape - and so are (re)evaluated in the same pass (see `_updateShapeControlsVisibility`),
        /// before the early returns below: each of those is a case where they are not on offer either.
        this._updateShapeControlsVisibility();
        this._clearElement(this._pager);
        if (!this._shapeable) { return; }
        /// Only a normal tabular result pages: no header (raw text, a chart, an image, an error) or no
        /// header row (the vertical single-row layout) means there is nothing to page through.
        if (!Array.isArray(this._header) || this._header.length === 0 || !this._dataTable.tHead) { return; }
        const active = this._pagination.page >= 1;
        if (!active && !this._incomplete_result) { return; }

        const current = active ? this._pagination.page : 1;
        const size = active ? this._pagination.size : this._pageSize();
        const last = this.rowCount >= size ? current + 1 : current;
        const first = Math.max(1, current - QueryResultElement._PAGER_PREVIOUS_PAGES);
        this._pager.style.display = 'flex';
        this._pager.appendChild(document.createTextNode('Page:'));
        for (let page = first; page <= last; ++page)
        {
            const button = document.createElement('button');
            button.type = 'button';
            button.className = page === current ? 'page-btn current' : 'page-btn';
            button.textContent = String(page);
            if (page === current)
            {
                button.setAttribute('aria-current', 'page');
                button.disabled = true;
            }
            else
            {
                button.title = 'Show page ' + page + ' (re-runs the query)';
                button.addEventListener('click', (e) => { e.stopPropagation(); this._goToPage(page); });
            }
            this._pager.appendChild(button);
        }
        this._appendPageJump();
        this._appendPageSize(size);
    }

    /// The trailing ellipsis of the pager: the number of pages is unknown, so instead of listing them
    /// it turns into an input for any page number. The number is taken when the input loses focus (as
    /// Enter does, by blurring it), so it is committed once however the user leaves the field.
    _appendPageJump()
    {
        const jump = document.createElement('button');
        jump.type = 'button';
        jump.className = 'page-btn';
        jump.textContent = '…';
        const label = 'Go to a page by number';
        jump.title = label;
        jump.setAttribute('aria-label', label);
        jump.addEventListener('click', (e) => {
            e.stopPropagation();
            const input = document.createElement('input');
            input.type = 'text';
            input.inputMode = 'numeric';
            input.className = 'page-input';
            input.placeholder = 'page';
            input.setAttribute('aria-label', label);
            /// Keep every key in the input: the page binds global shortcuts on the document.
            input.addEventListener('keydown', (ev) => {
                ev.stopPropagation();
                if (ev.key === 'Enter') { input.blur(); }
                else if (ev.key === 'Escape') { input.value = ''; input.blur(); }
            });
            input.addEventListener('keyup', (ev) => ev.stopPropagation());
            input.addEventListener('blur', () => {
                const page = Math.floor(Number(input.value.trim()));
                /// A blur with nothing usable typed just puts the ellipsis back, so an accidental
                /// click costs nothing.
                if (page >= 1) { this._goToPage(page); }
                else { this.renderPagination(); }
            });
            jump.replaceWith(input);
            input.focus();
        });
        this._pager.appendChild(jump);
    }

    /// How many rows a page holds, shown after the page numbers and edited the same way as the page
    /// jump: click the value, type another, and it is taken when the field loses focus.
    _appendPageSize(size)
    {
        const label = document.createElement('span');
        label.className = 'page-size-label';
        label.appendChild(document.createTextNode('Per page:'));
        this._pager.appendChild(label);

        const button = document.createElement('button');
        button.type = 'button';
        button.className = 'page-btn';
        button.textContent = String(size);
        const title = 'Rows per page (at most ' + this._pageSize() + ', which is all this result can show at once)';
        button.title = title;
        button.setAttribute('aria-label', title);
        button.addEventListener('click', (e) => {
            e.stopPropagation();
            const input = document.createElement('input');
            input.type = 'text';
            input.inputMode = 'numeric';
            input.className = 'page-input';
            input.value = String(size);
            input.setAttribute('aria-label', title);
            /// Keep every key in the input: the page binds global shortcuts on the document.
            input.addEventListener('keydown', (ev) => {
                ev.stopPropagation();
                if (ev.key === 'Enter') { input.blur(); }
                else if (ev.key === 'Escape') { input.value = ''; input.blur(); }
            });
            input.addEventListener('keyup', (ev) => ev.stopPropagation());
            input.addEventListener('blur', () => {
                const entered = Math.floor(Number(input.value.trim()));
                if (entered >= 1) { this._setPageSize(entered); }
                else { this.renderPagination(); }
            });
            button.replaceWith(input);
            input.focus();
            input.select();
        });
        this._pager.appendChild(button);
    }

    /// Re-cut the result into pages of a different size and show the first of them. The page number is
    /// not kept: pages of a new size hold different rows, so the one the user was on no longer denotes
    /// the slice they were looking at (the same reason changing the sort or a filter starts over).
    ///
    /// Capped at what this result can display at once: a larger page would return rows the table then
    /// truncates away, and the next page would start beyond them, so paging on would silently skip the
    /// rows that never fit. The cap is what the value shows afterwards, so it is always the size in
    /// effect rather than the one that was asked for.
    _setPageSize(size)
    {
        if (!this._shapeable) { return; }
        const cap = this._pageSize();
        if (!(size >= 1) || cap < 1) { return; }
        /// In place: `_pagination` is the owning cell's object, aliased by every element of that cell.
        this._pagination.size = Math.min(Math.floor(size), cap);
        this._pagination.page = 1;
        commitResultShape(this);
    }

    /// Show one page of the result: the page becomes the `page` construction setting and the display
    /// limit its `limit`, and the query is re-run. An already paginated result keeps the page size it
    /// started with, so the pages stay the same slices for the whole session.
    _goToPage(page)
    {
        if (!this._shapeable) { return; }
        const size = this._pagination.size >= 1 ? this._pagination.size : this._pageSize();
        /// A finite integer only: `Number('1e309')` is `Infinity`, which passes every lower bound and
        /// would make the pager's `for (let page = first; page <= last; ++page)` loop forever.
        if (!Number.isFinite(page) || !(page >= 1) || size < 1) { return; }
        /// In place: `_pagination` is the owning cell's object, aliased by every element of that cell.
        this._pagination.page = page;
        this._pagination.size = size;
        commitResultShape(this);
    }

    /// The sequence of color coding modes available for a column, in cycling order. Value columns
    /// (numbers, Date/DateTime) support all four modes; other columns only none <-> categorical.
    _colorModeCycle(name)
    {
        return this._columnSupportsValueColoring(name)
            ? ['bar', 'heatmap', 'categorical', 'none']
            : ['none', 'categorical'];
    }

    /// Switch a column to the next color coding mode. Numeric columns cycle through
    /// bar -> heatmap -> categorical -> none; non-numeric columns toggle none <-> categorical.
    _cycleColorMode(name)
    {
        const cycle = this._colorModeCycle(name);
        const idx = cycle.indexOf(this._effectiveColorMode(name));
        const next = cycle[(idx + 1) % cycle.length];

        /// Store only non-default choices, to keep the URL and history state compact.
        if (next === this._defaultColorMode(name))
        {
            delete this._colorModes[name];
        }
        else
        {
            this._colorModes[name] = next;
        }

        /// The modes are shared by column name WITHIN one notebook cell, so every result table of
        /// that cell which has this column must be repainted (not just the clicked one) to stay in
        /// sync: a "Run all" renders one table per statement, all sharing the cell's mode object.
        /// Scope to the owning cell (falling back to the tab's panel for a result with no cell, and
        /// to this element alone outside a tab): other cells and tabs keep their own modes.
        for (const el of this._sharedColorScope())
        {
            el.refreshColumnColor(name);
        }
        persistColorModes(this._ownerCell);
    }

    /// Repaint one column for the current (shared) mode and refresh its header toggle title.
    /// A no-op for tables that do not have this column, or that are not in normal tabular layout
    /// (raw/chart/image results, or the vertical transposed layout, which has no header row).
    refreshColumnColor(name)
    {
        if (!Array.isArray(this._header) || !this._dataTable.tHead) { return; }
        const col_idx = this._columnIndex(name);
        if (col_idx < 0) { return; }

        this._applyColumnColor(name, col_idx);
        /// The new mode can colorize (or de-colorize) a single-row table whose toggles were hidden,
        /// so re-evaluate their visibility to keep an active mode reachable.
        this._updateColorizeToggleVisibility();
        /// Keep the active-cell categorical emphasis consistent with the new mode.
        this._scheduleCategoricalEmphasis();

        /// The header cells are direct `<th>` children of `<thead>` (not wrapped in a `<tr>`),
        /// with the row-number header at index 0, so the column's header is `children[col_idx]`.
        const toggle = this._dataTable.tHead.children[col_idx]?.querySelector('.colorize-toggle');
        if (toggle) { this._updateColorizeToggleTitle(toggle, name); }
    }

    /// Per-type default color mode: `bar` for plain numbers, `none` for everything else
    /// (including Date/DateTime, which are colorable but show no visualization by default).
    _defaultColorMode(name)
    {
        return this._column_is_number[name] ? 'bar' : 'none';
    }

    /// Effective color coding mode for a column: an explicit user choice if present and supported
    /// by this column's type, otherwise the per-type default. The support check matters in
    /// multi-query mode, where the mode is shared by column name across tables: e.g. a numeric
    /// column's `heatmap` must not leak into a string column of the same name (which would also
    /// break its none <-> categorical cycle), so it falls back to the default there.
    _effectiveColorMode(name)
    {
        if (Object.prototype.hasOwnProperty.call(this._colorModes, name))
        {
            const stored = this._colorModes[name];
            if (this._colorModeCycle(name).includes(stored)) { return stored; }
        }
        return this._defaultColorMode(name);
    }

    /// Columns whose value can drive the bar/heatmap modes: plain numbers and Date/DateTime.
    _columnSupportsValueColoring(name)
    {
        return this._column_is_number[name] || this._column_is_date[name];
    }

    /// Numeric value of a cell's displayed text. Date/DateTime text is parsed into a timestamp
    /// so it can be ordered and scaled like a number; everything else is parsed as a plain number.
    _parseNumeric(name, text)
    {
        if (this._column_is_date[name])
        {
            /// Parse the calendar components and combine them with `Date.UTC`, so the value is
            /// independent of the viewer's browser timezone and DST (`Date.parse` would apply the
            /// local zone, which can make the color scale non-monotonic). Accepts `YYYY-MM-DD` and
            /// `YYYY-MM-DD HH:MM:SS[.fff]` (the time part and fractional seconds are optional).
            const m = String(text).match(/^(\d+)-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?)?/);
            if (!m) { return NaN; }
            const base = Date.UTC(+m[1], +m[2] - 1, +m[3], +(m[4] || 0), +(m[5] || 0), +(m[6] || 0));
            /// Add the fractional seconds OUTSIDE `Date.UTC`, whose millisecond argument is truncated
            /// to an integer, as a fractional number of milliseconds. The result is a JS double, so
            /// it is exact to roughly microsecond precision near modern timestamps (the ULP of a
            /// ~1.7e12 ms value is ~2e-4 ms). That covers `Date`, `DateTime` and `DateTime64` up to
            /// microseconds; `DateTime64(9)` differences below a microsecond are not distinguished
            /// in the color scale, which is acceptable for a visualization (such a span is not
            /// visually meaningful) and would otherwise require BigInt arithmetic throughout.
            const frac_ms = m[7] ? Number('0.' + m[7]) * 1000 : 0;
            return base + frac_ms;
        }
        return +text;
    }

    _columnIndex(name)
    {
        for (let i = 0; i < this._header.length; ++i)
        {
            if (this._header[i].name === name) { return i + 1; }
        }
        return -1;
    }

    /// Rows whose data cells participate in coloring: the body rows and the totals row,
    /// but not the header (so a categorical column does not tint its own header cell).
    _colorTargetRows()
    {
        let rows = [];
        for (const tbody of this._dataTable.tBodies)
        {
            for (const row of tbody.rows) { rows.push(row); }
        }
        if (this._dataTable.tFoot)
        {
            for (const row of this._dataTable.tFoot.rows) { rows.push(row); }
        }
        return rows;
    }

    /// Min/max for a numeric column. Prefers the server-provided extremes (computed over the
    /// whole result), falling back to the displayed values when the extremes are unavailable.
    _numericColumnRange(name, col_idx)
    {
        if (this._extremes.min && this._extremes.max
            && this._extremes.min[name] !== undefined && this._extremes.max[name] !== undefined)
        {
            const min = this._parseNumeric(name, this._extremes.min[name]);
            const max = this._parseNumeric(name, this._extremes.max[name]);
            if (Number.isFinite(min) && Number.isFinite(max) && max > min) { return { min, max }; }
        }

        let min = Infinity;
        let max = -Infinity;
        for (const row of this._colorTargetRows())
        {
            const cell = row.cells[col_idx];
            if (!cell) { continue; }
            const value = this._parseNumeric(name, (cell.querySelector('.cell-content') || cell).innerText);
            if (!Number.isFinite(value)) { continue; }
            if (value < min) { min = value; }
            if (value > max) { max = value; }
        }
        return max > min ? { min, max } : null;
    }

    /// Deterministic hue in [0, 360) from a string, using an FNV-1a hash. Only the hue varies;
    /// the lightness and chroma are fixed (see the `--viz-cell-*` variables). The full 32-bit
    /// hash is mapped across the hue circle (not reduced modulo 360) to minimize collisions.
    _hashHue(str)
    {
        let hash = 0x811c9dc5;
        for (let i = 0; i < str.length; ++i)
        {
            hash ^= str.charCodeAt(i);
            hash = Math.imul(hash, 0x01000193);
        }
        return (hash >>> 0) / 4294967296 * 360;
    }

    /// Reset coloring on both layers of every cell in a column: the inner `.cell-content` div
    /// (used by bar mode) and the `<td>` itself (used by heatmap/categorical to fill the whole cell).
    /// Also drops any categorical same-value font-weight emphasis.
    _clearColumnColor(col_idx)
    {
        for (const row of this._colorTargetRows())
        {
            const cell = row.cells[col_idx];
            if (!cell) { continue; }
            cell.style.background = '';
            const div = cell.querySelector('.cell-content');
            if (div) { div.style.background = ''; div.style.fontWeight = ''; div.style.color = ''; }
        }
    }

    /// Apply the current color coding mode to every cell of one column.
    _applyColumnColor(name, col_idx)
    {
        if (col_idx < 0) { return; }
        const mode = this._effectiveColorMode(name);
        const rows = this._colorTargetRows();

        /// Reset both layers first, so switching modes never leaves stale coloring behind.
        this._clearColumnColor(col_idx);

        if (mode === 'none')
        {
            return;
        }

        /// Heatmap and categorical color the whole cell: the background goes on the `<td>` (which
        /// spans the full row height) rather than the inner div, so a cell shorter than a taller
        /// neighbour in the same row is still fully filled.
        if (mode === 'categorical')
        {
            for (const row of rows)
            {
                const cell = row.cells[col_idx];
                if (!cell) { continue; }
                /// Empty strings and NULLs carry no category, so leave them uncolored. NULL is
                /// detected from the original value (marked in `_renderCell`), not the rendered
                /// glyph, so a real string value equal to the NULL glyph still gets a color.
                if (cell.dataset.isNull !== undefined) { continue; }
                const text = (cell.querySelector('.cell-content') || cell).innerText;
                if (text === '') { continue; }
                const hue = this._hashHue(text);
                cell.style.background = `oklch(var(--viz-cell-lightness) var(--viz-cell-chroma) ${hue})`;
            }
            return;
        }

        /// The remaining modes (bar, heatmap) need a numeric range; for non-numeric columns
        /// (other than Date/DateTime) there is nothing to scale, so leave the cleared coloring.
        const range = this._columnSupportsValueColoring(name) ? this._numericColumnRange(name, col_idx) : null;
        if (!range)
        {
            return;
        }

        if (mode === 'heatmap')
        {
            const span = range.max - range.min;
            for (const row of rows)
            {
                const cell = row.cells[col_idx];
                if (!cell) { continue; }
                const value = this._parseNumeric(name, (cell.querySelector('.cell-content') || cell).innerText);
                if (!Number.isFinite(value)) { continue; }
                const t = Math.min(1, Math.max(0, (value - range.min) / span));
                /// Map low -> high values to a blue -> red hue sweep.
                const hue = 260 - 235 * t;
                cell.style.background = `oklch(var(--viz-cell-lightness) var(--viz-cell-chroma) ${hue})`;
            }
            return;
        }

        /// mode === 'bar' for Date/DateTime: a zero baseline is meaningless for timestamps,
        /// so the bar spans the column's min..max range, with min rendered as an empty bar.
        if (this._column_is_date[name])
        {
            const span = range.max - range.min;
            for (const row of rows)
            {
                const cell = row.cells[col_idx];
                if (!cell) { continue; }
                const div = cell.querySelector('.cell-content') || cell;
                const value = this._parseNumeric(name, div.innerText);
                if (!Number.isFinite(value)) { div.style.background = ''; continue; }
                const ratio = Math.min(1, Math.max(0, (value - range.min) / span));
                div.style.background = `linear-gradient(to right,
                    var(--bar-color) 0%, var(--bar-color) ${100 * ratio}%,
                    var(--element-background-color) ${100 * ratio}%, var(--element-background-color) 100%)`;
            }
            return;
        }

        /// mode === 'bar': a horizontal bar whose length is proportional to the value,
        /// two-sided when the column has negative values.
        const double_sided = range.min < 0;
        const ratio_positive = range.max / (range.max - range.min);
        const ratio_negative = 1 - ratio_positive;

        for (const row of rows)
        {
            const cell = row.cells[col_idx];
            if (!cell) { continue; }
            const div = cell.querySelector('.cell-content') || cell;
            const value = this._parseNumeric(name, div.innerText);

            if (!double_sided)
            {
                if (value > 0)
                {
                    const ratio = value / range.max;
                    div.style.background = `linear-gradient(to right,
                        var(--bar-color) 0%, var(--bar-color) ${100 * ratio}%,
                        var(--element-background-color) ${100 * ratio}%, var(--element-background-color) 100%)`;
                }
                else
                {
                    div.style.background = '';
                }
            }
            else if (value > 0)
            {
                const ratio = value / range.max;
                div.style.background = `linear-gradient(to right,
                    var(--element-background-color) 0%, var(--element-background-color) ${100 * ratio_negative}%,
                    var(--bar-color) ${100 * ratio_negative}%, var(--bar-color) ${100 * (ratio_negative + ratio * ratio_positive)}%,
                    var(--element-background-color) ${100 * (ratio_negative + ratio * ratio_positive)}%, var(--element-background-color) 100%)`;
            }
            else if (value < 0)
            {
                const ratio = value / range.min;
                div.style.background = `linear-gradient(to right,
                    var(--element-background-color) 0%, var(--element-background-color) ${100 * (1 - ratio) * ratio_negative}%,
                    var(--bar-color-negative) ${100 * (1 - ratio) * ratio_negative}%, var(--bar-color-negative) ${100 * ratio_negative}%,
                    var(--element-background-color) ${100 * ratio_negative}%, var(--element-background-color) 100%)`;
            }
            else
            {
                div.style.background = '';
            }
        }
    }

    /// Whether a column is currently painted with color: it has an effective mode that both differs
    /// from the per-type default and actually colorizes (anything other than `none`). Such a column
    /// is "already colorized", so it keeps its toggle even on a single-row result — the modes are
    /// shared by column name across tables, so a mode persisted from an earlier multi-row query
    /// would otherwise have no visible control to switch it back off. A column explicitly set to
    /// `none` (e.g. a numeric column whose default is `bar`) paints nothing, so it does not qualify.
    _columnIsColorized(name)
    {
        const mode = this._effectiveColorMode(name);
        return mode !== 'none' && mode !== this._defaultColorMode(name);
    }

    /// Show or hide the per-column colorize toggles for this result. Per-column color coding
    /// compares values across rows; with no more than a single row there is nothing to compare, so
    /// the toggles are hidden. A totals row (from `WITH TOTALS`) is a second comparable value per
    /// column, so coloring stays meaningful there. The hiding is per column: a column already
    /// colorized with a non-default mode is exempted (its header keeps `keep-colorize-toggle`), so
    /// that mode stays clearable, while unrelated single-value columns still hide their toggle.
    /// Recomputed on the final repaint and whenever a mode is cycled (a shared mode can colorize a
    /// single-row table) — never per row.
    _updateColorizeToggleVisibility()
    {
        const tbody = this._dataTable.tBodies[0];
        this._dataTable.classList.toggle('hide-colorize-toggle',
            !this._totals && (!tbody || tbody.rows.length <= 1));

        /// Mark the header of every already-colorized column, so its toggle survives the table-wide
        /// hiding above. Iterating the header (rather than one class for the whole table) keeps the
        /// exemption per column: one colorized column must not reveal every other column's toggle.
        const thead = this._dataTable.tHead;
        if (!thead || !Array.isArray(this._header)) { return; }
        for (const column of this._header)
        {
            const th = thead.children[this._columnIndex(column.name)];
            if (th) { th.classList.toggle('keep-colorize-toggle', this._columnIsColorized(column.name)); }
        }
    }

    /// Re-apply color coding for every column (after rendering or restoring a result).
    applyColumnColors()
    {
        /// Only tabular results have a column header array; raw/chart/image results do not.
        if (!Array.isArray(this._header)) { return; }
        this._updateColorizeToggleVisibility();
        /// Vertical (transposed) single-row results do not show per-column color coding.
        if (this._willTranspose()) { return; }
        let col_idx = 0;
        for (const column of this._header)
        {
            ++col_idx;
            this._applyColumnColor(column.name, col_idx);
        }
        this._scheduleCategoricalEmphasis();
        /// Apply the pinned-column layout here too: `applyColumnColors` runs in every table-render
        /// path (live run and both history-restore paths) once all rows are present, so this is the
        /// single common point at which the pinned columns get their sticky offsets on first paint.
        this.applyPinnedColumns();
    }

    /// Recompute the categorical emphasis after a 100 ms quiet period. Coalesces bursts of
    /// selection changes (e.g. holding an arrow key) into a single recomputation.
    _scheduleCategoricalEmphasis()
    {
        clearTimeout(this._emphasis_timer);
        this._emphasis_timer = setTimeout(() => this._refreshCategoricalEmphasis(), 100);
    }

    /// Apply (or remove) the same-value emphasis on a single cell: a heavier font and a
    /// full-contrast text color (`--text-color-active` is pure black in the light theme and pure
    /// white in the dark theme). The background color is left unchanged.
    _setCellEmphasis(cell, on)
    {
        const target = cell.querySelector('.cell-content') || cell;
        target.style.fontWeight = on ? '600' : '';
        target.style.color = on ? 'var(--text-color-active)' : '';
    }

    /// Remove the emphasis from the previously emphasized column, if any, and reset the
    /// emphasis-tracking state.
    _clearCategoricalEmphasis()
    {
        if (this._emphasized_col_idx === null) { return; }
        for (const row of this._colorTargetRows())
        {
            const c = row.cells[this._emphasized_col_idx];
            if (c) { this._setCellEmphasis(c, false); }
        }
        this._emphasized_col_idx = null;
        this._emphasized_value = null;
        this._emphasized_active_cell = null;
    }

    /// In categorical mode, emphasize the other cells that share the active cell's value (the
    /// background colors stay unchanged). The active cell itself is left unemphasized. A no-op for
    /// any other mode. Called whenever the selection changes.
    _refreshCategoricalEmphasis()
    {
        /// The vertical (transposed) single-row layout shows no color coding (`applyColumnColors`
        /// skips it), so it must not participate in categorical emphasis either. A transposed table
        /// has no `tHead` (dropped by `transposeIfNeeded`), and every value cell there has
        /// `cellIndex == 1`, which would otherwise be matched against the first column's stored
        /// mode. Clear any leftover emphasis and bail out.
        if (!this._dataTable.tHead)
        {
            this._clearCategoricalEmphasis();
            return;
        }

        /// Identify the new emphasis target: the active cell's column and value, but only when it
        /// is a categorical column. Otherwise there is nothing to emphasize.
        const cell = this._current_selected_cell;
        let col_idx = null;
        let active_text = null;
        if (cell && Array.isArray(this._header))
        {
            const idx = cell.cellIndex;
            const name = this._header[idx - 1]?.name;
            if (name !== undefined && this._effectiveColorMode(name) === 'categorical')
            {
                /// Empty strings and NULLs carry no category (mirroring `_applyColumnColor`), so
                /// selecting one emphasizes nothing. NULL is detected from the original value marked
                /// in `_renderCell`, not the rendered glyph, so a real string value equal to the NULL
                /// glyph is still a category.
                const text = (cell.querySelector('.cell-content') || cell).innerText;
                if (cell.dataset.isNull === undefined && text !== '')
                {
                    col_idx = idx;
                    active_text = text;
                }
            }
        }

        /// Fast path: same column and same value as before, so the set of same-value cells is
        /// unchanged and only the active cell moved within it. The old active cell becomes an
        /// emphasized peer, the new active cell drops back to normal — no full re-scan.
        if (col_idx !== null && col_idx === this._emphasized_col_idx && active_text === this._emphasized_value)
        {
            if (this._emphasized_active_cell && this._emphasized_active_cell !== cell)
            {
                this._setCellEmphasis(this._emphasized_active_cell, true);
            }
            this._setCellEmphasis(cell, false);
            this._emphasized_active_cell = cell;
            return;
        }

        /// Clear the emphasis on the previously emphasized column.
        this._clearCategoricalEmphasis();

        if (col_idx === null) { return; }

        for (const row of this._colorTargetRows())
        {
            const c = row.cells[col_idx];
            if (!c) { continue; }
            /// A real NULL peer must not match a real string equal to the NULL glyph, so exclude
            /// NULL cells from grouping just like `_applyColumnColor` does. Empty cells never match
            /// here because `active_text` is guaranteed non-empty above.
            const target = c.querySelector('.cell-content') || c;
            this._setCellEmphasis(c, c !== cell && c.dataset.isNull === undefined && target.innerText === active_text);
        }
        this._emphasized_col_idx = col_idx;
        this._emphasized_value = active_text;
        this._emphasized_active_cell = cell;
    }

    renderTotals()
    {
        if (!this._totals) return;

        let table = this._dataTable;
        let tfoot = document.createElement('tfoot');
        let tr = document.createElement('tr');

        let td = document.createElement('td');
        td.className = 'row-number';
        td.appendChild(document.createTextNode('\u03A3'));
        tr.appendChild(td);

        for (const column of this._header)
        {
            const td = this._renderCell(column.name, this._totals[column.name]);
            tr.appendChild(td);
        }

        tfoot.appendChild(tr);
        table.appendChild(tfoot);
    }

    /// A single wide row is displayed vertically (each column becomes its own row). The condition
    /// is evaluated before `renderTotals`/`transposeIfNeeded`, where the DOM is identical, so
    /// `applyColumnColors` can rely on it to skip coloring in this mode.
    _willTranspose()
    {
        const table = this._dataTable;
        if (this._totals) { return false; }
        if (!Array.isArray(this._header) || this._header.length == 0) { return false; }
        /// A result the user has shaped keeps its horizontal layout even when it would otherwise be
        /// shown vertically. The vertical layout drops the header row, and with it the only controls
        /// that can change or clear the sort and the filters - so a filter matching nothing (an empty
        /// result, which is shown vertically) would leave the user with no way to take it off again.
        /// `_renderEmptyResultRow` shows the marker the vertical layout would have shown.
        if (this._hasResultShape()) { return false; }
        if (table.rows.length > 1) { return false; }
        /// An empty result (no data rows) is shown vertically too, so `transposeIfNeeded` can
        /// render its `empty result` marker; this does not depend on the column count.
        if (table.rows.length == 0) { return true; }
        /// A single row is shown vertically only when it is wide: more than five cells, counting
        /// the leading row-number cell.
        return table.rows[0].cells.length > 5;
    }

    /// Whether this result carries a user-chosen shape (see the result-shape helpers): a sort, a
    /// filter, or a selected page.
    _hasResultShape()
    {
        return this._sortColumns.length > 0
            || Object.keys(this._filters).length > 0
            || this._pagination.page >= 1;
    }

    /// Show the "empty result" marker as an ordinary row spanning the table, for a shaped result that
    /// came back empty and therefore keeps its header (see `_willTranspose`) instead of being replaced
    /// by the vertical layout that would otherwise carry the marker.
    _renderEmptyResultRow()
    {
        const tbody = this._dataTable.tBodies[0];
        if (!tbody || tbody.rows.length > 0) { return; }
        const tr = document.createElement('tr');
        const td = document.createElement('td');
        /// One cell across every data column plus the leading row-number column.
        td.colSpan = this._header.length + 1;
        td.className = 'empty-result';
        const div = document.createElement('div');
        div.className = 'empty-result';
        div.appendChild(document.createTextNode('empty result'));
        td.appendChild(div);
        tr.appendChild(td);
        tbody.appendChild(tr);
    }

    transposeIfNeeded()
    {
        /// A shaped result stays horizontal (see `_willTranspose`); when it is empty it still needs the
        /// marker the vertical layout would have drawn.
        if (this._hasResultShape() && !this._totals
            && Array.isArray(this._header) && this._header.length > 0
            && this._dataTable.rows.length === 0)
        {
            this._renderEmptyResultRow();
            return;
        }
        if (!this._willTranspose()) { return; }
        let table = this._dataTable;

        let heads = table.tHead.childNodes;
        let values = table.rows[0]?.cells;
        let num_cols = heads.length - 1;

        let new_tbody = document.createElement('tbody');
        for (let i = 0; i < num_cols; ++i)
        {
            let tr = document.createElement('tr');
            let th = heads[1];
            th.className = 'right';
            th.style.width = '0';
            th.removeChild(th.querySelector('.resizer'));
            /// No per-column color coding in vertical mode, so drop the colorize toggle too.
            const toggle = th.querySelector('.colorize-toggle');
            if (toggle) { th.removeChild(toggle); }
            /// No horizontal column layout in vertical mode, so drop the pin toggle too.
            const pin_toggle = th.querySelector('.pin-toggle');
            if (pin_toggle) { th.removeChild(pin_toggle); }
            /// Vertical mode is used for a result of at most one row, where sorting cannot reorder
            /// anything, so drop the sort arrows as well. `_toggleSort` is unreachable afterwards,
            /// and `refreshSortIndicators` tolerates their absence.
            const sort_toggles = th.querySelector('.sort-toggles');
            if (sort_toggles) { th.removeChild(sort_toggles); }
            tr.appendChild(th);
            if (values)
            {
                let td = values[1];
                td.classList.remove('right');
                tr.appendChild(td);
            }
            else if (i == 0)
            {
                let td = document.createElement('td');
                td.rowSpan = num_cols;
                td.className = 'empty-result';
                let div = document.createElement('div');
                div.appendChild(document.createTextNode("empty result"));
                div.className = 'empty-result';
                td.appendChild(div);
                tr.appendChild(td);
            }
            new_tbody.appendChild(tr);
        }

        table.removeChild(table.tHead);
        table.removeChild(table.tBodies[0]);
        table.appendChild(new_tbody);
    }

    /// A result that is exactly one row and one column (for example, `SHOW CREATE TABLE`) is shown
    /// with its full height instead of the default 3-line clamp, so the whole value is visible
    /// without having to select the cell.
    expandSingleValueIfNeeded()
    {
        const table = this._dataTable;
        const is_single_value = !this._totals
            && Array.isArray(this._header) && this._header.length == 1
            && table.rows.length == 1;
        table.classList.toggle('single-value', is_single_value);
    }

    /// Run the measurement-based layout passes that were deferred because this element's tab was
    /// hidden when its query finished (see `_pendingTranspose`/`_pendingChangeLayout`). Called on
    /// activation, once the panel is visible so `offsetWidth`/`offsetHeight` are meaningful.
    applyDeferredLayout()
    {
        if (this._pendingTranspose) { this._pendingTranspose = false; this.transposeIfNeeded(); }
        if (this._pendingChangeLayout) { this._pendingChangeLayout = false; this._changeTableLayout(); }
    }

    /// Finish a table whose query failed mid-stream, the same way on every failure path (the live
    /// mid-stream failure branches in `postImpl` and the snapshot-restore paths): keep any partial
    /// rows that arrived and finish their totals/coloring/transpose/layout so they look consistent
    /// under the error; when nothing but a header (or nothing at all) arrived, hide the empty table
    /// so only the error shows. Unlike `clear`, the empty case must not wipe the rest of the
    /// element: a framed stream has already rendered the exception (`renderError`) and the server
    /// logs by the time the failure is finalized, and both must survive. `measureNow` says whether
    /// the panel is visible: the transpose/layout passes measure widths (a hidden panel measures 0),
    /// so a background tab defers them (see `applyDeferredLayout`).
    finalizeFailedTable(measureNow)
    {
        if (this.rowCount > 0)
        {
            /// Render totals before coloring, so the totals row is colored too.
            this.renderTotals();
            this.applyColumnColors();
            /// No pager under a failed run: there are no further pages of a query that did not finish,
            /// and its shape is dropped by the caller anyway (see `postSingle`).
            this._clearElement(this._pager);
            if (measureNow) { this.transposeIfNeeded(); this._changeTableLayout(); }
            else { this._pendingTranspose = true; this._pendingChangeLayout = true; }
        }
        else
        {
            this._clearElement(this._dataTable);
            this._dataTable.classList.remove('fixed');
            this._dataTable.classList.remove('single-value');
            this._dataDiv.classList.remove('fixed');
            this._header = {};
            this._totals = null;
            this._extremes = {};
        }
    }

    _changeTableLayout()
    {
        const table = this._dataTable;

        /// This freezes the current (auto-layout) column widths into an explicit fixed layout by
        /// measuring offsetWidth/offsetHeight. If the table is not visible (e.g. the logs or metrics
        /// view is showing, so the result group is display:none), every measurement is 0 and the
        /// columns would collapse. Defer until the table is shown again (see showView).
        if (table.offsetParent === null)
        {
            this._table_layout_pending = true;
            return;
        }
        this._table_layout_pending = false;

        const headers = table.querySelectorAll('th');

        table.style.setProperty('--table-width', `${table.getBoundingClientRect().width}px`);

        /// Use the exact fractional border-box width. `offsetWidth` rounds the real (fractional)
        /// layout width to the nearest integer, so it under-reports by up to ~0.5px about half the
        /// time. With `box-sizing: border-box`, writing that smaller value back shrinks the content
        /// box by the lost fraction, and the `.name` div (overflow: hidden; text-overflow: ellipsis)
        /// then clips the title even though it just fit before freezing. CSS `width` accepts
        /// fractional `px`, so freezing the raw widths preserves the auto-layout geometry exactly.
        let columnWidths = [];
        headers.forEach(header => {
            columnWidths.push(header.getBoundingClientRect().width);
        });

        /* Freeze row heights so that absolutely-positioned cell content
           does not cause reflow of the following rows. Read all heights first,
           then write, to avoid layout thrashing.
           A single-value result is deliberately shown unclamped at its full height
           (see `expandSingleValueIfNeeded`) and has a single row with nothing below it
           to reflow. Freezing that full height would keep the row full-height even after
           the cell is selected and its content collapses to a bounded 50vh overlay,
           leaving a large blank row; so skip the freeze for single-value tables and let
           the row follow its content (it then shrinks to the row-number cell's height
           when the value cell is selected). */
        const freeze_row_heights = !table.classList.contains('single-value');
        let rowHeights = [];
        if (freeze_row_heights)
        {
            for (let row of table.rows)
            {
                rowHeights.push(row.offsetHeight);
            }
        }

        table.classList.add('fixed');
        this._dataDiv.classList.add('fixed');

        headers.forEach((header, index) => {
            header.style.width = `${columnWidths[index]}px`;
        });

        if (freeze_row_heights)
        {
            let i = 0;
            for (let row of table.rows)
            {
                row.style.height = `${rowHeights[i++]}px`;
            }
        }

        /// Recompute the pinned-column offsets against the now-frozen column widths, so they match
        /// exactly whatever this layout pass measured (this also covers any render path that reaches
        /// `_changeTableLayout` without going through `applyColumnColors`).
        this.applyPinnedColumns();
    }

    _appendHeaderResizer(header)
    {
        let drag_state = {
            elem: null,
            is_dragging: true,
            offset_x: null,
            offset_width: null
        };

        const start = (e) => {
            if (e.button !== 0) { return; }

            this._changeTableLayout();
            drag_state.offset_x = e.clientX;
            drag_state.offset_width = header.offsetWidth;
            drag_state.is_dragging = true;
            drag_state.elem = e.target;
            drag_state.elem.classList.add('resizer-dragging');

            document.addEventListener('pointermove', move);
            document.addEventListener('pointerup', stop);
            document.addEventListener('pointercancel', stop);
        };

        const move = (e) => {
            if (!drag_state.is_dragging) { return; }

            const dx = e.clientX - drag_state.offset_x;
            header.style.width = `${drag_state.offset_width + dx}px`;
            if (dx < 0)
            {
                const table = this._dataTable;
                table.style.setProperty('--table-width', `${table.offsetWidth + dx}px`);
            }
        };

        const stop = (e) => {
            drag_state.is_dragging = false;
            drag_state.elem.classList.remove('resizer-dragging');

            document.removeEventListener('pointermove', move);
            document.removeEventListener('pointerup', stop);
            document.removeEventListener('pointercancel', stop);

            /// A resize changes column widths, so the pinned columns' stacking offsets must be
            /// recomputed to stay aligned with the new widths.
            this.applyPinnedColumns();
        };

        const resizer = document.createElement('div');
        resizer.className = 'resizer';
        resizer.addEventListener('pointerdown', start);
        resizer.addEventListener('touchstart', (e) => e.preventDefault());

        header.appendChild(resizer);
    }

    renderError(message)
    {
        this._error.innerText = message ? message : "No response.";
        this._error.style.display = 'block';
    }

    get logCount() { return this._log_count; }

    /// The result/logs switcher is the Logs toggle in the progress line
    /// (see QueryProgressElement.showLogsToggle); it appears on its own once the first log line
    /// arrives (see `_flushLogs`). This element only holds the two views. Kept as a no-op hook for
    /// the call sites that start a framing query.
    enableViews()
    {
    }

    /// Record that this result has server logs / profile-event metrics available, so its Logs /
    /// Metrics toggle can be offered. Availability is stored on the OWNING notebook cell (set in
    /// `getOrCreateCellDom` / `postMulti`), and the shared toggle in the progress line is revealed
    /// only while that cell is the one on screen. A background tab's — or a background cell's —
    /// stream thus marks its own availability, replayed by `syncActiveTabChrome` when it is next
    /// shown, instead of lighting up the toggle for the wrong result. Falls back to revealing the
    /// shared toggle directly for a result element with no owning cell.
    _markLogsAvailable()
    {
        const cell = this._ownerCell;
        if (cell)
        {
            cell.logsAvailable = true;
            if (!cellOwnsChrome(cell)) return;
        }
        progressEl.showLogsToggle();
    }

    _markMetricsAvailable()
    {
        const cell = this._ownerCell;
        if (cell)
        {
            cell.metricsAvailable = true;
            if (!cellOwnsChrome(cell)) return;
        }
        progressEl.showMetricsToggle();
    }

    /// Queue a server log entry (from a framing `log` packet) for the logs view. Lines are buffered
    /// and appended in batches per animation frame (see `_flushLogs`), so streaming many lines does
    /// not do a DOM insertion, reflow and counter update per line.
    appendLog(entry)
    {
        this._log_buffer.push(entry);
        ++this._log_count;

        /// Bound the pending queue too, not just the rendered DOM. `_flushLogs` drains at most
        /// `MAX_LOG_LINES_PER_FRAME` lines per animation frame, so a burst that arrives faster than
        /// frames fire would grow `_log_buffer` without limit. The budget is shared with the lines
        /// already in the DOM - counting only the queue would retain up to twice `MAX_LOG_DOM_LINES`
        /// (a full DOM plus a full queue) on the exact high-volume path this bounds - so subtract the
        /// rendered count (the dropped-lines marker is not a log line, so it does not count).
        /// The queue keeps at least one frame's worth of lines even when the DOM is already full: the
        /// most recent lines must survive and displace the oldest rendered ones (that is what
        /// `_flushLogs` does when it appends them), so retention stays within one flush chunk of the
        /// budget instead of dropping the newest lines and freezing the view on stale ones.
        /// Dropped lines are counted like the ones the DOM cap drops, so `logCount` still reports the
        /// true total and the "... N earlier lines were dropped ..." marker reflects them.
        const rendered = this._logsContent.childElementCount - (this._log_dropped_marker ? 1 : 0);
        const queue_budget = Math.max(MAX_LOG_DOM_LINES - rendered, MAX_LOG_LINES_PER_FRAME);
        if (this._log_buffer.length > queue_budget)
            this._log_dropped += this._log_buffer.splice(0, this._log_buffer.length - queue_budget).length;

        /// Now that there is at least one log line, reveal the Logs toggle (on the owning tab, and in
        /// the shared progress line when that tab is active - see `_markLogsAvailable`).
        this._markLogsAvailable();

        if (!this._log_flush_raf)
            this._log_flush_raf = requestAnimationFrame(() => this._flushLogs());
    }

    /// Append buffered log lines to the DOM. To keep the UI responsive when a very large burst
    /// arrives at once, at most `MAX_LOG_LINES_PER_FRAME` lines are built per frame; if more remain, another
    /// frame is scheduled. The lines stay in the DOM (so native find-in-page can search them);
    /// `content-visibility` keeps the off-screen ones cheap to render - but not free to hold, so
    /// retention is bounded: only the most recent `MAX_LOG_DOM_LINES` lines are kept, and the oldest
    /// are dropped, replaced by a single marker line carrying their count (`logCount` still
    /// reports the total number of lines received).
    _flushLogs()
    {
        this._log_flush_raf = 0;
        if (this._log_buffer.length === 0)
            return;

        const chunk = this._log_buffer.length > MAX_LOG_LINES_PER_FRAME
            ? this._log_buffer.splice(0, MAX_LOG_LINES_PER_FRAME)
            : this._log_buffer.splice(0);

        const fragment = document.createDocumentFragment();
        for (const entry of chunk)
            fragment.appendChild(this._buildLogLine(entry));
        this._logsContent.appendChild(fragment);

        let excess = this._logsContent.childElementCount - (this._log_dropped_marker ? 1 : 0) - MAX_LOG_DOM_LINES;
        if (excess > 0)
            this._log_dropped += excess;
        /// Surface the total dropped count (from the DOM cap here AND the pending-queue cap in
        /// `appendLog`) in a single italic marker line at the top; create it lazily on the first drop.
        if (this._log_dropped > 0)
        {
            if (!this._log_dropped_marker)
            {
                this._log_dropped_marker = document.createElement('div');
                this._log_dropped_marker.className = 'log-line';
                this._log_dropped_marker.style.fontStyle = 'italic';
                this._logsContent.prepend(this._log_dropped_marker);
            }
            while (excess-- > 0)
                this._log_dropped_marker.nextElementSibling.remove();
            this._log_dropped_marker.textContent = `... ${this._log_dropped} earlier lines were dropped ...`;
        }

        if (this._log_buffer.length > 0)
            this._log_flush_raf = requestAnimationFrame(() => this._flushLogs());
    }

    /// Build one log line element. It mirrors clickhouse-client's format (see `writeLogs` in
    /// src/Client/InternalTextLogs.cpp):
    ///   [host_name] event_time [ thread_id ] {query_id} <priority> source: text
    /// with each field hash-colored and the priority token colored by its level.
    _buildLogLine(entry)
    {
        const line = document.createElement('div');
        line.className = 'log-line';

        const plain = text => line.appendChild(document.createTextNode(text));
        const colored = text =>
        {
            const span = document.createElement('span');
            span.textContent = text;
            span.style.color = logColor(text);
            line.appendChild(span);
        };

        if (entry.host_name)
        {
            plain('[');
            colored(entry.host_name);
            plain('] ');
        }

        plain(entry.event_time);

        plain(' [ ');
        colored(String(entry.thread_id));
        plain(' ]');

        if (entry.query_id)
        {
            plain(' {');
            colored(entry.query_id);
            plain('}');
        }

        plain(' <');
        const prio = document.createElement('span');
        prio.textContent = entry.priority;
        prio.className = 'log-prio-' + entry.priority;
        line.appendChild(prio);
        plain('> ');

        colored(entry.source);
        plain(': ');
        plain(entry.text);

        return line;
    }

    /// Switch between the query result, the server logs, and the extended metrics table.
    showView(view)
    {
        this._view = view;
        this._resultGroup.style.display = view === 'result' ? '' : 'none';
        this._logsDiv.style.display = view === 'logs' ? 'block' : 'none';
        this._metricsDiv.style.display = view === 'metrics' ? 'block' : 'none';
        /// The metrics table is rendered lazily - only while its view is visible, plus once more on
        /// finish - so switching to it must render the current snapshot.
        if (view === 'metrics')
            this.renderMetricsTable();
        /// If the fixed table layout was deferred because the table was hidden (see
        /// _changeTableLayout), run it now that the result group is visible again.
        if (view === 'result' && this._table_layout_pending)
            this._changeTableLayout();
        this._btnResult.classList.toggle('active', view === 'result');
        this._btnLogs.classList.toggle('active', view === 'logs');
    }

    /// Update the extended profile-event metrics model from a `profile_events` packet, mirroring
    /// clickhouse-client's ProgressTable: only the per-query rows (thread_id 0) are used, each
    /// metric is aggregated per host, and ~1s snapshots feed the per-second rate. Reveals the
    /// Metrics toggle on the first metric and re-renders the table if it is the visible view.
    ///
    /// `time_sec` is the packet's own arrival time (seconds since the first packet of the stream).
    /// It is passed when a SAVED stream is replayed, where the whole stream is dispatched
    /// back-to-back: the wall clock would then collapse a multi-second query into milliseconds and
    /// the restored rates and sparkline history would show the replay speed instead of the original
    /// run (see `replayTimeSeconds` in `makeEventStreamHandler`). Live streaming leaves it undefined
    /// and the wall clock is used.
    updateMetrics(events, time_sec)
    {
        let now_sec;
        if (time_sec === undefined)
        {
            if (!this._metrics_t0)
                this._metrics_t0 = performance.now();
            now_sec = (performance.now() - this._metrics_t0) / 1000;
        }
        else
            now_sec = time_sec;
        this._metrics_last_sec = now_sec;

        let saw_any = false;
        for (const e of events)
        {
            /// Thread id 0 is the per-query aggregate across all threads on a host.
            if (e.thread_id !== '0') continue;
            const name = e.name;
            const value = +e.value;
            /// Store non-zero values only, like the client.
            if (!name || !value) continue;

            let m = this._metrics.get(name);
            if (!m)
            {
                /// Back-fill the sparkline history with a zero for every step taken so far, so this
                /// late-arriving metric stays aligned with the others (same number of points).
                m = { type: e.type, valueType: metricValueType(name), hosts: new Map(), priority: 0,
                      maxRate: 0, history: new Array(this._metrics_ticks).fill(0) };
                this._metrics.set(name, m);
            }
            let h = m.hosts.get(e.host_name);
            if (!h)
            {
                h = { value: 0, t: 0, prev: { v: 0, t: 0 }, cur: { v: 0, t: 0 } };
                m.hosts.set(e.host_name, h);
            }
            this._updateMetricHost(h, e.type, value, now_sec);
            saw_any = true;
        }

        if (!saw_any) return;

        /// Sample every metric's current per-second rate into its history, one point per packet, and
        /// track the observed maximum - both feed the sparkline column and its scaling. Every metric
        /// is stepped (even one with no new data this packet, whose rate is 0), so all histories keep
        /// the same length (`_metrics_ticks`) and the sparklines stay aligned. Done here (not only at
        /// render) so the history accrues even while the view is hidden.
        for (const m of this._metrics.values())
        {
            const rate = this._metricRecentRate(m, now_sec);
            m.maxRate = Math.max(m.maxRate || 0, rate);
            m.history.push(rate);
        }
        ++this._metrics_ticks;

        /// Bound the retained history so a long query does not grow the arrays - or the SVG the
        /// sparkline regenerates from them - without limit. When the point count reaches the cap,
        /// halve EVERY history in lockstep by averaging adjacent points: all histories stay the same
        /// length (so the sparklines remain time-aligned - `_metrics_ticks` tracks that shared
        /// length), while memory and the SVG node count stay bounded. Each retained point then spans
        /// twice as many packets, so the trace compresses in time rather than being truncated.
        const MAX_HISTORY_POINTS = 4000;
        if (this._metrics_ticks > MAX_HISTORY_POINTS)
        {
            for (const m of this._metrics.values())
                m.history = downsampleHistoryByHalf(m.history);
            this._metrics_ticks = Math.ceil(this._metrics_ticks / 2);
        }

        this._markMetricsAvailable();
        if (this._view === 'metrics')
            this.renderMetricsTable();
    }

    /// The metric's current per-second rate: the sum over hosts of the recent change over the ~1s
    /// snapshot window, ignoring hosts that went quiet (no update in the last 0.5s).
    _metricRecentRate(m, now_sec)
    {
        let recent = 0;
        for (const h of m.hosts.values())
            if (now_sec - h.t < 0.5 && h.cur.t > h.prev.t)
                recent += (h.cur.v - h.prev.v) / (h.cur.t - h.prev.t);
        return recent;
    }

    /// Fold one profile-event value into a metric's per-host snapshots, mirroring
    /// ProgressTable::MetricInfo::updateValue: an INCREMENT adds to the running value, a GAUGE
    /// replaces it; the previous/current snapshots (kept ~1s apart) are what the rate uses.
    _updateMetricHost(h, type, new_value, new_time)
    {
        if (new_time - h.t >= 0.5 || h.t === 0)
        {
            h.prev = { v: h.value, t: new_time - 1.0 };
            h.cur = { v: h.value, t: new_time - 1.0 };
        }
        if (type === 'gauge') h.value = new_value;
        else h.value += new_value;
        h.t = new_time;
        if (h.t - h.cur.t >= 0.5)
        {
            h.prev = h.cur;
            h.cur = { v: h.value, t: h.t };
        }
    }

    /// Mark the metrics as final once the query finishes, so the rate column shows the query-average
    /// rate (total / elapsed) and the values are the totals. Re-renders if the view is visible.
    finalizeMetrics()
    {
        this._metrics_final = true;
        if (this._view === 'metrics')
            this.renderMetricsTable();
    }

    /// Render (rebuild) the metrics table body. Metrics are sorted like the client's progress table:
    /// the freshest (updated within the last second) on top, then by magnitude - so rows reorder as
    /// the query runs. The rate is the recent per-second rate while running, or the query-average
    /// once finished. Selected (clicked) rows are pinned back to the position they had when selected.
    renderMetricsTable()
    {
        /// While the user is selecting text in the table, skip the live rebuild so the selection is
        /// not dropped; the next packet (once the selection is cleared) re-renders as usual.
        if (this._hasMetricsSelection()) return;

        const now_sec = this._metrics_last_sec;
        const final = this._metrics_final;
        /// Elapsed time used for the query-average rate on finish (fall back to the stored elapsed
        /// for a restored snapshot, where the replay is instantaneous).
        const elapsed_sec = Math.max(now_sec, this._elapsed_ns / 1e9, 1e-9);

        const rows = [];
        for (const [name, m] of this._metrics)
        {
            let value = 0, last_t = 0;
            for (const h of m.hosts.values())
            {
                value += h.value;
                last_t = Math.max(last_t, h.t);
            }
            /// Keep freshly-updated metrics towards the top and avoid flicker (see the client).
            if (now_sec - last_t < 1)
                ++m.priority;
            const rate = final ? value / elapsed_sec : this._metricRecentRate(m, now_sec);
            rows.push({
                name, valueType: m.valueType, value, rate, priority: m.priority,
                tier: metricRateTier(m.valueType, rate, m.maxRate), history: m.history || [], maxRate: m.maxRate || 0,
            });
        }

        rows.sort((a, b) =>
            (b.priority - a.priority)
            || (Math.floor(Math.log10(1 + b.value)) - Math.floor(Math.log10(1 + a.value)))
            || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));

        /// Pinned rows hold their position while the rest reorder around them: the clicked (selected)
        /// rows, plus the row currently under the pointer. Pull them out of the sorted order and
        /// re-insert each at the index it was pinned at.
        const pins = new Map(this._metrics_pinned_index);
        if (this._metrics_hover_name && this._metrics_hover_index >= 0 && !pins.has(this._metrics_hover_name))
            pins.set(this._metrics_hover_name, this._metrics_hover_index);
        const pinned = [];
        const unpinned = [];
        for (const row of rows)
            (pins.has(row.name) ? pinned : unpinned).push(row);
        pinned.sort((a, b) => pins.get(a.name) - pins.get(b.name));
        const ordered = unpinned;
        for (const row of pinned)
        {
            const idx = Math.min(pins.get(row.name) ?? ordered.length, ordered.length);
            ordered.splice(idx, 0, row);
        }

        const fragment = document.createDocumentFragment();
        for (const row of ordered)
        {
            const tr = document.createElement('tr');
            tr.dataset.metric = row.name;
            if (this._metrics_selected.has(row.name)) tr.className = 'selected';

            /// Hash-color each CamelCase word of the metric name (like the client colors log fields).
            /// Each word is tagged (data-word) for hover-highlighting, and the row's word set is kept
            /// on the element so the hover lookup does not re-tokenize every row.
            const name_td = document.createElement('td');
            const words = row.name.match(/[A-Z]+(?=[A-Z][a-z])|[A-Z][a-z]*|[a-z]+|[0-9]+/g) || [row.name];
            tr._wordSet = new Set(words);
            for (const word of words)
            {
                const span = document.createElement('span');
                span.textContent = word;
                span.dataset.word = word;
                span.style.color = logColor(word);
                name_td.appendChild(span);
            }

            const value_td = document.createElement('td');
            value_td.className = 'metric-value';
            value_td.textContent = formatMetricValue(row.valueType, row.value);

            const rate_td = document.createElement('td');
            rate_td.className = 'metric-rate metric-c' + row.tier;
            rate_td.textContent = row.rate > 0 ? formatMetricValue(row.valueType, row.rate) + '/s' : '';

            const spark_td = document.createElement('td');
            spark_td.className = 'metric-spark';
            spark_td.innerHTML = trustedHTML(this._sparklineSVG(row.history, row.valueType, row.maxRate));

            tr.append(name_td, value_td, rate_td, spark_td);
            fragment.appendChild(tr);
        }
        /// Replace the body in one go. Not `_clearElement`, which also hides the element (it is meant
        /// for the result panes that disappear when empty) - the table body must stay a row group.
        this._metricsBody.replaceChildren(fragment);
        /// Re-apply the current hover highlight to the freshly-built rows.
        this._applyWordHighlight();

        /// Decide how an over-wide trace is shown, based on whether the natural (one-sample-per-pixel)
        /// width exceeds the cell: while running it stays natural and scrolls (pinned right, latest
        /// window); once finished it is compressed to fit the cell so the whole history shows. When
        /// it still fits, neither applies and it grows left-to-right from the left edge.
        const cell = this._metricsBody.querySelector('td.metric-spark');
        const avail = cell ? cell.clientWidth : 0;
        const overflow = avail > 0 && this._metrics_ticks - 1 > avail;
        this._metricsTable.classList.toggle('scroll', overflow && !final);
        this._metricsTable.classList.toggle('fit', overflow && final);
    }

    /// Whether the user currently has a (non-empty) text selection inside the metrics table. Used
    /// to leave the selection alone: skip the pin-toggle click and the live re-render, which would
    /// otherwise rebuild the rows and drop the selection.
    _hasMetricsSelection()
    {
        const sel = this.shadowRoot.getSelection ? this.shadowRoot.getSelection() : window.getSelection();
        if (!sel || sel.isCollapsed || !sel.toString()) return false;
        const node = sel.anchorNode;
        return !!node && this._metricsBody.contains(node.nodeType === 1 ? node : node.parentNode);
    }

    /// Set the word currently hovered in a metric name (or null) and refresh the row highlight.
    _setHoveredWord(word)
    {
        if (word === this._hovered_word) return;
        this._hovered_word = word;
        this._applyWordHighlight();
    }

    /// Highlight every row whose metric name contains the hovered word.
    _applyWordHighlight()
    {
        const word = this._hovered_word;
        for (const tr of this._metricsBody.children)
            tr.classList.toggle('word-hover', !!(word && tr._wordSet && tr._wordSet.has(word)));
    }

    /// Remember which row the pointer is over, capturing its current position so the next render
    /// pins it there (like a selected row); a running query's re-renders then leave it under the
    /// cursor instead of reordering it away. No immediate re-render is needed - the pin applies on
    /// the next natural render, and a finished table does not reorder anyway.
    _setHoveredRow(name, tr)
    {
        if (name === this._metrics_hover_name) return;
        this._metrics_hover_name = name;
        this._metrics_hover_index = (name && tr)
            ? Array.prototype.indexOf.call(this._metricsBody.children, tr) : -1;
    }

    /// Build an SVG sparkline of a metric's per-second rate history, scaled to its observed maximum.
    /// At natural resolution the width attribute makes it one sample per pixel; in `fit` mode a CSS
    /// width of 100% stretches the same viewBox to the cell (preserveAspectRatio="none"). The 1px
    /// line is kept crisp with a non-scaling stroke. Zero samples are skipped (the line breaks over
    /// them). Each fragment is drawn in the color tier of its own sample, so the trace changes color
    /// with the rate over time (matching the rate column), rather than being one flat color.
    _sparklineSVG(history, valueType, maxRate)
    {
        const n = history.length;
        if (n < 2) return '';
        const H = 16;
        const scale = maxRate > 0 ? maxRate : Math.max(...history, 1);
        const y = v => (H - H * Math.min(1, v / scale)).toFixed(2);
        /// One colored <path> per run of consecutive segments sharing a tier (a segment's tier is
        /// that of its right-hand sample); a single-sample run becomes a dot (round cap).
        const seg = (a, b, tier) =>
        {
            let d = `M${a},${y(history[a])}`;
            for (let k = a + 1; k <= b; ++k) d += `L${k},${y(history[k])}`;
            if (a === b) d += `L${a},${y(history[a])}`;
            return `<path vector-effect="non-scaling-stroke" style="stroke:var(--metric-c${tier})" d="${d}"/>`;
        };
        let out = '';
        let i = 0;
        while (i < n)
        {
            if (!(history[i] > 0)) { ++i; continue; }
            let end = i;
            while (end < n && history[end] > 0) ++end;   /// run is [i, end)
            if (end - i === 1)
            {
                out += seg(i, i, metricRateTier(valueType, history[i], maxRate));
            }
            else
            {
                let start = i;
                let tier = metricRateTier(valueType, history[i + 1], maxRate);
                for (let k = i + 2; k < end; ++k)
                {
                    const t = metricRateTier(valueType, history[k], maxRate);
                    if (t !== tier) { out += seg(start, k - 1, tier); start = k - 1; tier = t; }
                }
                out += seg(start, end - 1, tier);
            }
            i = end;
        }
        if (!out) return '';
        return `<svg width="${n - 1}" height="${H}" viewBox="0 0 ${n - 1} ${H}" preserveAspectRatio="none">`
            + `<g fill="none" stroke-width="1" stroke-linecap="round" stroke-linejoin="round">${out}</g></svg>`;
    }

    updateRaw(data)
    {
        const fragment = document.createTextNode(data);
        this._dataUnparsed.appendChild(fragment);
        this._dataUnparsed.style.display = 'block';
    }

    /// Display an image result (e.g. `FORMAT PNG`, or the SVG of `FORMAT Chart`) instead of a table.
    /// `blob` is the raw response body; we wrap it in an object URL for the `<img>` element.
    /// An SVG is shown in the `<img>` as well, not inserted into the page: an image never runs
    /// scripts and never loads anything, whatever the response contains.
    renderImage(blob)
    {
        this._clearImage();
        this._imageObjectURL = URL.createObjectURL(blob);
        this._image.classList.toggle('vector', blob.type.startsWith('image/svg+xml'));
        this._image.src = this._imageObjectURL;
        this._image.style.display = 'block';
    }

    _clearImage()
    {
        if (this._imageObjectURL)
        {
            URL.revokeObjectURL(this._imageObjectURL);
            this._imageObjectURL = null;
        }
        this._image.removeAttribute('src');
        this._image.style.display = 'none';
    }

    update(json, fragment)
    {
        if (json.progress)
        {
            this._elapsed_ns = +json.progress.elapsed_ns;
            this.dispatchEvent(new CustomEvent('query-progress', { detail: json.progress }));
            return true;
        }
        else if (json.meta)
        {
            this.appendHeader(json.meta);
            return true;
        }
        else if (json.row)
        {
            if (this._is_explain_graph
                || (this._row_idx == 0 && Object.keys(json.row).length == 1 && json.row.explain == 'digraph'
                    && this._queryText.match(/^\s*EXPLAIN/i)))
            {
                this._is_explain_graph = true;
                this._explain_graph += json.row.explain + '\n';
                return true;
            }
            else
            {
                return this.appendRow(json.row, fragment);
            }
        }
        else if (json.totals)
        {
            this._totals = json.totals;
            return true;
        }
        else if (json.min)
        {
            this._extremes['min'] = json.min;
            return true;
        }
        else if (json.max)
        {
            this._extremes['max'] = json.max;
            return true;
        }
        else if (json.exception)
        {
            this.renderError(json.exception);
            return true;
        }
    }

    _handleKeyDown(e)
    {
        const arrows = ['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'];
        let cell = this._current_selected_cell;

        if (!cell)
        {
            /// The table is focused (e.g. via Tab) but nothing is selected yet:
            /// the first arrow key selects the first data cell so keyboard
            /// navigation can begin. Other keys (including Tab) are left alone so
            /// focus can move on to the next element.
            if (arrows.includes(e.key))
            {
                const first_cell = this._dataTable.querySelector('td:not(.row-number)');
                if (first_cell)
                {
                    e.preventDefault();
                    this._selectCell(first_cell);
                }
            }
            return;
        }

        if (e.key === 'Escape')
        {
            e.preventDefault();
            this.clearSelection();
            return;
        }

        const row = cell.parentElement;
        const table = row.parentElement;
        let cell_index = cell.cellIndex;
        /// `table` is the `<tbody>`, so `table.rows` is indexed within the section;
        /// use `sectionRowIndex` (not table-wide `rowIndex`, which counts the header)
        /// so both sides share the same coordinate system.
        let row_index = row.sectionRowIndex;

        switch(e.key)
        {
            case 'ArrowUp': --row_index; break;
            case 'ArrowDown': ++row_index; break;
            case 'ArrowLeft': --cell_index; break;
            case 'ArrowRight': ++cell_index; break;
            default:
                return;
        }

        if (row_index < 0 || cell_index <= 0) { return; }

        let new_cell = table.rows[row_index]?.cells[cell_index];
        if (!new_cell) { return; }

        e.preventDefault();

        cell.removeAttribute('tabindex');
        this._selectCell(new_cell);
    }

    /// Only for the JavaScript assets that ship with the server (see `_assetURL`):
    /// no third-party code is loaded into the page.
    _loadJS(src)
    {
        return new Promise((resolve, reject) => {
            const script = document.createElement('script');
            script.src = play_policy.createScriptURL(src);
            script.addEventListener('load', function() { resolve(true); });
            /// Reject on a failed load (missing asset or network error)
            /// so awaiting callers (the chart/graph renderers in the query lifecycle) fall into
            /// their `catch` and report the error instead of hanging forever - the script `error`
            /// event otherwise leaves this promise pending and the run stuck in flight.
            script.addEventListener('error', function() { reject(new Error('Failed to load script: ' + src)); });
            document.head.appendChild(script);
        });
    }

    /// Where a JavaScript asset that ships with the server lives. The server serves these from
    /// the site root, but a page opened straight from disk has no site root - `/js/...` there
    /// points at the root of the filesystem - so resolve the name against the document instead,
    /// which finds the copy sitting next to `play.html` in the source tree. The site-root path is
    /// kept for http(s), where the page is also served under `/play/` and a document-relative URL
    /// would resolve to `/play/js/...`, which the server does not serve.
    static _assetURL(name)
    {
        return location.protocol === 'file:'
            ? new URL('js/' + name, document.baseURI).href
            : '/js/' + name;
    }

    async _getViz()
    {
        if (QueryResultElement._vizInstance) { return QueryResultElement._vizInstance; }
        const src = QueryResultElement._assetURL('viz-standalone.js');
        if (!QueryResultElement._loadVizPromise)
        {
            /// Drop the cached promise on failure so a later attempt can retry the load
            /// instead of re-awaiting a permanently rejected promise.
            QueryResultElement._loadVizPromise = this._loadJS(src)
                .catch((e) => { QueryResultElement._loadVizPromise = null; throw e; });
        }
        await QueryResultElement._loadVizPromise;
        if (typeof Viz === 'undefined')
        {
            throw new Error('Viz.js failed to load from ' + src + '.');
        }
        QueryResultElement._vizInstance = await Viz.instance();
        return QueryResultElement._vizInstance;
    }

    _loadUplot()
    {
        if (QueryResultElement._loadUplotPromise) { return QueryResultElement._loadUplotPromise; }
        QueryResultElement._loadUplotPromise = this._loadJS(QueryResultElement._assetURL('uplot.js'))
            /// Drop the cached promise on failure so a later attempt can retry the load
            /// instead of re-awaiting a permanently rejected promise.
            .catch((e) => { QueryResultElement._loadUplotPromise = null; throw e; });
        return QueryResultElement._loadUplotPromise;
    }

    /// `isValid` (optional) is checked right after the async Viz load and before any DOM
    /// mutation, so a tab switch during the first (slow) load cannot let this stale render
    /// paint into the now-active tab's shared result element.
    async renderGraph(isValid)
    {
        this._clearElement(this._dataTable);
        const viz = await this._getViz();
        if (isValid && !isValid()) return;
        /// These are *default* attributes (like `dot -G`/`-N`/`-E`), so a graph setting them
        /// itself still wins. Graphviz defaults to Times, a serif face nothing else on the page
        /// uses; asking for Helvetica makes it lay the graph out with sans-serif metrics, which a
        /// stylesheet could not do - overriding `font-family` after the fact would leave the
        /// labels sized for the wrong font and spilling out of their boxes. A transparent
        /// background drops the opaque white canvas rectangle, letting `#graph` (and with it the
        /// light/dark theme) show through.
        const svg_text = viz.renderString(this._explain_graph, {
            format: 'svg',
            graphAttributes: { fontname: 'Helvetica', bgcolor: 'transparent' },
            nodeAttributes: { fontname: 'Helvetica' },
            edgeAttributes: { fontname: 'Helvetica' },
        });
        /// What `viz.renderSVGElement` does, but through the Trusted Types policy: its own
        /// `DOMParser` call passes a plain string and is blocked. Graphviz escapes the labels.
        const svg = new DOMParser().parseFromString(trustedHTML(svg_text), 'image/svg+xml').documentElement;
        this._graph.replaceChildren(svg);
        this._graph.style.display = 'block';
    }

    _legendAsTooltipPlugin({ className, style = {} } = {})
    {
        let legendEl;
        let multiline;

        function init(u, opts)
        {
            legendEl = u.root.querySelector(".u-legend");
            legendEl.classList.remove("u-inline");
            className && legendEl.classList.add(className);

            uPlot.assign(legendEl.style, {
                textAlign: "right",
                pointerEvents: "none",
                display: "none",
                position: "absolute",
                left: 0,
                top: 0,
                zIndex: 100,
                boxShadow: "2px 2px 10px rgba(0, 0, 0, 0.1)",
                ...style
            });

            const nodes = legendEl.querySelectorAll("th");
            for (let i = 0; i < nodes.length; i++)
                nodes[i]._order = i;

            if (opts.series.length == 2)
            {
                multiline = false;
                for (let i = 0; i < nodes.length; i++)
                    nodes[i].style.display = "none";
            }
            else
            {
                multiline = true;
                legendEl.querySelector("th").remove();
                legendEl.querySelector("td").setAttribute('colspan', '2');
                legendEl.querySelector("td").style.textAlign = 'center';
                let footer = legendEl.insertRow().insertCell();
                footer.setAttribute('colspan', '2');
                footer.style.textAlign = 'center';
                footer.classList.add('u-value');
                footer.parentNode.classList.add('u-series','footer');
                footer.textContent = ". . .";
            }

            const overEl = u.over;
            overEl.style.overflow = "visible";

            overEl.appendChild(legendEl);

            overEl.addEventListener("mouseenter", () => {legendEl.style.display = null;});
            overEl.addEventListener("mouseleave", () => {legendEl.style.display = "none";});
        }

        function nodeListToArray(nodeList)
        {
            return Array.prototype.slice.call(nodeList);
        }

        function update(u)
        {
            let { left, top } = u.cursor;
            left -= legendEl.clientWidth * (left / u.width);
            if (top >= legendEl.clientHeight)
            {
                top -= legendEl.clientHeight;
            }
            legendEl.style.transform = "translate(" + left + "px, " + top + "px)";

            if (multiline)
            {
                let nodes = nodeListToArray(legendEl.querySelectorAll("tr"));
                let header = nodes.shift();
                let footer = nodes.pop();
                let showLimit = Math.floor(u.height / 30);
                nodes.forEach(function (node) { node._sort_key = nodes.length > showLimit ? +node.querySelector("td").textContent.replace(/,/g,'') : node._order; });
                nodes.sort((a, b) => b._sort_key - a._sort_key);
                nodes.forEach(function (node) { node.parentNode.appendChild(node); });
                for (let i = 0; i < nodes.length; i++)
                {
                    nodes[i].style.display = i < showLimit ? null : "none";
                }
                footer.parentNode.appendChild(footer);
                footer.style.display = nodes.length > showLimit ? null : "none";
            }
        }

        return {
            hooks: {
                init: init,
                setCursor: update,
            }
        };
    }

    /// How much of an ISO 8601 timestamp, `2026-08-11T12:34:56.789123`, a chart shows: the date
    /// alone, the time of day up to minutes, up to seconds, milliseconds or microseconds. The
    /// values are the lengths of the corresponding prefixes, which is how `_formatChartTime` cuts
    /// them. Microseconds are the end of the line: a `DateTime64` travels through uPlot as a
    /// double, whose resolution at the present epoch is a fraction of a microsecond, so the digits
    /// of a finer scale would be noise.
    static _CHART_TIME_DATE = 10;
    static _CHART_TIME_MINUTE = 16;
    static _CHART_TIME_SECOND = 19;
    static _CHART_TIME_SUBSECOND = 23;
    static _CHART_TIME_MICROSECOND = 26;

    /// The `JSONCompactColumns` spelling of `Date`, `Date32`, `DateTime` and `DateTime64`:
    /// `2026-08-11`, `2026-08-11 12:34:56` and `2026-08-11 12:34:56.789`, as well as the
    /// `date_time_output_format = 'iso'` variants, which use `T` and add a `Z` or a `+03:00` offset.
    static _CHART_DATE_TIME_RE = /^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}):(\d{2})(\.\d+)?(Z|[+-]\d{2}:?\d{2})?)?$/;

    /// The `JSONCompactColumns` spelling of an `Int64`, a `UInt64` and their wider cousins, which
    /// arrive quoted because JSON numbers cannot carry them: `_compareChartX` compares such strings
    /// exactly, where a double would collapse the neighbouring values above 2^53.
    static _CHART_INTEGER_RE = /^-?\d+$/;

    /// Convert one such string to a Unix timestamp in seconds (fractional for `DateTime64`), which
    /// is what uPlot's time scale plots. Returns null for anything that is not a date or a time.
    ///
    /// A value carrying no offset is taken as is, and, because charts are drawn in UTC, it is shown
    /// back on the axis and in the balloon exactly as the server returned it - the timezone of a
    /// `DateTime` is a property of the column that the JSON does not spell out. An explicit offset
    /// (`date_time_output_format = 'iso'`) denotes an instant, and is converted to UTC.
    static _parseChartDateTime(value)
    {
        if (typeof value != 'string') { return null; }

        const match = QueryResultElement._CHART_DATE_TIME_RE.exec(value);
        if (!match) { return null; }
        const [, year, month, day, hour, minute, second, fraction, zone] = match;

        const offset = zone === undefined || zone == 'Z'
            ? 0
            : (zone[0] == '-' ? -1 : 1) * (+zone.slice(1, 3) * 60 + +zone.slice(-2));

        /// Set the fields instead of passing them to `Date.UTC`, which maps the years 0 to 99 into
        /// the 20th century - wrong for a `Date32` such as `0001-01-01`. Subtracting the offset from
        /// the minutes lets `Date` carry the overflow over to the hour, the day and the year.
        const date = new Date(0);
        date.setUTCFullYear(+year, +month - 1, +day);
        date.setUTCHours(+(hour ?? 0), +(minute ?? 0) - offset, +(second ?? 0), 0);

        return date.getTime() / 1000 + (fraction === undefined ? 0 : +fraction);
    }

    /// Convert a column of `Date`/`DateTime` strings to Unix timestamps in seconds, along with the
    /// format to show them in. Returns null when this is not such a column: when it has no values
    /// at all, or at least one non-null value that is not a date or a time, so that a `String`
    /// column which merely happens to start with a date is left alone. Nulls are kept as is -
    /// uPlot draws them as gaps.
    static _convertChartDateTimeColumn(column)
    {
        const values = [];
        let seen_value = false;
        let has_time = false;
        let subsecond_digits = 0;

        for (const value of column)
        {
            if (value === null)
            {
                values.push(null);
                continue;
            }
            const seconds = QueryResultElement._parseChartDateTime(value);
            if (seconds === null) { return null; }
            values.push(seconds);
            seen_value = true;
            /// The value has matched the pattern already, so a `:` means it carries a time of day,
            /// and a `.` means it carries subseconds - as many digits as the scale of the
            /// `DateTime64` writes.
            has_time = has_time || value.includes(':');
            const fraction = /\.(\d+)/.exec(value);
            if (fraction) { subsecond_digits = Math.max(subsecond_digits, fraction[1].length); }
        }

        if (!seen_value) { return null; }

        /// uPlot's own balloon format stops at whole minutes, which cannot tell apart the
        /// neighbouring points of a per-second or a `DateTime64` chart, so show as much as the data
        /// carries and no more: a `Date` needs no time of day, and a `DateTime64` gets its own
        /// scale, up to the microseconds a double can carry.
        const precision = !has_time
            ? QueryResultElement._CHART_TIME_DATE
            : subsecond_digits > 0
                ? Math.min(QueryResultElement._CHART_TIME_SECOND + 1 + subsecond_digits,
                    QueryResultElement._CHART_TIME_MICROSECOND)
                : QueryResultElement._CHART_TIME_SECOND;

        return { values, precision };
    }

    /// Render a Unix timestamp in ISO 8601, in UTC, as the rest of the interface does. `separator`
    /// replaces the `T` between the date and the time of day: a space reads better, and a newline
    /// makes uPlot put the time of day on a second line under the date.
    static _formatChartTime(seconds, precision, separator = ' ')
    {
        /// `toISOString` stops at milliseconds; the extra digits of a finer `DateTime64` are
        /// spelled out by hand. `toFixed` may round the fraction up to a whole `1.000...`,
        /// in which case the second it carried over is put back.
        if (precision > QueryResultElement._CHART_TIME_SUBSECOND)
        {
            let whole = Math.floor(seconds);
            const fraction = (seconds - whole).toFixed(precision - QueryResultElement._CHART_TIME_SECOND - 1);
            if (fraction[0] == '1') { ++whole; }
            return new Date(whole * 1000).toISOString().slice(0, QueryResultElement._CHART_TIME_SECOND)
                .replace('T', separator) + '.' + fraction.slice(2);
        }
        return new Date(seconds * 1000).toISOString().slice(0, precision).replace('T', separator);
    }

    /// Tick labels for a time axis: the date, and under it the time of day, as precise as the
    /// spacing of the ticks (`found_incr`, in seconds) requires. The date is repeated only where it
    /// changes, so that a chart of a single day is not a wall of identical dates.
    static _chartTimeAxisValues(u, ticks, axis_idx, found_space, found_incr)
    {
        const precision = found_incr >= 86400
            ? QueryResultElement._CHART_TIME_DATE
            : found_incr >= 60
                ? QueryResultElement._CHART_TIME_MINUTE
                : found_incr >= 1
                    ? QueryResultElement._CHART_TIME_SECOND
                    : found_incr >= 0.001
                        ? QueryResultElement._CHART_TIME_SUBSECOND
                        : QueryResultElement._CHART_TIME_MICROSECOND;

        return ticks.map((tick, i) =>
        {
            const label = QueryResultElement._formatChartTime(tick, precision, '\n');
            const same_date = i > 0 && label.slice(0, QueryResultElement._CHART_TIME_DATE) ==
                QueryResultElement._formatChartTime(ticks[i - 1], QueryResultElement._CHART_TIME_DATE);
            /// `+ 1` skips the newline; a date-only label has nothing to cut in the first place.
            return same_date && precision > QueryResultElement._CHART_TIME_DATE
                ? label.slice(QueryResultElement._CHART_TIME_DATE + 1)
                : label;
        });
    }

    /// Tick labels for a quantity axis: a metric suffix instead of the long chain of zeroes, the
    /// same way `dashboard.html` renders them.
    static _formatChartQuantity(value)
    {
        const magnitude = Math.abs(value);
        if (magnitude >= 1e15) { return (value / 1e15) + 'P'; }
        if (magnitude >= 1e12) { return (value / 1e12) + 'T'; }
        if (magnitude >= 1e9) { return (value / 1e9) + 'G'; }
        if (magnitude >= 1e6) { return (value / 1e6) + 'M'; }
        if (magnitude >= 1e3) { return (value / 1e3) + 'K'; }
        if (magnitude > 0 && magnitude < 1e-3) { return (value * 1e6) + 'μ'; }
        return value;
    }

    /// Compare two x values of a chart. They are numbers most of the time, but 64-bit integers and
    /// decimals arrive as strings in `JSONCompactColumns`, hence the numeric comparison of anything
    /// that looks like a number, with a lexicographic comparison as the last resort. Integers are
    /// compared exactly: above 2^53 the neighbouring values of an `Int64` or a `UInt64` collapse
    /// into the same double, which would pass a descending pair off as an ordered one.
    static _compareChartX(a, b)
    {
        if (typeof a == 'string' && typeof b == 'string'
            && QueryResultElement._CHART_INTEGER_RE.test(a) && QueryResultElement._CHART_INTEGER_RE.test(b))
        {
            const x = BigInt(a);
            const y = BigInt(b);
            return x < y ? -1 : x > y ? 1 : 0;
        }
        const x = Number(a);
        const y = Number(b);
        if (Number.isFinite(x) && Number.isFinite(y)) { return x < y ? -1 : x > y ? 1 : 0; }
        return a < b ? -1 : a > b ? 1 : 0;
    }

    /// Order the data by the x column and drop the rows whose x is null.
    ///
    /// uPlot requires the x values to be sorted in ascending order: it derives the x scale range
    /// from the first and the last value and locates the point under the cursor with a binary
    /// search over them. A descending result (`ORDER BY ... DESC`, a common way to write a query)
    /// still draws a plausible-looking line, but every hover balloon then shows a mirrored point.
    /// The order of the result is the user's business, so reorder the data here instead.
    ///
    /// A null x leaves the scale range null and the whole chart unusable, and a point without an x
    /// has nowhere to go on the axis anyway; a null y, in contrast, is kept and drawn as a gap.
    ///
    /// Returns the argument as is in the common case of an already ordered result.
    static _orderChartDataByX(json)
    {
        const x = json[0];
        let ordered = true;
        for (let i = 0; i < x.length; ++i)
        {
            if (x[i] === null || (i > 0 && QueryResultElement._compareChartX(x[i - 1], x[i]) > 0))
            {
                ordered = false;
                break;
            }
        }
        if (ordered) { return json; }

        /// The index is the tie-breaker, so that equal x values keep their relative order.
        const order = Array.from(x.keys())
            .filter((i) => x[i] !== null)
            .sort((a, b) => QueryResultElement._compareChartX(x[a], x[b]) || a - b);
        return json.map((column) => order.map((i) => column[i]));
    }

    /// Turn a `JSONCompactColumns` result into what `_drawChart` plots: the columns uPlot can chew
    /// on, plus how to format the x axis. Kept apart from the drawing so that a redraw (a theme
    /// switch) does not have to derive the format a second time - by then the dates are already
    /// timestamps, and nothing would be left to tell them apart from plain numbers.
    static _prepareChartData(json)
    {
        /// Date and time columns arrive as strings, which uPlot can neither scale nor plot, so
        /// convert them to Unix timestamps and give the x axis a time scale when x is one of them.
        /// Plain integer timestamps have no type information to go by, hence the range heuristic,
        /// and no precision of their own to show, hence the seconds.
        const time_columns = json.map((column) => QueryResultElement._convertChartDateTimeColumn(column));
        const data = QueryResultElement._orderChartDataByX(json.map((column, i) => time_columns[i]?.values ?? column));

        return {
            data,
            x_is_time: time_columns[0] !== null || (data[0][0] > 1000000000 && data[0][0] < 2000000000),
            x_precision: time_columns[0]?.precision ?? QueryResultElement._CHART_TIME_SECOND,
        };
    }

    /// `isValid` (optional) is checked right after the async uPlot load and before any DOM
    /// mutation, so a tab switch during the first (slow) load cannot let this stale render
    /// paint into the now-active tab's shared result element.
    async renderChart(json, isValid)
    {
        await this._loadUplot();
        if (isValid && !isValid()) return;

        this._chart_data = QueryResultElement._prepareChartData(json);
        this._drawChart();
    }

    /// Draw the chart prepared by the last `renderChart`, in the colours of the current theme.
    _drawChart()
    {
        const { data, x_is_time, x_precision } = this._chart_data;

        if (this._uplot)
        {
            this._uplot.destroy();
            this._uplot = null;
        }

        let chart = this._chart;
        chart.style.display = 'block';

        let paths = data[0].length < chart.clientWidth / 5 ? uPlot.paths.bars() : uPlot.paths.linear();

        const [line_color, fill_color, grid_color, axes_color] = theme == 'light'
            ? ["rgba(255, 0, 200, 100%)", "rgba(255, 128, 200, 50%)", "#CCC", "#444"]
            : ["rgba(255, 255, 0, 100%)", "rgba(255, 255, 100, 50%)", "#444", "#CCC"];

        /// A quantity axis gets metric suffixes, a time axis gets ISO 8601 dates. Both keep the tick
        /// labels short, so the left padding only has to cover the leftmost label of the x axis.
        const quantity_values = (self, ticks) => ticks.map(QueryResultElement._formatChartQuantity);
        const x_axis_values = x_is_time ? QueryResultElement._chartTimeAxisValues : quantity_values;
        const x_series_value = x_is_time
            ? (self, value) => QueryResultElement._formatChartTime(value, x_precision)
            : undefined;

        const opts = {
            width: chart.clientWidth,
            height: chart.clientHeight,
            scales: { x: { time: x_is_time } },
            /// Align the ticks of a time axis with UTC days and months, matching their ISO labels.
            tzDate: (timestamp) => uPlot.tzDate(new Date(timestamp * 1000), 'Etc/UTC'),
            axes: [ { stroke: axes_color,
                        grid: { width: 1 / devicePixelRatio, stroke: grid_color },
                        ticks: { width: 1 / devicePixelRatio, stroke: grid_color },
                        values: x_axis_values,
                        /// A date over a time of day needs more room than a bare number.
                        space: x_is_time ? 80 : 50 },
                    { stroke: axes_color,
                        grid: { width: 1 / devicePixelRatio, stroke: grid_color },
                        ticks: { width: 1 / devicePixelRatio, stroke: grid_color },
                        values: quantity_values } ],
            series: [ { label: "x", value: x_series_value },
                        { label: "y", stroke: line_color, fill: fill_color, paths, points: { show: false } } ],
            padding: [ null, null, null, 3 ],
            plugins: [ this._legendAsTooltipPlugin() ],
        };

        this._uplot = new uPlot(opts, data, chart);
    }

    _resizeChart()
    {
        if (this._uplot)
        {
            let chart = this._chart;
            this._uplot.setSize({ width: chart.clientWidth, height: chart.clientHeight });
        }
    }

    redrawChart()
    {
        if (this._uplot && this._chart.style.display == 'block')
        {
            this._drawChart();
        }
    }
}
customElements.define('query-result', QueryResultElement);


let logoEl = document.getElementById('logo-container');


/// A single reused floating element that previews an image when the cursor is over a
/// cell whose value is an image URL. Its size is capped to half the viewport by CSS;
/// smaller images keep their natural size.
let image_preview = null;


/// Latest cursor position, so a deferred `load` handler can place the preview at where
/// the cursor is now rather than where it was when the hover started.
let image_preview_x = 0;


let image_preview_y = 0;


/// URL the cursor is currently over (null when not over any image link). A load that
/// finishes after the cursor has left, or after a different image link was entered,
/// must not reveal the preview - the `load` handler checks this before showing.
let image_preview_hovered_url = null;


/// The result element (`query-result`) whose cell owns the current preview. The floating
/// preview is a single global element, but its anchor lives inside one specific result: when
/// that result is torn down (rerun via `clearCell`, tab removal, multi-query re-render) or
/// its panel is switched away from, the preview must be dismissed - but tearing down a
/// *different* (e.g. background) result must not dismiss a preview owned by another. See
/// `hideImagePreviewOwnedBy`, `QueryResultElement.clear`/`disconnectedCallback`, `setActivePanel`.
let image_preview_owner = null;


/// The preview only loads and displays while Ctrl (Cmd on Mac) is held: merely
/// moving the cursor over a table cell must not make the browser fetch a URL taken
/// from untrusted query results, so an explicit modifier key is required.
let image_preview_modifier_held = false;


/// Place the preview near the cursor, flipping to the opposite side/edge when it would
/// otherwise overflow the viewport, so the whole image stays visible.
function positionImagePreview() {
    if (!image_preview) return;
    const margin = 16;
    const rect = image_preview.getBoundingClientRect();
    let left = image_preview_x + margin;
    let top = image_preview_y + margin;
    if (left + rect.width > window.innerWidth - margin) {
        left = image_preview_x - margin - rect.width;
    }
    if (left < margin) { left = margin; }
    if (top + rect.height > window.innerHeight - margin) {
        top = image_preview_y - margin - rect.height;
    }
    if (top < margin) { top = margin; }
    image_preview.style.left = left + 'px';
    image_preview.style.top = top + 'px';
}


/// Load and show the image preview for `url`, i.e. actually assign `src` and fetch it.
/// Only called once the opt-in modifier is held (see `setImagePreviewModifierHeld`).
/// `owner` is the result element (`query-result`) the hovered cell belongs to, so its
/// teardown can dismiss the preview it owns (see `hideImagePreviewOwnedBy`).
function showImagePreview(url, owner) {
    image_preview_hovered_url = url;
    image_preview_owner = owner;
    if (!image_preview) {
        image_preview = document.createElement('img');
        image_preview.id = 'image-preview';
        image_preview.alt = '';
        document.body.appendChild(image_preview);
    }
    /// This exact image is already loaded (e.g. re-entering the same link): show it
    /// immediately, since no `load` event will fire for an unchanged `src`.
    if (image_preview.dataset.url === url && image_preview.complete && image_preview.naturalWidth)
    {
        image_preview.style.display = 'block';
        positionImagePreview();
        return;
    }
    /// A different image: keep the preview hidden until the new one finishes loading,
    /// otherwise the previously shown image would stay visible during the load.
    image_preview.dataset.url = url;
    image_preview.style.display = 'none';
    image_preview.onload = () => {
        /// Ignore a load the cursor has already moved away from or superseded.
        if (image_preview_hovered_url !== url) { return; }
        image_preview.style.display = 'block';
        positionImagePreview();
    };
    /// Keep it hidden if the image fails to load, so a broken image icon is not shown.
    image_preview.onerror = () => { image_preview.style.display = 'none'; };
    image_preview.src = url;
}


/// Show the image preview for `url` on hovering `link` while the modifier is held,
/// following the cursor while it moves, and hide it when the cursor leaves. `owner` is the
/// result element the link belongs to, so the preview can be torn down with that result.
function attachImagePreview(link, url, owner) {
    /// The gesture is opt-in, so it has to be discoverable: the tooltip shown while the
    /// cursor rests on the link is what tells the user the modifier reveals a preview.
    link.title = 'Ctrl/Cmd for preview';
    link.addEventListener('mouseenter', (event) => {
        image_preview_x = event.clientX;
        image_preview_y = event.clientY;
        if (image_preview_modifier_held) { showImagePreview(url, owner); }
    });
    link.addEventListener('mousemove', (event) => {
        image_preview_x = event.clientX;
        image_preview_y = event.clientY;
        /// Pressing the modifier while already over the link starts the preview on the
        /// next cursor movement: the bare `keydown` must not fetch (see
        /// `setImagePreviewModifierHeld`), and once the preview is active for this URL
        /// (`image_preview_hovered_url`), further movement only repositions it.
        if (image_preview_modifier_held && image_preview_hovered_url !== url) { showImagePreview(url, owner); }
        positionImagePreview();
    });
    link.addEventListener('mouseleave', () => {
        hideImagePreview();
    });
}


/// Hide the floating image preview and stop any pending work for it. Clearing
/// `image_preview_hovered_url` suppresses an in-flight `load` that would otherwise
/// reveal a stale preview; detaching the source aborts a still-running download, so a
/// slow or large image does not keep loading invisibly after the preview is dismissed
/// (re-showing the link refetches, normally from the browser cache).
function hideImagePreview() {
    image_preview_hovered_url = null;
    image_preview_owner = null;
    if (image_preview)
    {
        image_preview.style.display = 'none';
        image_preview.onload = null;
        image_preview.onerror = null;
        image_preview.removeAttribute('src');
        delete image_preview.dataset.url;
    }
}


/// Dismiss the preview only if it is currently anchored to `owner`. A result being torn
/// down (rerun via `clearCell`, tab removal, multi-query re-render) must dismiss the
/// preview whose hovered link it owns, but tearing down a *different* result (e.g. a
/// background tab) must not dismiss a preview owned by another, still-hovered result.
function hideImagePreviewOwnedBy(owner) {
    if (image_preview_owner === owner) { hideImagePreview(); }
}


let elapsed_ns = 0;


/// Output format names are case-insensitive in ClickHouse: `FormatFactory` looks them up by their
/// lowercased name (see `getCreators`), so `FORMAT jsoncompactcolumns` is the same format as
/// `FORMAT JSONCompactColumns`. The `X-ClickHouse-Format` response header, on the other hand, echoes
/// the identifier verbatim as the query spelled it (`result_details.format = format_name` in
/// `executeQuery.cpp`, taken from the `FORMAT` clause's identifier). Therefore EVERY dispatch on the
/// response format - the table and chart renderers, the image MIME, the in-band exception probes -
/// must compare a lowercased copy, or a valid non-canonical spelling silently takes another path:
/// a chart would render as raw text, and a late in-band exception would be missed entirely, letting
/// "Run all" continue past a failed statement.
function formatKey(format)
{
    return typeof format === 'string' ? format.toLowerCase() : '';
}


/// Whether the response format is `name`, compared case-insensitively (see `formatKey`).
function formatIs(format, name)
{
    return formatKey(format) === formatKey(name);
}


/// Color helpers for the logs view, mirroring how `clickhouse-client` colors streamed server logs
/// (see `writeLogs` in src/Client/InternalTextLogs.cpp): each of the host name, query id, thread id
/// and logger name is tinted by a hash of its value. The exact hash need not match the server's -
/// we reuse the same constant-luminance mapping (`setColor` in base/base/terminalColors.cpp) so the
/// palette has the same look.
function _logHash(s)
{
    /// A small FNV-1a hash; only the low 16 bits are used for the color.
    let h = 0x811c9dc5;
    for (let i = 0; i < s.length; ++i)
    {
        h ^= s.charCodeAt(i);
        h = (h + ((h << 1) + (h << 4) + (h << 7) + (h << 8) + (h << 24))) >>> 0;
    }
    return h;
}


function logColor(text)
{
    const hash = _logHash(text);
    const cb = hash % 256;
    const cr = Math.floor(hash / 256) % 256;
    const y = 128;
    /// `static_cast<UInt8>` truncates toward zero, and the values are clamped to [0, 255].
    const clamp = v => Math.max(0, Math.min(255, Math.trunc(v)));
    const r = clamp(y + 1.402 * (cr - 128));
    const g = clamp(y - 0.344136 * (cb - 128) - 0.714136 * (cr - 128));
    const b = clamp(y + 1.772 * (cb - 128));
    return `rgb(${r}, ${g}, ${b})`;
}


/// Parse a framing `EventStream` (HTTP server-sent events) response and drive the result element.
///
/// Every packet is an event named after its kind: `data`, `totals`, `extremes`, `progress`, `log`,
/// `profile_events`, `exception`. Payload packets (`data`/`totals`/`extremes`) carry the output
/// format bytes split over one `data:` field per line; per the SSE specification the client rebuilds
/// the payload by joining the `data:` field values with '\n'. Here the output format is the default
/// line-delimited JSON, so we feed each reconstructed line to `update`, exactly like the non-framed
/// streaming path. Auxiliary packets are JSON: `progress` updates the progress indicator, `log`
/// entries go to the logs view, `profile_events` feed the CPU/memory/disk meters, and `exception`
/// is rendered as an error.
///
/// Returns `{ reply, is_image, exception }`: the raw response text (collected only up to the
/// snapshot-size limit), whether an image was rendered, and whether an `exception` packet arrived
/// (the query failed even when the HTTP status was already 200); or `{ cancelled: true }` if a
/// newer request superseded this one.
/// Decode a base64 string (an `EventStream` payload for a binary output format) into a byte array.
function base64ToBytes(b64)
{
    const binary = atob(b64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; ++i)
        bytes[i] = binary.charCodeAt(i);
    return bytes;
}


/// Output formats that produce an image, mapped to their MIME type. With a framing format the
/// response `Content-Type` is `text/event-stream`, so the output format is taken from the
/// `X-ClickHouse-Format` header instead.
function imageMimeForFormat(format)
{
    return formatIs(format, 'PNG') ? 'image/png' : null;
}


/// The MIME type of the image that a response carries, or null if it is not an image. It is the
/// content type of the output format, so a format that writes an image or a text depending on the
/// settings is shown as what it wrote: `FORMAT Chart` is a picture, and with
/// `chart_output = 'unicode'` it is a text. With a framing format the response `Content-Type` is
/// `text/event-stream`, and the content type of the output format comes in the
/// `X-ClickHouse-Format-Content-Type` header. A server that does not send this header (or a
/// snapshot saved without it) is judged by the name of the format, as before.
function imageMimeOfResponse(format, format_content_type)
{
    const type = (typeof format_content_type === 'string' ? format_content_type : '').split(';')[0].trim().toLowerCase();
    return type.startsWith('image/') ? type : imageMimeForFormat(format);
}


/// The width in pixels of the picture to ask the `Chart` format for: the width of the result area.
/// The limits of the `chart_image_width` setting are wider than the limits here, so a request is
/// never refused for the size. The height is not asked for: the format chooses it itself, and for
/// a chart of bars or of rows it follows their number, which the page does not know in advance.
function chartImageWidth(targetResultEl)
{
    let width = targetResultEl.getBoundingClientRect().width;
    if (!(width > 0)) width = document.documentElement.clientWidth;
    return Math.min(8192, Math.max(300, Math.round(width)));
}


/// If the bytes begin with a known image signature, return the corresponding MIME type, else null.
function imageMimeFromBytes(bytes)
{
    const startsWith = (sig, offset = 0) => sig.every((b, i) => bytes[offset + i] === b);
    if (startsWith([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (startsWith([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (startsWith([0x47, 0x49, 0x46, 0x38])) return 'image/gif';
    if (startsWith([0x42, 0x4D])) return 'image/bmp';
    if (startsWith([0x52, 0x49, 0x46, 0x46]) && startsWith([0x57, 0x45, 0x42, 0x50], 8)) return 'image/webp';
    return null;
}


function getActiveTab() {
    return tabs.find(t => t.id === activeTabId) || null;
}


/// Clear one cell's result element and multi container (its logo state resets to visible). Only
/// touches the shared progress bar / logo when that cell owns the shared chrome; a background
/// clear stays local to the cell.
function clearCell(cell) {
    if (cell.resultEl) { cell.resultEl.clear(); cell.resultEl.style.display = ''; }
    if (cell.multiContainer) { cell.multiContainer.replaceChildren(); cell.multiContainer.style.display = 'none'; }
    /// A cleared cell no longer owns a result. Clear both the cell-owned controls and the data that
    /// backs the shared Download/Copy handlers, otherwise a connection failure after a successful
    /// query can leave actions for that previous, invisible result available.
    cell.downloadVisible = false;
    cell.copyVisible = false;
    cell.downloadQuery = '';
    cell.downloadParams = {};
    cell.downloadDatabase = '';
    cell.downloadUrl = '';
    cell.downloadUser = '';
    cell.logoVisible = true;
    /// A cleared cell has no logs/metrics and shows the result view; its toggles are re-offered as
    /// the new run streams them (see `_markLogsAvailable`). Reset the shared toggles too when the
    /// cell is the one on screen.
    cell.view = 'result';
    cell.logsAvailable = false;
    cell.metricsAvailable = false;
    /// Drop the cell-owned resource-meter state too, so a stale meter from a previous run is not
    /// re-adopted by `syncActiveTabChrome`; the next framed run creates a fresh one.
    cell.resources = null;
    cell.runElapsedBaseNs = null;
    if (cellOwnsChrome(cell)) { progressEl.clear(); progressEl.resetViewToggles(); logoEl.style.display = 'block'; elapsed_ns = 0; paintDownloadCopy(cell); }
    updateCellStatus(cell);
}


/// Reflect a query cell's own run state on its status dot. A finished cell is marked by nothing at
/// all — its result is right there below it — so the dot only shows a run in flight or a failure.
function updateCellStatus(cell) {
    if (!cell.statusEl) return;
    const running = cell.tab && cell.tab.inFlight && cell.tab.runCell === cell;
    const state = running ? 'running' : cell.progressPhase === 'error' ? 'error' : '';
    cell.statusEl.className = 'cell-status' + (state ? ' cell-status-' + state : '');
    cell.statusEl.title = running ? 'Running' : state === 'error' ? 'Failed' : '';
}


/// Point the shared download/copy buttons at one cell's stored state. The buttons sit in the run
/// row, which is docked under the cell whose run it reports (see `chromeCell`), so they always
/// describe the result shown right above them.
function paintDownloadCopy(cell) {
    document.getElementById('download-div').style.display = cell.downloadVisible ? 'block' : 'none';
    document.getElementById('copy-div').style.display = cell.copyVisible ? 'block' : 'none';
    last_query_for_download = cell.downloadQuery || '';
    last_params_for_download = cell.downloadParams || {};
    /// The construction settings the shown result was produced with, so the exported file holds the
    /// same rows in the same order as the table on screen.
    last_shape_for_download = cell.downloadShape || '';
    /// Target the download at the database and connection that produced this cell's result (see the
    /// download handler / `last_url_for_download`), so switching cells or tabs and downloading
    /// reproduces that result rather than whatever the previous one or the live inputs point at.
    last_database_for_download = cell.downloadDatabase || '';
    last_url_for_download = cell.downloadUrl || '';
    last_user_for_download = cell.downloadUser || '';
}


/// Clear the ACTIVE cell's result pane (its own element + multi container) and the shared
/// progress bar / logo. Used by the connection-check path to blank the pane before rendering an
/// error. Other cells and background tabs are untouched (see `clearCell`).
function clear()
{
    /// Also hide the floating image preview here, not only from `mouseleave` / `scroll`:
    /// rerunning a query (`Ctrl+Enter`) tears down the hovered result cell through this
    /// path without delivering either event, so the `position: fixed` preview would
    /// otherwise stay pinned over the next result until some later scroll.
    hideImagePreview();
    const tab = getActiveTab();
    const cell = tab && activeCell(tab);
    if (cell) clearCell(cell);
}


function formatReadable(number = 0, decimals = 2, units = []) {
    if (!isFinite(number)) number = 0;
    const k = 1000;
    let i = number ? Math.floor(Math.log(Math.abs(number)) / Math.log(k)) : 0;
    /// Clamp the unit index to the available units, so a value larger than the biggest unit is shown
    /// in that unit rather than producing a stray "undefined" suffix (e.g. a huge per-second rate).
    i = Math.min(Math.max(i, 0), units.length - 1);
    const unit = units[i] || '';
    const dm = unit ? decimals : 0;
    return Number(number / Math.pow(k, i)).toFixed(dm) + unit;
}


function formatReadableBytes(bytes) {
    const units = [' B', ' KB', ' MB', ' GB', ' TB', ' PB', ' EB', ' ZB', ' YB'];

    return formatReadable(bytes, 2, units);
}


function formatReadableRows(rows) {
    const units = ['', ' K', ' M', ' G', ' T', ' P'];

    return formatReadable(rows, 2, units);
}


/// Format a duration given in nanoseconds as ns / µs / ms / s, like clickhouse-client's
/// formatReadableTime (used for the time-based profile-event metrics).
function formatReadableTime(ns) {
    if (ns < 1e3) return ns.toFixed(0) + ' ns';
    if (ns < 1e6) return (ns / 1e3).toFixed(2) + ' µs';
    if (ns < 1e9) return (ns / 1e6).toFixed(2) + ' ms';
    return (ns / 1e9).toFixed(2) + ' s';
}


/// Halve a sparkline history by averaging adjacent points (a trailing odd point is kept as-is), so
/// a bounded number of points can span an unbounded stream while preserving the overall shape. All
/// histories have the same length before the call, so the result length (`ceil(n/2)`) is the same
/// for every metric and the sparklines stay time-aligned (see `updateMetrics`).
function downsampleHistoryByHalf(history) {
    const out = [];
    for (let i = 0; i < history.length; i += 2)
        out.push(i + 1 < history.length ? (history[i] + history[i + 1]) / 2 : history[i]);
    return out;
}


/// Infer a profile-event's value type from its name. The Web UI has no compiled ProfileEvents
/// metadata (unlike clickhouse-client, which calls getValueType), so this mirrors the naming
/// convention used by the events: a `*Bytes` suffix is bytes, `*Microseconds`/`*Milliseconds`/
/// `*Nanoseconds` are durations, everything else is a plain count.
function metricValueType(name) {
    if (name.endsWith('Microseconds')) return 'us';
    if (name.endsWith('Milliseconds')) return 'ms';
    if (name.endsWith('Nanoseconds')) return 'ns';
    /// `*Bytes` and `*Chars` counters and the memory trackers (MemoryTrackerUsage/PeakUsage) are
    /// sizes (`*Chars` events, e.g. OSReadChars, count bytes of I/O).
    if (name.endsWith('Bytes') || name.endsWith('Chars') || name.includes('Memory')) return 'bytes';
    return 'number';
}


/// Format a metric value (or a per-second rate) according to its inferred value type.
function formatMetricValue(valueType, value) {
    switch (valueType) {
        case 'bytes': return formatReadableBytes(value).trim();
        case 'ns': return formatReadableTime(value);
        case 'us': return formatReadableTime(value * 1e3);
        case 'ms': return formatReadableTime(value * 1e6);
        default: return formatReadableRows(value).trim();
    }
}


/// Number of thresholds not greater than `value` (equivalent to C++ std::upper_bound - begin over a
/// sorted array): used to pick a color tier from a threshold list.
function _tierIndex(thresholds, value) {
    let i = 0;
    while (i < thresholds.length && thresholds[i] <= value) ++i;
    return i;
}


/// Choose a color tier (0..6, see the --metric-cN variables) for a per-second rate, mirroring the
/// clickhouse-client progress table's setColorFor*Progress: bytes and time metrics use absolute
/// thresholds, plain counts are colored relative to that metric's own historical maximum rate.
function metricRateTier(valueType, rate, maxRate) {
    if (!(rate > 0)) return 0;
    if (valueType === 'bytes') {
        const MB = 1024 * 1024;
        /// 1MB, 100MB, 1GB, 10GB, 100GB, 1TB per second -> 7 tiers.
        return _tierIndex([MB, 100 * MB, 1000 * MB, 10000 * MB, 100000 * MB, 1000000 * MB], rate);
    }
    if (valueType === 'ns' || valueType === 'us' || valueType === 'ms') {
        /// Time units in one second, so the thresholds are fractions of "1s of time per second".
        const units = valueType === 'ms' ? 1e3 : valueType === 'us' ? 1e6 : 1e9;
        return [0, 1, 2, 3, 5][_tierIndex([0.001 * units, 0.01 * units, 0.1 * units, 1.0 * units], rate)];
    }
    /// Plain counts: relative to the metric's own peak rate (no meaningful absolute scale).
    if (!(maxRate > 0)) return 0;
    return [0, 1, 2, 3, 5][_tierIndex([0.05, 0.20, 0.80, 0.95], rate / maxRate)];
}


let lexer_module;


async function loadLexer() {
    // base64 -w0 build/src/Parsers/Lexer.wasm
    const lexer_base64 = "AGFzbQEAAAABHAVgAX8Bf2ACf38AYAAAYAR/f39/AGADf39/AX8DCQgCAQEDBAAAAAUDAQACBkULfwFBkIgEC38AQYAIC38AQYAIC38AQYQIC38AQZAIC38AQZCIBAt/AEGACAt/AEGQiAQLfwBBgIAIC38AQQALfwBBAQsHlgMTBm1lbW9yeQIAEV9fd2FzbV9jYWxsX2N0b3JzAAAYX1pOMkRCNUxleGVyOW5leHRUb2tlbkV2AAEdX1pOMkRCNUxleGVyMTNuZXh0VG9rZW5JbXBsRXYAAhdjbGlja2hvdXNlX2xleGVyX2NyZWF0ZQADG2NsaWNraG91c2VfbGV4ZXJfbmV4dF90b2tlbgAEJWNsaWNraG91c2VfbGV4ZXJfdG9rZW5faXNfc2lnbmlmaWNhbnQABR9jbGlja2hvdXNlX2xleGVyX3Rva2VuX2lzX2Vycm9yAAYdY2xpY2tob3VzZV9sZXhlcl90b2tlbl9pc19lbmQABxVjbGlja2hvdXNlX2xleGVyX3NpemUDAQxfX2Rzb19oYW5kbGUDAgpfX2RhdGFfZW5kAwMLX19zdGFja19sb3cDBAxfX3N0YWNrX2hpZ2gDBQ1fX2dsb2JhbF9iYXNlAwYLX19oZWFwX2Jhc2UDBwpfX2hlYXBfZW5kAwgNX19tZW1vcnlfYmFzZQMJDF9fdGFibGVfYmFzZQMKDAEBCoguCAMAAQtNAQF/IAAgARACAkACQAJAIAEoAgwiAkUNACAAKAIIIAEoAgAgAmpNDQBBMCECIABBMDoAAAwBCyAALQAAIgJBAkkNAQsgASACOgAQCwu+LAELfyABKAIEIgQgASgCCCIDTwRAIAAgAzYCCCAAIAM2AgQgAEEnOgAADwsgAUEEaiEGAkACQAJAAkACQAJAAkACQAJAAkACQAJAAn8CQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQAJAAkACQCAELQAAIgpBIGsOXgEWBBMgFCQDBgcRDwwQDhICAgICAgICAgICGw0XFRgZHSQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkCB4JGiQFJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQKHAsACyAKQQlrQQVJDQAgCkHiAUcNIyAEQQNqIgEgA0sNHiAELQABQYgBRw0eIAQtAAJBkgFHDR4gACABNgIIIAAgBDYCBCAAQRQ6AAAMLAsgBiAEQQFqIgE2AgACQCABIANPDQADQCABLQAAIgJBCWtBBU8gAkEgR3ENASAGIAFBAWoiATYCACABIANHDQALIAMhAQsMLAsgAS0AEEEPRgRAIAYgBEEBaiIBNgIAIAEgA08NKANAIAEtAAAiAkEwa0H/AXFBCk8EQCACQd8ARw0qIAFBAWoiAiADTw0qIAItAABBMGtB/wFxQQlLDSoLIAYgAUEBaiIBNgIAIAEgA0cNAAsgAyEBDCgLIApBMEcgBEECaiIBIANPcg0kIARBAWohAgJAIAQtAAEiBUHhAE0EQCAFQcIARg0gIAVB2ABGDQEMJgsgBUHiAEYNHyAFQfgARw0lC0EBIQUgAS0AACIJQTBrQf8BcUEKSQ0jQQAgCUHBAGsiCUH/AXFBJk8NJRpCv4CAgPAHIAmtiKdBAXFFDSYMIwsgBiAGKAIAQQFqIgI2AgACQANAAkAgAiADRg0AA0AgAi0AACIBQSdGIAFB3ABGcg0BIAJBAWoiAiADRw0ACyADIQILIAYgAjYCAEEqIQUCQCACIANPDQACQCACLQAAIgFB3ABHBEAgAUEnRw0DIAYgAkEBaiIBNgIAQQQhBSABIANPDQQgAS0AAEEnRg0BDAQLIAYgAkEBaiIBNgIAIAEgA08NAQsgBiACQQJqIgI2AgAMAQsLIAMhAQsgACABNgIIIAAgBDYCBCAAIAU6AAAPCyAGIAYoAgBBAWoiAjYCAAJAA0ACQCACIANGDQADQCACLQAAIgFBIkYgAUHcAEZyDQEgAkEBaiICIANHDQALIAMhAgsgBiACNgIAQSshBQJAIAIgA08NAAJAIAItAAAiAUHcAEcEQCABQSJHDQMgBiACQQFqIgE2AgBBBSEFIAEgA08NBCABLQAAQSJGDQEMBAsgBiACQQFqIgE2AgAgASADTw0BCyAGIAJBAmoiAjYCAAwBCwsgAyEBCyAAIAE2AgggACAENgIEIAAgBToAAA8LIAYgBigCAEEBaiICNgIAAkADQAJAIAIgA0YNAANAAkAgAi0AAEHcAGsOBQIAAAACAAsgAkEBaiICIANHDQALIAMhAgsgBiACNgIAQSwhBQJAIAIgA08NAAJAAkACQCACLQAAQdwAaw4FAQQEBAAECyAGIAJBAWoiATYCAEEFIQUgASADTw0EIAEtAABB4ABGDQEMBAsgBiACQQFqIgE2AgAgASADTw0BCyAGIAJBAmoiAjYCAAwBCwsgAyEBCyAAIAE2AgggACAENgIEIAAgBToAAA8LIAAgBDYCBCAAQQY6AAAMKAsgACAENgIEIABBBzoAAAwnCyAAIAQ2AgQgAEEIOgAADCYLIAAgBDYCBCAAQQk6AAAMJQsgACAENgIEIABBCjoAAAwkCyAAIAQ2AgQgAEELOgAADCMLIAAgBDYCBCAAQQw6AAAMIgsgACAENgIEIABBDToAAAwhCwJAIAQgASgCAE0NAAJAIARBAWoiAiADTw0AIAItAABBMGtB/wFxQQlLDQAgAS0AECIBQQlLQQEgAXRBrAVxRXINAQsgACACNgIIIAAgBDYCBCAAQQ86AAAgBiACNgIADwsgBiAEQQFqIgI2AgAgBCEFIAIgA08NFiAEQQJqIQFBASEFA0AgAUEBay0AACICQTBrQf8BcUEKTwRAIAUgAkHfAEdyQQFxIAEgA09yDRUgAS0AAEEwa0H/AXFBCUsNFQsgBiABNgIAIAEgA0ZBACEFIAFBAWohAUUNAAsgAUECayEFIAMhAgwWCyAAIAQ2AgQgAEETOgAADB8LIAYgBEEBaiICNgIAAkAgAiADTw0AIAItAAAiAUEtRwRAIAFBPkcNASAAIAQ2AgQgAEEXOgAADCELDBsLIAAgAjYCCCAAIAQ2AgQgAEEUOgAADwsgACAENgIEIABBEDoAAAwdCyAGIARBAWoiAjYCAAJAIAIgA08NACACLQAAIgFBKkcEQCABQS9HDQEMGgsgBiAEQQJqIgE2AgAgAyAEQQRqIgJPBEBBASEIA0ACQAJAAkACQCABLQAAIgVBKkcEQCAFQS9HDQMgAS0AAUEqRw0DIAYgAjYCACAIQQFqIQgMAQsgAS0AAUEvRw0CIAYgAjYCACAIQQFrIghFDQELIAIhAQwCCyAAIAI2AgggACAENgIEIABBAToAAA8LIAYgAUEBaiIBNgIACyABQQJqIgIgA00NAAsLIAAgAzYCCCAAIAQ2AgQgAEEpOgAAIAYgAzYCAA8LIAAgAjYCCCAAIAQ2AgQgAEEVOgAADwsgBiAEQQFqIgE2AgACQCABIANPDQAgAS0AAEH+AXFBIEcNAAJAA0AgAS0AAEEKRg0BIAFBAWoiASADRw0ACyADIQELDBkLDB0LIAAgBDYCBCAAQRY6AAAMGgsgBiAEQQFqIgE2AgACQCABIANPDQAgAS0AAEE9Rw0AIAYgBEECaiIBNgIACyAAIAE2AgggACAENgIEIABBHDoAAA8LIAYgBEEBaiIBNgIAAkAgASADTw0AIAEtAABBPUcNACAAIAQ2AgQgAEEdOgAADBoLIAAgATYCCCAAIAQ2AgQgAEEtOgAADwsgBiAEQQFqIgI2AgACQCAEQQJqIgEgA08NACACLQAAQT1HDQAgAS0AAEE+Rw0AIAAgBDYCBCAAQSI6AAAgACAEQQNqIgA2AggMGwsCQCACIANPDQACQAJAIAItAABBPWsOAgABAgsgACABNgIIIAAgBDYCBCAAQSA6AAAMFwsgACABNgIIIAAgBDYCBCAAQR06AAAMFgsgACACNgIIIAAgBDYCBCAAQR46AAAPCyAGIARBAWoiATYCAAJAIAEgA08NACABLQAAQT1HDQAgACAENgIEIABBIToAAAwYCyAAIAE2AgggACAENgIEIABBHzoAAA8LIAAgBDYCBCAAQRg6AAAMFQsgACAENgIEIABBGjoAAAwUCyAGIARBAWoiATYCAAJAIAEgA08NACABLQAAQTpHDQAgACAENgIEIABBGzoAAAwVCyAAIAE2AgggACAENgIEIABBGToAAA8LIAYgBEEBaiIBNgIAAkAgASADTw0AIAEtAABB/ABHDQAgACAENgIEIABBJDoAAAwUCyAAIAE2AgggACAENgIEIABBIzoAAA8LIAYgBEEBaiIBNgIAAkAgASADTw0AIAEtAABBwABHDQAgACAENgIEIABBJjoAAAwTCyAAIAE2AgggACAENgIEIABBJToAAA8LIAYgBEEBaiIBNgIAAkAgASADTw0AIAEtAABBxwBHDQAgACAENgIEIABBDjoAAAwSCwwSCyAEQQVqIANPDQQgBC0AAUGAAUcNBAJAIAQtAAIiB0GYAWsOBQAFBQUABQsgBiABNgIAIAAhAkEEQQUgB0GYAUYiABshAUEqQSsgABshACAGKAIAIQUgB0EBasBB/wFxIQkDQAJAAkAgAyAFRg0AA0AgBS0AAEHiAUYNASAFQQFqIgUgA0cNAAsgAyEFCyAGIAU2AgACQAJAIAMgBUECaiIHTQRAIAAhAQwBCyAFLQAAQeIBRw0BIAUtAAFBgAFHDQEgBy0AACAJRw0BIAYgBUEDaiIDNgIACyACIAM2AgggAiAENgIEIAIgAToAAAwBCyAGIAVBAWoiBTYCAAwBCwsPCyAEQQFqIgIhBQJAIAIgA0YNACACIQUDQCAFLQAAQSRGDQEgBUEBaiIFIANHDQALIAMhBQsgAyAFRg0CIAVBAWoiCSAEayEHIAIhAQNAIAEgBUkEQCABLQAAIgtBMGshCCABQQFqIQEgC0HfAEYgCEH/AXFBCklyIAtB3wFxQcEAa0H/AXFBGklyDQEMBAsLAn8CQCAHIAMgCSIBayILTQRAIAdBAWohCANAQQAhBQJAIAdFDQADQCABIAVqLQAAIAQgBWotAABHDQEgByAFQQFqIgVHDQALDAMLIAUgB0YNAiABQQFqIQEgCCAMaiAMQQFqIQwgC00NAAsLQX8MAQsgDAsiAUF/Rg0CIAAgBDYCBCAAQRE6AAAgACABIAlqIAdqIgA2AggMEQtBACEFIAEtAABB/gFxQTBGDQQMBwsgAUEBayECIAFBAmshBQwCCyACIANJBEBBASEFIAItAAAiAUHfAEYgAUE6a0H/AXFB9QFLciABQd8BcUHbAGtB/wFxQeUBS3INAQsgACACNgIIIAAgBDYCBCAAQRI6AAAgBiACNgIADwsCQCAEQQJqIANPDQAgBC0AAUEnRw0AAkAgCkHhAE0EQCAKQcIARiAKQdgARnINAQwCCyAKQfgARg0AIApB4gBHDQELIAAhASAGKAIAIgAtAAAhAiAGIABBAmoiADYCAAJAIAJBIHJB+ABGBEAgACADTw0BA0AgAC0AACICQTBrQf8BcUEKSSACQeEAa0EGSXJFIAJBwQBrQQVLcQ0CIAYgAEEBaiIANgIAIAAgA0cNAAsgAyEADAELAkAgACADRg0AA0AgAC0AAEH+AXFBMEcNASAAQQFqIgAgA0cNAAsgAyEACyAGIAA2AgALQSohAiAAIANJBEAgAEEBaiADIAAtAABBJ0YiABshA0EEQSogABshAgsgASADNgIIIAEgBDYCBCABIAI6AAAgBiADNgIADwsgCkEwa0H/AXFBCkkgCkHfAXFBwQBrQf8BcUEaSXIgCkHfAEZyIAVyQQFGBEAgBEEBaiEFA0ACQCAGIAUiATYCACABIANPDQAgAUEBaiEFIAEtAAAiB0EwayECIAdBJEYgB0HfAEZyIAJB/wFxQQpJIAdB3wFxQcEAa0H/AXFBGklycg0BCwsMEAsCQCADIAQiAU0NAANAAn9BASABLQAAIgJBCWtBBUkNABpBASACQSBGDQAaIAJBwgFHIAFBAWoiByADT3JFBEBBAiAHLQAAIgJBhQFGIAJBoAFGcg0BGgwDCyABQQJqIgUgA08NAgJAAkACQAJAAkAgAkHhAWsOAwECAwALIAJB7wFHDQYgBy0AAEG7AUcNBiAFLQAAQb8BRg0DDAYLIActAABBoAFHDQUgBS0AAEGOAUYNAgwFCwJAAkAgBy0AAEGAAWsOAgABBgtBAyAFLAAAIgJBi39IIAJBfnFBqH9Gcg0DGkEDIAJB/wFxIgJBiwFrQQNJIAJBrwFGcg0DGgwFCyAFLQAAQeEAakH/AXFBAkkNAQwECyAHLQAAQYABRw0DIAUtAABBgAFHDQMLQQMLIAFqIgEgA0kNAAsLIAYgATYCACABIARNBEAgAUEBaiECA0ACQCAGIAIiATYCACABIANPDQAgAUEBaiECIAEsAABBQEgNAQsLDA0LDAkLAkAgBUECaiIBIANPDQAgAi0AAEEgckHlAEcNACAGIAE2AgACQCAFQQNqIgIgA08NAAJAIAEtAABBK2sOAwABAAELIAYgAjYCACACIQELAkAgASADTw0AQQEhAgNAIAEtAAAiBUEwa0H/AXFBCk8EQCACIAVB3wBHckEBcQ0CIAFBAWoiAiADTw0CIAItAABBMGtB/wFxQQlLDQILIAYgAUEBaiIBNgIAQQAhAiABIANHDQALIAMhAgwBCyABIQILIAAgAjYCCAwNC0EBIQggASECIAUhBwwCCyAEQQFqIQJBAAshBwsgBiACNgIAAkACQCACIANPDQADQCACLQAAIgVBMGshAQJAAkAgBwRAIAFB/wFxQQpJIAVBwQBrQQZJcg0CIAVB4QBrQQZPDQEMAgsgAUH/AXFBCkkNAQsgCCAFQd8AR3JBAXFFBEACQAJAIAJBAWoiCSADTw0AIAktAAAiBUEwayEBIAdFDQEgAUH/AXFBCkkgBUHBAGtBBklyDQAgBUHhAGtBBk8NBgsgAyAJRw0CDAQLIAFB/wFxQQpJDQEMBAsgBUEuRw0CIAYgAkEBaiICNgIAIAIgA08NAkEBIQgDQCACLQAAIgVBMGshAQJAAkAgBwRAIAFB/wFxQQpJIAVBwQBrQQZJcg0CIAVB4QBrQQZPDQEMAgsgAUH/AXFBCkkNAQsgCCAFQd8AR3JBAXENBAJAIAJBAWoiCSADTw0AIAktAAAiBUEwayEBIAcEQCABQf8BcUEKSSAFQcEAa0EGSXINASAFQeEAa0EGTw0HDAELIAFB/wFxQQlLDQYLIAMgCUYNBAsgBiACQQFqIgI2AgBBACEIIAIgA0kNAAsMAgsgBiACQQFqIgI2AgBBACEIIAIgA0cNAAsLIAJBAWoiASADTw0AIAItAAAhBQJAIAcEQCAFQSByQfAARw0CDAELIAVBIHJB5QBHDQELIAYgATYCAAJAIAJBAmogA08NAAJAIAEtAABBK2sOAwABAAELIAYgAUEBaiIBNgIAIAEgA08NAgtBASECA0AgAS0AACIFQTBrQf8BcUEKTwRAIAIgBUHfAEdyQQFxDQMgAUEBaiICIANPDQMgAi0AAEEwa0H/AXFBCUsNAwsgBiABQQFqIgE2AgBBACECIAEgA0cNAAsMAQsgAiEBCwJ/AkACQCABIANPDQAgAS0AACICQd8ARiACQTBrQf8BcUEKSXJFIAJB3wFxQcEAa0H/AXFBGUtxDQAgAUEBaiEFA0AgBiAFIgE2AgAgASADTw0CIAFBAWohBSABLQAAIgdBMGshAiAHQd8ARiACQf8BcUEKSXIgB0HfAXFBwQBrQf8BcUEaSXINAAsgAUEBawwCCyAAIAE2AggMCgsgAUEBawshAwJAIAEgBE0NACAEQQFrIQUDQCAFQQFqIgUtAAAiAkEkRiACQd8ARnIgAkEwa0H/AXFBCklyRSACQd8BcUHBAGtB/wFxQRpPcUUEQCADIAVLDQEMAgsLIAAgATYCCCAAIAQ2AgQgAEEvOgAADwsMCQsgBiAEQQJqIgE2AgACQCABIANGDQADQCABLQAAQQpGDQEgAUEBaiIBIANHDQALIAMhAQsLIAAgATYCCCAAIAQ2AgQgAEEBOgAACyAGIAE2AgAPCyAAIAE2AgggACAENgIEIABBADoAAA8LIAAgBEEBaiIANgIIDAILIAAgBEECaiIANgIIDAELIAAgATYCCCAAIAQ2AgQgAEEoOgAADwsgBiAANgIADwsgACAENgIEIABBAzoAAA8LIAAgATYCCCAAIAQ2AgQgAEECOgAACyUAIABBADoAECAAIAM2AgwgACACNgIIIAAgATYCBCAAIAE2AgALNgEBfyMAQRBrIgMkACADQQRqIAAQASABIAMoAgg2AgAgAiADKAIMNgIAIAMtAAQgA0EQaiQACwcAIABBAUsLBwAgAEEnSwsHACAAQSdGCwsIAQBBgAgLARQAeQlwcm9kdWNlcnMBDHByb2Nlc3NlZC1ieQEFY2xhbmdZMjAuMC4wZ2l0IChnaXRAZ2l0aHViLmNvbTpsbHZtL2xsdm0tcHJvamVjdC5naXQgNmNiYzY0ZWQ5MjJjYzY5YmMyOTJkMzk0YmE1YzY4MWZhMzA5ZjQwNCkAaw90YXJnZXRfZmVhdHVyZXMGKw9tdXRhYmxlLWdsb2JhbHMrE25vbnRyYXBwaW5nLWZwdG9pbnQrC2J1bGstbWVtb3J5KwhzaWduLWV4dCsPcmVmZXJlbmNlLXR5cGVzKwptdWx0aXZhbHVl";

    if (!lexer_module) {
        const binary = atob(lexer_base64);
        const bytes = new Uint8Array(binary.length);

        for (let i = 0; i < binary.length; i++) {
            bytes[i] = binary.charCodeAt(i);
        }

        lexer_module = await WebAssembly.instantiate(bytes);
    }
}


async function tokenize(query) {
    await loadLexer();
    return tokenizeSync(query);
}


/// The synchronous core of `tokenize`: everything after the module is instantiated is plain WASM
/// calls. Callers that cannot await (e.g. `captureActiveTab` re-deriving the parameter set for a
/// history write) use this directly once `lexer_module` is loaded.
function tokenizeSync(query) {
    const exports = lexer_module.instance.exports;

    /// Lay out the buffers this function owns (the lexer object, the query bytes and the two token
    /// out-pointers) starting at `__heap_base`, NOT at offset 0: the module's own shadow stack
    /// occupies the low memory up to `__heap_base` and its call frames grow DOWN from there, so a
    /// buffer placed below that boundary is silently overwritten by the lexer's own calls once the
    /// query is large enough to reach the frame region (~64 KiB). The corrupted token stream then
    /// came back with garbage types - never end-of-stream, never an error - so the loop below
    /// never terminated and the page hung before any request was sent.
    const bytes = new TextEncoder().encode(query);
    let memory_offset = exports.__heap_base.value;

    const lexer_offset = memory_offset;
    memory_offset += exports.clickhouse_lexer_size;

    const query_begin = memory_offset;
    memory_offset += bytes.length;
    const query_end = memory_offset;

    const token_begin = memory_offset;
    memory_offset += 4;
    const token_end = memory_offset;
    memory_offset += 4;

    /// Grow the memory when the query does not fit above `__heap_base` (the initial heap is
    /// smaller than the 64 KiB stack region). Growth detaches the previous `ArrayBuffer`, so the
    /// buffer is read only after this point; it persists for the module's lifetime, so subsequent
    /// calls reuse it without growing again.
    if (memory_offset > exports.memory.buffer.byteLength) {
        exports.memory.grow(Math.ceil((memory_offset - exports.memory.buffer.byteLength) / 65536));
    }
    const buffer = exports.memory.buffer;

    /// Copy the query
    new Uint8Array(buffer, query_begin, bytes.length).set(bytes);

    /// Initialize the lexer. `max_query_size = 0` means no limit: the previous 64 KiB cap made the
    /// lexer flag every token crossing that boundary as an error, silently truncating the token
    /// stream of a big query - and the analyses built on it (the framing/format detection, the
    /// read-only classification, the `Run all` splitting) would then reason about a prefix of the
    /// query. The page lexes whatever the editor holds; the server applies its own limits.
    exports.clickhouse_lexer_create(lexer_offset, query_begin, query_end, 0);

    let result = [];
    let previous_end = query_begin;

    while (true) {
        const token_type = exports.clickhouse_lexer_next_token(lexer_offset, token_begin, token_end);
        if (exports.clickhouse_lexer_token_is_error(token_type) || exports.clickhouse_lexer_token_is_end(token_type)) {
            break;
        }

        const view = new DataView(buffer);
        const begin = view.getUint32(token_begin, true);
        const end = view.getUint32(token_end, true);

        /// The tokens of a query are contiguous, so every token past the guard above must advance.
        /// A token that does not says the lexer state is corrupted; throwing turns a would-be
        /// page hang into an exception the callers translate into their text-match fallbacks.
        if (end <= previous_end) {
            throw new Error('SQL lexer stopped advancing at offset ' + (end - query_begin) + ' of ' + bytes.length);
        }
        previous_end = end;

        const token_bytes = new Uint8Array(buffer, begin, end - begin);
        /// `ignoreBOM` keeps a leading `U+FEFF` (which the lexer reads as whitespace) in the token:
        /// the callers compute offsets into the original text from the token lengths.
        let token = new TextDecoder('utf-8', { ignoreBOM: true }).decode(token_bytes);

        result.push({type: token_type, significant: exports.clickhouse_lexer_token_is_significant(token_type), token: token});
    }

    return result;
}


/// `tokenize` for the callers that stand on the mandatory request path (`detectFramingSetting`,
/// `detectExplicitFormatClause`, `queryIsReadOnly`, `splitAllQueries`, `getQueryUnderCursor`):
/// returns the token list, or null when the lexer cannot produce one - WebAssembly is unavailable,
/// or tokenization failed (e.g. the memory could not grow to fit the text, or the forward-progress
/// guard fired). A null tells the caller to use its fallback - the same token walk over
/// `fallbackTokenize` for the two detectors that shape the request (see `tokenizeWithFallback`), a
/// best-effort text heuristic for the rest - so a query the lexer cannot handle still runs instead
/// of failing or hanging the tab before any request is sent.
async function tokenizeOrNull(text)
{
    if (typeof WebAssembly !== 'object' || typeof WebAssembly.instantiate !== 'function') return null;
    try
    {
        return await tokenize(text);
    }
    catch (e)
    {
        console.error('Tokenization failed, falling back to a text match:', e);
        return null;
    }
}


/// The token type of everything `fallbackTokenize` does not classify (multi-char operators, a lone
/// `?`, unicode, ...). No token walk treats it specially, which is the conservative direction for
/// both detectors below: an unclassified token never opens a settings context and never ends an
/// expression, so nothing is mistaken for a real clause.
const TT_FALLBACK_OTHER = -1;


/// Plain-JS fallback for `tokenizeSync`, used on the request path when the WASM lexer cannot
/// produce a token list (WebAssembly is unavailable, or `tokenize` threw). It emits tokens in the
/// same shape (`{type, significant, token}`, tiling the input exactly) with the same `TT` codes for
/// every category the token walks classify - bare words, quoted identifiers, string literals,
/// heredocs, numbers, comments, brackets, commas, `=`, `;`, `+`, `-`, `*` - so
/// `detectFramingSetting` and `detectExplicitFormatClause` run the SAME walk they run on the lexer
/// tokens. The regex heuristics this replaces kept reintroducing exactly the context bugs the walks
/// fix: `SELECT settings x, framing_output_format = 'None' FROM t` was refused as if it disabled
/// framing, and `WITH 1 AS format SELECT format JSONCompactColumns SETTINGS max_threads = 1` or
/// `SELECT 1 -- FORMAT JSON` were taken for a real trailing `FORMAT` clause. The tokenization rules
/// mirror `src/Parsers/Lexer.cpp` for the classified categories (`--`/`//`/`# `/`#!` line comments,
/// nested `/* */`, `\`-escapes and doubled quotes in strings and quoted identifiers, `$tag$...$tag$`
/// heredocs, words of `[A-Za-z0-9_$]`); the C++ port driven by the gtest regressions lives in
/// `src/Parsers/tests/play_fallback_tokenizer.h` - keep the two in sync.
function fallbackTokenize(text)
{
    const tokens = [];
    let i = 0;
    /// Emits `[i, end)` as one token and advances. Unterminated constructs (a string or comment
    /// running off the end) are emitted as-is rather than as errors: the fallback is best-effort
    /// and must always produce a token list for the whole text.
    const push = (type, end, significant = true) =>
    {
        tokens.push({ type, significant, token: text.slice(i, Math.min(end, text.length)) });
        i = Math.min(end, text.length);
    };
    const isWordChar = (c) => c !== undefined && /[A-Za-z0-9_$]/.test(c);
    /// A quoted token (string literal or quoted identifier): `\` escapes the next character, a
    /// doubled quote continues the token.
    const quoted = (type) =>
    {
        const quote = text[i];
        let j = i + 1;
        while (j < text.length)
        {
            if (text[j] === '\\') { j += 2; continue; }
            if (text[j] === quote)
            {
                if (text[j + 1] === quote) { j += 2; continue; }
                ++j;
                break;
            }
            ++j;
        }
        push(type, j);
    };
    const lineComment = () =>
    {
        let j = text.indexOf('\n', i);
        push(TT.Comment, j < 0 ? text.length : j, false);
    };
    while (i < text.length)
    {
        const c = text[i];
        if (c === ' ' || c === '\t' || c === '\n' || c === '\r' || c === '\f' || c === '\v')
        {
            let j = i + 1;
            while (j < text.length && ' \t\n\r\f\v'.includes(text[j])) ++j;
            push(TT.Whitespace, j, false);
        }
        else if (c === '-' && text[i + 1] === '-') lineComment();
        else if (c === '/' && text[i + 1] === '/') lineComment();
        else if (c === '#' && (text[i + 1] === ' ' || text[i + 1] === '!')) lineComment();
        else if (c === '/' && text[i + 1] === '*')
        {
            /// Nested multiline comments, as in the SQL standard.
            let level = 1;
            let j = i + 2;
            while (j + 1 < text.length && level > 0)
            {
                if (text[j] === '/' && text[j + 1] === '*') { ++level; j += 2; }
                else if (text[j] === '*' && text[j + 1] === '/') { --level; j += 2; }
                else ++j;
            }
            push(TT.Comment, level > 0 ? text.length : j, false);
        }
        else if (c === '\'') quoted(TT.StringLiteral);
        else if (c === '`' || c === '"') quoted(TT.QuotedIdentifier);
        else if (/[0-9]/.test(c) || (c === '.' && /[0-9]/.test(text[i + 1])))
        {
            /// Approximates the lexer's number token: word characters and dots, with a sign allowed
            /// right after an exponent marker. The walks only need the token's span and its text.
            let j = i + 1;
            while (j < text.length
                && (/[0-9A-Za-z_.]/.test(text[j])
                    || ((text[j] === '+' || text[j] === '-') && /[eEpP]/.test(text[j - 1]))))
                ++j;
            push(TT.Number, j);
        }
        else if (c === '(') push(TT.OpeningRoundBracket, i + 1);
        else if (c === ')') push(TT.ClosingRoundBracket, i + 1);
        else if (c === '[') push(TT.OpeningSquareBracket, i + 1);
        else if (c === ']') push(TT.ClosingSquareBracket, i + 1);
        else if (c === '{') push(TT.OpeningCurlyBrace, i + 1);
        else if (c === '}') push(TT.ClosingCurlyBrace, i + 1);
        else if (c === ',') push(TT.Comma, i + 1);
        else if (c === ';') push(TT.Semicolon, i + 1);
        else if (c === '*') push(TT.Asterisk, i + 1);
        else if (c === '+') push(TT.Plus, i + 1);
        else if (c === '=') push(TT.Equals, text[i + 1] === '=' ? i + 2 : i + 1);
        else if (c === '-') push(text[i + 1] === '>' ? TT_FALLBACK_OTHER : TT.Minus, text[i + 1] === '>' ? i + 2 : i + 1);
        else if ((c === '!' && text[i + 1] === '=')
            || (c === '<' && (text[i + 1] === '=' || text[i + 1] === '>'))
            || (c === '>' && text[i + 1] === '=')
            || (c === '|' && text[i + 1] === '|')
            || (c === ':' && text[i + 1] === ':'))
        {
            /// A two-character operator is consumed atomically, so its second character can never
            /// leak out as a spurious `=` in front of a settings walk.
            push(TT_FALLBACK_OTHER, i + 2);
        }
        else if (c === '$')
        {
            /// A `$tag$...$tag$` heredoc is one token, so nothing inside it can look like a clause.
            const tag_end = text.indexOf('$', i + 1);
            const tag_ok = tag_end >= 0 && [...text.slice(i + 1, tag_end)].every(ch => /[A-Za-z0-9_]/.test(ch));
            const closing = tag_ok ? text.indexOf(text.slice(i, tag_end + 1), tag_end + 1) : -1;
            if (closing >= 0)
                push(TT.HereDoc, closing + (tag_end + 1 - i));
            else if (!isWordChar(text[i + 1]))
                push(TT_FALLBACK_OTHER, i + 1);
            else
            {
                let j = i + 1;
                while (j < text.length && isWordChar(text[j])) ++j;
                push(TT.BareWord, j);
            }
        }
        else if (/[A-Za-z_]/.test(c))
        {
            let j = i + 1;
            while (j < text.length && isWordChar(text[j])) ++j;
            push(TT.BareWord, j);
        }
        else push(TT_FALLBACK_OTHER, i + 1);
    }
    return tokens;
}


/// `tokenizeOrNull` for the two detectors whose answer changes the request shape
/// (`detectFramingSetting`, `detectExplicitFormatClause`): when the lexer cannot produce a token
/// list, the same walk runs over `fallbackTokenize`'s tokens instead of a divergent text-match
/// heuristic.
async function tokenizeWithFallback(text)
{
    return await tokenizeOrNull(text) ?? fallbackTokenize(text);
}


/// `ParserInsertQuery` treats everything after `INSERT ... FORMAT <input format>` as inline input
/// data, including an `INSERT ... SELECT input(...) FORMAT ...`. Although an optional `SETTINGS`
/// list can be parsed there when `allow_settings_after_format_in_insert` is enabled, the page cannot
/// know that session setting. Stop request-shaping walks at the input boundary so default-server
/// payload is never mistaken for SQL.
function tokensBeforeInlineInsertPayload(tokens)
{
    let depth = 0;
    let saw_insert = false;
    let leading_with = false;
    let leading_explain = false;
    let with_depth = -1;
    let alias_follows = false;
    let saw_select_source = false;
    let select_reads_inline_data = false;
    for (let i = 0; i < tokens.length; ++i) {
        const t = tokens[i];
        /// Mirror `selectReadsInlineDataViaInputFunction` in `ParserInsertQuery`: recognize an
        /// `input` call at any bracket depth before filtering top-level statement syntax below.
        if (saw_select_source
            && t.type === TT.BareWord
            && t.token.toLowerCase() === 'input'
            && tokens[i + 1]
            && tokens[i + 1].type === TT.OpeningRoundBracket) {
            select_reads_inline_data = true;
        }
        if (OPENING_BRACKETS.has(t.type)) {
            alias_follows = false;
            ++depth;
            continue;
        }
        if (CLOSING_BRACKETS.has(t.type)) {
            alias_follows = false;
            if (depth > 0) --depth;
            continue;
        }
        if (depth !== 0 || t.type !== TT.BareWord) {
            alias_follows = false;
            continue;
        }

        const lower = t.token.toLowerCase();
        if (!saw_insert) {
            /// A leading `WITH` may use any bare word as an explicit alias, including `insert`.
            /// Skip aliases positionally, as `statementIsReadOnly` does, before deciding whether a
            /// top-level `insert` is the statement keyword.
            if (leading_with && depth === with_depth) {
                if (alias_follows) {
                    alias_follows = false;
                    continue;
                }
                if (lower === 'as') {
                    alias_follows = true;
                    continue;
                }
                const next = tokens[i + 1];
                if (next && next.type === TT.BareWord && next.token.toLowerCase() === 'as') continue;
            }
            if (lower === 'insert') {
                saw_insert = true;
                continue;
            }
            /// `ParserInsertQuery` accepts a leading `WITH`; `ParserExplainQuery` can wrap that
            /// insert. Keep scanning those prefixes until their top-level `INSERT`, while returning
            /// as soon as they resolve to a non-insert statement such as `WITH ... SELECT`.
            if (!leading_with && lower === 'with') {
                leading_with = true;
                with_depth = depth;
                continue;
            }
            if (!leading_with && !leading_explain && lower === 'explain') {
                leading_explain = true;
                continue;
            }
            /// Once a leading `WITH` / `EXPLAIN` resolves to any other statement, a later table
            /// or alias named `insert` cannot make it an `INSERT`. Enumerating the statements that
            /// can follow is hopeless - `ParserExplainQuery` hands `EXPLAIN AST ...` to the full
            /// `ParserQuery`, so the surface is the whole language - so the walk instead continues
            /// only while the prefix itself is still unresolved, and stops at the first token that
            /// cannot belong to it. A `WITH` prefix has no such tokens left here: its aliases are
            /// already consumed above, so any other bare word resolves the statement.
            if (leading_explain && !leading_with) {
                /// The `EXPLAIN` kinds of `ParserExplainQuery`, spelled as individual words:
                /// `AST`, `SYNTAX`, `QUERY TREE`, `PIPELINE`, `PLAN`, `ESTIMATE`,
                /// `TABLE OVERRIDE`, `CURRENT TRANSACTION`, `ANALYZE`, `WHATIF`.
                if (EXPLAIN_KIND_WORDS.has(lower)) continue;
                /// The optional settings list `ParserExplainQuery` accepts between the kind and the
                /// explained query, as in `EXPLAIN PLAN header = 1 INSERT INTO t FORMAT TSV`. Each
                /// entry is `name = value`, so a settings name is followed by `=` and a bare-word
                /// value (`true`) is preceded by one.
                if (tokens[i + 1] && tokens[i + 1].type === TT.Equals) continue;
                if (tokens[i - 1] && tokens[i - 1].type === TT.Equals) continue;
            }
            return tokens;
        }
        /// `SELECT`, `WITH`, and `FROM` start the query source of an `INSERT ... SELECT`. Its
        /// `FORMAT` clauses are SQL unless that source reads inline rows with `input`.
        if (lower === 'select' || lower === 'with' || lower === 'from') {
            saw_select_source = true;
            continue;
        }
        if (lower === 'format'
            && tokens[i + 1]
            && (tokens[i + 1].type === TT.BareWord || tokens[i + 1].type === TT.QuotedIdentifier)) {
            if (saw_select_source && !select_reads_inline_data) return tokens;
            const before_payload = tokens.slice(0, i);
            /// `SETTINGS` immediately after an input format is ambiguous: it is a real settings
            /// clause only when `allow_settings_after_format_in_insert` is enabled, but is the
            /// first inline row with the default grammar. Preserve that fact so the request path
            /// can reject a framing-affecting ambiguous statement instead of silently assuming
            /// either grammar.
            before_payload.has_ambiguous_post_format_settings = tokens[i + 2]
                && tokens[i + 2].type === TT.BareWord
                && tokens[i + 2].token.toLowerCase() === 'settings';
            return before_payload;
        }
    }
    return tokens;
}


/// Decide whether the query carries its own `framing_output_format` setting and, if so, whether that
/// setting is a query-level choice (an inline `SETTINGS` clause), disables framing (`= 'None'`), or is
/// a standalone `SET` statement that changes the setting for the whole session. Values the page cannot
/// know upfront - `= DEFAULT` (a reset to the session/server default, which is `None` out of the box)
/// and a query-parameter placeholder (`= {fmt:String}`, which may resolve to `None`) - are classified
/// conservatively as disabling, so such a query is refused with a clear error instead of being sent
/// with a request shape the response might not match. Used by `postImpl` to
/// leave a query that chose its own framing untouched (its framing applies alone), to refuse a query
/// that turns framing off (this page renders only the framed path), and to refuse a standalone
/// `SET framing_output_format = ...` (this page appends its own `framing_output_format` to every
/// request, so it cannot honor a session-level change and would silently override it on the next
/// query). Returns `{ user_framing, user_disables_framing, user_sets_session_framing }`.
///
/// The detection walks the lexer tokens rather than matching the raw text, and it counts
/// `framing_output_format = value` only when it appears in a real settings context: a top-level
/// `SETTINGS` clause (at bracket depth 0) or a standalone `SET` statement (the setting is the leading
/// keyword). A settings context is recognized by its list grammar, not by the keyword alone: the
/// keyword must be followed by a settings list - `name = value` pairs, or bare `name` shorthand
/// entries standing for `= true` (`ParserSetQuery` accepts those for `Bool` settings, so
/// `SELECT 1 SETTINGS optimize_move_to_prewhere, framing_output_format = 'None'` is a valid query and
/// the walk consumes such entries too) - separated by commas, and the context ends where
/// that list grammar ends. An occurrence inside a string literal, a comment, a subquery's own
/// `SETTINGS`, or the query body as an ordinary comparison is ignored - including next to a column
/// that is merely NAMED `settings`, e.g. `SELECT settings, framing_output_format = 'None' FROM
/// values('settings UInt8, framing_output_format String', (1, 'None'))`, where a keyword-only match
/// would wrongly refuse the query as disabling framing. A plain regex is fooled by e.g.
/// `SELECT 'framing_output_format = None'` (refused as if it disabled framing),
/// `SELECT 'framing_output_format'` (framing silently dropped, so the compact default renders as raw
/// text instead of a table), or `SELECT framing_output_format = 'None' FROM values(...)` (a boolean
/// comparison refused as if it turned framing off). The `SETTINGS` clause may follow the `FORMAT`
/// clause (`SELECT 1 FORMAT TSV SETTINGS framing_output_format = 'None'` is valid). A standalone
/// `SET framing_output_format = ...` is distinguished from a query-level `SETTINGS` clause because the
/// former persists in the session (when the connection uses a `session_id`), which this page cannot
/// honor. When the lexer cannot produce a token list - WebAssembly is unavailable, or tokenization
/// failed - the same walk runs over `fallbackTokenize`'s tokens, so the classification (and every
/// context rule above) is identical in both paths.
async function detectFramingSetting(query)
{
    const raw_tokens = await tokenizeWithFallback(query);
    const tokens = tokensBeforeInlineInsertPayload(raw_tokens.filter(t => t.significant));
    const has_ambiguous_post_format_settings = tokens.has_ambiguous_post_format_settings === true;
    /// `ParserSetQuery` parses the setting name with a full identifier parser, so the name may also
    /// be spelled as a quoted identifier: a backquoted `framing_output_format` in `SETTINGS` or `SET`
    /// is the same real setting. Accept both spellings and compare by the unquoted, lowercased name;
    /// returns null for a token that cannot be a setting name.
    const settingName = (tok) => {
        if (!tok) return null;
        if (tok.type === TT.BareWord) return tok.token.toLowerCase();
        if (tok.type === TT.QuotedIdentifier) return tok.token.slice(1, -1).toLowerCase();
        return null;
    };
    let depth = 0;
    /// True at the start of the query and right after a top-level `;`, so a leading `SET` is
    /// recognized per statement.
    let at_statement_start = true;
    /// The server keeps duplicate `SETTINGS` entries and applies them in order, so the last
    /// assignment wins: `SETTINGS framing_output_format = 'None', framing_output_format =
    /// 'EventStream'` leaves framing enabled. The walk therefore records every assignment
    /// (each overwriting the previous) and classifies after it, instead of exiting on the first.
    let saw_query_setting = false;
    let query_setting_disables = false;
    for (let i = 0; i < tokens.length; ++i) {
        const t = tokens[i];
        const is_top_level_semicolon = depth === 0 && t.type === TT.Semicolon;
        if (OPENING_BRACKETS.has(t.type)) {
            ++depth;
        } else if (CLOSING_BRACKETS.has(t.type)) {
            if (depth > 0) --depth;
        } else if (t.type === TT.BareWord && depth === 0) {
            const lower = t.token.toLowerCase();
            const is_settings = lower === 'settings';
            const is_set = lower === 'set' && at_statement_start;
            /// `SELECT settings x, ...` starts with exactly the same candidate shorthand-list
            /// shape as `... SETTINGS x, ...`, but `settings` immediately following `SELECT` is
            /// necessarily a select-list identifier. Do not let its later comma-separated
            /// expression open a settings context merely because it eventually reaches `FROM`.
            const follows_select = is_settings && tokens[i - 1]
                && tokens[i - 1].type === TT.BareWord && tokens[i - 1].token.toLowerCase() === 'select';
            /// A `settings` identifier can also occur later in a select list, where a preceding
            /// comma proves it is an expression position rather than a clause. In particular,
            /// `SELECT 1, settings x, framing_output_format = 'None' FROM ...` must not be
            /// reshaped as a settings list.
            const follows_select_list_separator = is_settings && tokens[i - 1]
                && tokens[i - 1].type === TT.Comma;
            /// A real settings context is not just the keyword: the keyword must be followed by an
            /// actual settings list. A list entry is `name = value`, or - `ParserSetQuery` accepts
            /// the shorthand form for `Bool` settings - a bare `name` standing for `name = true`,
            /// so the list may well begin with one (`SELECT 1 SETTINGS optimize_move_to_prewhere,
            /// framing_output_format = 'None'` is a valid query whose framing choice must be
            /// honored). A leading `name = value` entry identifies a settings list on its own; a
            /// leading shorthand entry is much weaker evidence - `SELECT settings x, ... FROM t` has
            /// the same token shape - so such a list is trusted only when it also ENDS where a
            /// settings list can end (see `list_ends_properly` below). A column merely named
            /// `settings` in the query body stays out of the walk either way: in `SELECT settings,
            /// framing_output_format = 'None' FROM values('settings UInt8, framing_output_format
            /// String', (1, 'None'))` the keyword is followed by a `,` right away, in `SELECT
            /// settings framing_output_format FROM t` by an implicit alias, and in `SELECT settings
            /// x, framing_output_format = 'None' FROM t` the list would run into a `FROM`.
            if ((is_settings || is_set) && !follows_select && !follows_select_list_separator
                && settingName(tokens[i + 1]) !== null
                && tokens[i + 2] && (tokens[i + 2].type === TT.Equals || tokens[i + 2].type === TT.Comma)) {
                /// Walk the settings list itself - `name = value` pairs (or bare `name` shorthand
                /// entries) separated by commas - and leave the settings context where the list
                /// grammar ends, so nothing after the list (e.g. a trailing `FORMAT` clause) is
                /// scanned as if it were a setting.
                const opened_by_shorthand = tokens[i + 2].type !== TT.Equals;
                const saved_saw_query_setting = saw_query_setting;
                const saved_query_setting_disables = query_setting_disables;
                let j = i + 1;
                while (settingName(tokens[j]) !== null) {
                    const name = settingName(tokens[j]);
                    if (!tokens[j + 1] || tokens[j + 1].type !== TT.Equals) {
                        /// A shorthand entry (`name` with no value, meaning `= true`). It is a list
                        /// entry only where the list continues with a `,` or ends - at the end of the
                        /// query or at a statement-terminating `;`. Anything else (a trailing
                        /// `FORMAT` clause, an operator, an implicit alias) ends the list instead, so
                        /// those tokens are not walked as if they were settings.
                        const next = tokens[j + 1];
                        const continues = next && next.type === TT.Comma;
                        if (!continues && next && next.type !== TT.Semicolon) break;
                        if (name === 'framing_output_format') {
                            /// `framing_output_format` is a `String` setting, so the server rejects
                            /// the shorthand form (only `Bool` settings can omit the value). Still
                            /// count it as a query-level framing choice: the page then adds no
                            /// framing of its own and the server's own error about the query is what
                            /// the user sees, instead of an error about a request the page reshaped.
                            if (is_set) {
                                return { user_framing: false, user_disables_framing: false, user_sets_session_framing: true };
                            }
                            saw_query_setting = true;
                            query_setting_disables = false;
                        }
                        ++j;
                        if (continues) { ++j; continue; }
                        break;
                    }
                    j += 2;
                    /// A numeric value may carry a sign (`SETTINGS priority = -1`), which the lexer
                    /// reports as a separate token.
                    if (tokens[j] && (tokens[j].type === TT.Minus || tokens[j].type === TT.Plus)
                        && tokens[j + 1] && tokens[j + 1].type === TT.Number) {
                        ++j;
                    }
                    const value_token = tokens[j];
                    if (!value_token) break;
                    if (name === 'framing_output_format') {
                        /// A standalone `SET framing_output_format = ...` changes the setting for the
                        /// whole session; this page overrides `framing_output_format` on every request,
                        /// so it cannot honor a session-level change and refuses it rather than
                        /// silently overriding it.
                        if (is_set) {
                            return { user_framing: false, user_disables_framing: false, user_sets_session_framing: true };
                        }
                        saw_query_setting = true;
                        if (value_token.type === TT.OpeningCurlyBrace) {
                            /// A query-parameter placeholder (`= {fmt:String}`): the page cannot know
                            /// what it resolves to (it may well be `None`), so classify it
                            /// conservatively as disabling and refuse the query rather than send a
                            /// request shape the response might not match.
                            query_setting_disables = true;
                        } else {
                            /// A string-literal value carries its surrounding quotes.
                            let value = value_token.token;
                            if (value_token.type === TT.StringLiteral) {
                                value = value.slice(1, -1);
                            }
                            value = value.toLowerCase();
                            /// `ParserSetQuery` also accepts `= DEFAULT` - a reset to the session/server
                            /// default, which the page cannot know (and which is `None` out of the box) -
                            /// so it is classified as disabling too.
                            query_setting_disables = value === 'none' || value === 'default';
                        }
                    }
                    /// A query-parameter placeholder value (`{name:Type}`) spans several tokens
                    /// (for any setting, not just the framing one); consume it so the walk continues
                    /// at the list grammar after it.
                    if (tokens[j].type === TT.OpeningCurlyBrace) {
                        while (tokens[j] && tokens[j].type !== TT.ClosingCurlyBrace) ++j;
                        if (!tokens[j]) break;
                    }
                    ++j;
                    if (tokens[j] && tokens[j].type === TT.Comma) ++j;
                    else break;
                }
                /// `tokens[j]` is now the token the list stopped at. A list that was opened by a
                /// shorthand entry alone is trusted only when it ends where a settings list really
                /// can end: at the end of the query, at a statement-terminating `;`, or at one of the
                /// clauses that may follow a settings list. Anything else (a `FROM`, an operator, ...)
                /// means the keyword was an ordinary identifier after all, so the walk is rolled back
                /// and this occurrence contributes nothing - the page then keeps its own framing, as
                /// it did before shorthand entries were understood at all.
                const list_ends_properly = !tokens[j] || tokens[j].type === TT.Semicolon
                    || tokens[j].type === TT.OpeningRoundBracket
                    || (tokens[j].type === TT.BareWord && SETTINGS_LIST_FOLLOWERS.has(tokens[j].token.toLowerCase()));
                if (opened_by_shorthand && !list_ends_properly) {
                    saw_query_setting = saved_saw_query_setting;
                    query_setting_disables = saved_query_setting_disables;
                } else {
                    /// Resume the main walk right after the settings list (the loop's `++i` steps past
                    /// the last consumed token).
                    i = j - 1;
                }
            }
        }
        /// The next token starts a new statement only right after a top-level `;`.
        at_statement_start = is_top_level_semicolon;
    }
    if (has_ambiguous_post_format_settings) {
        return { user_framing: false, user_disables_framing: false, user_sets_session_framing: false, has_ambiguous_post_format_settings: true };
    }
    if (saw_query_setting) {
        if (query_setting_disables) {
            return { user_framing: false, user_disables_framing: true, user_sets_session_framing: false, has_ambiguous_post_format_settings: false };
        }
        return { user_framing: true, user_disables_framing: false, user_sets_session_framing: false, has_ambiguous_post_format_settings: false };
    }
    return { user_framing: false, user_disables_framing: false, user_sets_session_framing: false, has_ambiguous_post_format_settings: false };
}


/// Detect a real `FORMAT` clause in the query and return `{ name, start, end }` - the format name
/// (e.g. `JSON`) and the character span of the whole `FORMAT <name>` clause in `query` - or `null`
/// when there is none. Used by `postImpl` (via `detectExplicitFormat`) to decide whether the page's
/// default format applies, and by the download handler to strip only the real `FORMAT` clause so the
/// download's `default_format` applies while the rest of the query is left byte-for-byte intact.
///
/// Like `detectFramingSetting`, the detection walks the lexer tokens rather than matching the raw
/// text, and it counts `FORMAT` only as a real trailing clause: a `BareWord` `format` at bracket
/// depth 0, PRECEDED by a token that ends an expression (a literal, an identifier, `*`, or a
/// closing bracket - the clause is tried exactly where an alias could appear, mirroring the server
/// parser), immediately followed by the format name (a `BareWord`, or a `QuotedIdentifier` - the
/// server parses it with an identifier parser, so a backquoted name is a real clause), after which the query has
/// nothing more except an optional statement-terminating `;` or a trailing `SETTINGS` clause (the
/// `FORMAT` and `SETTINGS` clauses may appear in either order). This ignores a `FORMAT` mention
/// inside a string literal or a comment and, crucially, a column named `format` in the query body:
/// a plain regex is fooled by e.g. `SELECT 'FORMAT JSONCompactColumns'` or
/// `SELECT format JSONCompactColumns FROM values('format UInt8', (1))` (a column aliased as
/// `JSONCompactColumns`), either of which would make `use_framing` false and silently drop the page's
/// own `EventStream` request, or (for the download) rewrite the query into a different statement.
/// The clause span is derived by summing token lengths, which are JS-string offsets into `query`
/// (the same contiguous token stream `getQueryUnderCursor` relies on). When the lexer cannot produce
/// a token list - WebAssembly is unavailable, or tokenization failed - the same walk runs over
/// `fallbackTokenize`'s tokens, so the clause detection (and the span the download strips) is
/// identical in both paths.
async function detectExplicitFormatClause(query)
{
    const raw_tokens = await tokenizeWithFallback(query);

    /// Annotate the significant tokens with their character offsets in `query`, accumulating the
    /// length of every token (significant or not) so the offsets track the original string exactly.
    const all_tokens = [];
    let offset = 0;
    for (const t of raw_tokens) {
        if (t.significant) all_tokens.push({ type: t.type, token: t.token, start: offset, end: offset + t.token.length });
        offset += t.token.length;
    }
    const tokens = tokensBeforeInlineInsertPayload(all_tokens);
    /// Bare words after which an operand (an expression, or a table/column name) is expected, so a
    /// following `format` word is that operand, not the `FORMAT` clause keyword. The server tries
    /// the `FORMAT` clause exactly where an alias could appear - only after a COMPLETE expression -
    /// so e.g. in `WITH 1 AS format SELECT format JSONCompactColumns SETTINGS max_threads = 1` both
    /// `format` words are identifiers (the second aliased by the next word), not a clause, even
    /// though the second one is in trailing position.
    const OPERAND_EXPECTING_KEYWORDS = new Set([
        'select', 'from', 'where', 'prewhere', 'having', 'by', 'and', 'or', 'not', 'as', 'on',
        'using', 'in', 'when', 'then', 'else', 'case', 'distinct', 'all', 'any', 'some', 'join',
        'union', 'intersect', 'except', 'with', 'settings', 'limit', 'offset', 'top', 'interval',
        'like', 'ilike', 'between', 'is', 'over', 'global', 'array', 'to', 'if', 'mod', 'div',
        'cross', 'inner', 'outer', 'left', 'right', 'full', 'asof', 'semi', 'anti', 'paste',
        'apply', 'lateral', 'sample', 'into', 'values',
    ]);
    /// Whether the token ENDS an expression, so the `FORMAT` clause may begin right after it:
    /// a literal, an identifier, `*`, or a closing bracket. Operators, commas, opening brackets
    /// and operand-expecting keywords all mean an expression is still being read, so a `format`
    /// word there is an identifier in the query body.
    const endsExpression = (tok) => {
        if (!tok) return false;
        if (tok.type === TT.Number || tok.type === TT.StringLiteral || tok.type === TT.QuotedIdentifier
            || tok.type === TT.Asterisk
            || tok.type === TT.ClosingRoundBracket || tok.type === TT.ClosingSquareBracket
            || tok.type === TT.ClosingCurlyBrace) {
            return true;
        }
        return tok.type === TT.BareWord && !OPERAND_EXPECTING_KEYWORDS.has(tok.token.toLowerCase());
    };
    let depth = 0;
    for (let i = 0; i + 1 < tokens.length; ++i) {
        const t = tokens[i];
        if (OPENING_BRACKETS.has(t.type)) {
            ++depth;
        } else if (CLOSING_BRACKETS.has(t.type)) {
            if (depth > 0) --depth;
        } else if (depth === 0
            && t.type === TT.BareWord
            && t.token.toLowerCase() === 'format'
            && (tokens[i + 1].type === TT.BareWord || tokens[i + 1].type === TT.QuotedIdentifier)
            && endsExpression(i > 0 ? tokens[i - 1] : null)) {
            /// A real `FORMAT` clause is the last clause of the statement: only `;` or a trailing
            /// `SETTINGS` list may follow the format name.
            const after = tokens[i + 2];
            if (!after
                || after.type === TT.Semicolon
                || (after.type === TT.BareWord && after.token.toLowerCase() === 'settings')) {
                /// The server parses the format name with an identifier parser, so a backquoted
                /// spelling is a real clause too; report the unquoted name while the span keeps the
                /// quotes so the download strips the whole clause.
                const name_token = tokens[i + 1];
                const name = name_token.type === TT.QuotedIdentifier
                    ? name_token.token.slice(1, -1)
                    : name_token.token;
                return { name, start: t.start, end: name_token.end };
            }
        }
    }
    return null;
}


/// Regression coverage for this function lives in
/// `src/Parsers/tests/gtest_play_get_query_under_cursor.cpp` (a port of the token-walking
/// algorithm on top of the same `DB::Lexer`). Keep the two in sync when changing the logic.
/// Pure w.r.t. the DOM: it takes a snapshot of the editor (`all_queries` + `cursor_position`,
/// captured by the caller before any await) and RETURNS the query to run plus the editor range to
/// highlight and the query's start offset (`{ query, selStart, selEnd, queryStart, isMulti }`).
/// `isMulti` reports whether the SNAPSHOTTED text contains more than one statement, so the caller
/// can decide multi-query behavior (e.g. what to record as the tab's full draft) from the launched
/// text itself rather than from the global `isMultiQuery` flag, which a tab switch during the
/// caller's awaits rewrites to describe another tab's content. `selStart` is
/// null when nothing should be selected (single query, or the WebAssembly-less fallback). `queryStart`
/// is the absolute character offset of the query in the editor, threaded into `highlightQueryError`
/// so a server-reported error position maps back to the statement that actually ran, even when the
/// same query text appears more than once. The caller applies the selection/focus, and only when its
/// tab is still active — so a background run cannot move the foreground editor.
async function getQueryUnderCursor(all_queries, cursor_position) {
    const tokens = await tokenizeOrNull(all_queries);
    if (tokens === null) {
        return { query: all_queries, selStart: null, selEnd: null, queryStart: 0, isMulti: false };
    }

    const should_select_query = getQueryBoundaries(tokens, all_queries).length > 1;

    let current_query_start = 0;
    let current_offset = 0;
    /// Track the most recently completed non-empty query so that if the cursor
    /// is past the last `;` (with only whitespace/comments after it, or only
    /// further delimiter-only segments like `;;`), we run that query instead
    /// of returning an empty string or a bare delimiter.
    let last_query_start = -1;
    let last_query_end = -1;

    for (const elem of tokens) {
        if (current_query_start == current_offset && !elem.significant) {
            current_query_start += elem.token.length;
        }
        const offset_before_token = current_offset;
        current_offset += elem.token.length;
        if (elem.token == ';') {
            /// If `current_query_start == offset_before_token`, the segment up
            /// to this `;` has no significant content (only whitespace/comments
            /// that the leading-skip above has consumed, or nothing at all).
            /// Treat such a delimiter-only segment as empty: do not run it and
            /// do not record it as the last completed query.
            const has_content = current_query_start < offset_before_token;
            if (has_content && current_offset >= cursor_position) {
                return {
                    query: all_queries.substring(current_query_start, current_offset),
                    selStart: should_select_query ? current_query_start : null,
                    selEnd: should_select_query ? current_offset : null,
                    queryStart: current_query_start,
                    isMulti: should_select_query,
                };
            }
            if (has_content) {
                last_query_start = current_query_start;
                last_query_end = current_offset;
            }
            current_query_start = current_offset;
        }

    }

    /// The cursor is past the last `;`. If the tail has no significant content
    /// (only whitespace/comments, which the leading-skip loop above will have
    /// advanced `current_query_start` past until it equals `current_offset`),
    /// fall back to the query that ended at the last `;` rather than returning
    /// an empty string. This is what handles the "single query ending in `;`
    /// with the cursor placed after it" case.
    if (current_query_start === current_offset && current_offset === all_queries.length && last_query_end >= 0) {
        return {
            query: all_queries.substring(last_query_start, last_query_end),
            selStart: should_select_query ? last_query_start : null,
            selEnd: should_select_query ? last_query_end : null,
            queryStart: last_query_start,
            isMulti: should_select_query,
        };
    }

    /// Cursor is in the last query (no trailing semicolon).
    return {
        query: all_queries.substring(current_query_start),
        selStart: should_select_query ? current_query_start : null,
        selEnd: should_select_query ? all_queries.length : null,
        queryStart: current_query_start,
        isMulti: should_select_query,
    };
}


const PARALLELIZABLE_KEYWORDS = new Set([
    'SELECT', 'SHOW', 'DESCRIBE', 'DESC', 'EXISTS', 'EXPLAIN', 'WITH', 'FROM'
]);


/// Statement keywords that introduce a write or DDL statement. Used to resolve the real kind of a
/// query that begins with a `WITH` (CTE) clause: `WITH ... INSERT ...` is a write even though it
/// starts with the read-only-looking `WITH`. These are reserved keywords that cannot be a bare CTE
/// alias, so their presence at the statement level after a leading `WITH` unambiguously marks a
/// write (see `queryIsReadOnly`).
const WRITE_STATEMENT_KEYWORDS = new Set([
    'INSERT', 'CREATE', 'ALTER', 'DROP', 'DELETE', 'TRUNCATE', 'OPTIMIZE', 'SYSTEM', 'RENAME',
    'ATTACH', 'DETACH', 'GRANT', 'REVOKE', 'KILL', 'BACKUP', 'RESTORE'
]);


/// The statement kind of one statement, given as its significant lexer tokens: the upper-cased
/// keyword that says what the statement IS, or null when the walk cannot name one. Shared by
/// `statementIsReadOnly` (the no-framing retry gate and the `Run all` parallelizable/barrier
/// classification) and `queryIsShapeable` (whether the result header may offer sorting), so all of
/// them resolve the statement kind the same way.
///
/// The leading keyword is not enough: ClickHouse allows a query to begin with a `WITH` (CTE) clause,
/// so `WITH y AS (SELECT * FROM numbers(10)) INSERT INTO x SELECT * FROM y` starts with the
/// read-only-looking `WITH` yet is a write. The real statement kind is the first statement keyword
/// that follows the CTE list, which is found by walking the tokens and skipping the CTE list
/// (its `AS`, `RECURSIVE`, aliases, commas, and parenthesized subqueries live either at the same
/// level as ordinary identifiers or nested one level deeper). Only a keyword that names a statement
/// kind ends that walk, so the words of the CTE list itself are stepped over.
///
/// A CTE alias is NOT restricted to non-keyword words: with an explicit `AS`, the parser accepts any
/// bare word as the alias (`ParserAlias` only rejects keyword aliases when `AS` is omitted), so
/// `WITH 1 AS select INSERT INTO t ...` carries a keyword-shaped alias before the real statement
/// keyword. Aliases are therefore skipped positionally, not by keyword set: the bare word right
/// after a same-level `AS` (the `expr AS alias` form), and a bare word immediately followed by `AS`
/// (the name in the `name AS (subquery)` form), are never taken as the statement kind.
///
/// Regression coverage lives in `src/Parsers/tests/gtest_play_query_is_read_only.cpp` (a port of the
/// token-walking algorithm on top of the same `DB::Lexer`). Keep the two in sync.
function statementKeyword(tokens)
{
    /// `PARALLEL WITH` combines full statements, so it has no single statement kind: its children can
    /// carry writes even when the first child begins with `SELECT`, and it is not a `SELECT` the
    /// server can wrap for sorting either. Report every occurrence as unresolved, which is the
    /// conservative answer for both callers (a barrier that is never retried or parallelized, and no
    /// sorting).
    for (let i = 0; i + 1 < tokens.length; ++i) {
        if (tokens[i].type === TT.BareWord
            && tokens[i].token.toUpperCase() === 'PARALLEL'
            && tokens[i + 1].type === TT.BareWord
            && tokens[i + 1].token.toUpperCase() === 'WITH') {
            return null;
        }
    }
    let depth = 0;
    /// Bracket depth at which the leading `WITH` sits (so the CTE list is scanned at the same level
    /// even when the whole statement is wrapped in parentheses); -1 until the leading keyword is seen.
    let with_depth = -1;
    /// Whether the previous same-level token was `AS`, making the current bare word a CTE alias.
    /// Cleared by any non-bare-word token: after `AS (subquery)` there is no bare-word alias.
    let alias_follows = false;
    for (let i = 0; i < tokens.length; ++i) {
        const t = tokens[i];
        if (OPENING_BRACKETS.has(t.type)) { alias_follows = false; ++depth; continue; }
        if (CLOSING_BRACKETS.has(t.type)) { alias_follows = false; if (depth > 0) --depth; continue; }
        if (t.type !== TT.BareWord) { alias_follows = false; continue; }
        const keyword = t.token.toUpperCase();
        if (with_depth < 0) {
            /// The first significant keyword (possibly wrapped in leading brackets). If it is not a
            /// leading `WITH`, it is the statement kind - whatever it is, including a keyword neither
            /// caller recognizes (`USE`, `SET`, `CHECK`, ...), which they both reject.
            if (keyword !== 'WITH') return keyword;
            with_depth = depth;
            continue;
        }
        /// After the leading `WITH`: the real statement keyword sits at the CTE-list level; CTE
        /// subqueries are nested deeper and are skipped.
        if (depth !== with_depth) continue;
        /// A bare word right after `AS` is the CTE alias of the `expr AS alias` form - skip it even
        /// when it is keyword-shaped.
        if (alias_follows) { alias_follows = false; continue; }
        if (keyword === 'AS') { alias_follows = true; continue; }
        /// A bare word immediately followed by `AS` is the CTE name of the `name AS (subquery)`
        /// form - skip it too; a real statement keyword is never followed by `AS`.
        const next = tokens[i + 1];
        if (next && next.type === TT.BareWord && next.token.toUpperCase() === 'AS') continue;
        if (WRITE_STATEMENT_KEYWORDS.has(keyword) || PARALLELIZABLE_KEYWORDS.has(keyword)) return keyword;
    }
    return null;
}


/// Whether one statement, given as its significant lexer tokens, is read-only. Used by
/// `queryIsReadOnly` (the no-framing retry gate) and `splitAllQueries` (the `Run all`
/// parallelizable/barrier classification), so both make the same decision. An unresolved statement
/// kind (see `statementKeyword`) is not read-only: never resubmitting or parallelizing a statement
/// whose kind we could not name is the safe direction.
function statementIsReadOnly(tokens)
{
    const keyword = statementKeyword(tokens);
    return keyword !== null && PARALLELIZABLE_KEYWORDS.has(keyword);
}


/// Statement kinds the query-construction settings can shape, i.e. the ones the server parses into an
/// `ASTSelectWithUnionQuery` and can therefore wrap as a derived table with an outer `ORDER BY`.
/// Deliberately narrower than `PARALLELIZABLE_KEYWORDS`: `SHOW` / `DESCRIBE` / `EXISTS` do produce a
/// table, but they are not `SELECT`s, so the `order` setting is silently ignored for them; and for
/// `EXPLAIN` the setting applies to the EXPLAINED query (changing the plan that is printed) rather
/// than sorting the printed plan. Offering the header arrows for any of those would leave an active
/// sort indicator over a result that is not sorted.
const SHAPEABLE_STATEMENT_KEYWORDS = new Set(['SELECT', 'FROM']);


/// Whether the result of `query` may be sorted by re-running it with an `order` setting. Without the
/// lexer the statement kind cannot be resolved (the text-level fallback used elsewhere resolves only
/// a leading keyword, and a leading `WITH` hides the real one), so sorting is simply not offered:
/// unlike the parallelization and retry gates, which must decide something either way, this only
/// withholds an optional affordance.
async function queryIsShapeable(query)
{
    const tokens = await tokenizeOrNull(query);
    if (tokens === null) { return false; }
    return SHAPEABLE_STATEMENT_KEYWORDS.has(statementKeyword(tokens.filter(t => t.significant)));
}


/// Best-effort text-level fallback for `statementIsReadOnly`, used only when WebAssembly - hence
/// the lexer - is unavailable: the leading keyword after whitespace, comments, and opening brackets.
/// A leading `WITH` is conservatively treated as not read-only, because without the lexer the
/// statement keyword hidden behind the CTE list cannot be resolved reliably (never resubmitting or
/// parallelizing a possibly-mutating `WITH ...` is the safe default).
function leadingKeywordIsReadOnly(query)
{
    let s = query;
    for (;;)
    {
        const t = s.replace(/^\s+/, '');
        if (t.startsWith('--'))
        {
            const nl = t.indexOf('\n');
            s = nl < 0 ? '' : t.slice(nl + 1);
        }
        else if (t.startsWith('/*'))
        {
            const end = t.indexOf('*/');
            s = end < 0 ? '' : t.slice(end + 2);
        }
        else if (t.startsWith('('))
        {
            s = t.slice(1);
        }
        else
        {
            s = t;
            break;
        }
    }
    const keyword = s.split(/[\s(;]/)[0].toUpperCase();
    /// Without the lexer we cannot identify the boundaries of `PARALLEL WITH` children reliably.
    /// A composite can contain writes after a leading `SELECT`, so fail closed before allowing the
    /// compatibility retry or Run all parallelization. A false positive merely leaves a read query
    /// serialized, while a false negative can resubmit a write.
    return PARALLELIZABLE_KEYWORDS.has(keyword) && keyword !== 'WITH' && !/\bparallel\s+with\b/i.test(s);
}


/// Split the textarea content into individual queries using the lexer.
/// Returns an array of { query, is_select } objects.
/// `is_select` is true for read-only statements, resolved by the same CTE-aware statement-kind walk
/// as the retry gate (`statementIsReadOnly`), so a write hidden behind a leading `WITH` (CTE) clause
/// - e.g. `WITH y AS (SELECT 1) INSERT INTO t SELECT * FROM y` - stays a barrier in `Run all` and is
/// never launched in parallel with the reads that follow it.
async function splitAllQueries(text) {
    const tokens = await tokenizeOrNull(text);
    if (tokens === null) {
        return [{ query: text, is_select: leadingKeywordIsReadOnly(text), start: 0, end: text.length, queryStart: 0 }];
    }

    const queries = [];
    let current_query_start = 0;
    let current_offset = 0;
    let statement_tokens = []; /// Significant tokens of the current query, for `statementIsReadOnly`.
    let has_significant = false;
    let first_significant_offset = -1;
    let last_significant_end = -1;

    for (const elem of tokens) {
        current_offset += elem.token.length;

        if (elem.token == ';') {
            if (has_significant) {
                const raw = text.substring(current_query_start, current_offset);
                const q = raw.trim();
                if (q && q !== ';') {
                    queries.push({
                        query: q,
                        is_select: statementIsReadOnly(statement_tokens),
                        start: first_significant_offset,
                        end: last_significant_end,
                        /// Exact character offset where the trimmed query text begins in `text`,
                        /// so a server-reported error position can be mapped to this statement even
                        /// when the same text appears more than once (e.g. `SELECT 1; SELECT 1`).
                        queryStart: current_query_start + (raw.length - raw.trimStart().length),
                    });
                }
            }
            current_query_start = current_offset;
            statement_tokens = [];
            has_significant = false;
            first_significant_offset = -1;
            last_significant_end = -1;
        } else if (elem.significant) {
            if (!has_significant) {
                first_significant_offset = current_offset - elem.token.length;
            }
            last_significant_end = current_offset;
            has_significant = true;
            statement_tokens.push(elem);
        }
    }

    /// The lexer stops at the first error (e.g. an unterminated string literal or comment), so the
    /// tokens may cover only a prefix of the text. The unlexed remainder belongs to the last query:
    /// it is sent to the server as is, which reports the error, instead of silently being dropped.
    if (current_offset < text.length) {
        if (!has_significant) {
            first_significant_offset = current_offset;
        }
        last_significant_end = text.length;
        has_significant = true;
    }

    /// Last query (no trailing semicolon)
    if (has_significant) {
        const raw = text.substring(current_query_start);
        const last = raw.trim();
        if (last && last !== ';') {
            queries.push({
                query: last,
                is_select: statementIsReadOnly(statement_tokens),
                start: first_significant_offset,
                end: last_significant_end,
                queryStart: current_query_start + (raw.length - raw.trimStart().length),
            });
        }
    }

    return queries;
}


/// Return an array of { start, end } character offsets for each non-empty query.
/// Includes surrounding whitespace/semicolons so spans cover the full text without gaps.
/// Used by updateQueryParams to detect multi-query mode and to highlight query regions.
function getQueryBoundaries(tokens, text) {
    const boundaries = [];
    let current_query_start = 0;
    let current_offset = 0;
    let has_significant = false;

    let first_significant_offset = -1;
    let last_significant_end = -1;

    for (const elem of tokens) {
        current_offset += elem.token.length;
        if (elem.token == ';') {
            if (has_significant) {
                boundaries.push({ start: first_significant_offset, end: last_significant_end });
            }
            current_query_start = current_offset;
            has_significant = false;
            first_significant_offset = -1;
            last_significant_end = -1;
        } else if (elem.significant) {
            if (!has_significant) {
                first_significant_offset = current_offset - elem.token.length;
            }
            last_significant_end = current_offset;
            has_significant = true;
        }
    }

    /// Last query (no trailing semicolon).
    if (has_significant) {
        boundaries.push({ start: first_significant_offset, end: last_significant_end });
    }

    return boundaries;
}


function escapeHTML(s) {
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}


/// Pretty-print the text of a JSON value into a DocumentFragment: two-space indentation, one member
/// or element per line, an empty object or array kept on its own line as `{}` / `[]`. Keys, strings,
/// numbers and the literals `true`, `false`, `null` are wrapped in spans (`.json-key`, `.json-string`,
/// `.json-number`, `.json-literal`) for the highlighting in the result element's stylesheet; the
/// punctuation and the indentation stay plain text between them. Everything is added as text nodes,
/// never as HTML, so a value cannot inject markup.
///
/// Only the layout changes, never the value: the text is walked by a small recursive-descent parser
/// that copies every scalar lexeme verbatim instead of going through `JSON.parse`, which would turn a
/// number into an IEEE-754 double (`9007199254740993` shown as `9007199254740992`, `1e309` as the
/// non-JSON `Infinity`), re-escape strings, drop a repeated key and move integer-like keys first.
/// Text that is not JSON throws a `SyntaxError`, like `JSON.parse` does.
function prettyPrintJSON(json)
{
    const fragment = document.createDocumentFragment();
    /// Plain text is accumulated and flushed as one node before each highlighted span, so the
    /// punctuation and indentation between two spans make a single text node rather than several.
    let pending = '';
    const flush = () =>
    {
        if (pending) { fragment.appendChild(document.createTextNode(pending)); pending = ''; }
    };
    const text = (str) => { pending += str; };
    const token = (cls, str) =>
    {
        flush();
        const span = document.createElement('span');
        span.className = cls;
        span.textContent = str;
        fragment.appendChild(span);
    };

    let pos = 0;
    const fail = () => { throw new SyntaxError(`Invalid JSON at position ${pos}`); };
    const skipSpace = () =>
    {
        while (pos < json.length && ' \t\n\r'.includes(json[pos])) { ++pos; }
    };
    const expect = (c) =>
    {
        skipSpace();
        if (json[pos] !== c) { fail(); }
        ++pos;
    };
    /// The grammar of the JSON scalars (RFC 8259), matched sticky at the current position.
    const STRING = /"(?:[^"\\\u0000-\u001F]|\\(?:["\\\/bfnrt]|u[0-9A-Fa-f]{4}))*"/y;
    const NUMBER = /-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?/y;
    const LITERAL = /true|false|null/y;
    const lexeme = (re) =>
    {
        skipSpace();
        re.lastIndex = pos;
        const match = re.exec(json);
        if (!match) { fail(); }
        pos = re.lastIndex;
        return match[0];
    };

    const render = (indent) =>
    {
        skipSpace();
        const c = json[pos];
        if (c === '{' || c === '[')
        {
            const close = c === '{' ? '}' : ']';
            ++pos;
            skipSpace();
            if (json[pos] === close) { ++pos; text(c + close); return; }
            const inner = indent + '  ';
            text(c + '\n' + inner);
            for (;;)
            {
                if (c === '{')
                {
                    token('json-key', lexeme(STRING));
                    expect(':');
                    text(': ');
                }
                render(inner);
                skipSpace();
                if (json[pos] !== ',') { break; }
                ++pos;
                text(',\n' + inner);
            }
            expect(close);
            text('\n' + indent + close);
        }
        else if (c === '"') { token('json-string', lexeme(STRING)); }
        else if (c === '-' || (c >= '0' && c <= '9')) { token('json-number', lexeme(NUMBER)); }
        else { token('json-literal', lexeme(LITERAL)); }
    };

    render('');
    skipSpace();
    if (pos !== json.length) { fail(); }
    flush();
    return fragment;
}


/// Numeric TokenType values, matching the order of the C++ enum in src/Parsers/Lexer.h.
/// Only the categories we actually classify are named; everything else is treated as
/// "default" (unstyled) and renders in the canonical text color via the diff blend.
const TT = {
    Whitespace: 0, Comment: 1, BareWord: 2, Number: 3, StringLiteral: 4, QuotedIdentifier: 5,
    OpeningRoundBracket: 6, ClosingRoundBracket: 7,
    OpeningSquareBracket: 8, ClosingSquareBracket: 9,
    OpeningCurlyBrace: 10, ClosingCurlyBrace: 11,
    Comma: 12, Semicolon: 13, Asterisk: 16, HereDoc: 17, DollarSign: 18,
    Plus: 19, Minus: 20, Slash: 21, Percent: 22, Arrow: 23,
    QuestionMark: 24, Colon: 25, Caret: 26, DoubleColon: 27,
    Equals: 28, NotEquals: 29, Less: 30, Greater: 31,
    LessOrEquals: 32, GreaterOrEquals: 33, Spaceship: 34,
    PipeMark: 35, Concatenation: 36, At: 37, DoubleAt: 38,
};


/// SQL keywords recognized for highlighting. The lexer reports them as BareWord, so we
/// disambiguate identifiers from keywords here. Comparisons are case-insensitive.
const SQL_KEYWORDS = new Set([
    'ADD', 'AFTER', 'ALL', 'ALTER', 'AND', 'ANTI', 'ANY', 'ARRAY', 'AS', 'ASC', 'ASCENDING',
    'ASOF', 'AST', 'ASYNC', 'ATTACH', 'BACKUP', 'BEGIN', 'BETWEEN', 'BOTH', 'BY',
    'CACHE', 'CASCADE', 'CASE', 'CAST', 'CHANGE', 'CHANGED', 'CHECK', 'CLEAR', 'CLUSTER',
    'CODEC', 'COLLATE', 'COLUMN', 'COLUMNS', 'COMMENT', 'COMMIT', 'CONSTRAINT', 'CREATE',
    'CROSS', 'CUBE', 'CURRENT',
    'DATABASE', 'DATABASES', 'DAY', 'DEDUPLICATE', 'DEFAULT', 'DELETE', 'DESC', 'DESCENDING',
    'DESCRIBE', 'DETACH', 'DICTIONARIES', 'DICTIONARY', 'DISK', 'DISTINCT', 'DISTRIBUTED',
    'DROP', 'ELSE', 'END', 'ENGINE', 'ESTIMATE', 'EXCEPT', 'EXCHANGE', 'EXISTS',
    'EXPLAIN', 'EXPRESSION', 'EXTENDED', 'EXTRACT',
    'FALSE', 'FETCH', 'FETCHES', 'FILE', 'FILESYSTEM', 'FINAL', 'FIRST', 'FLUSH', 'FOLLOWING',
    'FOR', 'FOREIGN', 'FORMAT', 'FREEZE', 'FROM', 'FULL', 'FUNCTION',
    'GLOBAL', 'GRANT', 'GROUP', 'GROUPS', 'HAVING', 'HIERARCHICAL', 'HOUR',
    'ID', 'IDENTIFIED', 'IF', 'ILIKE', 'IN', 'INDEX', 'INF', 'INHERIT', 'INJECTIVE',
    'INNER', 'INSERT', 'INTERSECT', 'INTERVAL', 'INTO', 'INVISIBLE', 'IS', 'IS_OBJECT_ID',
    'JOIN', 'KEY', 'KEYED', 'KILL',
    'LAST', 'LATERAL', 'LAYOUT', 'LEADING', 'LEFT', 'LIFETIME', 'LIKE', 'LIMIT', 'LIMITS',
    'LIVE', 'LOCAL', 'LOGS',
    'MATERIALIZE', 'MATERIALIZED', 'MAX', 'MERGES', 'MICROSECOND', 'MILLISECOND', 'MIN',
    'MINUTE', 'MODIFY', 'MONTH', 'MOVE', 'MUTATION',
    'NAN_SQL', 'NEXT', 'NO', 'NONE', 'NOT', 'NULL', 'NULLS',
    'OFFSET', 'ON', 'ONLY', 'OPTIMIZE', 'OPTION', 'OR', 'ORDER', 'OUTER', 'OUTFILE', 'OVER',
    'PARTITION', 'PASTE', 'PERMANENTLY', 'PLAN', 'POPULATE', 'PRECEDING', 'PRECISION',
    'PREWHERE', 'PRIMARY', 'PROFILE', 'PROJECTION', 'QUARTER', 'QUERY', 'QUOTA',
    'RANDOMIZED', 'RANGE', 'RECURSIVE', 'REFRESH', 'REGEXP', 'RELOAD', 'REMOTE', 'RENAME',
    'REPLACE', 'REPLICA', 'REPLICAS', 'RESET', 'RESTORE', 'RESTRICT', 'RESTRICTIVE',
    'RETURNS', 'REVOKE', 'RIGHT', 'ROLE', 'ROLLBACK', 'ROLLUP', 'ROW', 'ROWS',
    'SAMPLE', 'SECOND', 'SELECT', 'SEMI', 'SENDS', 'SET', 'SETS', 'SETTINGS', 'SHARD',
    'SHOW', 'SIGNED', 'SOURCE', 'SQL_SECURITY', 'START', 'STEP', 'STORAGE', 'STRICT',
    'SUBPARTITION', 'SUBSTRING', 'SUSPEND', 'SYNC', 'SYNTAX', 'SYSTEM',
    'TABLE', 'TABLES', 'TEMPORARY', 'TEST', 'THEN', 'TIES', 'TIMESTAMP', 'TO', 'TOP',
    'TOTALS', 'TRACKING', 'TRAILING', 'TRANSACTION', 'TRIGGER', 'TRIM', 'TRUE', 'TRUNCATE',
    'TYPE',
    'UNBOUNDED', 'UNFREEZE', 'UNION', 'UNIQUE', 'UNSIGNED', 'UPDATE', 'USE', 'USING',
    'UUID', 'VALUES', 'VARYING', 'VIEW', 'VIRTUAL', 'VISIBLE',
    'WEEK', 'WHEN', 'WHERE', 'WINDOW', 'WITH', 'WORK', 'WRITABLE',
    'XOR', 'YEAR', 'ZKPATH',
]);


/// Bracket token types, grouped by kind. Used for rainbow parentheses (coloring by
/// nesting depth) and matched-bracket highlighting.
const OPENING_BRACKETS = new Set([TT.OpeningRoundBracket, TT.OpeningSquareBracket, TT.OpeningCurlyBrace]);


const CLOSING_BRACKETS = new Set([TT.ClosingRoundBracket, TT.ClosingSquareBracket, TT.ClosingCurlyBrace]);


/// The words that make up the `EXPLAIN` kinds of `ParserExplainQuery`: `AST`, `SYNTAX`,
/// `QUERY TREE`, `PIPELINE`, `PLAN`, `ESTIMATE`, `TABLE OVERRIDE`, `CURRENT TRANSACTION`,
/// `ANALYZE`, `WHATIF`. Used by `tokensBeforeInlineInsertPayload` to walk an `EXPLAIN` prefix up to
/// the statement it wraps; an unlisted word only means the walk stops earlier, treating the query
/// as one that has no inline `INSERT` payload.
const EXPLAIN_KIND_WORDS = new Set([
    'ast', 'syntax', 'query', 'tree', 'pipeline', 'plan', 'estimate', 'table', 'override',
    'current', 'transaction', 'analyze', 'whatif']);
/// The keywords a query-level settings list may run into: the output clauses of
/// `ParserQueryWithOutput` (`FORMAT`, `INTO OUTFILE`) and the data of an `INSERT ... SETTINGS ...
/// VALUES ...`, or the `SELECT` source of `INSERT ... SETTINGS ...`. Used by `detectFramingSetting` to tell a real settings list that begins with a
/// shorthand entry from an identifier that merely looks like one (see `list_ends_properly`); the
/// set is deliberately small, because an unlisted keyword only makes the page keep its own framing.
const SETTINGS_LIST_FOLLOWERS = new Set(['format', 'into', 'values', 'select', 'with', 'from']);
/// The closing type that matches each opening type.
const BRACKET_PAIR = {
    [TT.OpeningRoundBracket]:  TT.ClosingRoundBracket,
    [TT.OpeningSquareBracket]: TT.ClosingSquareBracket,
    [TT.OpeningCurlyBrace]:    TT.ClosingCurlyBrace,
};


/// Number of distinct rainbow colors before the cycle repeats (see the --syntax-bracket-* vars).
const RAINBOW_BRACKET_COUNT = 7;


/// Compute, for every token, its rainbow-bracket depth (-1 for non-brackets and for
/// unmatched brackets) and the set of bracket tokens to embolden as the matched pair around
/// the cursor.
///
/// Depth is assigned with a type-aware stack, but only once a bracket has a real mate: the
/// matching opening and closing brackets both take the pair's nesting depth so they share a
/// color. A bracket without a counterpart — a lone `(`, a stray `)`, or a mismatched pair —
/// is left at depth -1 so it keeps the default color instead of a rainbow one, mirroring
/// `clickhouse-client`, which colors a bracket only after it finds its match.
///
/// Once the nesting is broken (a closer that does not match the innermost opener), the
/// outstanding openers are discarded so a later closer cannot reach over the break and
/// retroactively match an opener that was never properly closed — e.g. `SELECT ([)]` colors
/// nothing. A `;` is not treated as a statement boundary: like `clickhouse-client` (whose
/// rainbow loop skips `;` without clearing its bracket stack), brackets still match across it,
/// so `SELECT (; SELECT )` pairs the `(` with the later `)`.
///
/// The matched pair is the bracket adjacent to the cursor (preferring the one immediately
/// before the caret, as most editors do) together with its counterpart.
function computeBracketInfo(tokens, cursor, focused) {
    const depth = new Array(tokens.length).fill(-1);
    const matchOf = new Array(tokens.length).fill(-1);
    const starts = new Array(tokens.length).fill(0);

    const stack = [];
    let offset = 0;
    for (let i = 0; i < tokens.length; ++i) {
        starts[i] = offset;
        offset += tokens[i].token.length;
        const type = tokens[i].type;
        if (OPENING_BRACKETS.has(type)) {
            /// Depth stays -1 until a matching closing bracket is found below.
            stack.push(i);
        } else if (CLOSING_BRACKETS.has(type)) {
            const top = stack.length ? stack[stack.length - 1] : -1;
            if (top >= 0 && BRACKET_PAIR[tokens[top].type] === type) {
                stack.pop();
                matchOf[i] = top;
                matchOf[top] = i;
                /// The pair's nesting depth is the stack size after popping; the opening and
                /// closing brackets share it so they render with the same rainbow color.
                depth[top] = depth[i] = stack.length;
            } else if (top >= 0) {
                /// A closing bracket that does not match the innermost opener breaks the
                /// nesting (e.g. the `)` in `([)]`). Discard every outstanding opener so a
                /// later closer cannot reach over the mismatch and retroactively "match" an
                /// opener that was never properly closed. The mismatched closer itself keeps
                /// depth -1.
                stack.length = 0;
            }
            /// A closing bracket with no match keeps depth -1 (rendered with the default color).
        }
    }

    const bold = new Set();
    if (focused) {
        /// Prefer the bracket ending at the cursor (the char just before the caret), then
        /// fall back to the bracket starting at the cursor (the char just after).
        let found = -1;
        for (let i = 0; i < tokens.length; ++i) {
            const type = tokens[i].type;
            if (!OPENING_BRACKETS.has(type) && !CLOSING_BRACKETS.has(type)) continue;
            if (starts[i] + tokens[i].token.length === cursor) { found = i; break; }
        }
        if (found < 0) {
            for (let i = 0; i < tokens.length; ++i) {
                const type = tokens[i].type;
                if (!OPENING_BRACKETS.has(type) && !CLOSING_BRACKETS.has(type)) continue;
                if (starts[i] === cursor) { found = i; break; }
            }
        }
        if (found >= 0 && matchOf[found] >= 0) {
            bold.add(found);
            bold.add(matchOf[found]);
        }
    }

    return { depth, bold };
}


/// Map a single token to a CSS class. For BareWords we also peek at the next
/// non-whitespace, non-comment token to distinguish a function call (`foo(`) from a plain
/// identifier — the lexer alone cannot tell them apart. Skipping comments as well as
/// whitespace matches `highlightWithLexer` in `src/Client/ClientBaseHelpers.cpp`, so
/// `sum/*c*/(x)` is a function name here too.
function tokenClass(tokens, i) {
    const elem = tokens[i];
    switch (elem.type) {
        case TT.Comment: return 'q-com';
        case TT.Number: return 'q-num';
        case TT.StringLiteral:
        case TT.HereDoc: return 'q-str';
        case TT.QuotedIdentifier: return 'q-qid';
        case TT.BareWord: {
            if (SQL_KEYWORDS.has(elem.token.toUpperCase())) return 'q-kw';
            for (let j = i + 1; j < tokens.length; ++j) {
                if (tokens[j].type === TT.Whitespace || tokens[j].type === TT.Comment) continue;
                return tokens[j].type === TT.OpeningRoundBracket ? 'q-fn' : 'q-id';
            }
            return 'q-id';
        }
        case TT.Asterisk: case TT.Plus: case TT.Minus: case TT.Slash: case TT.Percent:
        case TT.Arrow: case TT.QuestionMark: case TT.Colon: case TT.DoubleColon: case TT.Caret:
        case TT.Equals: case TT.NotEquals:
        case TT.Less: case TT.Greater: case TT.LessOrEquals: case TT.GreaterOrEquals:
        case TT.Spaceship: case TT.PipeMark: case TT.Concatenation:
        case TT.At: case TT.DoubleAt: case TT.DollarSign:
            return 'q-op';
        default:
            return '';
    }
}


/// A token is a matchable identifier if it renders as a plain identifier (`q-id`) or a
/// quoted identifier (`q-qid`) — i.e. not a keyword, function name, number, etc.
function isMatchableIdentifier(tokens, i) {
    const cls = tokenClass(tokens, i);
    return cls === 'q-id' || cls === 'q-qid';
}


/// If the cursor is inside an identifier, return the set of token indices of every identifier
/// with the same text, so they can be underlined together (as `clickhouse-client` does).
function computeMatchingIdentifiers(tokens, cursor, focused) {
    const result = new Set();
    if (!focused) return result;

    let offset = 0;
    let target = -1;
    for (let i = 0; i < tokens.length; ++i) {
        const start = offset;
        offset += tokens[i].token.length;
        /// The caret must be strictly inside the token (`start <= cursor < end`), matching the
        /// CLI: sitting right after an identifier does not trigger the highlight.
        if (start <= cursor && cursor < offset && isMatchableIdentifier(tokens, i)) {
            target = i;
            break;
        }
    }
    if (target < 0) return result;

    const text = tokens[target].token;
    for (let i = 0; i < tokens.length; ++i) {
        if (tokens[i].token === text && isMatchableIdentifier(tokens, i)) result.add(i);
    }
    return result;
}


/// For a plain decimal number token, return the set of character indices to underline as
/// digit-group separators. Mirrors `clickhouse-client`: only the integer part of a regular
/// base-10 number (no exponent, hex/bin prefix, or `_` separators) is considered, and only
/// when it has at least 5 digits; then one digit is underlined at each group-of-three boundary
/// counting from the right (before the decimal point).
function digitGroupUnderlines(token) {
    const result = new Set();
    let is_regular = true;
    let finished = false; /// Passed the decimal point.
    let first = -1;
    let last = -1;

    for (let i = 0; i < token.length; ++i) {
        const c = token[i];
        if (c === '-') {
            /// Skip (the lexer emits `-` as a separate token, but be safe).
        } else if (c >= '0' && c <= '9') {
            if (!finished) {
                if (first < 0) first = i;
                last = i;
            }
        } else if (c === '.') {
            finished = true;
        } else {
            /// Exponent, hex/bin, or `_` separators: not a plain number, do not highlight.
            is_regular = false;
            break;
        }
    }

    if (is_regular && first >= 0 && last >= 0) {
        const length = 1 + last - first;
        if (length >= 5) {
            for (let off = length - 4; off >= 0; off -= 3) result.add(first + off);
        }
    }
    return result;
}


/// Render a number token's inner HTML, underlining the digit-group separators.
function renderNumberContent(token) {
    const underlines = digitGroupUnderlines(token);
    if (underlines.size === 0) return escapeHTML(token);

    let html = '';
    for (let i = 0; i < token.length; ++i) {
        const ch = escapeHTML(token[i]);
        html += underlines.has(i) ? '<span class="q-underline">' + ch + '</span>' : ch;
    }
    return html;
}


/// The theme was already applied by the script in the head, see `theme_explicit`.
let theme = document.documentElement.getAttribute('data-theme');


let last_query_for_download = '';


let last_params_for_download = {};


/// The query-construction URL parameters behind the downloadable result: the sort, the filters and
/// the page the user chose in the result view (snapshotted at run time and on restore, like the query
/// itself), so Download re-runs the query with the same shape and the file matches the visible table.
let last_shape_for_download = '';


/// The default database that produced the downloadable result (snapshotted at run time and on
/// restore), so Download stays tied to the displayed result even if the panel selection changes.
let last_database_for_download = '';


/// The server address and user that produced the downloadable result, snapshotted alongside the
/// query/params/database (at run time and on history restore) so Download reproduces the shown
/// result against the connection that produced it, not the current live connection: after running
/// on one server and then switching the connection — or navigating Back to an entry produced on
/// another server while the live connection stays elsewhere — Download would otherwise re-run the
/// query on the live server and could export different data than the result on screen. The
/// password is intentionally not snapshotted (it must never be stored in browser history); the
/// live password is used, so a mismatched connection surfaces as a visible authentication error
/// rather than silently exporting data from the wrong server.
let last_url_for_download = '';


let last_user_for_download = '';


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
    if (html.endsWith('\n')) html += ' ';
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
