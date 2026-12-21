-- Hosts of observability vendors, and their trend over a year (1e9 / rank).
-- This is trend analysis, not a comparison: read each row against its own past (`times_year_ago`), not against other rows.
-- `backend` receives data from servers and agents. `browser` is called from the browsers of everybody who visits
-- the customers' websites, so it is far more popular for the same number of customers. `mixed` gets both kinds.
-- A day when a host is outside the top million counts as zero. A vendor can move its clients to a new host:
-- Better Stack went from in.logtail.com to in.logs.betterstack.com to betterstackdata.com, so read these rows together.
WITH
    (SELECT max(date) FROM cisco_umbrella WHERE domain = 'google.com') AS last_date,
    hosts AS
    (
        SELECT * FROM values('product String, kind String, domain String',
            ('Datadog', 'browser', 'browser-intake-datadoghq.com'),
            ('Datadog', 'browser', 'www.datadoghq-browser-agent.com'),
            ('Datadog', 'backend', 'agent.datadoghq.com'),
            ('Datadog', 'backend', 'trace.agent.datadoghq.com'),
            ('Datadog', 'backend', 'api.datadoghq.com'),
            ('Datadog', 'app', 'app.datadoghq.com'),
            ('Better Stack', 'backend', 'betterstackdata.com'),
            ('Better Stack', 'backend', 'in.logs.betterstack.com'),
            ('Better Stack', 'backend', 'in.logtail.com'),
            ('Better Stack', 'app', 'uptime.betterstack.com'),
            ('Honeycomb', 'backend', 'api.honeycomb.io'),
            ('Honeycomb', 'backend', 'api.eu1.honeycomb.io'),
            ('SigNoz', 'backend', 'signoz.cloud'),
            ('SigNoz', 'website', 'signoz.io'),
            ('HyperDX (ClickStack)', 'backend', 'in-otel.hyperdx.io'),
            ('Dash0', 'backend', 'aws.dash0.com'),
            ('Dash0', 'backend', 'gcp.dash0.com'),
            ('Axiom', 'backend', 'api.axiom.co'),
            ('Axiom', 'backend', 'edge.axiom.co'),
            ('Observe', 'backend', 'collect.observeinc.com'),
            ('Chronosphere', 'backend', 'chronosphere.io'),
            ('Coralogix', 'backend', 'coralogix.com'),
            ('Coralogix', 'backend', 'coralogix.us'),
            ('Grafana', 'mixed', 'grafana.net'),
            ('Grafana', 'telemetry', 'stats.grafana.org'),
            ('New Relic', 'browser', 'bam.nr-data.net'),
            ('New Relic', 'browser', 'js-agent.newrelic.com'),
            ('New Relic', 'backend', 'log-api.newrelic.com'),
            ('New Relic', 'backend', 'otlp.nr-data.net'),
            ('Dynatrace', 'browser', 'bf.dynatrace.com'),
            ('Dynatrace', 'mixed', 'live.dynatrace.com'),
            ('Splunk', 'mixed', 'splunkcloud.com'),
            ('Splunk', 'mixed', 'signalfx.com'),
            ('Sentry', 'mixed', 'ingest.sentry.io'),
            ('Sentry', 'mixed', 'ingest.us.sentry.io'),
            ('Sentry', 'browser', 'browser.sentry-cdn.com'),
            ('AppDynamics', 'browser', 'eum-appdynamics.com'),
            ('Instana', 'browser', 'eum.instana.io'),
            ('Bugsnag', 'mixed', 'notify.bugsnag.com'),
            ('Rollbar', 'mixed', 'api.rollbar.com'),
            ('Raygun', 'mixed', 'api.raygun.io'),
            ('Sumo Logic', 'backend', 'collection.us2.sumologic.com'),
            ('Sumo Logic', 'backend', 'collection.sumologic.com'),
            ('Loggly', 'mixed', 'logs-01.loggly.com'),
            ('Papertrail', 'backend', 'papertrailapp.com'),
            ('Mezmo (LogDNA)', 'backend', 'logs.mezmo.com'),
            ('Mezmo (LogDNA)', 'backend', 'logs.logdna.com'),
            ('Logz.io', 'backend', 'listener.logz.io'),
            ('Cribl', 'backend', 'cribl.cloud'),
            ('Last9', 'backend', 'last9.io'),
            ('Middleware', 'backend', 'middleware.io'),
            ('Highlight', 'mixed', 'highlight.io'),
            ('AppSignal', 'mixed', 'appsignal-endpoint.net'),
            ('LogicMonitor', 'backend', 'logicmonitor.com'),
            ('Netdata', 'backend', 'netdata.cloud'),
            ('Site24x7', 'backend', 'plus.site24x7.com'),
            ('Azure Monitor', 'mixed', 'in.applicationinsights.azure.com'),
            ('Azure Monitor', 'backend', 'ods.opinsights.azure.com'),
            ('Amazon CloudWatch', 'backend', 'monitoring.us-east-1.amazonaws.com'),
            ('Amazon CloudWatch', 'backend', 'logs.us-east-1.amazonaws.com'),
            ('Google Cloud Observability', 'backend', 'logging.googleapis.com'),
            ('Google Cloud Observability', 'backend', 'monitoring.googleapis.com'))
    )
SELECT product, kind, domain,
       round(sumIf(1e9 / rank, date > last_date - 30) / 30) AS usage,
       round(sumIf(1e9 / rank, date > last_date - 395 AND date <= last_date - 365) / 30) AS usage_year_ago,
       if(usage_year_ago > 0, round(usage / usage_year_ago, 2), NULL) AS times_year_ago,
       min(rank) AS best_rank,
       count() AS days_in_list,
       min(date) AS first_seen,
       max(date) AS last_seen
FROM cisco_umbrella
INNER JOIN hosts USING (domain)
WHERE domain IN (SELECT domain FROM hosts) AND rank > 0
GROUP BY product, kind, domain
ORDER BY product, kind, domain;
