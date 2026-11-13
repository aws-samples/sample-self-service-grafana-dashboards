#!/usr/bin/env python3
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

"""
Generate all Grafana dashboard JSON templates for the self-service dashboard platform.

WHY THIS EXISTS
---------------
Every panel query in this sample is built here, then rendered by Terraform
(modules/dashboard) into a dashboard per team and application. Templates are
generated, never hand-edited, so that every panel follows the same query
contract and `lint()` can enforce it.

THE DATA PATH
-------------
Panels query AWS vended metrics (AWS/EC2, AWS/RDS, AWS/Lambda,
AWS/ApplicationELB, AWS/NetworkELB) through the PromQL query type of the
Amazon CloudWatch data source. That requires, on the AWS side:

  * OTel enrichment of vended metrics (`aws cloudwatch start-otel-enrichment`)
    and resource tags on telemetry (`aws observabilityadmin
    start-telemetry-enrichment`) in every source account and Region. Enriched
    metrics carry the resource's AWS tags as `@aws.tag.<key>` labels and the
    source account/Region as `@aws.account` / `@aws.region`.
  * Optionally, a CloudWatch centralization rule that copies those metrics
    from many accounts and Regions into one destination account. Verified
    live in this project: enriched EC2 metrics from two source accounts
    arrived in the destination with `@aws.account` and `@aws.tag.Application`
    intact.
  * Grafana 13+ on Amazon Managed Grafana (CloudWatch plugin 12.10.0+ when
    self-managed) for the PromQL query type.

THE CORE QUERY SHAPE
---------------------
Every scoped panel is one PromQL target, for example (CPU, average):

    histogram_avg(sum by ("InstanceId", "@aws.account", "@aws.region") (sum_over_time(
      {__name__="CPUUtilization", "@instrumentation.@name"="cloudwatch.aws/ec2",
       "InstanceId"!="", ..., ${promql_matchers}}[300s])))

  * `${promql_matchers}` is supplied by Terraform (modules/resource-scope):
    the application tag matcher plus the `$account_id` account matcher. A
    template never builds the tag filter itself.
  * `"@instrumentation.@name"` pins the source service, because several
    services publish the same metric name (EC2 and RDS both publish
    CPUUtilization).
  * `by (<resource dimension>, "@aws.account", "@aws.region")` gives one
    series per resource, labelled with its source account and Region (the
    PromQL equivalent of the old `GROUP BY <dimension>`). The account and
    Region labels are also what tools/verify_dashboards.py uses to check each
    series against the Resource Groups Tagging API in the right account.
  * The `[<period>s]` window plus the target's `interval` (minimum step) keep
    each point equivalent to one CloudWatch period.

HISTOGRAMS VS SUMS
------------------
OTel enrichment republishes each vended metric as one of two instrument types
(AWS documents the type per metric in "Supported AWS resources and metrics for
OpenTelemetry enrichment"; the ones this sample uses are in METRIC_KINDS
below). Both use DELTA temporality, so `rate()`/`increase()` are wrong for
them; this generator only uses `*_over_time` functions.

  Histogram (e.g. CPUUtilization): AVG -> histogram_avg, MAX/MIN ->
    histogram_quantile(1 / 0, ...), SUM -> histogram_sum. Verified live:
    plain avg()/max() on a histogram returns an empty result, not an error.
  Sum (e.g. NetworkIn, Invocations): sum_over_time / max_over_time /
    avg_over_time / min_over_time.

THE `type` FIELD ON EVERY TARGET
---------------------------------
The CloudWatch plugin's backend routes a query by its `type` field
("promqlQuery"), not by `metricQueryType`. Grafana's browser query runner sets
`type` at run time, but anything that calls /api/ds/query directly (this
repo's tools/verify_dashboards.py, alerting, public dashboards) sends the
stored target as-is. Without `type`, the backend treats a PromQL target as a
Metrics Insights query and fails with a generic HTTP 500
("plugin.requestFailureError"). Verified live on Grafana 13.2 / plugin
12.10.2. Every target therefore stores `"type": "promqlQuery"`.

WHAT IS NOT COVERED
--------------------
CloudWatch agent metrics (CWAgent mem_used_percent / disk_used_percent) are
classic custom metrics. They are not OTel-enriched, so they carry no tag
labels and are not visible to the PromQL API. Those panels were removed
rather than shipped unscoped. To chart memory or disk, send them through the
CloudWatch agent's OpenTelemetry pipeline and add panels for the resulting
OTLP metrics.

Run:  python3 tools/generate_templates.py
"""

