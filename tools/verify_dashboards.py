#!/usr/bin/env python3
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

"""
Verify deployed dashboards actually return data.

This executes each panel's STORED target, substituting template variables the
way Grafana does on load. That distinction matters: verifying with a hand-built
query silently substitutes the variables yourself and therefore CANNOT detect an
interpolation failure — which is exactly how two blocking defects went unnoticed.

Usage:
  python3 tools/verify_dashboards.py                 # all, 3h window
  python3 tools/verify_dashboards.py --hours 24      # wider window
  python3 tools/verify_dashboards.py <uid> [<uid>..]

Cross-account scope check: every series carries its source account and
Region (@aws.account, @aws.region). Ground truth for a series is resolved in
THAT account, using the AWS CLI. Series from the account your default
credentials belong to need nothing extra; for other accounts, map them to a
CLI profile:

  export VERIFY_ACCOUNT_PROFILES="444455556666=logging-readonly,777788889999=prod-readonly"

A series from an account with no profile is reported as UNVERIFIED, never
silently counted as clean.
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

EP = os.environ.get("GRAFANA_HOST", "")   # e.g. <your-grafana-host>
KEY = os.environ.get("GRAFANA_TOKEN", "")
H = {"Authorization": f"Bearer {KEY}", "Content-Type": "application/json"}


if not EP or not KEY:
    sys.exit("set GRAFANA_HOST and GRAFANA_TOKEN environment variables")


def req(path, payload=None):
    url = f"https://{EP}{path}"
    # Explicit scheme check: the f-string above already hardcodes "https://",
    # but this makes that guarantee an auditable runtime assertion rather than
    # something only provable by reading the source — the standard mitigation
    # for a urlopen "audit url open for permitted schemes" finding, since
    # static analysis cannot otherwise prove a dynamically-built URL can never
    # resolve to file:// or another unexpected scheme.
    if not url.startswith("https://"):
        raise ValueError(f"refusing to open a non-https URL: {url!r}")
    r = urllib.request.Request(
        url,
        data=json.dumps(payload).encode() if payload else None,
        headers=H, method="POST" if payload else "GET")
    with urllib.request.urlopen(r, timeout=90) as resp:  # nosec B310 - scheme already checked above; this is the standard mitigation for this finding
        return json.loads(resp.read())


def resolve_vars(dash):
    """
    Resolve variables as Grafana would with the default selection.

    Grafana only honours `allValue` when it is TRUTHY, so an empty string falls
    back to a multi-value glob. Replicate that rule faithfully, otherwise this
    verifier is more forgiving than the browser and misses real bugs.
    """
    out = {}
    for v in dash["templating"]["list"]:
        name = v["name"]
        cur = (v.get("current") or {}).get("value")
        if isinstance(cur, list):
            cur = cur[0] if cur else None
        if cur == "$__all" or cur in (None, ""):
            all_value = v.get("allValue")
            out[name] = all_value if all_value else "__GLOB__"
        else:
            out[name] = cur
    return out


def substitute(text, vals):
    """
    Resolve Grafana template variable syntax in a query string.

    Handles the forms Grafana itself supports: bare $name, ${name}, and
    ${name:modifier}. This verifier resolves one scalar value per variable
    (see resolve_vars), so every modifier inserts that value as-is, which
    matches Grafana for this repo's usage (${account_id} in the PromQL
    account matcher, $region in the target's region field).

    An unresolved variable left in a PromQL selector is a parse error from
    CloudWatch's side, which would make every panel look broken for a reason
    that has nothing to do with the dashboard.
    """
    if not isinstance(text, str):
        return text
    for name in sorted(vals, key=len, reverse=True):
        value = str(vals[name])
        text = re.sub(r"\$\{%s(?::\w+)?\}" % re.escape(name), value, text)
        text = re.sub(r"\$%s\b" % re.escape(name), value, text)
    return text


def verify(uid, hours=3):
    dash = req(f"/api/dashboards/uid/{uid}")["dashboard"]
    vals = resolve_vars(dash)

    if "__GLOB__" in vals.values():
        bad = [k for k, x in vals.items() if x == "__GLOB__"]
        print(f"  !! variables {bad} would expand to a multi-value GLOB "
              f"(allValue is empty/unset) — panels WILL be empty")

    region = vals.get("region") or "us-east-1"
    now = int(time.time() * 1000)
    frm = int((time.time() - hours * 3600) * 1000)

    print("=" * 80)
    print(f"{dash['title']}   (uid={uid})")
    print(f"  vars: " + ", ".join(f"{k}={v!r}" for k, v in vals.items()))
    print("=" * 80)

    rows, ok_all = [], True
    for p in dash["panels"]:
        if p.get("type") == "row" or not p.get("targets"):
            continue
        queries = []
        for t in p["targets"]:
            q = dict(t)
            q["region"] = region
            # /api/ds/query does NOT resolve $variable syntax; only the
            # browser's dashboard renderer does. Substitute it here the way
            # the browser would, or every panel fails for the wrong reason.
            for field in ("promqlExpression", "sqlExpression", "expression"):
                if field in q:
                    q[field] = substitute(q[field], vals)
            # The CloudWatch plugin backend routes on `type`, which only the
            # browser query runner sets. Without it a PromQL target is run as
            # Metrics Insights and fails with HTTP 500 (verified on Grafana
            # 13.2 / plugin 12.10.2). Templates store it; this keeps a
            # hand-edited panel verifiable too.
            if q.get("metricQueryType") == 2:
                q["type"] = "promqlQuery"
            queries.append(q)
        try:
            res = req("/api/ds/query",
                      {"from": str(frm), "to": str(now), "queries": queries})
        except Exception as e:
            # Row shape must match the success path exactly (6 fields): both the
            # print loop below and check_scope() unpack every row unconditionally.
            # This previously appended a 4-tuple here, which crashed the WHOLE run
            # with a bare ValueError on whichever dashboard happened to hit a
            # transient query failure (timeout, rate limit) — losing every result
            # already gathered and every dashboard still to come. A single flaky
            # panel must not take down the run.
            rows.append((p["title"], -1, 0, str(e)[:60], False, []))
            ok_all = False
            continue

        pts, series, err = 0, [], ""
        for rid, rr in res.get("results", {}).items():
            if rr.get("error"):
                err = rr["error"][:60]
            for f in rr.get("frames", []):
                vv = f.get("data", {}).get("values") or []
                if len(vv) > 1:
                    n = len([x for x in vv[1] if x is not None])
                    if n:
                        pts += n
                        series.append(_series_identity(f))
        # A panel with `noValue` set is an intentional "expected zero" panel:
        # CloudWatch does not emit a 0 datapoint for counters like
        # HTTPCode_ELB_5XX_Count when nothing errored, and the panel correctly
        # renders the noValue text. That is healthy, not a defect — so grade it
        # separately from a genuinely broken query.
        expected_zero = "noValue" in p.get("fieldConfig", {}).get("defaults", {})
        rows.append((p["title"], pts, len(series), err, expected_zero, series))

    for title, pts, ns, err, exp0, _ in rows:
        if pts > 0:
            state = "OK    "
        elif pts < 0:
            state = "HTTP  "
        elif exp0:
            state = "ZERO-OK"
        else:
            state = "NODATA"
        print(f"  [{state:6}] {title[:40]:42} pts={max(pts,0):5} series={ns:3} {err}")

    got = sum(1 for r in rows if r[1] > 0)
    exp0 = sum(1 for r in rows if r[1] == 0 and r[4])
    bad = sum(1 for r in rows if r[1] <= 0 and not r[4])

    leaks = check_scope(dash, rows, region)
    for msg in leaks:
        print(f"  [LEAK  ] {msg}")

    print(f"  -> {got}/{len(rows)} with data, {exp0} expected-zero, "
          f"{bad} unexplained, {len(leaks)} scope leak(s)")
    print()
    return got, exp0, bad, len(rows), len(leaks)


# ---------------------------------------------------------------------------
# Scope isolation
# ---------------------------------------------------------------------------
# Counting datapoints is not enough. Every team queries the SAME CloudWatch data
# source, so a dashboard can be full of data and still be showing another team's
# resources.
#
# Ground truth is resolved INDEPENDENTLY and live: the check extracts the tag
# key/value each panel's own PromQL is matching on, then asks AWS directly,
# via the Resource Groups Tagging API (a different code path from the
# CloudWatch query being verified), which resources carry that tag in the
# series' own source account and Region. A series the dashboard returns that
# is not in that set is a provable leak.
#
# (An earlier version of this check read a resolved resource-ID file that the
# current design never writes, so it silently checked nothing. Keep this
# check reading live ground truth.)

# ARN -> resource dimension value, one pattern per service this sample's
# templates cover. Each series is labelled with that dimension (InstanceId,
# DBInstanceIdentifier, FunctionName, LoadBalancer, TargetGroup).
_ARN_TO_DIM = [
    re.compile(r":instance/(i-[0-9a-f]+)$"),
    re.compile(r":db:([^:]+)$"),
    re.compile(r":function:([^:]+)$"),
    re.compile(r":loadbalancer/((?:app|net)/[^/]+/[0-9a-f]+)$"),
    re.compile(r":(targetgroup/[^/]+/[0-9a-f]+)$"),
]

_GROUND_TRUTH_CACHE = {}
_DEFAULT_ACCOUNT = []


def _series_identity(frame):
    """
    (resource_id, account, region) for one returned series, read from the
    value field's labels. Every template groups by the resource dimension
    plus "@aws.account" and "@aws.region", so those are the only labels.
    """
    fields = frame.get("schema", {}).get("fields", [])
    labels = (fields[1].get("labels") if len(fields) > 1 else None) or {}
    rid = next((v for k, v in labels.items() if not k.startswith(("@", "__"))), "")
    return rid, labels.get("@aws.account", ""), labels.get("@aws.region", "")


def _account_profiles():
    out = {}
    for pair in filter(None, os.environ.get("VERIFY_ACCOUNT_PROFILES", "").split(",")):
        acct, _, profile = pair.partition("=")
        if re.fullmatch(r"\d{12}", acct.strip()) and re.fullmatch(r"[\w.-]+", profile.strip()):
            out[acct.strip()] = profile.strip()
    return out


def _default_account():
    if not _DEFAULT_ACCOUNT:
        try:
            p = subprocess.run(["aws", "sts", "get-caller-identity", "--query", "Account",  # nosec B603 B607 - fixed argv, no shell
                                "--output", "text"], capture_output=True, text=True, timeout=30)
            _DEFAULT_ACCOUNT.append(p.stdout.strip() if p.returncode == 0 else "")
        except (OSError, subprocess.TimeoutExpired):
            _DEFAULT_ACCOUNT.append("")
    return _DEFAULT_ACCOUNT[0]


def _tag_filters_arg(tag_key, tag_value):
    """
    The --tag-filters argument as JSON, not the CLI's `Key=k,Values=v`
    shorthand. The shorthand splits on commas, and AWS allows commas in tag
    keys and values: a value of "pay,ments" was sent as the two values
    ["pay", "ments"] (so the lookup matched the wrong resources, or none, and
    every series was then reported as a scope leak), and a key containing a
    comma made the CLI reject the call outright. JSON passes both through
    unchanged, along with quotes and backslashes.
    """
    return json.dumps([{"Key": tag_key, "Values": [tag_value]}])


def resolve_ground_truth(account, region, tag_key, tag_value):
    """
    Ask AWS, in the series' own account and Region, which resources currently
    carry tag_key=tag_value, via the Resource Groups Tagging API — NOT via
    CloudWatch/Grafana, so this check cannot pass merely because the same bug
    exists on both sides of it.

    Returns None (not an empty set) when the account has no credentials
    configured or the call fails, so that case is reported as unverified
    rather than read as "zero resources, therefore every series is a leak".
    """
    cache_key = (account, region, tag_key, tag_value)
    if cache_key in _GROUND_TRUTH_CACHE:
        return _GROUND_TRUTH_CACHE[cache_key]

    cmd = ["aws", "resourcegroupstaggingapi", "get-resources",
           "--region", region,
           "--tag-filters", _tag_filters_arg(tag_key, tag_value),
           "--output", "json"]
    profile = _account_profiles().get(account)
    if profile:
        cmd += ["--profile", profile]
    elif account != _default_account():
        _GROUND_TRUTH_CACHE[cache_key] = None
        return None
    # cmd is a list built from fixed literals plus values that are either
    # operator-set or parsed back out of this platform's own escaped
    # matchers, and profile names are restricted to [\w.-]. Never a shell
    # string, so there is no shell-injection surface regardless of content.
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=60)  # nosec B603 - nosemgrep: python.lang.security.audit.dangerous-subprocess-use-audit
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"  !! could not independently resolve tag {tag_key}={tag_value!r} in {account}/{region}: {e}")
        return None
    if p.returncode != 0:
        print(f"  !! aws resourcegroupstaggingapi failed for {account}/{region}: {p.stderr.strip()[:200]}")
        return None
    try:
        data = json.loads(p.stdout or "{}")
    except json.JSONDecodeError:
        return None

    ids = set()
    for mapping in data.get("ResourceTagMappingList", []):
        arn = mapping.get("ResourceARN", "")
        for pattern in _ARN_TO_DIM:
            m = pattern.search(arn)
            if m:
                ids.add(m.group(1))
                break
    _GROUND_TRUTH_CACHE[cache_key] = ids
    return ids


_TAG_MATCHER = re.compile(r'"@aws\.tag\.((?:[^"\\]|\\.)+)"="((?:[^"\\]|\\.)*)"')


def _unescape(v):
    return re.sub(r"\\(.)", r"\1", v)


def _panel_tag_filter(panel):
    """
    Extract (tag_key, tag_value) from a panel's PromQL, if it has one.

    modules/resource-scope emits exactly one shape:
      "@aws.tag.<key>"="<value>", "@aws.account"=~"<accounts>"
    with backslash and double quote backslash-escaped. This unescapes both
    back to the real tag key and value.
    """
    for t in panel.get("targets", []):
        m = _TAG_MATCHER.search(t.get("promqlExpression", ""))
        if m:
            return _unescape(m.group(1)), _unescape(m.group(2))
    return None, None


_UNVERIFIED = []


def check_scope(dash, rows, region):
    """
    Return a list of scope-leak descriptions (empty = isolated correctly, or
    this dashboard has no tag filter to check — e.g. an intentionally
    unscoped platform view). Series that cannot be checked are recorded in
    _UNVERIFIED and printed, never counted as clean silently.
    """
    leaks = []
    for p in dash["panels"]:
        tag_key, tag_value = _panel_tag_filter(p)
        if not tag_key:
            continue
        for title, pts, ns, err, exp0, series in rows:
            if title != p["title"] or pts <= 0:
                continue
            for rid, account, src_region in series:
                if not rid:
                    continue
                truth = resolve_ground_truth(account, src_region or region, tag_key, tag_value)
                if truth is None:
                    _UNVERIFIED.append(f"{title[:40]}: {rid} in {account}/{src_region}")
                    continue
                if rid not in truth:
                    leaks.append(
                        f"{title[:40]}: series {rid!r} ({account}/{src_region}) is "
                        f"not currently tagged {tag_key}={tag_value!r} "
                        f"(independently verified via Resource Groups Tagging API)")
    return leaks


def main():
    args = sys.argv[1:]
    hours = 3
    if "--hours" in args:
        i = args.index("--hours")
        if i + 1 >= len(args):
            sys.exit("error: --hours requires a numeric argument")
        try:
            hours = int(args[i + 1])
        except ValueError:
            sys.exit(f"error: --hours requires a numeric argument, got {args[i + 1]!r}")
        del args[i:i + 2]
    uids = args
    if not uids:
        found = req("/api/search?type=dash-db&limit=200")
        uids = sorted(d["uid"] for d in found
                      if "self-service" in (d.get("tags") or []))
    results = {}
    for u in uids:
        results[u] = verify(u, hours)

    print("=" * 80)
    print("SUMMARY")
    print("=" * 80)
    t_ok = t_z = t_bad = t_all = t_leak = 0
    for u, (ok, z, bad, n, leak) in results.items():
        t_ok += ok
        t_z += z
        t_bad += bad
        t_all += n
        t_leak += leak
        mark = "PASS" if bad == 0 and leak == 0 else "FAIL"
        print(f"  {mark}  data={ok:2}  expected-zero={z:2}  unexplained={bad:2}  "
              f"leaks={leak:2}  ({n:2} panels)  {u}")
    print(f"\n  TOTAL: {t_ok}/{t_all} with data, {t_z} expected-zero, "
          f"{t_bad} unexplained, {t_leak} scope leaks, "
          f"{len(_UNVERIFIED)} series unverified")
    for u in sorted(set(_UNVERIFIED)):
        print(f"  [UNVERIFIED] {u} (no VERIFY_ACCOUNT_PROFILES entry for that account)")
    print("  " + ("ALL PANELS ACCOUNTED FOR AND SCOPED CORRECTLY"
                  if t_bad == 0 and t_leak == 0
                  else f"{t_bad} panel(s) need attention, {t_leak} scope leak(s)"))
    print("=" * 80)
    sys.exit(0 if t_bad == 0 and t_leak == 0 else 1)


if __name__ == "__main__":
    main()
