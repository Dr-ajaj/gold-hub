#!/usr/bin/env bash
# Publishes the hub to the public site repo under $SITE_PATH (only that folder
# is touched). Mode "full": page + latest.json + Android/Windows files + PWA.
# Mode "mac": adds the macOS zip and its latest.json entry.
# Needs: SITE_TOKEN, SITE_PATH, NAME, VERSION, BUILD; artifacts under art/.
set -euo pipefail
mode="$1"
if [ -z "${SITE_TOKEN:-}" ]; then
  if [ -n "${GITHUB_ACTIONS:-}" ]; then
    echo "::warning::No SITE_TOKEN secret: the build is kept as artifacts; publish it from a Claude session."; exit 0
  fi
  g() { git "$@"; }   # run by hand: the machine's own git login
else
auth="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$SITE_TOKEN" | base64 -w0 2>/dev/null || printf 'x-access-token:%s' "$SITE_TOKEN" | base64)"
g() { git -c http.https://github.com/.extraheader="$auth" "$@"; }
fi
site="${RUNNER_TEMP:=/tmp}/site"; rm -rf "$site"
export RUNNER_TEMP
g clone --depth 1 -b main https://github.com/Dr-ajaj/dr-ajaj.github.io.git "$site"
d="$site/$SITE_PATH"
base="https://dr-ajaj.github.io/$SITE_PATH"
size() { wc -c < "$1" | tr -d ' '; }

if [ "$mode" = full ]; then
  old_mac="$(ls "$d"/dl/*-mac.zip 2>/dev/null | head -1 || true)"
  [ -n "$old_mac" ] && cp "$old_mac" "$RUNNER_TEMP/"
  old_json="$d/latest.json"; [ -f "$old_json" ] && cp "$old_json" "$RUNNER_TEMP/old.json" || true
  rm -rf "$d"; mkdir -p "$d/dl" "$d/app"
  cp distribution/site/index.html distribution/site/icon.png "$d/"
  cp -R art/web/. "$d/app/"
  cp art/android/*.apk art/windows/*-setup.exe art/windows/*-windows.zip "$d/dl/"
  [ -n "$old_mac" ] && cp "$RUNNER_TEMP/$(basename "$old_mac")" "$d/dl/"
  apk="$NAME-$VERSION.apk"; exe="$NAME-$VERSION-setup.exe"; zip="$NAME-$VERSION-windows.zip"
  python3 - "$d" "$base" "$VERSION" "$BUILD" "$apk" "$exe" "$zip" "${old_mac:+$(basename "$old_mac")}" <<'PY'
import hashlib, json, os, sys, datetime
d, base, ver, build, apk, exe, zip_, mac = (sys.argv[1:] + [""])[:8]
b = int(build)
def ent(url, f, **k):
    path = os.path.join(d, "dl", f)
    digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
    return dict(version=ver, build=b, url=url, size=os.path.getsize(path), sha256=digest, **k)
p = {
  "android": ent(f"{base}/dl/{apk}", apk),
  "windows": ent(f"{base}/dl/{exe}", exe, installer_url=f"{base}/dl/{exe}", zip_url=f"{base}/dl/{zip_}"),
  "web": dict(version=ver, build=b, url=f"{base}/app/"),
}
try:
    old = json.load(open(os.path.join(os.environ["RUNNER_TEMP"], "old.json")))
    if mac and "macos" in old.get("platforms", {}):
        p["macos"] = old["platforms"]["macos"]
except Exception:
    pass
j = dict(name_ar="قاعدة البيانات", version=ver, build=b, required=False,
         date=datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"), page_url=f"{base}/", platforms=p)
json.dump(j, open(os.path.join(d, "latest.json"), "w"), ensure_ascii=False, indent=2)
PY
else
  rm -f "$d"/dl/*-mac.zip
  f="$NAME-$VERSION-mac.zip"
  cp "art/macos/$f" "$d/dl/"
  python3 - "$d" "$base" "$VERSION" "$BUILD" "$f" <<'PY'
import json, os, sys
d, base, ver, build, f = sys.argv[1:6]
p = os.path.join(d, "latest.json"); j = json.load(open(p))
j.setdefault("platforms", {})["macos"] = dict(version=ver, build=int(build), url=f"{base}/dl/{f}", size=os.path.getsize(os.path.join(d, "dl", f)))
json.dump(j, open(p, "w"), ensure_ascii=False, indent=2)
PY
fi

cd "$site"
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A "$SITE_PATH"
git commit -qm "Hub $VERSION ($BUILD) $mode" || { echo "nothing to publish"; exit 0; }
for i in 1 2 3 4; do
  if g push origin HEAD:main; then exit 0; fi
  sleep $((i * 5)); g pull --rebase -q origin main
done
exit 1