import json
import os
import sys

OUT_DIR = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "templates", "reference_templates",
)

DS = {"type": "cloudwatch", "uid": "${data_source_uid}"}

TIMESERIES_CUSTOM = {
    "drawStyle": "line",
    "lineInterpolation": "linear",
    "lineWidth": 2,
    "fillOpacity": 10,
    "gradientMode": "none",
    "spanNulls": False,
    "showPoints": "auto",
    "pointSize": 5,
    "axisPlacement": "auto",
    "axisLabel": "",
    "axisSoftMin": 0,
    "scaleDistribution": {"type": "linear"},
    "stacking": {"mode": "none", "group": "A"},
    "lineStyle": {"fill": "solid"},
    "hideFrom": {"tooltip": False, "viz": False, "legend": False},
}

TIMESERIES_OPTIONS = {
    "tooltip": {"mode": "multi", "sort": "desc"},
    "legend": {"displayMode": "list", "placement": "bottom",
               "showLegend": True, "calcs": []},
}

STAT_OPTIONS = {
    "reduceOptions": {"calcs": ["lastNotNull"], "fields": "", "values": False},
    "orientation": "auto", "textMode": "auto", "colorMode": "value",
    "graphMode": "area", "justifyMode": "auto",
}


def thresholds(steps):
    out = []
    for i, (color, value) in enumerate(steps):
        out.append({"color": color, "value": None if i == 0 else value})
    return {"mode": "absolute", "steps": out}


# Per-namespace query contract.
#   scope    OTel instrumentation scope that identifies the source service.
#   matchers Extra label matchers that pick the right series:
#     - EC2 publishes CPUUtilization etc. under several attribute sets
#       (InstanceId alone, plus combinations with AutoScalingGroupName,
#       ImageId, InstanceType). Requiring the others to be absent selects
#       the InstanceId-only set, the PromQL equivalent of
#       SCHEMA("AWS/EC2", InstanceId), so ASG instances are not counted
#       several times.
#     - ALB and NLB share one instrumentation scope; the LoadBalancer label
#       prefix (app/ vs net/) separates them.
NAMESPACES = {
    "AWS/EC2": {"scope": "cloudwatch.aws/ec2",
                "matchers": ['"AutoScalingGroupName"=""', '"ImageId"=""', '"InstanceType"=""']},
    "AWS/RDS": {"scope": "cloudwatch.aws/rds", "matchers": []},
    "AWS/Lambda": {"scope": "cloudwatch.aws/lambda", "matchers": []},
    "AWS/ApplicationELB": {"scope": "cloudwatch.aws/elasticloadbalancing",
                           "matchers": ['"LoadBalancer"=~"app/.+"']},
    "AWS/NetworkELB": {"scope": "cloudwatch.aws/elasticloadbalancing",
                       "matchers": ['"LoadBalancer"=~"net/.+"']},
}

# OTel instrument type per metric, from AWS's "Supported AWS resources and
# metrics for OpenTelemetry enrichment" page and confirmed live (__type__
# label) for every metric that had data in the test account.
H, S = "histogram", "sum"
METRIC_KINDS = {
    ("AWS/EC2", "CPUUtilization"): H, ("AWS/EC2", "StatusCheckFailed"): H,
    ("AWS/EC2", "StatusCheckFailed_Instance"): H, ("AWS/EC2", "StatusCheckFailed_System"): H,
    ("AWS/EC2", "StatusCheckFailed_AttachedEBS"): H, ("AWS/EC2", "CPUCreditBalance"): H,
    ("AWS/EC2", "EBSByteBalance%"): H, ("AWS/EC2", "EBSIOBalance%"): H,
    ("AWS/EC2", "NetworkIn"): S, ("AWS/EC2", "NetworkOut"): S,
    ("AWS/EC2", "NetworkPacketsIn"): S, ("AWS/EC2", "NetworkPacketsOut"): S,
    ("AWS/EC2", "EBSReadOps"): S, ("AWS/EC2", "EBSWriteOps"): S,
    ("AWS/EC2", "EBSReadBytes"): S, ("AWS/EC2", "EBSWriteBytes"): S,
    ("AWS/RDS", "CPUUtilization"): H, ("AWS/RDS", "DatabaseConnections"): H,
    ("AWS/RDS", "FreeableMemory"): H, ("AWS/RDS", "FreeStorageSpace"): H,
    ("AWS/RDS", "ReadIOPS"): H, ("AWS/RDS", "WriteIOPS"): H,
    ("AWS/RDS", "ReadLatency"): H, ("AWS/RDS", "WriteLatency"): H,
    ("AWS/RDS", "ReplicaLag"): H, ("AWS/RDS", "SwapUsage"): H,
    ("AWS/Lambda", "Invocations"): S, ("AWS/Lambda", "Errors"): S,
    ("AWS/Lambda", "Throttles"): S, ("AWS/Lambda", "AsyncEventsDropped"): S,
    ("AWS/Lambda", "Duration"): H, ("AWS/Lambda", "ConcurrentExecutions"): H,
    ("AWS/ApplicationELB", "RequestCount"): S, ("AWS/ApplicationELB", "NewConnectionCount"): S,
    ("AWS/ApplicationELB", "HTTPCode_Target_5XX_Count"): S,
    ("AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count"): S,
    ("AWS/ApplicationELB", "TargetResponseTime"): H,
    ("AWS/ApplicationELB", "HealthyHostCount"): H, ("AWS/ApplicationELB", "UnHealthyHostCount"): H,
    ("AWS/ApplicationELB", "ActiveConnectionCount"): H,
    ("AWS/NetworkELB", "ProcessedBytes"): S, ("AWS/NetworkELB", "TCP_Target_Reset_Count"): S,
}

