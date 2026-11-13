#!/usr/bin/env bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Intake validation checks for scripts/new_request.py
# =============================================================================
# Mirrors modules/dashboard-set/tests/contract.tftest.hcl. The two layers must
# agree: intake gives an actionable message at request time, the module catches
# anything hand-written or pipeline-injected. If these two ever disagree, one of
# them is wrong.
#
# See docs/MODULE_CONTRACT.md for the table these cases enumerate.
#
# Run from the repository root:  ./scripts/test_new_request.sh
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GEN="$HERE/new_request.py"
fails=0

expect_fail() {
  local label="$1"; shift
  local out
  if out="$(python3 "$GEN" "$@" --stdout 2>&1 >/dev/null)"; then
    printf '  %-42s ACCEPTED (should have been rejected)\n' "$label"
    printf '%s\n' "$out" | sed 's/^/      wrote: /' | head -3
    fails=$((fails + 1))
  else
    printf '  %-42s rejected\n' "$label"
  fi
}

expect_ok() {
  local label="$1"; shift
  if python3 "$GEN" "$@" --stdout >/dev/null 2>&1; then
    printf '  %-42s accepted\n' "$label"
  else
    printf '  %-42s REJECTED (should have been accepted)\n' "$label"
    python3 "$GEN" "$@" --stdout 2>&1 >/dev/null | sed 's/^/      /' | head -3
    fails=$((fails + 1))
  fi
}

TEAM=(--placement team --team-name team1 --app-name payments --services ec2 --account-ids 111122223333)
PLAT=(--placement platform --team-name platform --app-name estate --services ec2 --folder-name "Estate Health")
SHAR=(--placement shared --team-name programme --app-name o2c --services alb --folder-name "Order to Cash")

echo "VALID — must be accepted:"
expect_ok "team, one application" \
  "${TEAM[@]}" --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14
expect_ok "platform, unscoped estate view" \
  "${PLAT[@]}" --scope-mode unscoped --org-wide-read
expect_ok "platform, tag-scoped to a group" \
  "${PLAT[@]}" --scope-mode tag_filtered --application-tag-values payments,checkout
expect_ok "platform, operator-only" \
  "${PLAT[@]}" --scope-mode unscoped --viewer-team-ids 3
expect_ok "platform, with an editor team" \
  "${PLAT[@]}" --scope-mode unscoped --editor-team-ids 7
expect_ok "shared, several applications" \
  "${SHAR[@]}" --scope-mode tag_filtered --application-tag-values payments,inventory --viewer-team-ids 14,15
expect_ok "shared, single application" \
  "${SHAR[@]}" --scope-mode tag_filtered --application-tag-values payments --viewer-team-ids 1,10
expect_ok "shared, editor only" \
  "${SHAR[@]}" --scope-mode tag_filtered --application-tag-values payments,inventory --editor-team-ids 10

echo
echo "Table 1 — placement x scope_mode x tag values:"
expect_fail "tag_live (removed)" \
  "${TEAM[@]}" --scope-mode tag_live --application-tag-values payments --owner-team-id 14
expect_fail "team + unscoped" \
  "${TEAM[@]}" --scope-mode unscoped --owner-team-id 14
expect_fail "team, no tag values" \
  "${TEAM[@]}" --scope-mode tag_filtered --owner-team-id 14
expect_fail "team, two applications" \
  "${TEAM[@]}" --scope-mode tag_filtered --application-tag-values payments,inventory --owner-team-id 14
expect_fail "shared + unscoped" \
  "${SHAR[@]}" --scope-mode unscoped --viewer-team-ids 14
expect_fail "shared, no tag values" \
  "${SHAR[@]}" --scope-mode tag_filtered --viewer-team-ids 14
expect_fail "platform, unscoped WITH tag values" \
  "${PLAT[@]}" --scope-mode unscoped --application-tag-values payments
expect_fail "platform, tag_filtered with no tag values" \
  "${PLAT[@]}" --scope-mode tag_filtered

echo
echo "Table 2 — access fields per placement:"
expect_fail "team, no owner_team_id" \
  "${TEAM[@]}" --scope-mode tag_filtered --application-tag-values payments
expect_fail "team + viewer_team_ids" \
  "${TEAM[@]}" --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14 --viewer-team-ids 99
expect_fail "team + editor_team_ids" \
  "${TEAM[@]}" --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14 --editor-team-ids 99
expect_fail "team + org_wide_read" \
  "${TEAM[@]}" --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14 --org-wide-read
expect_fail "shared + org_wide_read" \
  "${SHAR[@]}" --scope-mode tag_filtered --application-tag-values payments,inventory --viewer-team-ids 14 --org-wide-read
expect_fail "shared with no audience" \
  "${SHAR[@]}" --scope-mode tag_filtered --application-tag-values payments,inventory
expect_fail "platform + owner_team_id" \
  "${PLAT[@]}" --scope-mode unscoped --owner-team-id 14

echo
echo "Naming and inputs:"
expect_fail "platform, no folder name" \
  --placement platform --team-name platform --app-name estate --services ec2 --scope-mode unscoped
expect_fail "unknown service" \
  --placement team --team-name team1 --app-name payments --services ec2,mysql \
  --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14
expect_fail "malformed account id" \
  --placement team --team-name team1 --app-name payments --services ec2 --account-ids 12345 \
  --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14
expect_fail "uppercase team name" \
  --placement team --team-name Team1 --app-name payments --services ec2 \
  --scope-mode tag_filtered --application-tag-values payments --owner-team-id 14

echo
echo "Tag value content (injection sanity bound — the real fix is the PromQL"
echo "escaping in modules/resource-scope; this is the same bound mirrored here):"
expect_fail "tag value with a control character" \
  --placement team --team-name team1 --app-name payments --services ec2 \
  --scope-mode tag_filtered --application-tag-values "$(printf 'payments\nDROP')" --owner-team-id 14
expect_fail "tag value over 256 characters" \
  --placement team --team-name team1 --app-name payments --services ec2 \
  --scope-mode tag_filtered --application-tag-values "$(printf 'a%.0s' {1..257})" --owner-team-id 14
expect_ok "tag value containing a quote (must be ACCEPTED — escaped, not rejected)" \
  --placement team --team-name team1 --app-name payments --services ec2 \
  --scope-mode tag_filtered --application-tag-values "o'brien" --owner-team-id 14

echo
if [[ $fails -eq 0 ]]; then
  echo "all intake validation checks behaved as expected"
else
  echo "$fails check(s) behaved unexpectedly"
fi
exit $fails
