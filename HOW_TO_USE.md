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
| 6 | **Grafana teams**: one "admin" team and one "operations" team to own folder permissions, plus one team per application team, ideally backed by an SSO group (names are yours to choose — see Step 2). An application team is a different team from the admin and operations teams | Grafana → Administration → Teams; note their **numeric** `id` (not their `uid` — see the warning below) |
| 7 | **Users in those teams, with the right role.** Dashboard consumers need the Viewer role. How the role is set depends on the workspace's authentication method (IAM Identity Center, SAML, or both). With IAM Identity Center authentication, assign users or groups to the workspace in the Amazon Managed Grafana console, and set their role there. With SAML authentication, including IAM Identity Center used as a SAML application, the role comes from two settings that must match: the role attribute in your identity provider's attribute mapping, and the **Assertion attribute role**, **Admin role values** and **Editor role values** in the workspace's SAML configuration. Users whose value matches neither list become Viewers, and a user appears in Grafana after signing in once | Amazon Managed Grafana console → the workspace → **Authentication** tab shows the method and the SAML role settings; Grafana → Administration → Users and access → Users shows each user's role |
| 8 | *(Only if you will set `manage_data_source = true`, see Step 2)* **An IAM role in the account that holds the metrics**, assumable by Grafana, with `cloudwatch:GetMetricData` and `cloudwatch:ListMetrics` | `aws iam get-role --role-name <role>` |
| 9 | **Resource tags on telemetry and OTel enrichment** enabled in every account **and Region** whose resources should appear: `aws observabilityadmin start-telemetry-enrichment`, then `aws cloudwatch start-otel-enrichment`. Enrichment is what puts a resource's tags on its metrics as `@aws.tag.<key>` labels. Opt-in; NOT automatic | `aws cloudwatch get-otel-enrichment` returns `"Status": "Running"` in each account and Region |
| 10 | *(Multi-account / multi-Region only)* **A CloudWatch metrics centralization rule** from the source accounts and Regions to one destination account. Needs AWS Organizations, trusted access for `observabilityadmin.amazonaws.com`, and the management account or a delegated administrator. If the destination is the management account, create the service-linked role first: `aws iam create-service-linked-role --aws-service-name logs-centralization.observabilityadmin.amazonaws.com`. To create the rule from a delegated administrator account instead, first register that member account as the CloudWatch delegated administrator from the management account (CloudWatch console → **Settings** → **Organizations**) | `aws observabilityadmin get-centralization-rule-for-organization --rule-identifier <name> --query RuleHealth` returns `Healthy`. Only metrics emitted after the rule exists are copied |
| 11 | **An S3 bucket** for Terraform state, versioned, encrypted, not publicly accessible | `aws s3api get-bucket-versioning --bucket <name>` shows `"Status": "Enabled"` |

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

Edit `platform/platform.auto.tfvars`. It ships with example values. Replace
them with your own before the first apply, including the example team lists.
List only your application teams in `team_names` and `team_grafana_team_ids`;
the admin and operations teams already get access to every folder through
`admin_team_id` and `bau_team_id`. Set `root_parent_folder_uid = ""` to create
the folders at the Grafana root, or see "Should the whole hierarchy nest under
an existing folder?" below. `assume_role_arn`, `default_region` and
`additional_regions` apply only with `manage_data_source = true`.