# Metrics whose enriched series are split per Availability Zone and must be
# ADDED across zones to match the per-target-group CloudWatch value (a host
# count in two AZs is the total of both, not their average).
SUM_ACROSS_SERIES = {("AWS/ApplicationELB", "HealthyHostCount"),
                     ("AWS/ApplicationELB", "UnHealthyHostCount")}

VALID_STATS = {"AVG", "MAX", "MIN", "SUM"}

# Placeholder rendered by Terraform: the tag + account matchers from
# modules/resource-scope. Kept as one constant so lint() can require it.
SCOPE_PLACEHOLDER = "${promql_matchers}"


def promql_expression(namespace, dim_key, metric, stat, period):
    """Build the PromQL expression for one panel. See the module docstring."""
    spec = NAMESPACES[namespace]
    kind = METRIC_KINDS[(namespace, metric)]
    matchers = ([f'__name__="{metric}"',
                 f'"@instrumentation.@name"="{spec["scope"]}"',
                 f'"{dim_key}"!=""']
                + spec["matchers"] + [SCOPE_PLACEHOLDER])
    sel = "{" + ", ".join(matchers) + "}"
    win = f"[{period}s]"
    by = f'by ("{dim_key}", "@aws.account", "@aws.region")'
    if kind == H:
        merged = f"sum {by} (sum_over_time({sel}{win}))"
        if stat == "AVG" and (namespace, metric) in SUM_ACROSS_SERIES:
            return f"sum {by} (histogram_avg(sum_over_time({sel}{win})))"
        if stat == "AVG":
            return f"histogram_avg({merged})"
        if stat == "MAX":
            return f"histogram_quantile(1, {merged})"
        if stat == "MIN":
            return f"histogram_quantile(0, {merged})"
        return f"sum {by} (histogram_sum(sum_over_time({sel}{win})))"
    fn = {"SUM": "sum", "MAX": "max", "AVG": "avg", "MIN": "min"}[stat]
    return f"{fn} {by} ({fn}_over_time({sel}{win}))"


def prom_target(ref_id, namespace, dim_key, metric, stat, period=300, schema_dims=None):
    """
    ONE PromQL target. `dim_key` is the resource dimension each series is
    keyed by (InstanceId, DBInstanceIdentifier, FunctionName, LoadBalancer,
    TargetGroup). `schema_dims` is accepted for call-site compatibility with
    the earlier Metrics Insights generator and is not needed: PromQL matches
    on labels, not on an exact dimension set.
    """
    assert stat in VALID_STATS, f"{metric}: unsupported stat {stat!r}"
    assert (namespace, metric) in METRIC_KINDS, (
        f"{namespace}/{metric} has no entry in METRIC_KINDS. Look it up in AWS's "
        f"OTel enrichment supported-metrics list before adding a panel for it.")
    expr = promql_expression(namespace, dim_key, metric, stat, period)
    return {
        "refId": ref_id,
        "datasource": DS,
        "queryMode": "Metrics",
        "type": "promqlQuery",
        "metricQueryType": 2,
        "metricEditorMode": 1,
        "promqlExpression": expr,
        "range": True,
        "instant": False,
        "interval": f"{period}s",
        "format": "time_series",
        "legendFormat": "{{" + dim_key + "}} ({{@aws.account}})",
        "region": "$region",
        "namespace": namespace,
        "metricName": metric,
        "id": f"q_{ref_id.lower()}",
        "hide": False,
    }


