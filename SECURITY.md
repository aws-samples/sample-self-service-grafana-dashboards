# Security Policy

## Disclaimer

This repository contains sample code for demonstration and educational purposes. It is
**not** intended for production use without additional security review, testing and
hardening for your environment. See "Production Hardening Recommendations" below.

## Reporting Vulnerabilities

If you discover a potential security issue in this project, please notify AWS/Amazon
Security via our [vulnerability reporting page](http://aws.amazon.com/security/vulnerability-reporting/)
or directly via email to aws-security@amazon.com. Please do **not** create a public GitHub issue.

## AWS Services Used

This sample does not create AWS compute, storage or network resources. It provisions
resources *inside* an existing Grafana instance and reads from Amazon CloudWatch.

- Amazon Managed Grafana (or self-managed Grafana) — folders, dashboards and folder
  permissions are created via the Grafana provider.
- Amazon CloudWatch — OTel-enriched vended metrics, queried read-only with PromQL by the
  Grafana CloudWatch data source; optionally a metrics centralization rule (AWS
  Organizations) that copies metrics from source accounts and Regions into one
  destination account. The sample does not create the rule or enable enrichment.
- Amazon S3 — stores Terraform state (bucket supplied by you; see `backend.hcl`).
- AWS IAM — a read-only role assumed by the Grafana data source (only if
  `manage_data_source = true`; see README "IAM permissions").
- AWS CodeBuild — optional, illustrative pipeline in `examples/cicd/`.

## Prerequisites and Permissions

- A Grafana service-account token with the **Admin** role. Admin is required because the
  sample manages folder permissions (and, optionally, a data source). Create a dedicated
  service account for this tooling, set a token expiry, rotate it when teams are offboarded,
  and supply it only via `TF_VAR_grafana_api_token` / `GRAFANA_TOKEN` (never in files).
- An S3 bucket for Terraform state: versioned, encrypted (SSE-KMS recommended), Block Public
  Access enabled, with a bucket policy that denies non-TLS access, and the IAM policy shown
  in HOW_TO_USE.md "Configure the state backend". Terraform state contains your folder and
  permission structure and team IDs — treat it as sensitive.
- Only if you let the sample create the data source (`manage_data_source = true`): an IAM role
  with the read-only policy in the README "IAM permissions" section. It grants only
  `cloudwatch:GetMetricData` and `cloudwatch:ListMetrics`, the two actions PromQL queries
  need (verified as the role's only permissions); add scoped `logs:*` permissions only if
  you add Logs panels yourself.
- Creating a centralization rule requires the Organizations management account or a
  delegated administrator, and trusted access for `observabilityadmin.amazonaws.com`.
  Prefer a delegated administrator over day-to-day use of the management account.

## Trust boundary — what the tag filter does and does not do

Every panel's PromQL query is filtered by the team's application tag
(`"@aws.tag.<key>"="<value>"`) and by the `$account_id` dashboard variable. This scopes
**what a dashboard shows by default**. It is not a tenant security boundary:

- Anyone who can run their own query against the shared CloudWatch data source (Grafana
  Explore, panel edit) can read any metric the data source's IAM role can read. With a
  centralization rule, that is every source account's centralized metrics.
- Access to dashboards is controlled by **Grafana folder permissions** (see README
  "Dashboard placement"). After every apply, run `scripts/scheduled_checks.sh` to confirm
  the grants match Terraform state and each dashboard is scoped correctly, and check what a
  Viewer can reach as described in `docs/OPERATIONS_GUIDE.md` ("Run this on a schedule, not
  only when someone notices").
- The tag filter trusts tags. Anyone who can tag a resource with a team's application tag
  value makes it appear on that team's dashboards. Control who may apply which tag values with
  IAM conditions (`aws:RequestTag`, `aws:TagKeys`) or tag policies / SCPs in AWS Organizations.
- If teams must not be able to see each other's metrics, give each team its own CloudWatch
  data source and IAM role (scoped by namespace/tags), apply Amazon Managed Grafana data
  source permissions, or use one Grafana workspace per tenant.

## Known Security Considerations

| Item | Category | Rationale |
|------|----------|-----------|
| `$account_id` dashboard variable (was SD-1) | Mitigated (URL path untested) | Option values are now plain 12-digit account IDs, validated in `modules/resource-scope`; "All" is a regex alternation of the configured accounts; the variable sets `allowCustomValue: false`, Grafana's setting for refusing values outside the list (stored on the deployed dashboards). Whether Grafana refuses a hand-edited `?var-account_id=` URL value was not tested in this repo. Treat the variable as view-scoping, like the tag filter, and enable data source permissions in Amazon Managed Grafana so only intended teams can query the shared data source. The earlier design interpolated SQL fragments with `:raw`. |
| Tag value in the PromQL selector | Mitigated | `modules/resource-scope` backslash-escapes `\` and `"`. Verified live: an unescaped selector-breakout payload widened the query to another application's instance; the escaped form matched nothing. Covered by `terraform test`. |
| Grafana token requires org Admin | Security Debt | Needed to manage folder permissions. Mitigate with a dedicated service account, token expiry and rotation. |
| `scripts/onboard_team.py` runs `terraform apply -auto-approve` | Security Debt | Local convenience CLI; it echoes every command and asks for confirmation unless `--yes`. In CI, use `terraform plan -out` + review + `apply tfplan` as `examples/cicd/buildspec.yml` does. |
| CodeBuild example downloads Terraform with a same-origin SHA256 check | Security Debt | Version pinned and checksum verified; signature of SHA256SUMS is not verified. |
| `subprocess` / `urllib` call sites carry `# nosec` / `# nosemgrep` comments | Documented | Each is list-form argv with validated inputs, or an `urlopen` preceded by an explicit scheme check. See the comment at each site. |

## Production Hardening Recommendations

- **Variables**: keep every user-selectable variable `allowCustomValue: false` and keep
  option values as plain identifiers, never query fragments. `generate_templates.py` lints
  for the first; review new variables for the second.
- **Centralized data**: the destination account holds every source account's metrics. Limit
  who can assume roles in it, and give the Grafana data source role only the two PromQL
  actions above.
- **Tenant isolation**: one CloudWatch data source + IAM role per team (restrict with
  `cloudwatch:namespace` and resource-tag conditions), or one Grafana workspace per tenant;
  enable data source permissions in Amazon Managed Grafana.
- **Grafana token**: dedicated service account, short token expiry, store in your CI secret
  store (e.g. AWS Secrets Manager / Parameter Store) and inject as an environment variable.
- **State bucket**: SSE-KMS with a customer managed key, versioning, Block Public Access,
  `aws:SecureTransport` deny policy, access logging; restrict `s3:GetObject` on
  `*.tfstate` to the pipeline role.
- **Pipeline**: run `terraform plan`, require review, then `apply` the saved plan; verify the
  Terraform download signature (`SHA256SUMS.sig`) or use an image that ships Terraform.
- **Verification**: schedule `scripts/scheduled_checks.sh` (permission reconciliation and
  dashboard scope check) and alert on drift. Check Viewer access separately, as described in
  `docs/OPERATIONS_GUIDE.md`.

## Resource Cleanup

1. For each dashboard set: `cd dashboard-set && terraform init -reconfigure
   -backend-config=../backend.hcl -backend-config="key=<that set's key>" && terraform destroy
   -var-file=../shared.auto.tfvars -var-file=<that set's tfvars>`. Deleting a `grafana_folder`
   removes the dashboards inside it.
2. Then the platform stack: `cd platform && terraform init -reconfigure
   -backend-config=../backend.hcl -backend-config="key=grafana/platform.tfstate" && terraform destroy`.
3. Revoke the Grafana service-account token. Delete the Terraform state objects and the
   state bucket if no longer needed.

See [HOW_TO_USE.md → Cleanup](HOW_TO_USE.md#cleanup) for the exact commands used by this
repository's own backend key naming.

## Dependencies

No third-party libraries are bundled; Python tooling uses the standard library only.

| Dependency | Version | Notes |
|------------|---------|-------|
| Terraform | >= 1.11.0 | Required for S3-native state locking (`use_lockfile`). |
| `grafana/grafana` Terraform provider | ~> 4.49 (lock file) | MPL-2.0. Not the Grafana server — vulnerability scanners may mis-attribute Grafana server CVEs to this provider. |
| `hashicorp/aws` Terraform provider | per lock file | MPL-2.0. |
| OPA (`examples/policy-as-code`) | any recent | Optional, for request validation examples. |
