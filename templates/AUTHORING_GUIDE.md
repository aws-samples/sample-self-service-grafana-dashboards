# Dashboard Template Authoring Guide

For the Platform Operations team, who own authoring and maintaining the `.tpl`
template files below.

Read this before writing a template. Every rule below traces to a defect or a
platform behaviour that was verified against a live Amazon Managed Grafana
workspace (Grafana 13.2, CloudWatch plugin 12.10.2) and the CloudWatch PromQL
API.

---

## 1. Do not hand-write JSON. Use the generator.

`tools/generate_templates.py` builds every template from Python helpers and then
**lints** the result. The lint fails the build.

```bash
python3 tools/generate_templates.py
```

```
  ec2.json.tpl           vars=2 panels=17 targets=17  [ok]
  ...
done — all templates lint clean
```

The lint catches:

| Check | Why it exists |
|---|---|
| Every target is PromQL (`metricQueryType: 2`) and stores `"type": "promqlQuery"` | The plugin backend routes on `type`. Without it, anything that calls `/api/ds/query` directly (the verifier, alerting, public dashboards) gets HTTP 500 — see §3. |
| Every target embeds `${promql_matchers}` | A panel without it would show every team's resources. |
| No `rate()` / `increase()` | Enriched metrics use delta temporality; those functions assume cumulative counters and return wrong values without an error. |
| No Metrics Insights `sqlExpression` or Math `expression` | One query language per template keeps scoping in one place. |
| Custom variables set `allowCustomValue: false` | Intended to stop a viewer choosing a value outside the list. Untested for URL-supplied values (`?var-<name>=`), so do not rely on it as a security control. |
| `fieldConfig.overrides` present | Required in Grafana 9+. Omit it and axes render but no series are drawn. |
| No `filterByName` transformation | Live-verified to blank every panel (see §7). |

A hand-edited `.tpl` bypasses all of this. If you must hand-edit, re-run the
generator afterwards and reconcile.

---

## 2. The data the templates query

Panels query AWS vended metrics through the CloudWatch data source's **PromQL**
query type. Vended metrics are only visible to PromQL after **OTel enrichment**
(`aws cloudwatch start-otel-enrichment`, which needs resource tags on telemetry,
`aws observabilityadmin start-telemetry-enrichment`). Enrichment republishes
each metric as an OpenTelemetry series with these labels, among others:

| Label | Example | Used for |
|---|---|---|
| `__name__` | `CPUUtilization` | metric |
| `"@instrumentation.@name"` | `cloudwatch.aws/ec2` | source service (EC2 and RDS both publish `CPUUtilization`) |
| original dimensions | `InstanceId="i-0abc"` | per-resource series |
| `"@aws.tag.<key>"` | `"@aws.tag.Application"="payments"` | **application scoping** |
| `"@aws.account"`, `"@aws.region"` | `111122223333`, `us-east-2` | source account and Region; kept through a centralization rule |

Only metrics on AWS's
[supported OTel enrichment list](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-OTelEnrichment-SupportedMetrics.html)
are available. CloudWatch agent metrics (`CWAgent`) are classic custom metrics:
they are not enriched and are not visible to PromQL, which is why the EC2
template has no memory or disk panels.

---

## 3. The target shape

Use `prom_target()` for every metric:

```python
prom_target("A", "AWS/EC2", "InstanceId", "CPUUtilization", "AVG")
```

renders as (indented here):

```promql
histogram_avg(sum by ("InstanceId", "@aws.account", "@aws.region") (
  sum_over_time({__name__="CPUUtilization", "@instrumentation.@name"="cloudwatch.aws/ec2",
                 "InstanceId"!="", "AutoScalingGroupName"="", "ImageId"="", "InstanceType"="",
                 ${promql_matchers}}[300s])))
```

with `"interval": "300s"` (minimum step) and
`"legendFormat": "{{InstanceId}} ({{@aws.account}})"` on the target.

**Store `"type": "promqlQuery"`.** The CloudWatch plugin's backend chooses the
executor from the query's `type` field, not from `metricQueryType`. The browser
query runner sets `type` at run time, so a dashboard opened in a browser works
either way. A stored target sent straight to `/api/ds/query` without `type` is run
as Metrics Insights and fails with a generic 500 (`plugin.requestFailureError`).
This was the cause of the first failed attempt at this design.

