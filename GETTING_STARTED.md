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

```hcl
# platform/platform.auto.tfvars
grafana_url = "https://<your-grafana-host>"

manage_data_source       = false
existing_data_source_uid = "<your-existing-cloudwatch-datasource-uid>"

folder_nesting = "nested"   # run ./scripts/check_folder_nesting.sh first if unsure

admin_team_id = <numeric id of your admin team>
bau_team_id   = <numeric id of your operations team>

team_names = ["team-alpha"]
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

Paste the four printed lines into `shared.auto.tfvars`, replacing the
`REPLACE_AFTER_PLATFORM_APPLY` placeholders, and set
`application_tag_key` there to the tag key your resources actually carry:

```hcl
# shared.auto.tfvars
data_source_uid       = "..."
teams_root_folder_uid = "..."
platform_folder_uid   = "..."
shared_folder_uid     = "..."
application_tag_key   = "Application"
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

python3 tools/verify_dashboards.py
```

Expect `0 unexplained, 0 scope leaks`. Then open the dashboard URL from
step 3 in Grafana and confirm:
- Panels show real data, not "No data" (a few panels, like Replica Lag,
  are legitimately empty when the resource doesn't publish that metric)
- It sits under `Teams/team-alpha/payments`
- A member of `team-alpha` can open and edit it
- A Grafana user who is **not** a member cannot see it

---

## Next

- Add a second team or dashboard set: [HOW_TO_USE.md § Adding more dashboard sets](HOW_TO_USE.md#adding-more-dashboard-sets)
- Day-2 operations, troubleshooting, and authoring new templates: [docs/OPERATIONS_GUIDE.md](docs/OPERATIONS_GUIDE.md)
