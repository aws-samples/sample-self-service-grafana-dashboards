# Operations Guide

Everything needed to run this platform day to day, once it's deployed.
[GETTING_STARTED.md](../GETTING_STARTED.md) and [HOW_TO_USE.md](../HOW_TO_USE.md)
cover first-time setup; this document covers what happens afterward.

If you read one thing, read [The mental model](#the-mental-model). Nearly
every question about this repository answers itself once that's clear.

---

## Contents

1. [The mental model](#the-mental-model)
2. [Repository layout](#repository-layout)
3. [Fulfilling a dashboard request](#fulfilling-a-dashboard-request)
4. [The three placements](#the-three-placements)
5. [How data isolation works](#how-data-isolation-works)
6. [Always verify folder permissions after an apply](#always-verify-folder-permissions-after-an-apply)
7. [Troubleshooting](#troubleshooting)
8. [Authoring and changing templates](#authoring-and-changing-templates)
9. [The module contract, and how to test a change](#the-module-contract-and-how-to-test-a-change)

---

## The mental model

Three ideas, and everything else follows.

**1. One dashboard set = one file = one Terraform state.**
A "set" is one team's dashboards, one platform-wide view, or one shared
view. Adding a set means adding a file under `requests/`. No shared
Terraform is edited, ever.

This is what makes the platform scale: requests apply concurrently, one
broken request blocks only itself, and a plan shows only that request's
dashboards. It's also what makes automation safe — appending a file is a
safe thing for any intake process to do; editing a shared map is not.

**2. Every team queries the SAME CloudWatch data source.**
There's one data source attached to this Grafana instance (pointed at the
CloudWatch centralization destination account, or a single account), so
there's no data-source boundary to rely on. View scoping has to happen
*inside the query*. That's what the application tag does.

**3. Access and data are two separate controls, and you need both.**
Folder permissions decide who can **open** a dashboard. The tag scope
filter decides what **data** it returns. Permissions don't filter metrics,
and query scoping doesn't stop somebody browsing to another folder.

---

## Repository layout

```
.
├── modules/                       SHARED LOGIC — you rarely change this
│   ├── platform-stack/            shared folders + data source (applied once)
│   ├── dashboard-set/             ONE dashboard set: folder + dashboards + RBAC
│   └── folder/ dashboard/ rbac/ data-source/ resource-scope/   primitives
│
├── templates/                     DASHBOARD JSON — you own this
│   ├── AUTHORING_GUIDE.md         read before editing any template
│   └── reference_templates/       *.json.tpl
│
├── backend.hcl                    state storage settings (no key)
├── shared.auto.tfvars             estate-wide values: tag key, team IDs, data source UID
├── platform/                      ROOT MODULE — apply once
│   └── platform.auto.tfvars
├── dashboard-set/                 ROOT MODULE — apply once per request
├── requests/                      EMPTY skeleton — new requests get added here
│   ├── teams/
│   ├── platform/
│   └── shared/
│
├── examples/requests/             worked samples — copy, rename, never apply as-is
│
├── scripts/
│   ├── new_request.py             render + VALIDATE a request file
│   ├── onboard_team.py            scripted: register a team + its first set
│   └── test_new_request.sh        intake validation self-test
│
└── tools/
    ├── generate_templates.py      generate + LINT all templates
    ├── verify_dashboards.py       execute panels + assert isolation
    └── reconcile_folder_permissions.py   fix drifted folder permissions (see below)
```

Note what's **not** here: no single `main.tf` listing every dashboard.
That's deliberate — see idea 1 above.

---

## Fulfilling a dashboard request

Whatever your intake process looks like — a ticket, a form, a chat
message — it needs to end up as one file under `requests/`, written by
`new_request.py` rather than by hand so a bad request fails here, with a
message naming the field to fix, instead of later as a Terraform error.

```bash
python3 scripts/new_request.py \
  --placement team \
  --team-name team-alpha --app-name payments \
  --services ec2,rds \
  --account-ids 111122223333,444455556666 \
  --region us-east-2 \
  --application-tag-values payments \
  --owner-team-id 14
```

Apply directly — there's no resolve step. Every panel's PromQL selector
carries the tag as a label matcher, evaluated at query time, so a newly
tagged resource appears on the next dashboard refresh with no
re-provisioning needed:

```bash
cd dashboard-set
terraform init -reconfigure \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/teams/team-alpha-payments.tfstate"

terraform apply \
  -var-file=../shared.auto.tfvars \
  -var-file=../requests/teams/team-alpha/payments.tfvars \
  -var="team_folder_uid=<from: terraform output -json team_root_folder_uids, in platform/>"
```

**Read the `scope` output afterward** to confirm the tag key and value in
scope. If a dashboard comes up empty, check the tag on the target
resources first, then confirm OTel enrichment is running in that
resource's account and Region, and that the centralization rule covers it
(see HOW_TO_USE.md, "Before you begin") — that's
far cheaper than waiting for a report of an empty dashboard.

For automating this intake → plan → apply sequence behind whatever
ticketing or CI/CD system you already run, see README.md's note on the
automation pattern — this repository intentionally ships the Terraform and
scripts only, so it stays usable regardless of which pipeline tool fronts it.

### Intake fields

| Field | Required | Notes |
|---|---|---|
| Placement | Yes | `team`, `platform` or `shared` |
| Team name | Yes | lowercase-hyphenated; becomes the folder prefix |
| Application name | Yes | lowercase-hyphenated |
| Dashboards | Yes | from the services with a template: `ec2 rds lambda alb` |
| AWS account IDs | Yes | 12 digits; populates the account selector |
| Region | Yes | default for the region selector |
| Application tag value(s) | Yes for team/shared | what scopes the data |
| Grafana team ID | Yes for team | who can open the folder |
| Folder title | Yes for platform/shared | e.g. `Estate Health` |
| Custom metrics | No | handled as manual effort, outside the standard templates |

> Offer **constrained selection**, not free text, for the dashboards
> field. Requesting teams generally don't know which CloudWatch metrics
> exist for the services they run, so a form accepting arbitrary metric
> names produces unbuildable requests.

> A team request **must** carry a Grafana team ID. Without it the folder
> is created but nobody on the requesting team can open it — a silent
> failure that surfaces later as a support ticket. Both the generator and
> the Terraform module reject the request instead.

---

## The three placements

| | `Teams/<team>/<app>/` | `Platform/<set>/` | `Shared/<set>/` |
|---|---|---|---|
| For | one application, one team | estate-wide operations | several applications, several teams |
| Request dir | `requests/teams/` | `requests/platform/` | `requests/shared/` |
| Scope | one tag value | unscoped, or a defined group | union of member applications |
| Read access | owning team only | org-wide by default | **explicit team list, never org-wide** |
| Owner | the app team | the platform team | a programme or value-stream owner |

**Choosing:** one team needs it → team folder. Everyone needs it and it
aggregates the estate → `Platform`. Named teams need a view across named
applications → `Shared`.

Two mistakes, both of which look fine in a plan:

- **An estate view in a team folder.** Only that team can open it. This is
  a placement error, not a permissions error — widening the team folder's
  permissions to compensate would expose that team's other dashboards too.
- **A shared dashboard with org-wide read.** It carries several
  applications' data on one page, so org-wide read hands every team a
  cross-application view they were never entitled to. The module fails the
  plan if a shared set grants no team access at all, since that's nearly
  always a forgotten team ID.

A dashboard with no application dimension (for example, one covering
account-wide security findings or network health) belongs at platform
level, not in a team folder — there's nothing to tag-scope it by, so
forcing it into a team folder either blanks every panel or silently drops
the isolation it was meant to have.

---

## How data isolation works

Every panel is one PromQL query against OTel-enriched AWS vended metrics,
with the application tag and account filter as label matchers:

```promql
histogram_avg(sum by ("InstanceId", "@aws.account", "@aws.region") (
  sum_over_time({__name__="CPUUtilization", "@instrumentation.@name"="cloudwatch.aws/ec2",
                 "InstanceId"!="", "@aws.tag.Application"="payments",
                 "@aws.account"=~"$account_id"}[300s])))
```

`by (...)` gives one series per resource, labelled with its source account
and Region. No resolve step, no committed resource-ID file.

**Why this works across accounts and Regions:** a CloudWatch metrics
centralization rule copies each source account's enriched metrics into the
destination account, keeping the `@aws.tag.*`, `@aws.account` and
`@aws.region` labels. One query in the destination Region sees all of them.

**Per-resource breakout is the series, not a drill-down dropdown.**
Every panel already returns one series per resource, labelled with the
resource ID and account. A user isolates one resource by clicking its legend entry (Grafana's
built-in solo-series control) — no extra variable or transform involved,
so there's nothing that could pull in another application's data.

A per-resource drill-down **variable** (e.g. `$instance_id`) applied as a
Grafana `filterByName` transform on top of the query results is a known
dead end: against a real Grafana workspace, the transform's pattern
receives the literal unresolved text `"$instance_id"` rather than the
selected value, so every series is filtered out and the panel renders
permanently blank regardless of whether the underlying CloudWatch data is
correct. See `templates/AUTHORING_GUIDE.md` for the full finding —
`generate_templates.py`'s `lint()` fails the build if `filterByName` ever
appears in a panel's transformations.

**Prerequisite: OTel enrichment.** A resource's tags appear on its
metrics only when resource tags on telemetry and OTel enrichment are both
enabled in that account and Region — opt-in, not automatic. Without them, a
correctly tagged resource returns zero series. See HOW_TO_USE.md, "Before
you begin."

---

## Always verify folder permissions after an apply

**A successful `terraform apply` is not proof that folder permissions
were applied.** Treat permissions as unverified until you've read them
back.

Amazon Managed Grafana's access-control API does not reliably persist
`grafana_folder_permission` writes. Terraform can report the resource as
applied and record every grant in state, while a later read returns only
a subset, or nothing. `terraform plan` then correctly reports the resource
as drifted on the next run. Re-applying often fixes it, but convergence
isn't guaranteed on the first retry.

### Why this is not cosmetic

A dropped grant fails in both directions, and neither is visible in the
UI without looking:

- **Fails closed** — losing a team grant locks that team out of its own
  folder.
- **Fails open** — losing a grant on a **container** folder (`Teams/`,
  `Shared/`) restores Grafana's creation defaults of `Viewer=View` and
  `Editor=Edit`. Because nested folders inherit, that silently gives every
  signed-in user read access to every team's dashboards.

The fail-open case is the dangerous one and it's easy to miss: the team
folder's own grant list still looks correct, because the over-share is
inherited from above.

### What to do after every apply

1. Re-run `terraform plan`. If any `grafana_folder_permission` resource
   shows as changed, apply again and re-plan. Repeat until the plan is
   clean.
2. Read the permissions back and confirm the tree is what you expect,
   including that no container folder carries an `org-role:Viewer` or
   `org-role:Editor` grant.
3. If a resource won't converge after a few rounds, reconcile it over the
   REST API, which tends to persist reliably where the provider's write
   does not:

```bash
cd dashboard-set     # or platform/ — whichever stack's state you're reconciling
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<service account token>

python3 ../tools/reconcile_folder_permissions.py --dry-run   # show differences
python3 ../tools/reconcile_folder_permissions.py             # apply them
```

It reads the intended grants from **Terraform's own state** and writes
exactly those, so it can't invent access: anything the modules don't
declare is not written, and would be reverted by the next apply anyway. It
re-reads each folder afterward and exits non-zero if any folder still
disagrees.

Then re-run `terraform plan` — it should be clean, because state and
Grafana now match.

### Run this on a schedule, not only when someone notices

The fail-open direction above (a dropped grant on a container folder
silently handing every signed-in user read access to every team's
dashboards) is exactly the kind of thing worth catching on a cadence
rather than by report. `scripts/scheduled_checks.sh` wraps the
reconciliation step above together with `tools/verify_dashboards.py`'s
dashboard scope check into one command with a single pass/fail exit
code, meant to be pointed at by whatever scheduler you already have
(EventBridge Scheduler -> CodeBuild/Lambda, a cron job, a scheduled CI
job):

```bash
cd dashboard-set   # after terraform init -reconfigure against the state you want to check
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<service account token>
../scripts/scheduled_checks.sh
```

It checks ONE Terraform working directory's state — see the script's own
header comment for how to extend this to every dashboard set you've
provisioned, since this repository has no single manifest of that to loop
over automatically.

> Don't hand-write these grants with `curl`. If you must, note the
> endpoint takes **numeric** permission levels (`1`=View, `2`=Edit,
> `4`=Admin) and that a POST **replaces** the folder's entire grant list —
> so a partial list silently removes the grants you left out. Sending the
> strings `"View"`/`"Edit"`/`"Admin"` fails with an unhelpful
> `400 bad request data`.

> Reading a folder's permission list is necessary but not sufficient: it
> doesn't show what a user can reach through inheritance. `scheduled_checks.sh`
> confirms that the grants match Terraform state and that each dashboard shows
> only its own application's resources. To check what a Viewer can reach, use
> a temporary Viewer service account that isn't in any team:

> 1. In Grafana, choose **Administration** → **Users and access** →
   **Service accounts**, create a service account with the **Viewer** role,
   and add a token.
> 2. List the dashboards that account can see:
```bash
curl -s -H "Authorization: Bearer <viewer-service-account-token>" \
  "https://<your-grafana-host>/api/search?type=dash-db" | python3 -m json.tool
```
>3. Check the `folderTitle` of each result. Nothing from the `Teams` or
   `Shared` folders should appear. Platform dashboard sets with
   `org_wide_read = true` are expected to.
>4. Delete the service account when you're done.

---

## Troubleshooting

### A dashboard is empty

Check the **scope note panel** at the top of the dashboard first. It
states the tag key and value the dashboard is filtered by.

```bash
cd dashboard-set
terraform init -reconfigure -backend-config=../backend.hcl \
  -backend-config="key=grafana/teams/team-alpha-payments.tfstate"
terraform output scope
```

`scope` shows the tag key and value each dashboard matches. Then:

| Symptom | Likely cause | Fix |
|---|---|---|
| every panel empty | no resource carries that tag value, or OTel enrichment is off in the resource's account/Region | tag the resources; run `aws cloudwatch get-otel-enrichment` there |
| empty only for another account's resources | centralization rule doesn't cover that account or Region, or `$region` isn't the destination Region | check the rule's source scope and Regions; pick the destination Region |
| some panels empty | metric not published for this resource (e.g. Replica Lag without a replica) | expected; these panels set `noValue` |

### One resource is missing from a dashboard

Almost always a missing or misspelled tag on that resource. Tag it; it
appears on the next refresh once new datapoints arrive (the centralization
rule copies only datapoints emitted after it exists, and enrichment picks up
tag changes from AWS Resource Explorer).

### A team cannot open their folder

`owner_team_id` is wrong, or the Grafana team has no members. Team
membership comes from wherever your SSO groups sync into Grafana teams,
not from Grafana itself — check that sync first.

### "uid too long, max 40 characters"

Should not happen — the module truncates with a hash suffix. If it does,
the set key is extremely long; shorten `team_name` or `app_name`.

### A panel shows "No data" but nothing is wrong

Some metrics legitimately don't exist without the relevant resource:
`ReplicaLag` needs a read replica, `ConnectionState` needs Direct Connect,
`TunnelState` needs a VPN. Counters like `HTTPCode_Target_5XX_Count` aren't
published at all while nothing is failing. Those panels carry a `noValue`
message, and `tools/verify_dashboards.py` grades them as expected-zero
rather than defects.

---

## Authoring and changing templates

**Read `templates/AUTHORING_GUIDE.md` first.** Every rule in it traces to
a defect that reached a live workspace and produced blank panels.

Don't hand-write dashboard JSON. Use the generator, which also **lints**
and fails the build:

```bash
python3 tools/generate_templates.py
```

It catches, among others: a missing `fieldConfig.overrides` (required in
Grafana 9/10 — omit it and axes render but no series are drawn), an empty
`allValue` (falsy, so Grafana substitutes a multi-value glob that returns
zero datapoints), and any panel missing its application scope filter.

Then verify against a real workspace:

```bash
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<service account token>
python3 tools/verify_dashboards.py
python3 tools/verify_dashboards.py --hours 24   # sparse metrics, e.g. security findings
```

This executes each panel's **stored** query with variables resolved the
way Grafana resolves them on load, and asserts no returned series belongs
to another application. Substituting variables by hand can't detect an
interpolation failure.

### Adding a new service template

1. Confirm each metric is on AWS's OTel enrichment supported-metrics list,
   add it to `METRIC_KINDS` (histogram or sum), then write
   `build_<service>()` in `tools/generate_templates.py` using
   `prom_target()`. See `templates/AUTHORING_GUIDE.md`.
2. Register it in the `TEMPLATES` dict.
3. Add the service key to `service_template_map` in
   `modules/dashboard/main.tf`.
4. Run the generator, then the verifier.

### Adding a data source

`modules/data-source` is where a new data-source resource block goes, and
its UID passes into the dashboard module as a NEW template variable — don't
reuse `data_source_uid`, that name is implicitly CloudWatch's. The harder
part: every existing template's scoping is PromQL label matchers on
CloudWatch's enrichment labels, emitted by `modules/resource-scope`
(`promql_matchers`). A different backend (Elasticsearch/OpenSearch, Amazon
Managed Service for Prometheus, etc.) needs its own scoping module emitting
that backend's filter syntax and label names instead —
`${promql_matchers}` is not generically reusable across query languages the
way `${data_source_uid}` is reusable across data source UIDs. Confirm the
new data source's index pattern or label schema and the exact tag field
name FIRST — guessing either ships a dashboard that provisions cleanly but
returns zero rows on every panel. See README.md's "Extending the pattern"
section for the full reasoning.

---

## The module contract, and how to test a change

`docs/MODULE_CONTRACT.md` is the specification for what a valid
dashboard-set request is. Read it before changing `modules/dashboard-set`.

Its governing rule is worth internalising:

> **No input is ever silently ignored.** For a given placement, every
> field either takes effect or is rejected with a message naming the
> correct alternative.

That rule exists because enumerating the placement × scope × access
combinations uncovers silently-ignored inputs before they reach
production: a requester sets a restriction, the plan looks clean, and the
dashboard shows far more data than intended. Guard against this class of
defect specifically — `team` + `unscoped` placement, or an access field
that applies regardless of placement, are the shapes worth testing for.

### Testing a module change

```bash
cd modules/dashboard-set
terraform init
terraform test          # dozens of cases, seconds, NO AWS or Grafana calls
```

**This is the check that matters most for a module change.** Without it,
module correctness is only provable by a live apply to a real Grafana
workspace — real cost, and a real account. Nobody runs that before a
small change, which means module edits would otherwise get no feedback at
all.

If you add a rule to the contract, add a `run` block for it. If you add a
field, add cases for every placement where it should be rejected — that's
where the defects tend to hide.

Two overlapping layers, both runnable locally:

```bash
cd modules/dashboard-set && terraform test    # module contract
./scripts/test_new_request.sh                 # intake validation (mirrors the above)
```

The intake checks and the module tests deliberately duplicate each other.
Intake gives an actionable message at request time; the module catches
anything hand-written or injected by an automated intake process. If the
two ever disagree, one of them is wrong.

A live harness (`tools/verify_dashboards.py` against a real workspace) is
still required, but for a different question entirely: whether CloudWatch
actually returns the data. That can only be established empirically.

---

## References

- [Module Contract](MODULE_CONTRACT.md) — read before changing `modules/dashboard-set`
- [Template Authoring Guide](../templates/AUTHORING_GUIDE.md)
- [Repository README](../README.md)
