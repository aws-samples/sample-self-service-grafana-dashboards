#!/usr/bin/env python3
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

"""
Force Grafana's folder permissions to match what Terraform intends.

WHY THIS EXISTS
---------------
The AMG access-control API drops grafana_folder_permission writes. Terraform reports
the resource as applied and records every grant in state, and a later read returns a
subset or nothing. Re-applying sometimes fixes it and sometimes never converges: on
one deployment two resources drifted again on every one of six consecutive apply
rounds, while writing the identical list straight to the REST API persisted first
time and durably.

That left a manual step — a hand-written curl per folder — as the documented
remedy. Manual remediation of an ACCESS CONTROL boundary is the wrong place to
require care: a lost team grant locks a team out of its own folder, and a lost grant
on a CONTAINER folder (Teams/, Shared/) restores Grafana's creation defaults of
Viewer=View / Editor=Edit, which nested folders then inherit — silently giving every
signed-in user read access to every team's dashboards.

So this reads the desired grants from TERRAFORM'S OWN STATE and writes them via the
REST API. It invents nothing: if a grant is not in state, it is not written, and the
next terraform apply would revert it anyway.

Notes on the API
  - permission levels are NUMERIC: 1=View, 2=Edit, 4=Admin. Sending the strings
    "View"/"Edit"/"Admin" fails with an unhelpful 400 {"message":"bad request data"}.
  - POST replaces the folder's entire grant list, so the full desired set is sent in
    one call rather than one call per grant.

Usage:
    # from the directory holding the Terraform state (a dashboard-set or platform dir)
    GRAFANA_HOST=<endpoint> GRAFANA_TOKEN=<admin-key> \
        python3 tools/reconcile_folder_permissions.py [--dry-run]

    # or point at it explicitly
    ... reconcile_folder_permissions.py --terraform-dir dashboard-set

Run --dry-run first if you want to see the differences without writing.

Exit codes: 0 = every folder matches its intent, 1 = at least one still does not.
"""
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

HOST = os.environ.get("GRAFANA_HOST", "").replace("https://", "").replace("http://", "").rstrip("/")
TOKEN = os.environ.get("GRAFANA_TOKEN", "")
DRY = "--dry-run" in sys.argv

LEVEL = {"View": 1, "Edit": 2, "Admin": 4}
NAME = {v: k for k, v in LEVEL.items()}


def _terraform_dir():
    """
    Directory to run `terraform show` in.

    --terraform-dir makes this work for both layouts. The test harness keeps one
    state one level above tools/, while normal usage runs one state per dashboard
    set from dashboard-set/ or platform/ at the repo root. Defaulting to the CURRENT
    directory suits that case, where you are already in the set's directory when a
    permission fails to stick.
    """
    if "--terraform-dir" in sys.argv:
        i = sys.argv.index("--terraform-dir")
        if i + 1 >= len(sys.argv):
            sys.exit("error: --terraform-dir requires a directory argument")
        return sys.argv[i + 1]
    return os.getcwd()


def api(path, method="GET", body=None):
    url = f"https://{HOST}{path}"
    # Explicit scheme check — see tools/verify_dashboards.py's req() for why
    # this is the correct mitigation for a urlopen permitted-schemes finding.
    if not url.startswith("https://"):
        raise ValueError(f"refusing to open a non-https URL: {url!r}")
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        url, data=data, method=method,
        headers={"Authorization": f"Bearer {TOKEN}",
                 "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:  # nosec B310 - scheme already checked above; this is the standard mitigation for this finding
            raw = r.read().decode()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"__err__": e.code, "__body__": e.read().decode()[:300]}


