#!/usr/bin/env bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Does this Grafana instance honour subfolders?
# =============================================================================
# Answers the one question that decides `folder_nesting`, by actually creating a
# nested folder and reading back whether the parent stuck. It then deletes both.
#
# WHY THIS SCRIPT EXISTS
# ----------------------
# Subfolders are GA in Grafana 11. On Grafana 10.x they sit behind the
# `nestedFolders` feature toggle, and with the toggle OFF the API accepts
# parentUid and SILENTLY IGNORES IT. The folder is created at the root, no error is
# returned, and Terraform reports success.
#
# So a nested-mode apply against a non-nesting instance does not fail — it produces a
# flat pile of folders that merely look hierarchical in the config, and permission
# inheritance does not happen. Every team's grant would then have to be repeated per
# application, and nobody would know until someone audited access.
#
# Checking is a five-second API call. Guessing is a permissions incident.
#
# Usage:
#   export GRAFANA_HOST=<your-grafana-host>
#   export GRAFANA_TOKEN=<service account token with folder create/delete>
#   ./scripts/check_folder_nesting.sh
#
# Exit codes:  0 nesting works (use nested)   1 nesting ignored (use flat)   2 error
# =============================================================================
set -uo pipefail

HOST="${GRAFANA_HOST:-}"
TOKEN="${GRAFANA_TOKEN:-}"
HOST="${HOST#https://}"; HOST="${HOST#http://}"; HOST="${HOST%/}"

if [[ -z "$HOST" || -z "$TOKEN" ]]; then
  cat >&2 <<'EOF'
error: GRAFANA_HOST and GRAFANA_TOKEN must be set.

  export GRAFANA_HOST=<your-grafana-host>
  export GRAFANA_TOKEN=<service account token>

The token needs permission to create and delete folders. Nothing else is touched,
and both test folders are removed before the script exits.
EOF
  exit 2
fi

API="https://$HOST/api"
AUTH=(-H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json")
SUFFIX="$(date +%s)"
PARENT="nesting-check-parent-$SUFFIX"
CHILD="nesting-check-child-$SUFFIX"
parent_uid=""
child_uid=""

cleanup() {
  # Children first: deleting a parent with children can be refused.
  [[ -n "$child_uid" ]]  && curl -sS -X DELETE "${AUTH[@]}" "$API/folders/$child_uid"  >/dev/null 2>&1
  [[ -n "$parent_uid" ]] && curl -sS -X DELETE "${AUTH[@]}" "$API/folders/$parent_uid" >/dev/null 2>&1
}
trap cleanup EXIT

jqv() { python3 -c "import json,sys;d=json.load(sys.stdin);print(d.get(sys.argv[1]) or '')" "$1" 2>/dev/null; }

echo "instance: $HOST"

# --- version, for context ---------------------------------------------------
ver="$(curl -sS "${AUTH[@]}" "$API/health" | jqv version)"
echo "version:  ${ver:-unknown}"

# --- create a parent --------------------------------------------------------
parent_uid="$(curl -sS -X POST "${AUTH[@]}" -d "{\"title\":\"$PARENT\"}" "$API/folders" | jqv uid)"
if [[ -z "$parent_uid" ]]; then
  echo "error: could not create a test folder — check the token's permissions" >&2
  exit 2
fi

# --- create a child claiming that parent ------------------------------------
resp="$(curl -sS -X POST "${AUTH[@]}" \
  -d "{\"title\":\"$CHILD\",\"parentUid\":\"$parent_uid\"}" "$API/folders")"
child_uid="$(printf '%s' "$resp" | jqv uid)"
if [[ -z "$child_uid" ]]; then
  echo "error: could not create the child folder:" >&2
  printf '  %s\n' "$resp" >&2
  exit 2
fi

# --- read it BACK. This is the actual test. ---------------------------------
# With the toggle off, the POST above still succeeds and returns a folder; only the
# read-back reveals that parentUid was dropped.
actual_parent="$(curl -sS "${AUTH[@]}" "$API/folders/$child_uid" | jqv parentUid)"

echo
if [[ "$actual_parent" == "$parent_uid" ]]; then
  cat <<EOF
NESTING WORKS — parentUid was honoured.

  Set folder_nesting = "nested" everywhere:
    platform/platform.auto.tfvars
    shared.auto.tfvars

  You get Teams/<team>/<app>/ with each team's permission granted ONCE on
  Teams/<team>/ and inherited by every application subfolder.
EOF
  exit 0
else
  cat <<EOF
NESTING IGNORED — the folder was created but parentUid was dropped
  requested parent: $parent_uid
  actual parent:    ${actual_parent:-<none, root level>}

This instance is Grafana 10.x with the 'nestedFolders' feature toggle off. Note the
create call SUCCEEDED — which is why this has to be checked rather than assumed.

  Either:
    a) ask whoever operates Grafana to enable the nestedFolders toggle, then re-run
       this check. Preferred: it gives you per-team inherited permissions.
    b) set folder_nesting = "flat" everywhere. Folders become root-level with the
       path in the title ("Teams - team1 - payments"), and each application folder
       carries its own permission grant — so a team with four applications needs
       four grants instead of one.
EOF
  exit 1
fi