def panel_base(title, x, y, w, h, targets, transforms=None, desc=None):
    p = {
        "title": title,
        "gridPos": {"h": h, "w": w, "x": x, "y": y},
        "datasource": DS,
        "targets": targets,
    }
    if transforms:
        p["transformations"] = transforms
    if desc:
        p["description"] = desc
    return p


def timeseries(title, x, y, unit, targets, w=12, h=8, thr=None, desc=None,
               no_value=None, transforms=None):
    defaults = {"unit": unit, "custom": TIMESERIES_CUSTOM,
                "color": {"mode": "palette-classic"}}
    if thr:
        defaults["thresholds"] = thr
    if no_value is not None:
        defaults["noValue"] = no_value
    p = panel_base(title, x, y, w, h, targets, transforms, desc)
    p.update({
        "type": "timeseries",
        "fieldConfig": {"defaults": defaults, "overrides": []},
        "options": TIMESERIES_OPTIONS,
        "pluginVersion": "10.4.0",
    })
    return p


def stat_panel(title, x, y, targets, thr, unit="none", w=6, h=5, desc=None,
               no_value="0", transforms=None):
    defaults = {"unit": unit, "thresholds": thr, "color": {"mode": "thresholds"}}
    if no_value is not None:
        defaults["noValue"] = no_value
    p = panel_base(title, x, y, w, h, targets, transforms, desc)
    p.update({
        "type": "stat",
        "fieldConfig": {"defaults": defaults, "overrides": []},
        "options": STAT_OPTIONS,
        "pluginVersion": "10.4.0",
    })
    return p


def row(title, y):
    return {"title": title, "type": "row", "collapsed": False,
            "gridPos": {"h": 1, "w": 24, "x": 0, "y": y}, "panels": []}


class Layout:
    def __init__(self, start_y=0):
        self.y = start_y

    def row_of(self, panels, height):
        for p in panels:
            p["gridPos"]["y"] = self.y
        self.y += height
        return panels

    def advance(self, height):
        self.y += height


def var_region():
    """
    The Region whose CloudWatch PromQL endpoint the dashboard queries. With a
    centralization rule this is the destination Region, and one Region holds
    every source Region's metrics.
    """
    return {
        "name": "region",
        "label": "Region",
        "type": "custom",
        "current": {"text": "${region}", "value": "${region}", "selected": True},
        "options": [],
        "query": "${regions_csv}",
        "multi": False,
        "includeAll": False,
        "allowCustomValue": False,
    }


def var_account():
    """
    Account filter. Option values are plain 12-digit account IDs (validated in
    modules/resource-scope), never query fragments. "All" resolves to
    `allValue`, a regex alternation of the configured accounts. The PromQL
    matcher is `"@aws.account"=~"${account_id}"`.

    allowCustomValue = false is intended to stop a viewer choosing a value
    outside the list. Whether a hand-edited ?var-account_id= URL is refused
    is untested in this repo, so treat the variable as view-scoping, not a
    security boundary. The earlier Metrics Insights design (raw SQL fragments
    interpolated with :raw) had no such protection at all.
    """
    return {
        "name": "account_id",
        "label": "Account",
        "type": "custom",
        "current": {"text": "All", "value": "$__all", "selected": True},
        "options": [],
        "query": "${account_id_query}",
        "includeAll": True,
        "allValue": "${account_id_all_value}",
        "allowCustomValue": False,
        "multi": False,
    }


def scope_note_panel(y):
    return {
        "type": "text",
        "title": "Scope",
        "gridPos": {"h": 3, "w": 24, "x": 0, "y": y},
        "options": {
            "mode": "markdown",
            "content": (
                "**Team:** `${team_name}`  |  **Application:** `${app_name}`  |  "
                "**Region:** `$region`\n\n"
                "Scoped by tag **`${application_tag_key}` = `${application_tag_value}`** "
                "(mode: `${scope_mode}`). Only resources carrying this tag appear "
                "here. A missing resource almost always means a missing or "
                "misspelled tag — verify the tag, then wait for the next refresh; "
                "no pipeline re-run is needed.\n\n"
                "Region selector: **${regions_csv}**. With a CloudWatch "
                "centralization rule, pick the destination Region; it holds "
                "metrics from every source account and Region the rule covers."
            ),
        },
        "transparent": True,
    }


