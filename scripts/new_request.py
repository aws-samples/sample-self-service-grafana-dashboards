#!/usr/bin/env python3
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

"""
Render a dashboard-set request file from intake parameters.

This is the bridge between a ticketing-system catalog item (or a ticket) and the
repository. The CI/CD pipeline calls it, commits the resulting file to a branch and
opens a pull request; merging that PR is what triggers the deployment.

WHY GENERATE A FILE RATHER THAN APPLY DIRECTLY
----------------------------------------------
Automation appending a FILE is a safe operation. Automation editing shared
Terraform is not: at hundreds of requests a year, a pipeline mutating a common
`teams` map would eventually corrupt someone else's entry or lose a change to a
merge conflict.

Because each request is its own file and its own Terraform state, the pipeline can
never affect an existing dashboard set. And because the change arrives as a pull
request, the plan is reviewable before anything reaches Grafana.

VALIDATION HAPPENS HERE, NOT IN TERRAFORM
-----------------------------------------
A bad request should fail at intake with a message the requester can act on, not
at apply time with a Terraform type error. The checks below mirror the module's
preconditions so the two cannot disagree.

Usage:
  python3 scripts/new_request.py \
      --placement team \
      --team-name team1 --app-name payments \
      --services ec2,rds,alb \
      --account-ids 111122223333,444455556666 \
      --region us-east-2 \
      --application-tag-values payments \
      --owner-team-id 14 \
      --ticket TICKET-12345

  # Prints the state key the pipeline should init with:
  python3 scripts/new_request.py ... --print-state-key
"""

import argparse
import os
import re
import sys

VALID_SERVICES = ["ec2", "rds", "lambda", "alb", "nlb"]
VALID_PLACEMENTS = ["team", "platform", "shared"]
SUBDIR = {"team": "teams", "platform": "platform", "shared": "shared"}
STATE_SUBDIR = {"team": "teams", "platform": "platform-sets", "shared": "shared-sets"}

SLUG = re.compile(r"^[a-z0-9-]+$")


def _relpath(placement, a, set_key):
    """Request path relative to requests/."""
    if placement == "team":
        return f"teams/{a.team_name}/{a.app_name}.tfvars"
    return f"{SUBDIR[placement]}/{set_key}.tfvars"


def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(1)


def csv(value):
    return [v.strip() for v in (value or "").split(",") if v.strip()]


