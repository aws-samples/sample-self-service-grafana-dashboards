# Getting Started — One Team, One Dashboard Set

A fast, linear path to one working dashboard: deploy the platform stack
with a single team, generate one request, apply it, confirm it renders.
No pipelines, no second team, no promotion step — just enough to see the
isolation mechanism work end to end.

For every prerequisite, every option, and the full troubleshooting
narrative, see [HOW_TO_USE.md](HOW_TO_USE.md). This document skips the
explanations and keeps only the commands.

---

## Before you start

You need, already in hand:

- A Grafana instance (Amazon Managed Grafana on Grafana 13 or later, or
  self-managed with CloudWatch plugin 12.10.0+), and an Amazon CloudWatch
  data source already configured in it — note its UID
- A Grafana service account token with the Admin role
- Two Grafana teams' **numeric** team IDs (an "admin" team and an
  "operations" team) — not their `uid`, their `id` (see HOW_TO_USE.md's
  warning on this if unsure)
- One more Grafana team to own the dashboard you're about to create, also
  by its numeric ID
- The owning team must be a different team from the admin and operations
  teams, which already get access to every folder
- Two users for the check in step 4, both with the **Viewer** role: one in
  the owning team and one not in it. How you set the role depends on the
  workspace's authentication method:
  - With **AWS IAM Identity Center** authentication, assign the users to the
    workspace in the Amazon Managed Grafana console and set their role there.
  - With **SAML** authentication (any SAML identity provider, including IAM
    Identity Center used as a SAML application), the role comes from two
    settings that must match: the role attribute in your identity provider's
    attribute mapping, and the **Assertion attribute role**, **Admin role
    values** and **Editor role values** in the workspace's SAML
    configuration. Users whose value matches neither the Admin nor the
    Editor role values become Viewers. A SAML user appears in Grafana after
    signing in once.
- An S3 bucket for Terraform state (versioned, encrypted, not public)
- Terraform >= 1.11.0
- Resource tags on telemetry and OTel enrichment enabled in the AWS account
  and Region whose resources you want to chart
  (`aws observabilityadmin start-telemetry-enrichment`, then
  `aws cloudwatch start-otel-enrichment`), and at least one resource there
  tagged with a value you control (e.g. `Application = payments`)

If any of these is missing, stop here and work through HOW_TO_USE.md's
"Before you begin" table first — this quickstart assumes they already
exist.

---

## 1. Point Terraform at your state bucket

```hcl
# backend.hcl
bucket       = "<your-s3-bucket-for-terraform-state>"
region       = "<your-bucket-region>"
use_lockfile = true
encrypt      = true
```

## 2. Deploy the platform stack (once)
`platform/platform.auto.tfvars` ships with example values. Replace them with
your own before the first apply, including the example team lists. List only
your application teams in `team_names` and `team_grafana_team_ids`; the admin
and operations teams already get access to every folder through
`admin_team_id` and `bau_team_id`. Set `root_parent_folder_uid = ""` to create
the folders at the Grafana root, or see HOW_TO_USE.md to nest them inside an
existing folder. `assume_role_arn`, `default_region` and `additional_regions`
in that file apply only with `manage_data_source = true`.

```hcl
# platform/platform.auto.tfvars
grafana_url = "https://<your-grafana-host>"

manage_data_source       = false
existing_data_source_uid = "<your-existing-cloudwatch-datasource-uid>"

folder_nesting = "nested"   # run ./scripts/check_folder_nesting.sh first if unsure
root_parent_folder_uid = ""         # "" = folders at the Grafana root; see HOW_TO_USE.md to nest

admin_team_id = <numeric id of your admin team>
bau_team_id   = <numeric id of your operations team>

team_names = ["team-alpha"]   # application teams only; the admin and operations teams are set above
team_grafana_team_ids = {
  team-alpha = <numeric id of team-alpha>
}
```

```bash
export TF_VAR_grafana_api_token="<your service account token>"

cd platform
terraform init \
  -backend-config=../backend.hcl \
  -backend-config="key=grafana/platform.tfstate"

terraform apply
terraform output -raw handoff_tfvars
```
If the apply can't find the parent folder for Platform, Templates, Teams and
Shared, `root_parent_folder_uid` doesn't match an existing folder. Set it to
`""`, or to the UID of a folder that exists.

Paste the four printed lines into `shared.auto.tfvars`, replacing the
`REPLACE_AFTER_PLATFORM_APPLY` placeholders. Paste rather than redirect the
output into the file: it contains only the four UIDs, and the file holds
other settings too.

Then set the file's other values. Several repeat values from
`platform/platform.auto.tfvars`, so keep the two in step, and use the full
Grafana URL, including `https://`. Set `application_tag_key` to the tag key
your resources actually carry:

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

## 3. Generate and apply one dashboard set

```bash
cd ..   # repo root

python3 scripts/new_request.py \
  --placement team \
  --team-name team-alpha --app-name payments \
  --services ec2 \
  --account-ids <your-aws-account-id> \
  --region <your-region> \
  --application-tag-values payments \
  --owner-team-id <numeric id of team-alpha>
```
Pass `--region` explicitly, so the request targets your Region. Keep names,
folder names and tag values to plain text, without quotes or line breaks.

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

If the dashboards stay empty, the tag value is missing or misspelled on
your target resource, or OTel enrichment isn't running in that account and
Region — check both before assuming a defect.

## 4. Confirm it actually works

```bash
cd ..   # repo root
export GRAFANA_HOST=<your-grafana-host>
export GRAFANA_TOKEN=<your service account token>

# multi-account only: map each other source account to an AWS CLI profile
export VERIFY_ACCOUNT_PROFILES="<account-id>=<cli-profile>,<account-id>=<cli-profile>"

python3 tools/verify_dashboards.py
```

Expect `0 unexplained, 0 scope leaks`. Then open the dashboard URL from
step 3 in Grafana and confirm:
- Panels show real data, not "No data" (a few panels, like Replica Lag,
  are legitimately empty when the resource doesn't publish that metric)
- It sits under `Teams/team-alpha/payments`
- Signed in as a member of `team-alpha`, you can open and edit it
- Signed in as a Viewer who is **not** a member, you can't see it, not even
  with its direct URL

`verify_dashboards.py` checks what every panel shows; these two sign-ins
check who can open the dashboard.

---

## Next

- Add a second team or dashboard set: [HOW_TO_USE.md § Adding more dashboard sets](HOW_TO_USE.md#adding-more-dashboard-sets)
- Day-2 operations, troubleshooting, and authoring new templates: [docs/OPERATIONS_GUIDE.md](docs/OPERATIONS_GUIDE.md)