def dashboard(title_expr, uid_expr, variables, panels, tags):
    return {
        "title": title_expr,
        "uid": uid_expr,
        "timezone": "browser",
        "editable": True,
        "graphTooltip": 1,
        "refresh": "1m",
        "liveNow": False,
        "schemaVersion": 39,
        "time": {"from": "now-3h", "to": "now"},
        "timepicker": {},
        "templating": {"list": variables},
        "panels": panels,
        "tags": tags,
    }


def build_ec2():
    NS, DK = "AWS/EC2", "InstanceId"
    L = Layout(start_y=3)
    panels = [scope_note_panel(0)]

    panels += L.row_of([
        timeseries("CPU Utilization — Average (%)", 0, 0, "percent", [
            prom_target("A", NS, DK, "CPUUtilization", "AVG"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 70), ("red", 90)])),
        timeseries("CPU Utilization — Maximum (%)", 12, 0, "percent", [
            prom_target("A", NS, DK, "CPUUtilization", "MAX"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 70), ("red", 90)])),
    ], height=8)

    # Network* panels use MAX, not SUM — matches common EC2 drilldown dashboard
    # conventions, where NetworkIn/NetworkOut/NetworkPacketsIn/NetworkPacketsOut
    # panels show "[Max]". SUM would show cumulative traffic volume over the
    # period; MAX shows peak throughput, which is the more actionable signal.
    panels += L.row_of([
        timeseries("Network In (bytes)", 0, 0, "bytes", [
            prom_target("A", NS, DK, "NetworkIn", "MAX"),
        ], w=12),
        timeseries("Network Out (bytes)", 12, 0, "bytes", [
            prom_target("A", NS, DK, "NetworkOut", "MAX"),
        ], w=12),
    ], height=8)

    # StatusCheckFailed and EBSReadOps/EBSWriteOps use AVG, matching the
    # customer-provided EC2 Drilldown Dashboard reference JSON, whose
    # StatusCheckFailed/EBSReadOps/EBSWriteOps panels were all "[Avg]".
    panels += L.row_of([
        stat_panel("Status Check Failed", 0, 0, [
            prom_target("A", NS, DK, "StatusCheckFailed", "AVG", period=60),
        ], thresholds([("green", None), ("red", 1)]), w=6),
        stat_panel("CPU Credit Balance (burstable)", 6, 0, [
            prom_target("A", NS, DK, "CPUCreditBalance", "MIN"),
        ], thresholds([("red", None), ("yellow", 20), ("green", 50)]), w=6,
            desc="Only reported by burstable (T-family) instances."),
        timeseries("EBS Read Ops", 12, 0, "ops", [
            prom_target("A", NS, DK, "EBSReadOps", "AVG"),
        ], w=6, h=5),
        timeseries("EBS Write Ops", 18, 0, "ops", [
            prom_target("A", NS, DK, "EBSWriteOps", "AVG"),
        ], w=6, h=5),
    ], height=5)

    # StatusCheckFailed's two sub-checks, split out same as the customer's
    # reference JSON (StatusCheckFailed_Instance, StatusCheckFailed_System —
    # instance-level vs. underlying-hardware/network-level failures). The
    # combined "Status Check Failed" stat panel above stays as-is (AVG, useful
    # as a single at-a-glance tile); these break out which check actually
    # failed, which the combined panel alone cannot tell you.
    panels += L.row_of([
        stat_panel("Status Check Failed — Instance", 0, 0, [
            prom_target("A", NS, DK, "StatusCheckFailed_Instance", "AVG"),
        ], thresholds([("green", None), ("red", 1)]), w=6),
        stat_panel("Status Check Failed — System", 6, 0, [
            prom_target("A", NS, DK, "StatusCheckFailed_System", "AVG"),
        ], thresholds([("green", None), ("red", 1)]), w=6),
        stat_panel("Status Check Failed — Attached EBS", 12, 0, [
            prom_target("A", NS, DK, "StatusCheckFailed_AttachedEBS", "AVG"),
        ], thresholds([("green", None), ("red", 1)]), w=6,
            desc="Only reported when the instance has an EBS volume attached."),
    ], height=5)

    panels += L.row_of([
        timeseries("EBS Read Bytes", 0, 0, "bytes", [
            prom_target("A", NS, DK, "EBSReadBytes", "SUM"),
        ], w=12,
            desc="DiskReadOps/DiskWriteOps are instance-store only and are not "
                 "published by EBS-backed instances, so EBS byte throughput is "
                 "shown instead."),
        timeseries("EBS Write Bytes", 12, 0, "bytes", [
            prom_target("A", NS, DK, "EBSWriteBytes", "SUM"),
        ], w=12),
    ], height=8)

    # EBSByteBalance% / EBSIOBalance% — burst-balance metrics for EBS-backed
    # instances using gp2/gp3 burstable volumes, same as the customer's
    # reference JSON. Only meaningful for burstable volume types (same caveat
    # as CPU Credit Balance above); a non-burstable volume (io1/io2, or
    # provisioned-IOPS gp3) does not publish these at all.
    panels += L.row_of([
        timeseries("EBS Byte Balance (%)", 0, 0, "percent", [
            prom_target("A", NS, DK, "EBSByteBalance%", "AVG"),
        ], w=12, thr=thresholds([("red", None), ("yellow", 20), ("green", 50)]),
            no_value="not a burstable EBS volume",
            desc="Only reported by burstable-performance EBS volumes (gp2, "
                 "baseline gp3). Not published for io1/io2 or provisioned-IOPS "
                 "gp3 volumes."),
        timeseries("EBS I/O Balance (%)", 12, 0, "percent", [
            prom_target("A", NS, DK, "EBSIOBalance%", "AVG"),
        ], w=12, thr=thresholds([("red", None), ("yellow", 20), ("green", 50)]),
            no_value="not a burstable EBS volume",
            desc="Only reported by burstable-performance EBS volumes (gp2, "
                 "baseline gp3). Not published for io1/io2 or provisioned-IOPS "
                 "gp3 volumes."),
    ], height=8)

    # Network* panels use MAX, not SUM — see the note on NetworkIn/NetworkOut
    # above; same reasoning applies to packet-rate panels.
    panels += L.row_of([
        timeseries("Network Packets In", 0, 0, "pps", [
            prom_target("A", NS, DK, "NetworkPacketsIn", "MAX"),
        ], w=12),
        timeseries("Network Packets Out", 12, 0, "pps", [
            prom_target("A", NS, DK, "NetworkPacketsOut", "MAX"),
        ], w=12),
    ], height=8)

    # CWAgent memory/disk panels were removed: CloudWatch agent metrics are
    # classic custom metrics, not OTel-enriched, so they carry no tag labels
    # and are not visible to the PromQL API. See the module docstring.

    return dashboard("${title}", "${uid}",
                     [var_region(), var_account()],
                     panels,
                     ["${team_name}", "${app_name}", "ec2", "self-service"])