def build(a):
    placement = a.placement
    if placement not in VALID_PLACEMENTS:
        fail(f"placement must be one of {VALID_PLACEMENTS}")

    for name, value in (("team-name", a.team_name), ("app-name", a.app_name)):
        if not SLUG.match(value or ""):
            fail(f"{name} must be lowercase alphanumeric with hyphens, got {value!r}")

    services = csv(a.services)
    if not services:
        fail("at least one service is required")
    unknown = [s for s in services if s not in VALID_SERVICES]
    if unknown:
        fail(f"unknown service(s) {unknown}. Valid: {VALID_SERVICES}")

    accounts = csv(a.account_ids)
    for acct in accounts:
        if not re.match(r"^\d{12}$", acct):
            fail(f"account id must be 12 digits, got {acct!r}")

    tag_values = csv(a.application_tag_values)
    # SECURITY: tag values are interpolated into PromQL label matchers by
    # modules/resource-scope (which escapes backslash and double-quote
    # characters before doing so — this check is the same bound
    # mirrored at intake, not a substitute for that escaping). AWS's own tag
    # value limit is 256 characters; control characters have no legitimate
    # use in a tag value.
    for tv in tag_values:
        if len(tv) > 256:
            fail(f"--application-tag-values entry {tv!r} is {len(tv)} characters; "
                 f"AWS tag values are capped at 256 characters.")
        if re.search(r"[\x00-\x1f]", tv):
            fail(f"--application-tag-values entry {tv!r} contains a control "
                 f"character, which is never valid in a real tag value.")

    set_key = a.set_key or f"{a.team_name}-{a.app_name}"
    if not SLUG.match(set_key):
        fail(f"set_key must be lowercase alphanumeric with hyphens, got {set_key!r}")

    scope_mode = a.scope_mode

    # -----------------------------------------------------------------------
    # CONTRACT ENFORCEMENT — mirrors docs/MODULE_CONTRACT.md and the module's
    # preconditions. Deliberately duplicated: catching a bad request here gives an
    # actionable message at intake, and the module catches anything hand-written or
    # injected by a pipeline. The two must agree, which is what the contract tests
    # verify.
    #
    # Governing rule: no input is silently ignored. Every field either takes effect
    # for this placement or is rejected. All three defects this contract was written
    # to close were silently-ignored inputs.
    # -----------------------------------------------------------------------

    if placement in ("platform", "shared") and not a.folder_name:
        fail(f"--folder-name is required for placement={placement} "
             f"(the folder title, e.g. 'Estate Health')")

    # --- Table 1: placement x scope_mode x tag values ---
    if placement == "team":
        if scope_mode != "tag_filtered":
            fail("a team request must use --scope-mode tag_filtered. An unscoped "
                 "team dashboard shows every resource in the region, not the team's "
                 "application. For an estate-wide view use --placement platform.")
        if len(tag_values) != 1:
            fail(f"a team request needs exactly ONE --application-tag-values entry, "
                 f"got {len(tag_values)}. For a view spanning several applications "
                 f"use --placement shared.")

    if placement == "shared":
        if scope_mode != "tag_filtered":
            fail("a shared request must use --scope-mode tag_filtered. A shared "
                 "folder is a cross-application view, not an estate view — for the "
                 "latter use --placement platform.")
        if not tag_values:
            fail("a shared request needs --application-tag-values listing the member "
                 "applications, otherwise every participating team would see the "
                 "whole region.")

    if placement == "platform":
        if scope_mode == "unscoped" and tag_values:
            fail("--scope-mode unscoped ignores --application-tag-values, so "
                 "supplying both is contradictory. Either drop the tag values, or "
                 "use --scope-mode tag_filtered to genuinely limit this platform "
                 "view to those applications.")
        if scope_mode == "tag_filtered" and not tag_values:
            fail("a platform request with --scope-mode tag_filtered needs "
                 "--application-tag-values, otherwise it is unscoped in all but "
                 "name. State --scope-mode unscoped explicitly instead.")

    # --- Table 2: access fields per placement ---
    if placement == "team":
        if a.owner_team_id <= 0:
            fail("a team request needs --owner-team-id (the Grafana team backed by "
                 "the requesting team's SSO group). Without it the folder is created "
                 "but nobody on the team can open it.")
        if a.viewer_team_ids or a.editor_team_ids:
            fail("a team request must not set --viewer-team-ids or "
                 "--editor-team-ids: the team folder is the isolation boundary. To "
                 "share this application's dashboards with another team, create a "
                 "--placement shared request instead.")
        if a.org_wide_read:
            fail("--org-wide-read applies only to --placement platform. On a team "
                 "folder it defeats isolation entirely.")
    else:
        if a.owner_team_id > 0:
            fail(f"--owner-team-id applies only to --placement team. For a "
                 f"{placement} set use --editor-team-ids and --viewer-team-ids.")

    if placement == "shared":
        if a.org_wide_read:
            fail("--org-wide-read applies only to --placement platform. A shared "
                 "dashboard carries several applications' data on one page, so "
                 "org-wide read would expose a cross-application view to every "
                 "team in the organisation.")
        if not (a.viewer_team_ids or a.editor_team_ids):
            fail("a shared request needs --viewer-team-ids or --editor-team-ids. "
                 "Shared dashboards are never org-readable, so with no team granted "
                 "access only Platform Admin and Platform Operations could open it.")

    # --- render ---
    def hcl_list(items):
        return "[" + ", ".join(f'"{i}"' for i in items) + "]"

    def hcl_nums(items):
        return "[" + ", ".join(str(i) for i in items) + "]"

    lines = [
        "# " + "=" * 75,
        f"# REQUEST: {a.team_name} / {a.app_name}   (placement = {placement})",
        "# " + "=" * 75,
        "# GENERATED by scripts/new_request.py — do not hand-edit the header.",
    ]
    if a.ticket:
        lines.append(f"# Source request: {a.ticket}")
    if a.requested_by:
        lines.append(f"# Requested by:   {a.requested_by}")
    lines += [
        "#",
        "# One file = one dashboard set = one Terraform state. Environment-wide values",
        f"# (Grafana URL, folder UIDs, data source UID, tag key, Platform Admin/Operations team IDs)",
        f"# come from ../shared.auto.tfvars and are never repeated here.",
        "#",
        f"#   cd dashboard-set",
        f"#   terraform init -reconfigure -backend-config=../backend.hcl \\",
        f"#     -backend-config=\"key=grafana/{STATE_SUBDIR[placement]}/{set_key}.tfstate\"",
        f"#   terraform apply -var-file=../shared.auto.tfvars \\",
        f"#                   -var-file=../requests/{_relpath(placement, a, set_key)}",
        "# " + "=" * 75,
        "",
        f'set_key   = "{set_key}"',
        f'placement = "{placement}"',
    ]
    if placement != "team":
        lines.append(f'folder_name = "{a.folder_name}"')
    lines += [
        "",
        f'team_name = "{a.team_name}"',
        f'app_name  = "{a.app_name}"',
        "",
        f"services    = {hcl_list(services)}",
        f"account_ids = {hcl_list(accounts)}",
        f'region      = "{a.region}"',
        "",
    ]

    if scope_mode == "unscoped":
        lines += [
            "# Unscoped: returns every resource in the region, including stopped and",
            "# recently terminated ones (ListMetrics retains dead resources for about two",
            "# weeks). Intended for estate-wide operational views only.",
            'scope_mode = "unscoped"',
        ]
    else:
        lines += [
            "# Rendered into every panel's PromQL selector as a tag matcher,",
            "# evaluated at query time. This scopes what the dashboards show; folder",
            "# permissions decide who can open them (see SECURITY.md).",
            f'scope_mode             = "{scope_mode}"',
            f"application_tag_values = {hcl_list(tag_values)}",
        ]
    lines.append("")

    if placement == "team":
        lines += [
            "# Grafana team backed by the requesting team's SSO distribution list.",
            f"owner_team_id = {a.owner_team_id}",
        ]
    if placement == "platform":
        lines.append(f"org_wide_read = {'true' if a.org_wide_read else 'false'}")
        if a.viewer_team_ids:
            lines.append(f"viewer_team_ids = {hcl_nums(a.viewer_team_ids)}")
    if placement == "shared":
        lines += [
            "# Shared dashboards are NEVER org-readable: they carry several applications'",
            "# data on one page, so access is an explicit list of participating teams.",
        ]
        if a.editor_team_ids:
            lines.append(f"editor_team_ids = {hcl_nums(a.editor_team_ids)}")
        if a.viewer_team_ids:
            lines.append(f"viewer_team_ids = {hcl_nums(a.viewer_team_ids)}")

    return set_key, placement, "\n".join(lines) + "\n"


