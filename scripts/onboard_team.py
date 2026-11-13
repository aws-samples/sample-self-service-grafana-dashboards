#!/usr/bin/env python3
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

"""
Onboard one team end to end: platform stack registration, then (optionally)
its first dashboard set. The scripted form of HOW_TO_USE.md Steps 2-4.

WHAT THIS CHAINS TOGETHER
--------------------------
  Stage A (platform)      Add the team to the platform stack: team_names,
                           team_grafana_team_ids, and — if the team's Grafana
                           folder (and often its Grafana team) already exists —
                           existing_team_folder_uids. Then terraform apply the
                           platform stack once, exactly like HOW_TO_USE.md Step 2.
  Stage B (dashboard-set)  Generate a request (new_request.py), then
                           terraform apply the dashboard-set stack — Step 3.
                           No resolve step: dashboards match the tag at query
                           time (PromQL on OTel-enriched metrics), so nothing
                           has to be resolved to resource IDs before apply.

WHY A TEAM CAN EITHER BE "CREATED" OR "ATTACHED"
-------------------------------------------------
Some teams' Grafana folders (and Grafana teams) already exist before this
module is ever applied — created by hand, or migrated from a prior tool. This
script supports both:

  New team, folder created by Terraform (the default):
    ./scripts/onboard_team.py --team-name team6 --team-id 20 \
        --app-name payments --services ec2,rds --account-ids 111122223333 \
        --application-tag-values payments

  Team whose folder ALREADY EXISTS in Grafana — attach, don't recreate:
    ./scripts/onboard_team.py --team-name team4 --team-id 7 \
        --existing-folder-uid bfwj0xfgs27swc \
        --app-name payments --services ec2 --account-ids 111122223333 \
        --application-tag-values payments

  Same, but you only know the folder's TITLE, not its UID (requires
  GRAFANA_HOST reachable and a token in GRAFANA_TOKEN or
  TF_VAR_grafana_api_token — see --existing-folder-title below):
    ./scripts/onboard_team.py --team-name team4 --team-id 7 \
        --existing-folder-title "team4" \
        --app-name payments --services ec2 --account-ids 111122223333 \
        --application-tag-values payments

  Onboard the team to the PLATFORM ONLY (no dashboards yet — this is exactly
  the team4 "learn how to do it manually" case, run one stage at a time):
    ./scripts/onboard_team.py --team-name team4 --team-id 7 \
        --existing-folder-uid bfwj0xfgs27swc --platform-only

  Team already onboarded to the platform — skip straight to its first
  dashboard set:
    ./scripts/onboard_team.py --team-name team4 --skip-platform \
        --app-name payments --services ec2 --account-ids 111122223333 \
        --application-tag-values payments

DRY RUN IS A REAL PREVIEW, NOT JUST --help
-------------------------------------------
--dry-run runs real `terraform plan` calls against the real Grafana instance
(so it needs a working GRAFANA_URL / TF_VAR_grafana_api_token), but never
writes to platform.auto.tfvars or requests/**.tfvars, and never runs
`terraform apply`. It does this by passing the would-be change as `-var`
overrides on the plan command instead of editing the tracked file, and by
writing a generated request to a throwaway temp file instead of
requests/teams/<team>/<app>.tfvars. Only a confirmed, non-dry-run run edits
those two tracked files, and only after terraform reports the apply
succeeded — so a dry run is genuinely a no-op on the repository.

For a brand-new team (no --existing-folder-uid), the real Teams/<team>/
folder UID is assigned by Grafana on apply and cannot be known in advance, so
a --dry-run of Stage B for a brand-new team previews the dashboard-set plan
against a placeholder folder UID — real, but not yet applied. This does not
affect an ATTACHED team (--existing-folder-uid), whose UID is already known.

WHAT THIS SCRIPT DOES NOT DO
-----------------------------
It does not decide access policy, add teams no one asked for, or touch
anything in modules/. It is purely an orchestrator over the same commands
HOW_TO_USE.md already documents as manual steps — every terraform command it
runs is echoed to the terminal so nothing here is a black box.
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
PLACEHOLDER_UID = "<uid-known-after-platform-apply>"
HANDOFF_PLACEHOLDER = "REPLACE_AFTER_PLATFORM_APPLY"


def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(1)


def note(msg):
    print(f"-- {msg}")


def confirm(prompt, assume_yes):
    if assume_yes:
        return True
    try:
        return input(f"{prompt} [y/N] ").strip().lower() in ("y", "yes")
    except EOFError:
        return False


def run(cmd, cwd, env=None, capture=False):
    """Run a command, echoing it first so nothing here is a black box."""
    printable = " ".join(cmd)
    print(f"$ {printable}", file=sys.stderr)
    full_env = {**os.environ, **(env or {})}
    # cmd is always a list built from fixed literals plus values already
    # regex-validated upstream (team/app names are lowercase-hyphenated
    # slugs before they ever reach this function) — never a shell string,
    # so there is no shell-injection surface regardless of their content.
    if capture:
        p = subprocess.run(cmd, cwd=cwd, env=full_env, text=True,  # nosec B603 - nosemgrep: python.lang.security.audit.dangerous-subprocess-use-audit
                            capture_output=True)
        if p.returncode != 0:
            print(p.stdout, file=sys.stderr)
            print(p.stderr, file=sys.stderr)
            fail(f"command failed ({p.returncode}): {printable}")
        return p.stdout
    p = subprocess.run(cmd, cwd=cwd, env=full_env)  # nosec B603 - nosemgrep: python.lang.security.audit.dangerous-subprocess-use-audit
    if p.returncode != 0:
        fail(f"command failed ({p.returncode}): {printable}")
    return ""


# ---------------------------------------------------------------------------
# Minimal HCL block editing — enough for the four team-related blocks in
# platform.auto.tfvars (two lists of quoted strings, two maps of bare-key to
# number/quoted-string). Deliberately narrow: anything it does not recognise
# is left untouched and reported as an error rather than guessed at.
# ---------------------------------------------------------------------------

def _find_block(text, name):
    m = re.search(rf'(?m)^{re.escape(name)}\s*=\s*([\[{{])', text)
    if not m:
        return None
    open_char = m.group(1)
    close_char = ']' if open_char == '[' else '}'
    start = m.end()
    depth = 1
    i = start
    while i < len(text) and depth > 0:
        if text[i] == open_char:
            depth += 1
        elif text[i] == close_char:
            depth -= 1
        i += 1
    if depth != 0:
        return None
    close_pos = i - 1
    return {
        "body_start": start,
        "body_end": close_pos,
        "open_char": open_char,
        "body": text[start:close_pos],
    }


def _parse_string_list(body):
    return re.findall(r'"([^"]*)"', body)


def _render_list_body(items):
    if not items:
        return ""
    return "\n" + "\n".join(f'  "{it}",' for it in items) + "\n"


def _parse_number_map(body):
    pairs = {}
    for k, v in re.findall(r'(?m)^\s*([A-Za-z0-9_-]+)\s*=\s*(\d+)', body):
        pairs[k] = int(v)
    return pairs


def _parse_string_map(body):
    pairs = {}
    for k, v in re.findall(r'(?m)^\s*([A-Za-z0-9_-]+)\s*=\s*"([^"]*)"', body):
        pairs[k] = v
    return pairs


def _render_number_map_body(pairs):
    if not pairs:
        return ""
    width = max(len(k) for k in pairs)
    lines = [f'  {k.ljust(width)} = {v}' for k, v in pairs.items()]
    return "\n" + "\n".join(lines) + "\n"


def _render_string_map_body(pairs):
    if not pairs:
        return ""
    width = max(len(k) for k in pairs)
    lines = [f'  {k.ljust(width)} = "{v}"' for k, v in pairs.items()]
    return "\n" + "\n".join(lines) + "\n"


def compute_platform_changes(text, team_name, team_id, existing_uid, manage_existing):
    """
    Read the current team_names / team_grafana_team_ids /
    existing_team_folder_uids / manage_permissions_for_existing_teams blocks
    from platform.auto.tfvars, and compute the MERGED values that should
    result from onboarding this one team. Returns:

      merged   dict of the four full values (for -var overrides / for writing
                back to the file)
      changes  human-readable list of what will change (empty = team already
                fully onboarded, nothing to do)

    Never mutates the file — the caller decides whether/when to write it.
    """
    blocks = {}
    for name in ("team_names", "team_grafana_team_ids",
                 "existing_team_folder_uids",
                 "manage_permissions_for_existing_teams"):
        b = _find_block(text, name)
        if b is None:
            fail(f"could not find a '{name} = [...]' or '{{...}}' block in "
                 f"platform.auto.tfvars. This script only edits the exact "
                 f"shape shipped in the deliverable — if this file has been "
                 f"hand-restructured, add the team manually instead.")
        blocks[name] = b

    team_names = _parse_string_list(blocks["team_names"]["body"])
    team_ids = _parse_number_map(blocks["team_grafana_team_ids"]["body"])
    existing_uids = _parse_string_map(blocks["existing_team_folder_uids"]["body"])
    managed_existing = _parse_string_list(blocks["manage_permissions_for_existing_teams"]["body"])

    changes = []

    if team_name not in team_names:
        team_names.append(team_name)
        changes.append(f"add {team_name!r} to team_names")

    if team_name in team_ids and team_ids[team_name] != team_id:
        fail(f"team_grafana_team_ids already has {team_name!r} = "
             f"{team_ids[team_name]}, which does not match --team-id {team_id}. "
             f"If the Grafana team ID genuinely changed, edit "
             f"platform.auto.tfvars by hand and re-run without --team-id "
             f"disagreeing with it — this script will not silently overwrite "
             f"a team ID.")
    if team_ids.get(team_name) != team_id:
        team_ids[team_name] = team_id
        changes.append(f"set team_grafana_team_ids[{team_name!r}] = {team_id}")

    if existing_uid:
        if existing_uids.get(team_name) != existing_uid:
            if team_name in existing_uids:
                changes.append(
                    f"change existing_team_folder_uids[{team_name!r}] from "
                    f"{existing_uids[team_name]!r} to {existing_uid!r}")
            else:
                changes.append(
                    f"add existing_team_folder_uids[{team_name!r}] = {existing_uid!r} "
                    f"(attach to the existing folder instead of creating one)")
            existing_uids[team_name] = existing_uid

    if manage_existing:
        if team_name not in existing_uids and not existing_uid:
            fail("--manage-existing-permissions only makes sense together with "
                 "--existing-folder-uid / --existing-folder-title (or a team "
                 "already listed in existing_team_folder_uids) — there is no "
                 "attached folder to manage permissions on otherwise.")
        if team_name not in managed_existing:
            managed_existing.append(team_name)
            changes.append(
                f"add {team_name!r} to manage_permissions_for_existing_teams "
                f"(this REPLACES that folder's permission list on every future "
                f"apply — see the warning in platform.auto.tfvars)")

    merged = {
        "team_names": team_names,
        "team_grafana_team_ids": team_ids,
        "existing_team_folder_uids": existing_uids,
        "manage_permissions_for_existing_teams": managed_existing,
    }
    return merged, changes, blocks


def write_platform_tfvars(path, text, blocks, merged):
    """Splice the merged values back into the four located blocks, applying
    edits from the last block to the first so earlier offsets stay valid."""
    renderers = {
        "team_names": _render_list_body,
        "team_grafana_team_ids": _render_number_map_body,
        "existing_team_folder_uids": _render_string_map_body,
        "manage_permissions_for_existing_teams": _render_list_body,
    }
    edits = []
    for name, block in blocks.items():
        new_body = renderers[name](merged[name])
        edits.append((block["body_start"], block["body_end"], new_body))
    edits.sort(key=lambda e: e[0], reverse=True)
    new_text = text
    for start, end, new_body in edits:
        new_text = new_text[:start] + new_body + new_text[end:]
    path.write_text(new_text)


def resolve_folder_uid_by_title(grafana_url, token, title):
    """
    Convenience lookup: resolve a folder's UID from its TITLE via Grafana's
    search API, so you do not have to open the folder in the browser and copy
    the UID out of the address bar. Requires the folder title to be unique —
    Grafana allows duplicate titles in different parents, and this refuses to
    guess between them.
    """
    import urllib.parse
    import urllib.request

    url = (f"{grafana_url.rstrip('/')}/api/search?type=dash-folder&query="
           f"{urllib.parse.quote(title)}")
    # Unlike the other urlopen call sites in this repo, this URL's scheme is
    # NOT a hardcoded literal — it comes directly from the operator-supplied
    # grafana_url. A misconfigured non-http(s) value (e.g. a stray file://)
    # should fail with a clear error here, not be silently handed to
    # urlopen, which is also the standard mitigation for a urlopen
    # "permitted schemes" finding. https only — the Bearer token in this
    # request must not transit in cleartext; http is permitted only for an
    # explicit local-testing opt-in.
    allow_http = (os.environ.get("GRAFANA_ALLOW_INSECURE_HTTP") == "1"
                  and grafana_url.startswith("http://localhost"))
    if not (url.startswith("https://") or allow_http):
        fail(f"grafana_url must start with https:// (got {grafana_url!r}); "
             "set GRAFANA_ALLOW_INSECURE_HTTP=1 only for http://localhost testing")
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:  # nosec B310 - scheme already checked above; this is the standard mitigation for this finding
            results = json.loads(resp.read())
    except Exception as exc:  # noqa: BLE001 - surfaced to the user verbatim
        fail(f"could not query {grafana_url} for a folder titled {title!r}: {exc}")

    exact = [r for r in results if r.get("title") == title]
    if len(exact) == 1:
        note(f"resolved folder title {title!r} -> uid {exact[0]['uid']}")
        return exact[0]["uid"]
    if not exact:
        fail(f"no Grafana folder titled {title!r} found via /api/search. "
             f"Check the title (case-sensitive), or pass --existing-folder-uid "
             f"directly instead.")
    fail(f"{len(exact)} folders titled {title!r} found — ambiguous. Pass "
         f"--existing-folder-uid directly instead.")


def read_grafana_url(platform_tfvars_text):
    m = re.search(r'(?m)^grafana_url\s*=\s*"([^"]+)"', platform_tfvars_text)
    return m.group(1) if m else ""


# ---------------------------------------------------------------------------
# Stage A — platform stack
# ---------------------------------------------------------------------------

def stage_platform(args, platform_dir, root_dir):
    tfvars_path = platform_dir / "platform.auto.tfvars"
    if not tfvars_path.exists():
        fail(f"not found: {tfvars_path}")
    text = tfvars_path.read_text()

    existing_uid = args.existing_folder_uid
    if not existing_uid and args.existing_folder_title:
        grafana_url = read_grafana_url(text)
        if not grafana_url or "<your-" in grafana_url:
            fail("platform.auto.tfvars grafana_url is still a placeholder — "
                 "cannot look up a folder title. Set grafana_url first, or "
                 "pass --existing-folder-uid directly.")
        token = os.environ.get("GRAFANA_TOKEN") or os.environ.get("TF_VAR_grafana_api_token")
        if not token:
            fail("--existing-folder-title needs GRAFANA_TOKEN (or "
                 "TF_VAR_grafana_api_token) set in the environment.")
        existing_uid = resolve_folder_uid_by_title(grafana_url, token, args.existing_folder_title)

    merged, changes, blocks = compute_platform_changes(
        text, args.team_name, args.team_id, existing_uid, args.manage_existing_permissions)

    var_overrides = [
        "-var", f"team_names={json.dumps(merged['team_names'])}",
        "-var", f"team_grafana_team_ids={json.dumps(merged['team_grafana_team_ids'])}",
        "-var", f"existing_team_folder_uids={json.dumps(merged['existing_team_folder_uids'])}",
        "-var", f"manage_permissions_for_existing_teams={json.dumps(merged['manage_permissions_for_existing_teams'])}",
    ]

    if not changes:
        note(f"{args.team_name!r} is already fully onboarded in platform.auto.tfvars — "
             f"nothing to change. Reading its folder UID from state.")
        run(["terraform", "init", "-input=false"], cwd=platform_dir)
        out = run(["terraform", "output", "-json", "team_root_folder_uids"],
                   cwd=platform_dir, capture=True)
        uids = json.loads(out or "{}")
        if args.team_name not in uids:
            fail(f"{args.team_name!r} has no entry in the team_root_folder_uids "
                 f"output yet — the platform stack may never have been applied "
                 f"with this team. Remove --skip-platform (if set) and re-run.")
        return uids[args.team_name]

    print("\nplatform.auto.tfvars changes for this run:")
    for c in changes:
        print(f"  - {c}")
    print()

    run(["terraform", "init", "-input=false"], cwd=platform_dir)
    run(["terraform", "plan", "-input=false"] + var_overrides, cwd=platform_dir)

    if args.dry_run:
        note("dry run — platform.auto.tfvars was NOT modified and nothing was applied. "
             "Re-run without --dry-run to apply.")
        if existing_uid:
            return existing_uid
        note(f"{args.team_name!r} has no existing folder, so its real UID is only "
             f"assigned on apply. Dashboard-set preview (if requested) will use "
             f"the placeholder {PLACEHOLDER_UID!r}.")
        return PLACEHOLDER_UID

    if not confirm("Apply the platform stack with these changes?", args.yes):
        fail("aborted by user before apply")

    run(["terraform", "apply", "-input=false", "-auto-approve"] + var_overrides,
        cwd=platform_dir)

    # Persist the change to the tracked file only now that apply succeeded.
    write_platform_tfvars(tfvars_path, text, blocks, merged)
    note(f"wrote changes to {tfvars_path.relative_to(REPO_ROOT)}")

    handoff = json.loads(run(["terraform", "output", "-json"], cwd=platform_dir, capture=True))
    refresh_shared_tfvars(root_dir, handoff)

    uids = handoff.get("team_root_folder_uids", {}).get("value", {})
    if args.team_name not in uids:
        fail(f"apply succeeded but {args.team_name!r} is missing from the "
             f"team_root_folder_uids output — this should not happen; inspect "
             f"`terraform output team_root_folder_uids` in {platform_dir}.")
    return uids[args.team_name]


def refresh_shared_tfvars(root_dir, handoff):
    """
    If shared.auto.tfvars still has the shipped REPLACE_AFTER_PLATFORM_APPLY
    placeholders, replace them with this apply's handoff values — the thing
    HOW_TO_USE.md Step 2 otherwise asks you to paste in by hand. Never
    overwrites a value that has already been customised away from the
    placeholder, so a second team's onboarding cannot clobber the first team's
    (identical, environment-wide) handoff values by accident.
    """
    path = root_dir / "shared.auto.tfvars"
    if not path.exists():
        return
    text = path.read_text()
    if HANDOFF_PLACEHOLDER not in text:
        return

    mapping = {
        "data_source_uid": handoff.get("data_source_uid", {}).get("value", ""),
        "teams_root_folder_uid": handoff.get("teams_root_folder_uid", {}).get("value", ""),
        "platform_folder_uid": handoff.get("platform_folder_uid", {}).get("value", ""),
        "shared_folder_uid": handoff.get("shared_folder_uid", {}).get("value", ""),
    }
    changed = False
    for key, value in mapping.items():
        pattern = re.compile(rf'(?m)^{key}\s*=\s*"{HANDOFF_PLACEHOLDER}"')
        new_text, n = pattern.subn(f'{key} = "{value}"', text)
        if n:
            text = new_text
            changed = True
    if changed:
        path.write_text(text)
        note(f"filled in the handoff placeholders in {path.relative_to(REPO_ROOT)}")


def fetch_existing_team_uid(args, platform_dir):
    run(["terraform", "init", "-input=false"], cwd=platform_dir)
    out = run(["terraform", "output", "-json", "team_root_folder_uids"],
               cwd=platform_dir, capture=True)
    uids = json.loads(out or "{}")
    if args.team_name not in uids:
        fail(f"--skip-platform was set but {args.team_name!r} has no "
             f"team_root_folder_uids entry in {platform_dir} state. Onboard "
             f"the team to the platform first (drop --skip-platform).")
    return uids[args.team_name]


# ---------------------------------------------------------------------------
# Stage B — dashboard set
# ---------------------------------------------------------------------------

def stage_dashboard_set(args, dashboard_dir, root_dir, team_uid):
    scripts_dir = REPO_ROOT / "scripts"
    set_key = args.set_key or f"{args.team_name}-{args.app_name}"

    new_request_cmd = [
        sys.executable, str(scripts_dir / "new_request.py"),
        "--placement", "team",
        "--team-name", args.team_name, "--app-name", args.app_name,
        "--services", args.services,
        "--account-ids", args.account_ids,
        "--scope-mode", args.scope_mode,
        "--application-tag-values", args.application_tag_values,
        "--owner-team-id", str(args.owner_team_id or args.team_id),
    ]
    if args.region:
        new_request_cmd += ["--region", args.region]
    if args.ticket:
        new_request_cmd += ["--ticket", args.ticket]
    if args.requested_by:
        new_request_cmd += ["--requested-by", args.requested_by]

    real_request_path = root_dir / "requests" / "teams" / args.team_name / f"{args.app_name}.tfvars"

    if args.dry_run:
        content = run(new_request_cmd + ["--stdout"], cwd=REPO_ROOT, capture=True)
        print("\n-- request preview (NOT written to requests/) --")
        print(content)
        tmp = tempfile.NamedTemporaryFile(
            mode="w", suffix=".tfvars", prefix=f"onboard-{set_key}-", delete=False)
        tmp.write(content)
        tmp.close()
        request_path = Path(tmp.name)
    else:
        run(new_request_cmd, cwd=REPO_ROOT)
        request_path = real_request_path

    state_key = f"grafana/teams/{set_key}.tfstate"
    run(["terraform", "init", "-reconfigure", "-input=false",
         "-backend-config=../backend.hcl", f"-backend-config=key={state_key}"],
        cwd=dashboard_dir)

    plan_cmd = [
        "terraform", "plan", "-input=false",
        "-var-file=../shared.auto.tfvars",
        "-var", f"team_folder_uid={team_uid}",
        f"-var-file={request_path}",
    ]
    run(plan_cmd, cwd=dashboard_dir)

    if args.dry_run:
        Path(request_path).unlink(missing_ok=True)
        note(f"dry run — {real_request_path.relative_to(REPO_ROOT)} was NOT written "
             f"and nothing was applied. Re-run without --dry-run to apply.")
        return

    if not confirm(f"Apply dashboard set {set_key!r}?", args.yes):
        fail("aborted by user before apply")

    run(["terraform", "apply", "-input=false", "-auto-approve",
         "-var-file=../shared.auto.tfvars",
         "-var", f"team_folder_uid={team_uid}",
         f"-var-file={request_path}"],
        cwd=dashboard_dir)

    print("\n-- dashboard_urls --")
    print(run(["terraform", "output", "-json", "dashboard_urls"], cwd=dashboard_dir, capture=True))
    print("-- scope --")
    print(run(["terraform", "output", "-json", "scope"], cwd=dashboard_dir, capture=True))
    print("-- access --")
    print(run(["terraform", "output", "-json", "access"], cwd=dashboard_dir, capture=True))


# ---------------------------------------------------------------------------

def parse_args():
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--team-name", required=True)
    p.add_argument("--team-id", type=int, default=0,
                   help="Grafana team ID backed by the team's SSO group. "
                        "Required unless --skip-platform.")

    p.add_argument("--existing-folder-uid", default="",
                   help="This team's Teams/<team>/ folder ALREADY EXISTS in "
                        "Grafana — attach to it instead of creating a new one.")
    p.add_argument("--existing-folder-title", default="",
                   help="Same as --existing-folder-uid, but looked up by folder "
                        "TITLE via the Grafana API instead of a UID you copy "
                        "out of the URL. Needs GRAFANA_TOKEN (or "
                        "TF_VAR_grafana_api_token) in the environment.")
    p.add_argument("--manage-existing-permissions", action="store_true",
                   help="Also take over (and thereafter enforce) permissions on "
                        "an attached folder. Default: leave them untouched.")

    p.add_argument("--platform-only", action="store_true",
                   help="Onboard the team to the platform stack only; skip the "
                        "dashboard-set stage.")
    p.add_argument("--skip-platform", action="store_true",
                   help="Team is already onboarded to the platform; skip "
                        "straight to the dashboard-set stage.")

    p.add_argument("--app-name", default="")
    p.add_argument("--services", default="")
    p.add_argument("--account-ids", default="")
    p.add_argument("--region", default="")
    p.add_argument("--scope-mode", default="tag_filtered",
                   choices=["tag_filtered", "unscoped"])
    p.add_argument("--application-tag-values", default="")
    p.add_argument("--tag-key", default="Application")
    p.add_argument("--owner-team-id", type=int, default=0)
    p.add_argument("--set-key", default="")
    p.add_argument("--ticket", default="")
    p.add_argument("--requested-by", default="")

    p.add_argument("--dry-run", action="store_true",
                   help="Plan everything, write nothing, apply nothing.")
    p.add_argument("-y", "--yes", action="store_true",
                   help="Do not prompt for confirmation before apply.")

    args = p.parse_args()

    if args.platform_only and args.skip_platform:
        fail("--platform-only and --skip-platform are mutually exclusive")
    if not args.skip_platform and args.team_id <= 0:
        fail("--team-id is required unless --skip-platform is set")
    if not args.platform_only:
        missing = [f"--{n.replace('_', '-')}" for n, v in (
            ("app_name", args.app_name), ("services", args.services)) if not v]
        if missing:
            fail(f"{', '.join(missing)} required unless --platform-only is set")
        if args.scope_mode == "tag_filtered" and not args.application_tag_values:
            fail("--application-tag-values is required with --scope-mode "
                 "tag_filtered (the default) — use --scope-mode unscoped for an "
                 "unscoped team view, though that is unusual for a team set")
    return args


def main():
    args = parse_args()

    if shutil.which("terraform") is None:
        fail("terraform is not on PATH")
    if not os.environ.get("TF_VAR_grafana_api_token"):
        fail("TF_VAR_grafana_api_token is not set. export it before running "
             "(see HOW_TO_USE.md 'Before your first apply').")

    platform_dir = REPO_ROOT / "platform"
    dashboard_dir = REPO_ROOT / "dashboard-set"
    if not platform_dir.is_dir() or not dashboard_dir.is_dir():
        fail("platform/ and dashboard-set/ must both exist at the repo root — "
             "this script expects the single-environment layout.")

    if args.skip_platform:
        team_uid = fetch_existing_team_uid(args, platform_dir)
    else:
        team_uid = stage_platform(args, platform_dir, REPO_ROOT)

    if not args.platform_only:
        stage_dashboard_set(args, dashboard_dir, REPO_ROOT, team_uid)

    print(f"\ndone. team={args.team_name!r} "
          f"folder_uid={team_uid}"
          + ("" if args.platform_only else f" set_key={args.set_key or f'{args.team_name}-{args.app_name}'}"))
    if args.dry_run:
        print("(dry run — nothing was written or applied)")
    else:
        print("Next: verify with tools/verify_dashboards.py "
              "(see HOW_TO_USE.md Step 4).")


if __name__ == "__main__":
    main()