def build_rds():
    NS, DK = "AWS/RDS", "DBInstanceIdentifier"
    L = Layout(start_y=3)
    panels = [scope_note_panel(0)]

    panels += L.row_of([
        timeseries("CPU Utilization (%)", 0, 0, "percent", [
            prom_target("A", NS, DK, "CPUUtilization", "AVG"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 70), ("red", 90)])),
        timeseries("Database Connections — Average", 12, 0, "none", [
            prom_target("A", NS, DK, "DatabaseConnections", "AVG"),
        ], w=12),
    ], height=8)

    panels += L.row_of([
        timeseries("Database Connections — Maximum", 0, 0, "none", [
            prom_target("A", NS, DK, "DatabaseConnections", "MAX"),
        ], w=12),
        timeseries("Freeable Memory (bytes)", 12, 0, "bytes", [
            prom_target("A", NS, DK, "FreeableMemory", "AVG"),
        ], w=12),
    ], height=8)

    panels += L.row_of([
        timeseries("Free Storage Space (bytes)", 0, 0, "bytes", [
            prom_target("A", NS, DK, "FreeStorageSpace", "AVG"),
        ], w=12),
        timeseries("Read IOPS", 12, 0, "iops", [
            prom_target("A", NS, DK, "ReadIOPS", "AVG"),
        ], w=12),
    ], height=8)

    panels += L.row_of([
        timeseries("Write IOPS", 0, 0, "iops", [
            prom_target("A", NS, DK, "WriteIOPS", "AVG"),
        ], w=12),
        timeseries("Read Latency (s)", 12, 0, "s", [
            prom_target("A", NS, DK, "ReadLatency", "AVG"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 0.02)])),
    ], height=8)

    panels += L.row_of([
        timeseries("Write Latency (s)", 0, 0, "s", [
            prom_target("A", NS, DK, "WriteLatency", "AVG"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 0.02)])),
        timeseries("Replica Lag (s)", 12, 0, "s", [
            prom_target("A", NS, DK, "ReplicaLag", "MAX"),
        ], w=12, no_value="no read replica",
            desc="Only published by read replicas. Empty on a standalone instance."),
    ], height=8)

    panels += L.row_of([
        stat_panel("Swap Usage (bytes)", 0, 0, [
            prom_target("A", NS, DK, "SwapUsage", "MAX"),
        ], thresholds([("green", None), ("red", 1)]), unit="bytes", w=12),
    ], height=5)

    return dashboard("${title}", "${uid}",
                     [var_region(), var_account()],
                     panels,
                     ["${team_name}", "${app_name}", "rds", "self-service"])