**Pick the attribute set, like `SCHEMA()` used to.** One metric is often enriched
under several attribute sets. EC2 `CPUUtilization` exists for `InstanceId` alone
and for combinations with `AutoScalingGroupName`, `ImageId` and `InstanceType`.
Requiring the extra labels to be absent (`"ImageId"=""`) selects the
`InstanceId`-only set so an Auto Scaling instance is not counted several times.
The per-namespace matchers live in `NAMESPACES` in the generator. Check a
metric's real label sets before adding it:

```bash
# instant query against the CloudWatch PromQL API (SigV4, service "monitoring")
{__name__="RequestCount", "@instrumentation.@name"="cloudwatch.aws/elasticloadbalancing"}
```

Observed live:

| Metric | Enriched label sets |
|---|---|
| EC2 (all used here) | `InstanceId` (plus ASG/AMI/type variants for some) |
| RDS | `DBInstanceIdentifier` (plus `DBClusterIdentifier, Role` for Aurora) |
| Lambda | `FunctionName, Resource` (no `FunctionName`-only set) |
| ALB `RequestCount`, host counts | `AvailabilityZone, LoadBalancer, TargetGroup` — no per-load-balancer aggregate |
| ALB `HTTPCode_ELB_5XX_Count`, NLB metrics | `AvailabilityZone, LoadBalancer` |

ALB and NLB share the `cloudwatch.aws/elasticloadbalancing` scope, so the
generator separates them by the `LoadBalancer` prefix (`app/` vs `net/`).

---

## 4. Histograms vs sums

Each enriched metric is one of two OTel instrument types. Add the type to
`METRIC_KINDS` from AWS's supported-metrics list; `prom_target()` refuses a
metric that is not listed.

| Stat | Histogram (`CPUUtilization`, latencies, host counts) | Sum (`NetworkIn`, `Invocations`, `RequestCount`) |
|---|---|---|
| AVG | `histogram_avg(sum by (...) (sum_over_time(sel[w])))` | `avg by (...) (avg_over_time(sel[w]))` |
| MAX | `histogram_quantile(1, sum by (...) (sum_over_time(sel[w])))` | `max by (...) (max_over_time(sel[w]))` |
| MIN | `histogram_quantile(0, ...)` | `min ... min_over_time` |
| SUM | `sum by (...) (histogram_sum(sum_over_time(sel[w])))` | `sum by (...) (sum_over_time(sel[w]))` |

- Plain `avg()` / `max()` on a histogram returns an **empty** result, not an
  error. Use the histogram functions.
- Merging histograms across series (`sum by` before `histogram_avg`) gives a
  correctly weighted average across Availability Zones or Lambda qualifiers.
- Host counts are the exception: two AZs with one healthy host each is two
  hosts, not one. Those metrics are in `SUM_ACROSS_SERIES`, which adds the
  per-series averages instead.
- Percentiles are available (`histogram_quantile(0.99, ...)`); the shipped
  templates keep the Maximum panels they had before.

---

## 5. Scoping lives in `${promql_matchers}`

`${promql_matchers}` is supplied by Terraform (`modules/resource-scope`) and
contains both the tag matcher and the account matcher:

```promql
"@aws.tag.Application"="payments", "@aws.account"=~"${account_id}"
```

or, for `scope_mode = "unscoped"`, only the account matcher. A template never
builds the tag filter itself. `modules/resource-scope` backslash-escapes `\` and
`"` in the tag key and value; its tests include an injection attempt.

**`$account_id`** is a `type: custom` variable whose options are plain 12-digit
account IDs (`${account_id_query}`). "All" resolves to `${account_id_all_value}`,
a regex alternation of the configured accounts (`.+` when none were given).
`allowCustomValue: false` is intended to stop values outside the list. It is untested for
URL-supplied values, so treat the variable as view-scoping, not a boundary.

