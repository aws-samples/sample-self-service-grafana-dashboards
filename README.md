# Dashboard Factory — Self-Service Grafana Dashboards on AWS

> **Disclaimer**: This repository contains sample code for demonstration and educational
> purposes. It is **not** intended for production use without additional security review,
> testing and hardening for your environment. See [SECURITY.md](SECURITY.md) for known
> security considerations and production hardening recommendations.

Provision governed, standardised Grafana dashboards for application teams
**as code**, against your existing Grafana instance and Amazon CloudWatch setup.
Built on Terraform. AWS-native throughout.

![Architecture overview: requests become one tfvars file each, Terraform applies them against one shared Amazon Managed Grafana instance holding Platform, Teams, and Shared folders that all point at one CloudWatch data source. Every panel is a tag-scoped PromQL query against a CloudWatch centralization destination account, into which a centralization rule copies OTel-enriched metrics from several accounts and Regions.](assets/architecture-overview.png)

---

## The two questions this codebase answers

**1. How do many teams deploy and manage their own dashboards, safely, at
scale — without a platform team becoming a bottleneck or a single point of
failure?**
One shared set of Terraform modules and dashboard templates; one Terraform
state **per dashboard set**; one Grafana folder per team/application, with
folder permissions bound to the team's SSO group. Onboarding a team is a
configuration change, not a code change. See
[Core concepts](#core-concepts).

**2. How does a team see only its own application's data, when every team
queries the same shared CloudWatch data source?**
Each team's application **tag** (key and value are both variables) is
rendered into every panel's PromQL selector as a label matcher
(`"@aws.tag.Application"="payments"`), evaluated by CloudWatch at the moment
the panel renders — no resolve step, no committed resource-ID file. The tag
labels come from CloudWatch OTel enrichment of AWS vended metrics, and a
CloudWatch centralization rule brings every account's and Region's metrics
into one destination account. This is a *view-scoping* mechanism on a shared
data source, not a tenant security boundary: anyone who can query the data
source (Explore, panel edit, or editing the `$account_id` URL variable) can
see any metric the data source role can read. Access to dashboards is
controlled by Grafana folder permissions (see
[Dashboard placement](#dashboard-placement-team-platform-shared)); if teams
must be prevented from seeing each other's metrics, give each team its own
data source / IAM role or its own Grafana workspace. See
[How isolation works](#how-isolation-works) and SECURITY.md → "Trust
boundary".

---

## Is this different from what AWS already publishes?

Checked before building this: AWS Prescriptive Guidance's patterns for
Amazon Managed Grafana and cross-account CloudWatch monitoring cover setting
those services up, not provisioning dashboards for many
teams as code. The AWS blog "Deploy Multi-Account Amazon CloudWatch
Dashboards" auto-populates **native CloudWatch** dashboard widgets on tag
change — a different tool and a different mechanism (Lambda + SSM +
CloudFormation StackSets), solving "keep one dashboard populated," not
"let hundreds of teams self-serve their own isolated, access-controlled
dashboards." Nothing found combines this repo's specific mechanism: query-time
tag scoping on one shared Grafana data source, a
one-request-one-file-one-Terraform-state scaling model, and a three-tier
RBAC placement model.

---

## Prerequisites — this code does NOT provision these for you

| Prerequisite | Why it's a prerequisite, not a feature |
|---|---|
| A running Grafana instance: **Amazon Managed Grafana on Grafana 13 or later** (self-managed: CloudWatch plugin 12.10.0 or later) | This code provisions folders, dashboards, and permissions *inside* an existing Grafana instance, and every panel uses the CloudWatch data source's PromQL query type, which needs that version. See [Set up Amazon Managed Grafana](https://docs.aws.amazon.com/grafana/latest/userguide/getting-started-with-AMG.html). |
| A CloudWatch data source already configured in that Grafana instance | Default behaviour here is to **attach** to it, never create a competing one, unless you explicitly opt in (see `manage_data_source` below). Point it at the account and Region that hold the metrics (the centralization destination). |
| **Grafana teams, members and roles** | This code grants folder permissions to teams that already exist. Creating teams, adding users and setting their roles stay with your identity setup; see [Full prerequisites](#full-prerequisites).|
| **OTel enrichment** and **resource tags on telemetry**, in every account and Region whose resources you chart | Enrichment republishes AWS vended metrics as OpenTelemetry series carrying the resource's tags as `@aws.tag.<key>` labels. Without it, a correctly tagged resource returns no series at all. See [AWS vended metrics in OpenTelemetry format](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-OTelEnrichment.html). |
| (For multi-account / multi-Region) a **CloudWatch metrics centralization rule** | Copies metrics from source accounts and Regions into one destination account in your AWS Organization. See [Cross-account cross-Region metrics centralization](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatchMetrics_Centralization.html). Single-account use works without one. |
| A tagging convention for "which application owns this resource" | Any tag key works — this module's default is `Application`. |
| Terraform >= 1.11.0, and an S3 bucket for state | S3-native locking (`use_lockfile`) — no DynamoDB table needed. |

This repo is the provisioning layer on top of those — it does not replace
any of them.

---

## Contents

```
dashboard-factory/
├── modules/                       SHARED LOGIC — one implementation, one place to fix
│   ├── platform-stack/            shared folders + data source (apply once)
│   ├── dashboard-set/             ONE dashboard set: folder + dashboards + RBAC + scope
│   ├── folder/  dashboard/  rbac/  data-source/  resource-scope/    primitives
│
├── templates/
│   ├── AUTHORING_GUIDE.md         READ THIS before editing a template
│   └── reference_templates/       ec2 / rds / lambda / alb-nlb .json.tpl
│                                  (4 samples — the pattern extends to any service)
│
├── platform/                      ROOT MODULE — apply once
├── dashboard-set/                 ROOT MODULE — apply once per dashboard set
├── requests/                      EMPTY skeleton — real requests go here
│   ├── teams/  platform/  shared/
├── backend.hcl                    state storage settings (no key)
├── shared.auto.tfvars             environment-wide values
│
├── examples/requests/             WORKED SAMPLES — never applied directly
│   └── teams/  platform/  shared/
│
├── scripts/
│   ├── new_request.py             render + VALIDATE a request file
│   ├── onboard_team.py            scripted end-to-end team onboarding
│   ├── check_folder_nesting.sh    determine nested vs flat BEFORE first apply
│   └── test_new_request.sh       intake validation self-test
│
├── tools/
│   ├── generate_templates.py      generate + LINT all templates
│   ├── verify_dashboards.py       execute panels + assert isolation
│   └── reconcile_folder_permissions.py   fix non-converged folder permissions
│
├── docs/
│   ├── OPERATIONS_GUIDE.md        day-to-day operations
│   └── MODULE_CONTRACT.md         request specification (the decision table)
└── modules/dashboard-set/tests/   36 contract tests, seconds, no AWS calls
```

There is deliberately **no** single `main.tf` listing every dashboard. See below.

## Core concepts

### Scale model: one set, one file, one state

A "dashboard set" is one team's dashboards, one platform view, or one shared view.
Each set is:

- **one request file** under `requests/`
- **one Terraform state**, keyed by set
- provisioned by the same `dashboard-set` root module, which never grows

An estate with hundreds or thousands of dashboards needs this. A single
root module holding a map of every set would mean one state that every
request serialises against, a plan that touches every team's dashboards on
every change, and one bad request blocking everyone.

It also matters for automation. Adding a set is **appending a file**, which is a
safe operation for a pipeline. Editing a shared `teams` map is not — at hundreds of
requests a year it eventually clobbers another team's entry or loses a change to a
merge conflict.

```bash
cd dashboard-set

terraform init -reconfigure \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/teams/team-alpha-payments.tfstate"

terraform apply \
  -var-file=../shared.auto.tfvars \
  -var-file=../requests/teams/team-alpha/payments.tfvars \
  -var="team_folder_uid=<this team's folder UID, from the platform stack output>"
```

### Request flow

```
Request arrives (ticket, form, catalog item — your choice of intake)
   -> scripts/new_request.py validates it, writes requests/<placement>/<key>.tfvars
   -> terraform plan against the dashboard-set module
        -> reviewable: shows exactly what will be created
   -> terraform apply -> provisioned
```

This repo intentionally does not ship a specific CI/CD pipeline implementation —
the mechanics above work the same from a workstation, a GitHub Actions
workflow, AWS CodePipeline, or any other CI/CD tool. Wire the three steps
above (validate → plan → apply) into whichever system you already use;
nothing in the Terraform changes based on the trigger.

Intake validation lives in `scripts/new_request.py` and mirrors the module's
preconditions, so a bad request fails at intake with an actionable message rather
than at apply time with a Terraform type error. Self-test:

```bash
./scripts/test_new_request.sh
```

## Dashboard placement: team, platform, shared

Not every dashboard belongs to one application team. Three placements exist, and
the choice determines both where the dashboard lives and how it is scoped.

By default, `Platform/`, `Templates/`, `Teams/`, and `Shared/` are created at
the Grafana organisation root. Set `root_parent_folder_uid` on the platform
stack to nest all four inside an existing folder instead — see
[HOW_TO_USE.md's nesting section](HOW_TO_USE.md#should-the-whole-hierarchy-nest-under-an-existing-folder)
for the permission check to run first; nesting under a folder with broader
access than the two platform-operator teams would otherwise defeat the
isolation described below.

| | `Teams/<team>-<app>/` | `Platform/<set>/` | `Shared/<set>/` |
|---|---|---|---|
| **For** | One application, one team | Estate-wide operations | Several applications, several teams |
| **Variable** | `teams` | `platform_dashboards` | `shared_dashboards` |
| **Scope** | one tag value | unscoped (or a defined group) | union of member applications |
| **Read access** | owning team only | org-wide by default | **explicit team list, never org-wide** |
| **Owner** | the app team | the platform team | programme or value-stream owner |
| **Example** | `EC2-team-alpha-payments` | `Estate Health` | `Order to Cash` |

### Choosing

- One team needs it → **team folder**.
- Everyone needs it and it aggregates the whole estate → **`Platform`**.
- Named teams need a view across named applications → **`Shared`**.

The two mistakes to avoid, both of which look fine in a plan diff:

- **An estate view in a team folder.** Only that team can open it, which defeats
  the purpose.
- **A shared dashboard with org-wide read.** It carries several applications' data
  on one page, so org-wide read hands every team a cross-application view they
  were never entitled to. The `rbac` module fails the plan if a shared set grants
  no team access at all, since that is nearly always a forgotten team ID.

`terraform output placement_summary` prints where everything landed and how each
set is scoped — worth reading after every apply.

### Samples

Worked, realistic examples live under `examples/requests/` — copy one in,
rename it, and edit the values (or generate a fresh one with
`scripts/new_request.py` instead of copying by hand):

```hcl
# examples/requests/platform/estate-health.tfvars.example
set_key     = "estate-health"
placement   = "platform"
folder_name = "Estate Health"

team_name = "platform"
app_name  = "estate"

services    = ["ec2", "rds", "lambda", "alb"]
account_ids = ["111122223333", "444455556666"]
region      = "us-east-2"

scope_mode    = "unscoped"   # aggregating across applications is the point
org_wide_read = true
```

A platform view limited to a **defined group** of applications rather than the whole
estate — the case that needs list-valued tag scoping:

```hcl
# examples/requests/platform/tier1-services.tfvars.example
set_key                = "tier1-services"
placement              = "platform"
folder_name            = "Tier-1 Services"
services               = ["ec2", "rds", "alb"]
scope_mode              = "tag_filtered"
application_tag_values = ["payments", "checkout", "inventory"]
org_wide_read          = true
```

This does NOT produce one query matching all three tags. `modules/dashboard-set`
creates one full set of dashboards PER tag value, all in the "Tier-1 Services"
folder, so each dashboard is scoped to exactly one application and says which. See
[How isolation works](#how-isolation-works) and `docs/MODULE_CONTRACT.md`.

More samples: `examples/requests/teams/`, `examples/requests/shared/`.

## How isolation works

### How the tag scopes a query

Every panel is one PromQL query through the CloudWatch data source's PromQL
query type, against OTel-enriched AWS vended metrics. The application tag and
the account filter are label matchers in the selector (CPU, average, shown
indented):

```promql
histogram_avg(sum by ("InstanceId", "@aws.account", "@aws.region") (
  sum_over_time({__name__="CPUUtilization",
                 "@instrumentation.@name"="cloudwatch.aws/ec2",
                 "InstanceId"!="", "AutoScalingGroupName"="", "ImageId"="", "InstanceType"="",
                 "@aws.tag.Application"="payments",
                 "@aws.account"=~"$account_id"}[300s])))
```

The `by (...)` clause produces one series per resource, labelled with its
source account and Region. No resolve step, no committed resource-ID file — a
newly tagged resource appears on the next dashboard refresh.

Enriched metrics come in two OTel instrument types, and the query shape
follows the type. Histograms (`CPUUtilization`, latencies, host counts) use
`histogram_avg` / `histogram_quantile`; sums (`NetworkIn`, `Invocations`,
`RequestCount`) use `*_over_time`. Both use delta temporality, so `rate()` and
`increase()` would give wrong answers; `tools/generate_templates.py` lints for
them.

### Across accounts and Regions

A CloudWatch metrics centralization rule copies metrics from source accounts
and Regions into one destination account. The enrichment labels survive the
copy, so one query in the destination Region returns every source's series,
with `@aws.account` and `@aws.region` telling them apart. Verified live for
this repo: one dashboard in the destination (`us-east-1`) showed a tagged
instance from the destination account and one from a second account in
`us-east-2`, and nothing else.

- **Accounts:** every dashboard carries an `$account_id` dropdown ("All" or
  one account) seeded from the request's `account_ids`. Values are plain,
  validated account IDs, and the variable sets `allowCustomValue: false`,
  which is meant to stop a viewer choosing a value outside the list. This
  sample has not tested whether a hand-edited `?var-account_id=` URL is
  refused, so treat the variable as view-scoping, like the tag filter.
- **Regions:** `$region` picks which CloudWatch Region is queried. With a
  centralization rule, that is the destination Region and it covers every
  source Region. Without one, `$region` switches between Regions.

### Scope modes

| Mode | Behaviour | Use for |
|---|---|---|
| `tag_filtered` | Tag matcher in every panel's PromQL selector, evaluated at query time. | **Default.** All application teams. |
| `unscoped` | No tag matcher; every resource the account filter allows. | Estate-wide operational views only. |

### The tag key is a variable

`application_tag_key` defaults to `Application`, set per environment in
`shared.auto.tfvars`. Change it in one place and every dashboard's query
and its on-dashboard scope note all follow. Pick any key that matches your
organization's existing tagging convention — the important part is
consistency, not the specific string.

### Prerequisite: OTel enrichment in every source account and Region

Tag labels exist only on OTel-enriched metrics. Enrichment is per account and
per Region and needs resource tags on telemetry first:

```bash
aws observabilityadmin start-telemetry-enrichment   # resource tags on telemetry
aws cloudwatch start-otel-enrichment                # vended metrics -> OTel, with tag labels
aws cloudwatch get-otel-enrichment                  # expect "Running"
```

An account or Region without it returns no series for a correctly tagged
resource, which looks the same as a missing tag. See `HOW_TO_USE.md`.

Each dashboard also carries a scope note panel stating the tag key and value, so
"why is host X missing?" starts by checking the tag, not by filing a ticket.

---

## Full prerequisites

| Requirement | Detail |
|---|---|
| Terraform | >= 1.11.0 (S3-native state locking via `use_lockfile`) |
| Grafana provider | ~> 4.49 |
| Grafana API token | Service account with Admin role |
| Grafana teams | Two platform teams (admin and operations) plus one per consuming team, backed by an SSO/IdP group. Use each team's numeric `id`, not its `uid`. List only consuming teams in `team_names`; the admin and operations teams get access to every folder through `admin_team_id` and `bau_team_id` |
| Grafana users and roles | Users added to their team. Dashboard consumers need the Viewer role. With IAM Identity Center authentication, set the role when you assign users or groups to the workspace in the Amazon Managed Grafana console. With SAML authentication, the role comes from your identity provider's role attribute, matched against the Admin and Editor role values in the workspace's SAML configuration; users who match neither become Viewers |
| Amazon Managed Grafana version | 13 or later (PromQL query type). Self-managed: CloudWatch plugin 12.10.0 or later |
| **A CloudWatch data source already configured in Grafana** | The default is to attach to it (`manage_data_source = false`) — see [How isolation works](#how-isolation-works). Know its UID before you apply |
| OTel enrichment + resource tags on telemetry | In every source account and Region — see [above](#prerequisite-otel-enrichment-in-every-source-account-and-region) |
| CloudWatch metrics centralization rule | Only for multi-account / multi-Region. Created from the Organizations management account or a delegated administrator |
| IAM role (only if `manage_data_source = true`) | Only needed if you opt into creating a new, dedicated data source instead of attaching to the existing one |
| CI/CD system of your choice | Optional but recommended — see [Request flow](#request-flow) |

### IAM permissions

Grafana data source role (in the account that holds the metrics, read-only) —
**only required if `manage_data_source = true`**; not needed when attaching to
an existing data source (the default). PromQL queries need exactly two
actions ([IAM permissions for PromQL](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-PromQL.html#CloudWatch-PromQL-IAM)).
This sample was tested with them on `"Resource": "*"`; narrower resource
scoping was not tested:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "PromQLRead",
      "Effect": "Allow",
      "Action": ["cloudwatch:GetMetricData", "cloudwatch:ListMetrics"],
      "Resource": "*"
    }
  ]
}
```

Only add
`logs:*` or `cloudwatch:DescribeAlarms` if you add Logs or alarm panels
yourself, and scope them — e.g.
`arn:aws:logs:<region>:<ACCOUNT_ID>:log-group:<prefix>*` and
`arn:aws:cloudwatch:<region>:<ACCOUNT_ID>:alarm:*`.

---

## Module contract

`docs/MODULE_CONTRACT.md` specifies what a valid dashboard-set request is: every
combination of placement, scope mode and access fields is either valid and covered
by a test, or rejected with a message.

Governing rule: **no input is ever silently ignored.**

```bash
cd modules/dashboard-set && terraform init && terraform test
# 36 cases, seconds, no AWS or Grafana calls
```

Across all four modules there are 56 cases: `dashboard-set` 36, `resource-scope` 12, `folder` 4 and `platform-stack` 4. Run `terraform test`
in each module's directory.

This matters for ongoing maintenance: module correctness is provable
without a live apply to a real workspace — no cost, no AWS account needed,
and nobody skips a check that takes seconds.

## Verification

```bash
python3 tools/generate_templates.py            # regenerate + lint templates

export GRAFANA_HOST=<your-dev-grafana-host>
export GRAFANA_TOKEN=<service account token>
python3 tools/verify_dashboards.py             # execute stored panels + check isolation
```

`verify_dashboards.py` executes each panel's **stored** target with variables
resolved the way Grafana resolves them on load; substituting variables by hand
cannot detect an interpolation failure. For each tag-scoped panel, it checks
every returned series against the Resource Groups Tagging API in that series'
own account and Region, and reports a scope leak for any series whose resource
doesn't carry the panel's tag value. Series from your default credentials'
account need nothing extra. Map other accounts to CLI profiles with
`VERIFY_ACCOUNT_PROFILES="<account-id>=<profile>,..."`, or their series are
reported as unverified. Unscoped panels aren't checked.

It runs with the token in `GRAFANA_TOKEN`, normally the Admin service account
token, so it confirms what each dashboard shows. To confirm who can open it,
sign in as a Viewer who is a member of one team and open another team's
dashboard URL; Grafana should refuse it.

---

## Architecture rules (non-negotiable)

- Grafana is **visualisation only**. It does not alert, create incidents, or route
  notifications — pair it with CloudWatch Alarms for that.
- The CloudWatch centralization destination account (or a single account, if
  you're not multi-account) is the single aggregation point for the CloudWatch
  data this platform queries.
- All dashboard provisioning goes through Terraform. No manual dashboard creation.
- The CloudWatch data source is **attached, not created, by default**
  (`manage_data_source = false`) — this repo assumes your Grafana instance
  already has one configured, and does not provision a competing one unless you
  explicitly opt in. When it *is* opted in, Grafana authenticates to AWS with STS
  AssumeRole. No static access keys in production either way.

---

## Extending this pattern

**Adding a service template.** See `templates/AUTHORING_GUIDE.md`. The 4
shipped samples (EC2, RDS, Lambda, ALB/NLB) are a deliberately small
starting set, not a limit — the pattern (one `build_<service>()` function,
one `.json.tpl`, one `service_template_map` entry) extends to any
CloudWatch-metric-emitting AWS service.

**Adding a non-CloudWatch data source** (e.g. OpenSearch/Elasticsearch,
Prometheus). Real, but not a trivial extension: every shipped template's
isolation runs through `modules/resource-scope`, which emits PromQL label
matchers for CloudWatch's enrichment labels (`@aws.tag.<key>`,
`@aws.account`). A different data source needs its own scoping module
emitting that data source's native filter syntax (e.g. a Lucene fragment for
OpenSearch) — `${promql_matchers}` is specific to CloudWatch's label names, not a generic "whatever this panel's data source
happens to be" mechanism. Get the real index pattern / label schema and the
exact field carrying your application tag in that system FIRST — guessing
either ships a dashboard that provisions cleanly but returns zero rows on
every panel.

**Triggering this from a pipeline.** The validate -> plan -> apply flow in
[Request flow](#request-flow) works unchanged behind any CI/CD tool.
`examples/cicd/` has a worked, illustrative AWS CodeBuild buildspec for
teams standardizing on AWS-native CI/CD — not deployed or wired into
anything here, a starting point to adapt.

**Catching a bad request before `terraform plan`.** `examples/policy-as-code/`
has an OPA/Rego translation of `docs/MODULE_CONTRACT.md`, runnable as a
pre-commit hook or a required PR check against any changed file under
`requests/` — additive to, not a replacement for, intake validation and the
module's own preconditions.

---

## References

- [Getting Started](GETTING_STARTED.md) — deploy your first dashboard set end to end
- [How-To guide](HOW_TO_USE.md) — full setup, step by step
- [Operations Guide](docs/OPERATIONS_GUIDE.md) — day-to-day operations
- [Module Contract](docs/MODULE_CONTRACT.md) — the request specification and its tests
- [Template Authoring Guide](templates/AUTHORING_GUIDE.md)
- [Terraform Grafana Provider](https://registry.terraform.io/providers/grafana/grafana/latest/docs)
- [Query metrics with PromQL in CloudWatch](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-PromQL.html)
- [AWS vended metrics in OpenTelemetry format](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-OTelEnrichment.html)
- [Cross-account cross-Region metrics centralization](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatchMetrics_Centralization.html)
- [Using the PromQL query option in Amazon Managed Grafana](https://docs.aws.amazon.com/grafana/latest/userguide/CloudWatch-using-promql.html)

## Security

See [SECURITY.md](SECURITY.md) for the production hardening guide, known security
considerations and the trust-boundary explanation, and
[CONTRIBUTING](CONTRIBUTING.md#security-issue-notifications) for how to report a
vulnerability.

## License

This library is licensed under the MIT-0 License. See the LICENSE file.
