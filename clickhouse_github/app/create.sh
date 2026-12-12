#!/usr/bin/env bash
# Creates the GitHub App from manifest.json with GitHub's manifest flow, in two steps.
#
#   clickhouse_github/app/create.sh form <worker-url> [org]
#       writes create-app.html: open it in a browser logged in as an owner of the organization
#       and press the button. GitHub shows the App's settings for review; "Create" redirects to
#       the redirect_url with ?code=... in the address bar.
#   clickhouse_github/app/create.sh convert <code>
#       exchanges the code (valid for one hour) for the App's id, private key and webhook secret.
#       The key goes to ~/.config/clickhouse_github/app.pem (mode 600); the lines to add to
#       config.env and the wrangler command for the secret are printed.
#
# The manual alternative (Settings -> Developer settings -> GitHub Apps -> New) is in ../README.md.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"

case "${1:-}" in
form)
    url="${2:?worker URL, e.g. https://clickhouse-github-webhooks.<account>.workers.dev/}"
    org="${3:-ClickHouse}"
    manifest="$(python3 -c '
import json, sys
m = json.load(open(sys.argv[1]))
m["hook_attributes"]["url"] = sys.argv[2]
print(json.dumps(m))' "$here/manifest.json" "$url")"
    escaped="$(printf '%s' "$manifest" | python3 -c 'import html, sys; print(html.escape(sys.stdin.read(), quote=True))')"
    cat > create-app.html <<HTML
<!doctype html>
<form action="https://github.com/organizations/$org/settings/apps/new?state=clickhouse-github" method="post">
  <p>Creates the GitHub App described in clickhouse_github/app/manifest.json in the $org organization,
     sending webhooks to $url.</p>
  <input type="hidden" name="manifest" value="$escaped">
  <input type="submit" value="Create the GitHub App">
</form>
HTML
    echo "wrote $(pwd)/create-app.html"
    ;;
convert)
    code="${2:?the code from the redirect URL}"
    out="$HOME/.config/clickhouse_github"
    mkdir -p "$out"; chmod 700 "$out"
    r="$(curl -fsS -X POST -H "Accept: application/vnd.github+json" "https://api.github.com/app-manifests/$code/conversions")"
    umask 077
    printf '%s' "$r" | python3 -c '
import json, sys
r = json.load(sys.stdin)
open(sys.argv[1], "w").write(r["pem"])
print(f"""App created: {r["html_url"]} (id {r["id"]}, slug {r["slug"]})

Add to config.env:
    CLICKHOUSE_GITHUB_APP_ID={r["id"]}
    CLICKHOUSE_GITHUB_APP_KEY={sys.argv[1]}

Give the Worker the webhook secret (paste it when wrangler asks):
    cd clickhouse_github/worker && npx wrangler secret put WEBHOOK_SECRET
    {r["webhook_secret"]}

Then install the App on the organization: {r["html_url"]}/installations/new""")' "$out/app.pem"
    ;;
*)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