**`$region`** is the CloudWatch Region the panel's PromQL request goes to. With a
centralization rule, that is the destination Region, which already holds every
source Region's series, distinguished by `@aws.region`.

---

## 6. One application per dashboard

A shared set spanning several applications gets one full set of dashboards per
tag value, all in one folder (`for_each` over `application_tag_values` in
`modules/dashboard-set`). PromQL could match several values with a regex; one
value per dashboard is kept so that every dashboard is scoped to exactly one
application and its title says which. See `docs/MODULE_CONTRACT.md`.

---

## 7. Per-resource breakout is the series, not a filter transform

Each panel returns one series per resource (the `by (<dimension>, ...)` clause),
labelled through `legendFormat`. A user isolates one resource by clicking its
legend entry.

Do **not** add a per-resource dropdown applied through a Grafana `filterByName`
transformation. Live-verified on Amazon Managed Grafana: Grafana does not
interpolate `$variables` inside a transformation's options, so the pattern
arrives as the literal text `"$instance_id"`, matches nothing, and the panel is
permanently blank. `lint()` rejects it.

---

## 8. Distinguish "no data" from "zero"

CloudWatch publishes no datapoint for a counter that did not change, so
`HTTPCode_Target_5XX_Count` has no series while nothing is failing. Set
`no_value`:

```python
stat_panel("HTTP 5XX (target)", 0, y, [...], no_value="0")
timeseries("Replica Lag (s)", 0, y, "s", [...], no_value="no read replica")
```

`no_value` also tells `tools/verify_dashboards.py` to grade the panel as
expected-zero rather than as a defect.

---

## 9. Available template variables

Terraform substitutes these into the `.tpl`. Anything else will fail the render.

| Variable | Example |
|---|---|
| `${title}` | `EC2-team1-payments-us-east-1` |
| `${uid}` | `ec2-team1-payments-us-east-1` |
| `${team_name}` / `${app_name}` | `team1` / `payments` |
| `${region}` | `us-east-1` (default of `$region`) |
| `${regions_csv}` | `us-east-1,eu-west-1` |
| `${account_ids_csv}` | `111122223333,444455556666` |
| `${data_source_uid}` | CloudWatch data source UID |
| `${application_tag_key}` / `${application_tag_value}` | `Application` / `payments` (JSON-escaped) |
| `${scope_mode}` | `tag_filtered` |
| `${promql_matchers}` | `"@aws.tag.Application"="payments", "@aws.account"=~"${account_id}"` (JSON-escaped by `modules/dashboard`) |
| `${account_id_query}` | `111122223333,444455556666` |
| `${account_id_all_value}` | `111122223333\|444455556666` |

**Escaping.** `.tpl` files go through Terraform's `templatefile()`, so a literal
`${...}` that Terraform must not touch has to be written `$${...}` in Terraform
source. `modules/resource-scope` does this for `$${account_id}`. Grafana
variables written without braces (`$region`) need no escaping.

---

## 10. Verify against a real workspace before handing over

```bash
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<service account token>
export VERIFY_ACCOUNT_PROFILES="<other-account-id>=<cli-profile>"   # multi-account only
python3 tools/verify_dashboards.py            # 3h window
python3 tools/verify_dashboards.py --hours 24 # sparse metrics
```

The verifier executes each panel's **stored** target with variables resolved the
way Grafana resolves them on load, then checks every returned series against the
Resource Groups Tagging API in that series' own account and Region. A series from
an account with no profile mapping is reported as unverified, not as clean.

---

## 11. Adding a new template

1. Confirm every metric is on the OTel enrichment supported-metrics list, and
   check its real label sets (§3).
2. Add its namespace to `NAMESPACES` (scope and attribute-set matchers) and each
   metric to `METRIC_KINDS`.
3. Write `build_<service>()` in `tools/generate_templates.py` using
   `prom_target()`, and register it in `TEMPLATES`.
4. Add the service key to `service_template_map` in `modules/dashboard/main.tf`.
5. Run the generator, then the verifier against a workspace with real tagged
   resources.

Standard templates first, custom metrics second. A custom metric only becomes
PromQL-queryable when it is sent through the OTLP endpoint; adding it to a
standard template changes it for every team consuming that template.