def build_lambda():
    NS, DK = "AWS/Lambda", "FunctionName"
    L = Layout(start_y=3)
    panels = [scope_note_panel(0)]

    panels += L.row_of([
        timeseries("Invocations", 0, 0, "short", [
            prom_target("A", NS, DK, "Invocations", "SUM"),
        ], w=12),
        timeseries("Errors", 12, 0, "short", [
            prom_target("A", NS, DK, "Errors", "SUM"),
        ], w=12, thr=thresholds([("green", None), ("red", 1)])),
    ], height=8)

    panels += L.row_of([
        timeseries("Throttles", 0, 0, "short", [
            prom_target("A", NS, DK, "Throttles", "SUM"),
        ], w=12, thr=thresholds([("green", None), ("red", 1)])),
        timeseries("Duration — Average (ms)", 12, 0, "ms", [
            prom_target("A", NS, DK, "Duration", "AVG"),
        ], w=12),
    ], height=8)

    panels += L.row_of([
        # Maximum is histogram_quantile(1, ...) on the enriched histogram.
        timeseries("Duration — Maximum (ms)", 0, 0, "ms", [
            prom_target("A", NS, DK, "Duration", "MAX"),
        ], w=12),
        timeseries("Concurrent Executions", 12, 0, "short", [
            prom_target("A", NS, DK, "ConcurrentExecutions", "MAX"),
        ], w=12),
    ], height=8)

    panels += L.row_of([
        stat_panel("Async Events Dropped", 0, 0, [
            prom_target("A", NS, DK, "AsyncEventsDropped", "SUM"),
        ], thresholds([("green", None), ("red", 1)]), w=12),
    ], height=5)

    return dashboard("${title}", "${uid}",
                     [var_region(), var_account()],
                     panels,
                     ["${team_name}", "${app_name}", "lambda", "self-service"])


def build_alb():
    NS, DK = "AWS/ApplicationELB", "LoadBalancer"
    NLB_NS = "AWS/NetworkELB"
    L = Layout(start_y=3)
    panels = [scope_note_panel(0)]

    panels += L.row_of([
        timeseries("Request Count", 0, 0, "short", [
            prom_target("A", NS, DK, "RequestCount", "SUM"),
        ], w=12),
        timeseries("Target Response Time — Average (s)", 12, 0, "s", [
            prom_target("A", NS, DK, "TargetResponseTime", "AVG"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 1), ("red", 2)])),
    ], height=8)

    panels += L.row_of([
        # Maximum is histogram_quantile(1, ...) on the enriched histogram.
        timeseries("Target Response Time — Maximum (s)", 0, 0, "s", [
            prom_target("A", NS, DK, "TargetResponseTime", "MAX"),
        ], w=12, thr=thresholds([("green", None), ("yellow", 1), ("red", 2)])),
        stat_panel("HTTP 5XX (target)", 12, 0, [
            prom_target("A", NS, DK, "HTTPCode_Target_5XX_Count", "SUM"),
        ], thresholds([("green", None), ("yellow", 1), ("red", 10)]), w=6),
        stat_panel("HTTP 5XX (ELB)", 18, 0, [
            prom_target("A", NS, DK, "HTTPCode_ELB_5XX_Count", "SUM"),
        ], thresholds([("green", None), ("yellow", 1), ("red", 10)]), w=6),
    ], height=5)

    # HealthyHostCount/UnHealthyHostCount are keyed by TargetGroup and split
    # per Availability Zone in the enriched data; prom_target adds the zones
    # together (SUM_ACROSS_SERIES) so the panel shows total hosts.
    panels += L.row_of([
        timeseries("Healthy Hosts", 0, 0, "short", [
            prom_target("A", NS, "TargetGroup", "HealthyHostCount", "AVG",
                       schema_dims=["LoadBalancer", "TargetGroup"]),
        ], w=12, h=5),
        timeseries("Unhealthy Hosts", 12, 0, "short", [
            prom_target("A", NS, "TargetGroup", "UnHealthyHostCount", "AVG",
                       schema_dims=["LoadBalancer", "TargetGroup"]),
        ], w=12, h=5),
    ], height=5)

    panels += L.row_of([
        timeseries("Active Connections", 0, 0, "short", [
            prom_target("A", NS, DK, "ActiveConnectionCount", "SUM"),
        ], w=12),
        timeseries("New Connections", 12, 0, "short", [
            prom_target("A", NS, DK, "NewConnectionCount", "SUM"),
        ], w=12),
    ], height=8)

    panels += L.row_of([
        timeseries("NLB — Processed Bytes", 0, 0, "bytes", [
            prom_target("A", NLB_NS, "LoadBalancer", "ProcessedBytes", "SUM"),
        ], w=12, no_value="no NLB for this application",
            desc="Populates only when this application owns a Network Load Balancer."),
        timeseries("NLB — TCP Target Resets", 12, 0, "short", [
            prom_target("A", NLB_NS, "LoadBalancer", "TCP_Target_Reset_Count", "SUM"),
        ], w=12, no_value="no NLB for this application"),
    ], height=8)

    return dashboard("${title}", "${uid}",
                     [var_region(), var_account()],
                     panels,
                     ["${team_name}", "${app_name}", "alb", "nlb", "self-service"])



