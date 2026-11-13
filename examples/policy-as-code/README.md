# Example: policy-as-code pre-commit check

**Optional.** Nothing in this repository runs this automatically — it's an
example of wiring the request contract (`docs/MODULE_CONTRACT.md`) into a
pre-commit hook or a required pull-request check, so a hand-edited or
pipeline-generated `.tfvars` file that bypasses `scripts/new_request.py` is
still caught before it reaches `terraform plan`, not just at apply time.

Needs [Open Policy Agent](https://www.openpolicyagent.org/) (`opa`) installed
locally — nothing else.

## What's here

- `dashboard_request.rego` — the policy itself. Mirrors every rule in
  `docs/MODULE_CONTRACT.md` Tables 1 and 2, plus an injection sanity
  bound (length and control-character checks) on the application tag
  value — the actual fix is the PromQL string escaping in
  `modules/resource-scope/main.tf`, which this policy does not duplicate;
  it only mirrors the same cheap bound as an earlier, pre-apply check.
- `dashboard_request_test.rego` — 13 test cases, run with `opa test .`.
- `render_request.py` — a deliberately minimal `.tfvars` → JSON converter,
  so the policy has something to evaluate without pulling in a full HCL
  parser. It only understands the handful of assignment shapes
  `scripts/new_request.py` itself ever writes. A real CI integration would
  likely use a proper HCL-to-JSON library instead.

## Try it

```bash
cd examples/policy-as-code

# Run the policy's own test suite
opa test . -v

# Check a real worked example from this repo
python3 render_request.py ../requests/teams/team1/payments.tfvars.example \
  > /tmp/request.json
opa eval -i /tmp/request.json -d dashboard_request.rego \
  "data.dashboard_request.deny"
# -> [] (empty — the example request is valid)

# Check a deliberately bad one
echo '{"placement": "team", "team_name": "team1", "app_name": "payments", "scope_mode": "unscoped", "owner_team_id": 14}' \
  | opa eval -i /dev/stdin -d dashboard_request.rego "data.dashboard_request.deny"
# -> one denial, explaining why
```

## Wiring this into a real check

A pre-commit hook or CI step that runs against every changed file under
`requests/`:

```bash
for f in $(git diff --name-only --diff-filter=ACM -- 'requests/**/*.tfvars'); do
  python3 examples/policy-as-code/render_request.py "$f" > /tmp/req.json
  denials=$(opa eval -i /tmp/req.json -d examples/policy-as-code/dashboard_request.rego \
    "data.dashboard_request.deny" --format raw)
  if [ "$denials" != "[]" ]; then
    echo "policy violation in $f: $denials" >&2
    exit 1
  fi
done
```

This is **additive, not a replacement** for the two layers that already
exist: `scripts/new_request.py` (actionable message at request time) and
the module's own preconditions (`modules/dashboard-set/main.tf`, backstopped
by `modules/dashboard-set/tests/*.tftest.hcl`). If this policy and the
module ever disagree about whether a request is valid, one of them is
wrong — same principle `docs/MODULE_CONTRACT.md` already states for the
first two layers.
