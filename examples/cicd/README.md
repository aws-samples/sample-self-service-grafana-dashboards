# Example: triggering this from a pipeline

**Optional, illustrative only.** This repository deliberately ships the
Terraform and the intake scripts (`scripts/new_request.py`,
`scripts/onboard_team.py`) without prescribing a specific CI/CD tool — see
`README.md`'s "Request flow" section. The same three steps (validate → plan →
apply) work unchanged whether you run them by hand from a workstation, from
GitHub Actions, from AWS CodePipeline, or from anything else.

`buildspec.yml` in this directory is ONE way to wire that flow into AWS
CodeBuild, for teams standardizing on AWS-native CI/CD. It is not deployed or
referenced by anything else in this repository, and it is not a complete
pipeline — see the comments at the top of that file for exactly what it does
and does not cover (a real pipeline needs a plan stage, an approval-gated
apply stage, a source action, and scoped IAM around all of it; this file is
the build step only).

## What it assumes

- `TF_STATE_KEY` and `TFVARS_FILE` are supplied by whatever triggers the
  build — in a real pipeline, these come from which file changed in the pull
  request (one request under `requests/`), not a hard-coded value.
- `TF_VAR_grafana_api_token` comes from AWS Secrets Manager via CodeBuild's
  own `secrets-manager` environment variable syntax (commented in the file)
  — never a plaintext buildspec value.
- The three module `terraform test` suites and `scripts/test_new_request.sh`
  are the same checks `CONTRIBUTING.md` already asks a human contributor to
  run before opening a PR; running them in the build is the same bar, not a
  new one.

## Composing with the policy-as-code example

`examples/policy-as-code/` shows a pre-plan check against the module
contract. A real pipeline would typically run that check as an earlier,
faster-failing step in the same build, before the `terraform init`/`plan`
calls this buildspec runs — rejecting a malformed request in milliseconds
instead of waiting on a Terraform plan to fail.
