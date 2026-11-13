# How To Use — Setup and Deployment Guide

**Start here for first-time setup.** This is the exact sequence to get from
nothing to a working, self-service dashboard platform.

**Just want to see it work quickly?** [GETTING_STARTED.md](GETTING_STARTED.md)
is a shorter, linear walkthrough for a single team, single dashboard set.
This document is the complete reference — every prerequisite, every file,
every option — for setting this up as an ongoing platform.

---

## Contents

1. [Before you begin](#before-you-begin)
2. [Step 1 — Configure the state backend](#step-1--configure-the-state-backend)
3. [Step 2 — Deploy the platform stack](#step-2--deploy-the-platform-stack)
4. [Step 3 — Deploy your first dashboard set](#step-3--deploy-your-first-dashboard-set)
5. [Step 4 — Verify](#step-4--verify)
6. [Adding more dashboard sets](#adding-more-dashboard-sets)
7. [Should the whole hierarchy nest under an existing folder?](#should-the-whole-hierarchy-nest-under-an-existing-folder)
8. [Cleanup](#cleanup)

---

## Before you begin

This repository provisions **inside** an existing Grafana instance and an
existing Amazon CloudWatch setup. It does not create either. Confirm these first:

| # | Requirement | How to confirm it |
|---|---|---|
| 1 | **A Grafana instance** — Amazon Managed Grafana **13 or later**, or self-managed with CloudWatch plugin 12.10.0+ (needed for the PromQL query type every panel uses) | You can log in and reach **Administration → Service accounts**; `aws grafana describe-workspace --workspace-id <id> --query workspace.grafanaVersion` shows 13.x |
| 2 | **A CloudWatch data source already configured in that Grafana instance**, pointed at the account and Region that hold the metrics (the centralization destination, or your single account) | Grafana → Connections → Data sources → (the data source). Its UID is the last segment of the settings URL: `.../datasources/edit/<uid>` |
| 3 | **Terraform** >= 1.11.0 — required for S3-native state locking (`use_lockfile`) | `terraform version` |
| 4 | **Grafana Terraform provider** `grafana/grafana` ~> 4.49 — pinned in `providers.tf`, downloaded automatically by `terraform init` | n/a |
| 5 | **A Grafana service account token**, Admin role | `curl -H "Authorization: Bearer <token>" https://<grafana-url>/api/org` returns your org, not a 401/403 |
| 6 | **Two Grafana teams** to own folder permissions: one "admin" team and one "operations" team (names are yours to choose — see Step 2) | Grafana → Administration → Teams; note their **numeric** `id` (not their `uid` — see the warning below) |
| 7 | *(Only if you will set `manage_data_source = true`, see Step 2)* **An IAM role in the account that holds the metrics**, assumable by Grafana, with `cloudwatch:GetMetricData` and `cloudwatch:ListMetrics` | `aws iam get-role --role-name <role>` |
| 8 | **Resource tags on telemetry and OTel enrichment** enabled in every account **and Region** whose resources should appear: `aws observabilityadmin start-telemetry-enrichment`, then `aws cloudwatch start-otel-enrichment`. Enrichment is what puts a resource's tags on its metrics as `@aws.tag.<key>` labels. Opt-in; NOT automatic | `aws cloudwatch get-otel-enrichment` returns `"Status": "Running"` in each account and Region |
| 8a | *(Multi-account / multi-Region only)* **A CloudWatch metrics centralization rule** from the source accounts and Regions to one destination account. Needs AWS Organizations, trusted access for `observabilityadmin.amazonaws.com`, and the management account or a delegated administrator. If the destination is the management account, create the service-linked role first: `aws iam create-service-linked-role --aws-service-name logs-centralization.observabilityadmin.amazonaws.com` | `aws observabilityadmin get-centralization-rule-for-organization --rule-identifier <name> --query RuleHealth` returns `Healthy`. Only metrics emitted after the rule exists are copied |
| 9 | **An S3 bucket** for Terraform state, versioned, encrypted, not publicly accessible | `aws s3api get-bucket-versioning --bucket <name>` shows `"Status": "Enabled"` |

> **A Grafana team has both a numeric `id` and an alphanumeric `uid`. Every
> field in this platform that asks for a "team ID" wants the numeric `id`,
> never the `uid`.** Passing the `uid` fails at apply time with a
> `setResourcePermissionsBadRequest` error — on some Grafana versions this
> surfaces as a confusing `"built-in role [] is not valid"` message instead
> of a clear "bad team ID" error. Look it up with:
> ```bash
> curl -s -H "Authorization: Bearer <token>" \
>   "https://<grafana-url>/api/teams/search?query=<team-name>"
> # use "id" (a small integer, e.g. 24) — never "uid" (e.g. "bg0orz0mbhptsf")
> ```

### Determine folder nesting before your first apply

Subfolders are generally available from Grafana 11 onward with no toggle
needed. On Grafana 10.x they sit behind a feature toggle, and with it off
the API silently accepts a parent folder reference and drops it — the
apply succeeds, but produces a flat pile of folders with no permission
inheritance. Check, don't assume:

```bash
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<a token with folder create/delete>
./scripts/check_folder_nesting.sh
```

Exit code `0` and "NESTING WORKS" → use `folder_nesting = "nested"`
everywhere below. Exit code `1` → use `"flat"` everywhere instead.

---

## Step 1 — Configure the state backend

```hcl
# backend.hcl
bucket       = "<your-s3-bucket-for-terraform-state>"
region       = "<your-bucket-region>"
use_lockfile = true
encrypt      = true
```

**S3-native state locking, no DynamoDB.** Terraform >= 1.11 locks state
directly in S3 via a `.tflock` companion object next to the state file.

The bucket needs this IAM policy (adjust `<bucket>`):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    { "Effect": "Allow", "Action": ["s3:ListBucket"], "Resource": "arn:aws:s3:::<bucket>" },
    { "Effect": "Allow", "Action": ["s3:GetObject", "s3:PutObject"], "Resource": "arn:aws:s3:::<bucket>/*" },
    { "Effect": "Allow", "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"], "Resource": "arn:aws:s3:::<bucket>/*.tflock" }
  ]
}
```

---

## Step 2 — Deploy the platform stack

The platform stack is the shared foundation — folder hierarchy, the
CloudWatch data source attachment, and permissions on the shared folders.
**Apply it once.**

Edit `platform/platform.auto.tfvars`:

```hcl
grafana_url = "https://<your-grafana-host>"

manage_data_source        = false   # attach to your existing data source (default)
existing_data_source_uid  = "<your-existing-cloudwatch-datasource-uid>"

folder_nesting = "nested"   # or "flat" — from check_folder_nesting.sh above

admin_team_id = <numeric id of your "admin" team>
bau_team_id   = <numeric id of your "operations" team>

team_names = ["team-alpha"]   # start with one team; add more later, see below

team_grafana_team_ids = {
  team-alpha = <numeric id>
}
```

`TF_VAR_grafana_api_token` must be set as an environment variable — never
written to a file:

```bash
export TF_VAR_grafana_api_token="<your service account token>"

cd platform

terraform init \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/platform.tfstate"

terraform plan     # review before applying
terraform apply

terraform output -raw handoff_tfvars
```

**Paste those four lines into `shared.auto.tfvars`**, replacing the
`REPLACE_AFTER_PLATFORM_APPLY` placeholders:

```hcl
data_source_uid       = "..."
teams_root_folder_uid = "..."
platform_folder_uid   = "..."
shared_folder_uid     = "..."
```

Also set `application_tag_key` in that same file — any key works, but it
must match a tag your resources actually carry (see README.md's
["How isolation works"](README.md#how-isolation-works)):

```hcl
application_tag_key = "Application"   # or your organization's real tag key
```

---

## Step 3 — Deploy your first dashboard set

Generate the request rather than hand-writing it — the generator
validates it, so a bad request fails here with an actionable message
instead of at apply time with a Terraform error:

```bash
cd ..   # repo root

python3 scripts/new_request.py \
  --placement team \
  --team-name team-alpha --app-name payments \
  --services ec2,rds \
  --account-ids 111122223333 \
  --region us-east-1 \
  --application-tag-values payments \
  --owner-team-id <team-alpha's numeric Grafana team id>
```

Get this team's folder UID, then apply:

```bash
cd platform
terraform output -json team_root_folder_uids
cd ../dashboard-set

terraform init -reconfigure \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/teams/team-alpha-payments.tfstate"

terraform apply \
  -var-file=../shared.auto.tfvars \
  -var-file=../requests/teams/team-alpha/payments.tfvars \
  -var="team_folder_uid=<the UID from team_root_folder_uids>"

terraform output scope            # confirm the tag value you expect
terraform output dashboard_urls
```

---

## Step 4 — Verify

```bash
cd ..   # repo root
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<your service account token>

python3 tools/verify_dashboards.py
```

Expect `0 unexplained, 0 scope leaks`. Then, in the Grafana UI:
- Confirm panels show real data, not "No data" (unless the metric
  legitimately doesn't exist for your test resource, e.g. Replica Lag
  without a read replica)
- Confirm the dashboard landed under `Teams/team-alpha/payments`
- As a member of `team-alpha`, confirm you can open and edit it
- As a Grafana user who is NOT a member, confirm you canNOT see it

**If a dashboard is empty:** the application tag is missing or misspelled
on your target resource(s), or OTel enrichment isn't running in that
resource's account and Region (Before You Begin, item 8), or the
centralization rule doesn't cover it (item 8a) — check those before
assuming a code defect.

---

## Adding more dashboard sets

Repeat Step 3 with a new `--team-name`/`--app-name`/`--services` for each
new request. For a team not yet in `platform/platform.auto.tfvars`'s
`team_names`, add it there first and re-apply the platform stack — or use
the scripted path, which does both steps for you:

```bash
./scripts/onboard_team.py --team-name team-beta --team-id <numeric id> \
  --app-name checkout --services ec2,alb --account-ids 111122223333 \
  --application-tag-values checkout
```

Add `--dry-run` to preview with real `terraform plan` output and nothing
written or applied.

---

## Should the whole hierarchy nest under an existing folder?

By default, `Platform/`, `Templates/`, `Teams/`, and `Shared/` are created
at the Grafana organisation root. Set `root_parent_folder_uid` in
`platform/platform.auto.tfvars` to nest all four inside an existing
container folder instead.

**Before doing this, audit that container folder's current permission
list.** Grafana folder permissions are strictly additive down the tree — a
child folder can never be granted *less* access than its parent
(confirmed against Grafana's own folder access-control documentation:
permission inheritance always flows downward). If the parent folder has a
broader grant than your two platform-operator teams — an org-wide
Viewer/Editor role, or any other team — nesting underneath it silently
hands that same broad access to every team folder created beneath it,
including teams that should never see each other's dashboards.

```bash
curl -s -H "Authorization: Bearer <token>" \
  "https://<grafana-url>/api/folders/<the-container-folder-uid>/permissions"
```

If anything broader than your two platform-operator teams is present, do
not nest under it until that folder's permission list is narrowed first —
this platform has no ownership of a pre-existing folder and should not
overwrite its permissions unprompted.

---

## Cleanup

Tear down in the reverse order of how it was built — dashboard sets first,
then the platform stack:

```bash
# For each dashboard set you applied (one per team/application):
cd dashboard-set
terraform init -reconfigure \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/teams/<team>-<app>.tfstate"
terraform destroy \
  -var-file=../shared.auto.tfvars \
  -var-file=../requests/teams/<team>/<app>.tfvars \
  -var="team_folder_uid=<the UID you applied with>"

# Then, once every dashboard set is destroyed, the platform stack:
cd ../platform
terraform init -reconfigure \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/platform.tfstate"
terraform destroy
```

Deleting a `grafana_folder` deletes every dashboard inside it — there is no
separate dashboard-by-dashboard step. After the platform stack is destroyed,
revoke the Grafana service-account token you created for this and remove the
Terraform state objects (and the state bucket, if nothing else uses it). See
[SECURITY.md](SECURITY.md) for the full cleanup and hardening checklist.
