# Module Contract — `dashboard-set`

The specification for what a valid dashboard-set request is. Every cell below is
either **valid and covered by a test**, or **rejected with a message**.

This document exists because the platform was built feature by feature and each
feature was verified on its own. The interactions were not. Enumerating the
combinations found three defects that individual testing had missed — all three
silently produced a dashboard showing far more data than intended, with no error.

## The governing rule

> **No input is ever silently ignored.**
> For a given placement, every field either takes effect or is rejected with a
> message naming the correct alternative.

A silently ignored field is worse than a rejected one. The requester believes they
set a restriction, the plan looks clean, and the dashboard is wrong. All three
defects found were instances of this.

## Dimensions

| Dimension | Values |
|---|---|
| `placement` | `team`, `platform`, `shared` |
| `scope_mode` | `tag_filtered`, `unscoped` |
| tag values | count of `application_tag_values` |
| access | `owner_team_id`, `editor_team_ids`, `viewer_team_ids`, `org_wide_read` |

`tag_resolved` was **removed**. See [Removed: tag_resolved](#removed-tag_resolved).

---

## Table 1 — placement × scope_mode × tag values

| placement | scope_mode | tag values | Verdict | Reason |
|---|---|---|---|---|
| `team` | `tag_filtered` | 1 | **VALID** | The normal case: one application, one team. |
| `team` | `tag_filtered` | 0 | REJECT | Would resolve to no filter and show the whole region. |
| `team` | `tag_filtered` | >1 | REJECT | A team folder holds one application. Use `shared`. |
| `team` | `unscoped` | any | REJECT | An application team must never receive an estate-wide view. Use `platform`. |
| `platform` | `unscoped` | 0 | **VALID** | The normal case: aggregate estate view. |
| `platform` | `unscoped` | >0 | REJECT | Contradictory. `unscoped` ignores tag values, so the requester's restriction would vanish silently. |
| `platform` | `tag_filtered` | ≥1 | **VALID** | A platform view limited to a defined group, e.g. tier-1 services. |
| `platform` | `tag_filtered` | 0 | REJECT | Silently unscoped. State `unscoped` explicitly instead. |
| `shared` | `tag_filtered` | ≥1 | **VALID** | Several applications' dashboards in one folder — see note below. |
| `shared` | `tag_filtered` | 0 | REJECT | Would show the whole region to every participating team. |
| `shared` | `unscoped` | any | REJECT | A shared folder is not an estate view. Use `platform`. |

A `shared` set with exactly one tag value is valid: a single application's
dashboards shared with the platform team and a programme office is a real case, and it
differs from a team set in who can read it.

**A `shared` or `platform` set with SEVERAL tag values does not combine them
into one query.** Each dashboard stays scoped to exactly one application, so its
title and scope note say which one. `modules/dashboard-set` creates one fully
independent set of dashboards **per tag value**, all landing in the same folder
(`for_each` over `application_tag_values` — see `main.tf`'s header comment). A
three-application "Order to Cash" shared set therefore produces three EC2
dashboards in one folder — `order-to-cash-payments`, `order-to-cash-inventory`,
`order-to-cash-fulfilment` — not one EC2 dashboard covering all three. RBAC is
still applied exactly once, on the folder, regardless of how many tag values it
holds.

---

## Table 2 — access fields per placement

`—` means the field must be unset; supplying it is rejected.

| Field | `team` | `platform` | `shared` |
|---|---|---|---|
| `owner_team_id` | **required**, > 0 | — | — |
| `editor_team_ids` | — | optional | optional |
| `viewer_team_ids` | — | optional | optional |
| `org_wide_read` | — (must be `false`) | optional, default `true` | — (must be `false`) |
| Platform Admin team | Admin (always) | Admin (always) | Admin (always) |
| Platform Operations team | Edit (always) | Edit (always) | Edit (always) |
| At least one of editor/viewer | n/a | not required | **required** |

Reasons for the rejections:

- **`team` + `viewer_team_ids`** — the team folder is the isolation boundary. If
  another team needs read access, the correct answer is a `shared` set, which is
  scoped to the union of both applications and is visible in the folder structure
  as a cross-team artefact. Quietly widening a team folder hides that.
- **`team` / `shared` + `org_wide_read`** — org-wide read on a team folder defeats
  isolation outright. On a shared folder it is worse than it looks: the dashboard
  carries several applications' data on one page, so it would hand every team in
  the organisation a cross-application view.
- **`team` + `editor_team_ids`** — same reasoning as viewer.
- **`shared` with no editor and no viewer** — only Platform Admin and Platform Operations could open it,
  so the set has no audience. In practice this is always a forgotten team ID.
- **`platform` + `editor_team_ids` is allowed.** A network team maintaining
  "Network Backbone" is legitimate. It was previously accepted and silently
  ignored, which violates the governing rule.

---

## Table 3 — platform-stack handoff

| Field | Required for | Reject when |
|---|---|---|
| `data_source_uid` | all placements | empty |
| `team_folder_uid` | `team` | empty |
| `platform_folder_uid` | `platform` | empty |
| `shared_folder_uid` | `shared` | empty |

A missing parent UID would create the folder at the organisation root — outside the
governed hierarchy and outside the permission model — so this fails the plan rather
than producing a stray folder.

`data_source_uid` is empty in a real, reachable case, not just a typo: the platform
stack defaults to `manage_data_source = false` (attach to the CloudWatch data
source your organization already has, rather than create a second one — see
`modules/data-source/main.tf`). If that stack was applied without
`existing_data_source_uid` or `existing_data_source_name` set, its handoff carries
an empty `data_source_uid`, and every dashboard in the set would otherwise be
provisioned with no data source at all — invisible until someone opens one and
finds every panel broken. The precondition catches it at plan time instead.

---

## Removed: `tag_resolved`

`tag_resolved` was the original scope mode: resolve the application tag to
concrete resource IDs at provisioning time (`scripts/resolve_tagged_resources.py`,
which queried an org-wide inventory such as AWS Resource Explorer or a Config
aggregator) and inject them into every panel's CloudWatch `SEARCH()` expression
as an OR-set, e.g. `("i-0aaa" OR "i-0bbb")`.

It is removed, not merely deprecated, for three reasons found once a live tag +
region redesign was underway:

- **Staleness.** A resource tagged after the last resolve run was invisible until
  the next pipeline run re-resolved it — sometimes hours later.
- **An extra hard dependency.** The resolver needed either AWS Resource Explorer
  with an org-wide aggregator index, or an AWS Config organisation aggregator, on
  top of everything else your organization had to stand up.
- **A resolve step wired into every pipeline**, adding a stage, a script, and a
  committed JSON artifact (`.resolved/<set_key>.json`) that had
  to exist before `terraform plan` could produce a correct plan.

`scope_mode = "tag_filtered"` replaces it: every panel's PromQL selector matches
the `@aws.tag.<key>` label that CloudWatch OTel enrichment puts on AWS vended
metrics, evaluated at query time. A centralization rule keeps those labels when
it copies metrics into the destination account, so this works across accounts
and Regions — unlike the EC2/tagging API lookups of the removed `tag_live` mode
below. No resolve step, no committed file, no staleness: a newly tagged resource
appears on the next dashboard refresh.

Anything set to `tag_resolved` is now rejected, so a hand-edited tfvars or an
older pipeline artifact cannot silently route through dead code.

### Also removed, earlier: `tag_live`

`tag_live` was documented as "Grafana resolves the application tag at query time
using its native `ec2InstanceAttribute` / `resourceARNs` variable queries". It was
accepted by every validation path and **implemented in none** — a request set to
`tag_live` fell through to the unscoped filter with no error. It is not viable at
your organization because those are EC2 and Resource Groups Tagging API calls, executed only
in the account whose role the Grafana data source assumes, so across a
multi-account estate it would see that account's resources only.
`tag_filtered` is different: the tags travel on the metric series themselves
(enrichment labels), so wherever the metrics are, the tags are too.

---

## Where each rule is enforced

Three layers, deliberately overlapping. A request reaching Terraform by hand still
hits every rule.

| Layer | File | Catches |
|---|---|---|
| Intake | `scripts/new_request.py` | Bad requests at generation, with actionable messages |
| Module | `modules/dashboard-set/main.tf` preconditions | Anything hand-written or pipeline-injected |
| Tests | `modules/dashboard-set/tests/*.tftest.hcl` | Regressions, in seconds and with no AWS calls |

```bash
# Contract tests — no AWS or Grafana calls, runs in seconds
cd modules/dashboard-set && terraform test

# Intake validation self-test
./scripts/test_new_request.sh

```

The contract tests are the ones that matter for the Platform Operations team. Module correctness
was previously provable only by a live apply to a real Grafana workspace — two
applies, real cost and a real AWS account. Nobody runs that before a small
change, which means module edits had no feedback at all. These run in seconds.

The live harness is still required, but for a different question: whether CloudWatch
actually returns the data. That can only be established empirically.