```hcl
grafana_url = "https://<your-grafana-host>"

manage_data_source        = false   # attach to your existing data source (default)
existing_data_source_uid  = "<your-existing-cloudwatch-datasource-uid>"

folder_nesting         = "nested"   # or "flat" — from check_folder_nesting.sh above
root_parent_folder_uid = ""         # "" = org root; see "Should the whole hierarchy nest under an existing folder?"

admin_team_id = <numeric id of your "admin" team>
bau_team_id   = <numeric id of your "operations" team>

team_names = ["team-alpha"]   # application teams only; start with one, add more later, see below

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
If the apply can't find the parent folder for Platform, Templates, Teams and
Shared, `root_parent_folder_uid` doesn't match an existing folder. Set it to
`""`, or to the UID of a folder that exists.

**Paste those four lines into `shared.auto.tfvars`**, replacing the
`REPLACE_AFTER_PLATFORM_APPLY` placeholders. Paste rather than redirect the
output into the file: it contains only the four UIDs, and the file holds
other settings too.

Then set the file's other values. Several repeat values from
`platform/platform.auto.tfvars`, so keep the two in step, and use the full
Grafana URL, including `https://`. `application_tag_key` can be any key, but
it must match a tag your resources actually carry (see README.md's
["How isolation works"](README.md#how-isolation-works)):

```hcl
# shared.auto.tfvars
grafana_url         = "https://<your-grafana-host>"   # same as platform/platform.auto.tfvars
default_region      = "<your-region>"                 # used when a request doesn't set a Region
folder_nesting      = "nested"                        # same as platform/platform.auto.tfvars
application_tag_key = "Application"
admin_team_id       = <numeric id of your admin team>
bau_team_id         = <numeric id of your operations team>

# the four lines from: terraform output -raw handoff_tfvars
data_source_uid       = "..."
teams_root_folder_uid = "..."
platform_folder_uid   = "..."
shared_folder_uid     = "..."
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
Pass `--region` explicitly, so the request targets your Region. Keep names,
folder names and tag values to plain text, without quotes or line breaks.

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

# multi-account only: map each other source account to an AWS CLI profile
export VERIFY_ACCOUNT_PROFILES="<account-id>=<cli-profile>,<account-id>=<cli-profile>"

python3 tools/verify_dashboards.py
```

Expect `0 unexplained, 0 scope leaks`. Then, in the Grafana UI:
- Confirm panels show real data, not "No data" (unless the metric
  legitimately doesn't exist for your test resource, e.g. Replica Lag
  without a read replica)
- Confirm the dashboard landed under `Teams/team-alpha/payments`
- Signed in as a member of `team-alpha`, confirm you can open and edit it
- Signed in as a Viewer who is NOT a member, confirm you canNOT see it,
  not even with its direct URL

`verify_dashboards.py` checks what every panel shows; these two sign-ins
check who can open the dashboard.

**If a dashboard is empty:** the application tag is missing or misspelled
on your target resource(s), or OTel enrichment isn't running in that
resource's account and Region (Before You Begin, item 9), or the
centralization rule doesn't cover it (item 10) — check those before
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

For a `shared` or `platform` request, list each team once: editors can
already view, and the admin and operations teams already have access to
every folder. To give a platform set an editor team, add
`editor_team_ids = [<id>]` to the generated request file.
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

**A container folder you create for this starts with broad access.** A new
Grafana folder gets the default grants Viewer = View and Editor = Edit, and
every folder below it inherits them. Before the platform apply, narrow it:

1. In Grafana, choose **Dashboards**, open the container folder, and choose
   the **Permissions** tab.
2. Remove the **Viewer** and **Editor** role entries.
3. Add your admin team with **Admin** and your operations team with **Edit**.
4. Run the `curl` command above again. The list should show no `Viewer` or
   `Editor` role entries, and no teams other than your two platform teams.

Terraform doesn't manage this folder, so delete it yourself after you destroy
the platform stack.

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

If you set any of these up only for this walkthrough, remove them too:

- **The container folder**, if you nested the hierarchy inside one. Terraform
  doesn't manage it, so delete it in Grafana.
- **The centralization rule**, from the management account or delegated
  administrator account that created it:
  `aws observabilityadmin delete-centralization-rule-for-organization --rule-identifier <rule-name>`
- **OTel enrichment, then resource tags on telemetry**, in each account and
  Region where you turned them on. In the CloudWatch console, choose
  **Settings**, turn off **OTel Enrichment for AWS Metrics**, then turn off
  **resource tags for telemetry**. For the second, you can also run
  `aws observabilityadmin stop-telemetry-enrichment`.
