#!/usr/bin/env bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Drift and exposure check for ONE dashboard set's (or the platform stack's)
# Terraform state — meant to be run on a schedule, not only when someone
# notices a problem.
# =============================================================================
# WHY THIS SCRIPT EXISTS
# -----------------------
# A successful `terraform apply` is not proof that Grafana's folder
# permissions actually landed (see docs/OPERATIONS_GUIDE.md, "Always verify
# folder permissions after an apply") — Amazon Managed Grafana's access
# control API can report success and then silently drop a grant. The
# dangerous direction fails OPEN: losing a grant on a CONTAINER folder
# (Teams/, Shared/) resets Grafana's own creation defaults, which nested
# folders inherit, silently handing every signed-in user read access to
# every team's dashboards underneath it.
#
# Both tools this script runs already exist (tools/reconcile_folder_permissions.py,
# tools/verify_dashboards.py). What is missing without this script is routine,
# scheduled execution — catching drift on a cadence instead of by report.
#
# WHAT THIS DOES NOT DO
# ----------------------
# This checks ONE Terraform working directory's state (whichever directory
# you run it from, same convention every other script in this repo uses —
# `cd` to the `platform/` or `dashboard-set/` directory you already
# `terraform init -reconfigure`'d against a specific state key first). It
# does not discover or loop over every dashboard set you have ever
# provisioned — this repo has no manifest of that; your own request
# inventory (every file under requests/) is the closest thing to one. Wire
# this into a loop over that inventory, or into one invocation per state key
# you care about, via whatever scheduler you already use (EventBridge
# Scheduler -> CodeBuild/Lambda, a cron job, a scheduled CI job — the choice
# is yours, same "bring your own trigger" principle as the rest of this
# repository's automation story).
#
# Usage:
#   cd dashboard-set   # (or platform/) — after terraform init -reconfigure
#                      # against the state key you want to check
#   export GRAFANA_HOST=<your-grafana-host>
#   export GRAFANA_TOKEN=<service account token>
#   ../scripts/scheduled_checks.sh
#
# Exit codes: 0 everything matches intent, 1 drift was found and could not be
# fully reconciled or the Viewer-visibility check failed. Either is meant to
# fire an alarm on whatever scheduler calls this, not to be silently retried.
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
status=0

if [[ -z "${GRAFANA_HOST:-}" || -z "${GRAFANA_TOKEN:-}" ]]; then
  echo "error: GRAFANA_HOST and GRAFANA_TOKEN must be set." >&2
  exit 1
fi

echo "-- reconciling folder permissions against this state --"
if ! python3 "$HERE/../tools/reconcile_folder_permissions.py"; then
  echo "error: folder permissions did not converge — see output above." >&2
  status=1
fi

echo
echo "-- verifying what a plain Viewer can actually reach --"
if ! python3 "$HERE/../tools/verify_dashboards.py"; then
  echo "error: verify_dashboards.py reported unexplained panels or a scope leak." >&2
  status=1
fi

exit "$status"