TEMPLATES = {
    "ec2.json.tpl": build_ec2,
    "rds.json.tpl": build_rds,
    "lambda.json.tpl": build_lambda,
    "alb-nlb.json.tpl": build_alb,
}


def lint(fname, dash):
    errs = []

    for v in dash["templating"]["list"]:
        if v["type"] == "query" and "queryType" not in (v.get("query") or {}):
            errs.append(f"variable {v['name']}: query is missing queryType — "
                        f"the dropdown will never populate.")
        if v["type"] == "custom" and v.get("allowCustomValue", True):
            errs.append(f"variable {v['name']}: allowCustomValue must be false "
                        f"so the dropdown is limited to its listed values.")

    for p in dash["panels"]:
        if p.get("type") in ("row", "text"):
            continue
        fc = p.get("fieldConfig") or {}
        if "overrides" not in fc:
            errs.append(f"panel {p['title']!r}: fieldConfig.overrides missing — "
                        f"required in Grafana 9/10; axes render but no series.")

        # Regression guard: filterByName was live-verified to blank every
        # panel (Grafana does not interpolate $variables inside a
        # transformation's options). Do not reintroduce it.
        for t in p.get("transformations", []):
            if t.get("id") == "filterByName":
                errs.append(f"panel {p['title']!r}: emits a filterByName "
                            f"transformation, which blanks every panel on a "
                            f"real Grafana workspace. Use the per-resource "
                            f"series and the legend instead.")

        for t in p.get("targets", []):
            ref = t.get("refId")
            if t.get("metricQueryType") != 2 or t.get("type") != "promqlQuery":
                errs.append(f"panel {p['title']!r} target {ref}: must be a PromQL "
                            f"target (metricQueryType 2, type promqlQuery). "
                            f"Without `type`, /api/ds/query callers get HTTP 500.")
            if "sqlExpression" in t or "expression" in t:
                errs.append(f"panel {p['title']!r} target {ref}: carries a Metrics "
                            f"Insights/Math expression; this design is PromQL only.")
            expr = t.get("promqlExpression", "")
            if SCOPE_PLACEHOLDER not in expr:
                errs.append(f"panel {p['title']!r} target {ref}: no "
                            f"{SCOPE_PLACEHOLDER} — the panel would show every "
                            f"team's resources.")
            if "rate(" in expr or "increase(" in expr:
                errs.append(f"panel {p['title']!r} target {ref}: rate()/increase() "
                            f"are wrong for delta-temporality enriched metrics.")
    return errs


def main():
    out = os.path.normpath(OUT_DIR)
    print(f"writing templates to {out}\n")
    failed = False
    for fname, builder in TEMPLATES.items():
        d = builder()
        errs = lint(fname, d)
        path = os.path.join(out, fname)
        with open(path, "w") as f:
            json.dump(d, f, indent=2)
            f.write("\n")
        n_panels = len([p for p in d["panels"] if p["type"] not in ("row", "text")])
        n_targets = sum(len(p.get("targets", [])) for p in d["panels"])
        status = "FAIL" if errs else "ok"
        print(f"  {fname:22} vars={len(d['templating']['list'])} "
              f"panels={n_panels} targets={n_targets}  [{status}]")
        for e in errs:
            failed = True
            print(f"      ! {e}")
    print("\nFAILED — fix the issues above" if failed else "\ndone — all templates lint clean")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