def desired_from_state():
    """
    Every grafana_folder_permission in state -> (address, folder_uid, items).

    Terraform is the single source of truth here. Reading the intent from state rather
    than re-deriving it from tfvars means this cannot drift from what the modules
    actually declare.
    """
    # argv is a fully static literal list — nothing dynamic reaches it at all.
    out = subprocess.run(["terraform", "show", "-json"], cwd=_terraform_dir(),  # nosec B603
                         capture_output=True, text=True, timeout=300)
    if out.returncode != 0:
        sys.exit(f"terraform show -json failed in {_terraform_dir()}:\n"
                 f"{out.stderr[:500]}")
    doc = json.loads(out.stdout)

    def walk(mod):
        for r in mod.get("resources", []):
            if r.get("type") == "grafana_folder_permission":
                yield r
        for c in mod.get("child_modules", []):
            yield from walk(c)

    root = doc.get("values", {}).get("root_module", {})
    found = []
    for r in walk(root):
        v = r.get("values", {}) or {}
        uid = v.get("folder_uid")
        if not uid:
            continue
        items = []
        for p in v.get("permissions") or []:
            lvl = LEVEL.get(p.get("permission"))
            if not lvl:
                continue
            role = p.get("role")
            team = p.get("team_id")
            team = int(team) if team not in (None, "", "0", 0) else 0
            if role:
                items.append({"role": role, "permission": lvl})
            elif team:
                items.append({"teamId": team, "permission": lvl})
        found.append((r["address"], uid, items))
    return found


def actual(uid):
    """Current grants as a comparable set. Inherited grants are excluded: they are
    not this folder's own record and are not what Terraform manages here."""
    got = api(f"/api/folders/{uid}/permissions")
    if isinstance(got, dict):
        return None
    s = set()
    for p in got:
        if p.get("inherited"):
            continue
        lvl = LEVEL.get(p.get("permissionName"))
        if not lvl:
            continue
        if p.get("role"):
            s.add(("role", p["role"], lvl))
        elif p.get("teamId"):
            s.add(("team", int(p["teamId"]), lvl))
    return s


def as_set(items):
    s = set()
    for i in items:
        if "role" in i:
            s.add(("role", i["role"], i["permission"]))
        else:
            s.add(("team", i["teamId"], i["permission"]))
    return s


def describe(s):
    if not s:
        return "(none)"
    return ", ".join(
        f"{'role:' + str(k) if kind == 'role' else 'team ' + str(k)}={NAME[l]}"
        for kind, k, l in sorted(s, key=str))


def main():
    if not HOST or not TOKEN:
        sys.exit("set GRAFANA_HOST and GRAFANA_TOKEN")

    targets = desired_from_state()
    if not targets:
        print("no grafana_folder_permission resources in state — nothing to do")
        return 0

    print(f"{len(targets)} folder permission resource(s) in state\n")

    fixed = matched = failed = 0
    for addr, uid, items in sorted(targets, key=lambda t: t[0]):
        want = as_set(items)
        have = actual(uid)
        short = addr.replace("module.dashboard_set", "ds").replace(
            "module.platform.module.rbac[0]", "rbac").replace(
            "module.platform", "platform")

        if have is None:
            print(f"  ! {short}\n      cannot read permissions for {uid}")
            failed += 1
            continue

        if have == want:
            matched += 1
            continue

        print(f"  ~ {short}  (folder {uid})")
        print(f"      intended: {describe(want)}")
        print(f"      actual:   {describe(have)}")

        if DRY:
            fixed += 1
            failed += 1  # drift found; still report it as a non-zero exit
            continue

        r = api(f"/api/folders/{uid}/permissions", "POST", {"items": items})
        if isinstance(r, dict) and "__err__" in r:
            print(f"      WRITE FAILED: {r}")
            failed += 1
            continue

        again = actual(uid)
        if again == want:
            print("      reconciled")
            fixed += 1
        else:
            print(f"      STILL WRONG after write: {describe(again)}")
            failed += 1

    print(f"\n  {matched} already correct, {fixed} "
          f"{'would be' if DRY else ''} reconciled, {failed} "
          f"{'drifted' if DRY else 'failed'}")

    if failed:
        print("\n  Permissions are NOT as intended. Do not treat isolation as proven.")
        return 1
    print("\n  All folder permissions match Terraform's intent.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