def main():
    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--placement", default="team")
    p.add_argument("--set-key", default="")
    p.add_argument("--folder-name", default="")
    p.add_argument("--team-name", required=True)
    p.add_argument("--app-name", required=True)
    p.add_argument("--services", required=True, help="comma-separated")
    p.add_argument("--account-ids", default="", help="comma-separated 12-digit IDs")
    p.add_argument("--region", default="us-east-2")
    p.add_argument("--scope-mode", default="tag_filtered",
                   choices=["tag_filtered", "unscoped"])
    p.add_argument("--application-tag-values", default="", help="comma-separated")
    p.add_argument("--owner-team-id", type=int, default=0)
    p.add_argument("--editor-team-ids", default="",
                   type=lambda s: [int(x) for x in csv(s)])
    p.add_argument("--viewer-team-ids", default="",
                   type=lambda s: [int(x) for x in csv(s)])
    p.add_argument("--org-wide-read", action="store_true")
    p.add_argument("--ticket", default="")
    p.add_argument("--requested-by", default="")
    p.add_argument("--repo-root", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), ".."))
    p.add_argument("--print-state-key", action="store_true",
                   help="Print only the Terraform state key and exit.")
    p.add_argument("--print-path", action="store_true",
                   help="Print only the request file path and exit.")
    p.add_argument("--stdout", action="store_true", help="Print the file, do not write.")
    a = p.parse_args()

    if isinstance(a.editor_team_ids, str):
        a.editor_team_ids = []
    if isinstance(a.viewer_team_ids, str):
        a.viewer_team_ids = []

    set_key, placement, content = build(a)

    root = os.path.normpath(a.repo_root)

    # Team requests nest by team; platform and shared stay flat.
    # set_key is UNCHANGED either way ("team1-payments"), so the Terraform state key
    # and the resolver output filename are unaffected by the layout.
    if placement == "team":
        rel = f"requests/teams/{a.team_name}/{a.app_name}.tfvars"
    else:
        rel = f"requests/{SUBDIR[placement]}/{set_key}.tfvars"
    path = os.path.join(root, rel)
    state_key = f"grafana/{STATE_SUBDIR[placement]}/{set_key}.tfstate"

    if a.print_state_key:
        print(state_key)
        return
    if a.print_path:
        print(rel)
        return
    if a.stdout:
        print(content, end="")
        return

    requests_dir = os.path.join(root, "requests")
    if not os.path.isdir(requests_dir):
        fail(f"requests/ directory not found at repo root ({requests_dir}) — "
             f"run this from the repository, or pass --repo-root explicitly.")

    os.makedirs(os.path.dirname(path), exist_ok=True)
    existed = os.path.exists(path)
    with open(path, "w") as f:
        f.write(content)

    print(f"{'updated' if existed else 'created'} {rel}", file=sys.stderr)
    print(f"state key: {state_key}", file=sys.stderr)


if __name__ == "__main__":
    main()
