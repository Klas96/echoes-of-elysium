#!/usr/bin/env bash
# Ask Klas96/fdroid to rebuild, sign, and deploy the F-Droid Pages site.
# That workflow downloads Echoes APKs from GitHub Releases. This script does
# not clone Klas96/fdroid and does not push APKs into git.
#
# Required:
#   FDROID_DISPATCH_TOKEN  fine-grained PAT with Contents: Read and write
#                          on Klas96/fdroid. This repo's GITHUB_TOKEN cannot
#                          send repository_dispatch to another repository.
# Optional client_payload fields (empty values are omitted):
#   FDROID_CLIENT_REPO, FDROID_CLIENT_TAG, FDROID_CLIENT_VERSION,
#   FDROID_CLIENT_VERSION_CODE, FDROID_CLIENT_APK, FDROID_CLIENT_SHA,
#   FDROID_CLIENT_RUN_URL, FDROID_CLIENT_REASON
set -euo pipefail

API_URL="https://api.github.com/repos/Klas96/fdroid/dispatches"

if [ -z "${FDROID_DISPATCH_TOKEN:-}" ]; then
  echo "::error::Secret FDROID_DISPATCH_TOKEN is not set. POST ${API_URL} needs a fine-grained PAT with Contents: Read and write on Klas96/fdroid. This repo's GITHUB_TOKEN cannot send repository_dispatch to another repository, and FDROID_DEPLOY_KEY is an SSH key so it cannot call the API."
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "::error::jq is required to build the repository_dispatch body"
  exit 1
fi

repo="${FDROID_CLIENT_REPO:-${GITHUB_REPOSITORY:-}}"
tag="${FDROID_CLIENT_TAG:-}"
version="${FDROID_CLIENT_VERSION:-}"
version_code="${FDROID_CLIENT_VERSION_CODE:-}"
apk="${FDROID_CLIENT_APK:-}"
sha="${FDROID_CLIENT_SHA:-${GITHUB_SHA:-}}"
reason="${FDROID_CLIENT_REASON:-release}"
if [ -n "${FDROID_CLIENT_RUN_URL:-}" ]; then
  run_url="$FDROID_CLIENT_RUN_URL"
elif [ -n "${GITHUB_SERVER_URL:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ] && [ -n "${GITHUB_RUN_ID:-}" ]; then
  run_url="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
else
  run_url=""
fi

payload=$(jq -n \
  --arg repo "$repo" \
  --arg tag "$tag" \
  --arg version "$version" \
  --arg version_code "$version_code" \
  --arg apk "$apk" \
  --arg sha "$sha" \
  --arg run_url "$run_url" \
  --arg reason "$reason" \
  '{
    event_type: "publish-fdroid",
    client_payload: (
      {
        repo: $repo,
        tag: $tag,
        version: $version,
        version_code: $version_code,
        apk: $apk,
        sha: $sha,
        run_url: $run_url,
        reason: $reason
      } | with_entries(select(.value != ""))
    )
  }')

body_file=$(mktemp)
header_file=$(mktemp)
response_file=$(mktemp)
cleanup() {
  rm -f "$body_file" "$header_file" "$response_file"
}
trap cleanup EXIT

umask 077
printf 'Authorization: Bearer %s\n' "$FDROID_DISPATCH_TOKEN" > "$header_file"
printf '%s' "$payload" > "$body_file"

set +e
status=$(curl -sS \
  -o "$response_file" \
  -w "%{http_code}" \
  -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  -H @"$header_file" \
  "$API_URL" \
  --data-binary @"$body_file")
curl_rc=$?
set -e

if [ "$curl_rc" -ne 0 ]; then
  echo "::error::POST ${API_URL} failed before GitHub returned a status (curl exit ${curl_rc})."
  exit 1
fi

if ! [[ "$status" =~ ^[0-9]{3}$ ]] || [ "$status" -lt 200 ] || [ "$status" -ge 300 ]; then
  echo "::error::POST ${API_URL} returned HTTP ${status}. A 401, 403, or 404 means FDROID_DISPATCH_TOKEN cannot send repository_dispatch. It needs Contents: Read and write on Klas96/fdroid. This repo's GITHUB_TOKEN cannot dispatch into another repository."
  if [ -s "$response_file" ]; then
    echo "GitHub response:" >&2
    cat "$response_file" >&2
  fi
  exit 1
fi

echo "Triggered publish-fdroid on Klas96/fdroid (HTTP ${status}) reason=${reason} tag=${tag:-n/a} version=${version:-n/a} versionCode=${version_code:-n/a} apk=${apk:-n/a}"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### F-Droid"
    echo "Accepted \`publish-fdroid\` for Klas96/fdroid (HTTP ${status})."
    echo
    echo "- reason: \`${reason}\`"
    if [ -n "$tag" ]; then echo "- tag: \`${tag}\`"; fi
    if [ -n "$version" ]; then echo "- version: ${version} (${version_code})"; fi
    if [ -n "$apk" ]; then echo "- release asset: \`${apk}\`"; fi
    echo "- deploy: https://github.com/Klas96/fdroid/actions/workflows/deploy-pages.yml"
    echo
    echo "Deploy F-Droid Pages downloads the newest Echoes APKs from GitHub Releases, rebuilds and signs the index, and publishes https://klas96.github.io/fdroid/repo. This step only confirms GitHub accepted the dispatch."
  } >> "$GITHUB_STEP_SUMMARY"
fi
