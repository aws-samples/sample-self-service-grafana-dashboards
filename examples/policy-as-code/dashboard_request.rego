# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# EXAMPLE — policy-as-code translation of docs/MODULE_CONTRACT.md
# =============================================================================
# This is an OPTIONAL example, not wired into anything in this repository.
# It exists to show how a team could reject a malformed request BEFORE it
# reaches `terraform plan` at all — as a pre-commit hook or a required PR
# check against any changed file under requests/ — rather than catching it
# only at intake (scripts/new_request.py) or at plan time (the module's own
# preconditions, mirrored by modules/dashboard-set/tests/*.tftest.hcl).
#
# This policy MIRRORS those two layers; it does not replace them. If this
# policy and the module ever disagree about whether a request is valid, one
# of them is wrong — same principle docs/MODULE_CONTRACT.md already states
# for intake vs. module validation.
#
# INPUT SHAPE
# -----------
# Run this against a JSON rendering of one request's fields — the same
# fields scripts/new_request.py writes into a *.tfvars file. See
# render_request.py in this directory for a small helper that converts a
# *.tfvars request file into the JSON this policy expects (a real CI
# integration would likely use a proper HCL-to-JSON library instead of that
# helper, which is intentionally minimal).
#
# Example:
#   {
#     "placement": "team",
#     "team_name": "team-alpha",
#     "app_name": "payments",
#     "scope_mode": "tag_filtered",
#     "application_tag_values": ["payments"],
#     "owner_team_id": 14,
#     "editor_team_ids": [],
#     "viewer_team_ids": [],
#     "org_wide_read": false
#   }
#
# USAGE
# -----
#   opa eval -i request.json -d dashboard_request.rego "data.dashboard_request.deny"
#
# A non-empty result means the request would be rejected, with the same
# reasons docs/MODULE_CONTRACT.md documents.
# =============================================================================

package dashboard_request

import rego.v1

# -----------------------------------------------------------------------------
# Table 1 — placement x scope_mode x tag values
# -----------------------------------------------------------------------------

tag_count := count(object.get(input, "application_tag_values", []))

deny contains msg if {
	input.placement == "team"
	input.scope_mode == "tag_filtered"
	tag_count != 1
	msg := sprintf("team placement needs exactly ONE application_tag_values entry, got %d", [tag_count])
}

deny contains msg if {
	input.placement == "team"
	input.scope_mode == "unscoped"
	msg := "team placement must never be unscoped — an application team must not receive an estate-wide view. Use placement = platform instead."
}

deny contains msg if {
	input.placement == "platform"
	input.scope_mode == "unscoped"
	tag_count > 0
	msg := "platform + unscoped ignores application_tag_values, so supplying both is contradictory — drop the tag values or use scope_mode = tag_filtered"
}

deny contains msg if {
	input.placement == "platform"
	input.scope_mode == "tag_filtered"
	tag_count == 0
	msg := "platform + tag_filtered needs at least one application_tag_values entry, otherwise it is unscoped in all but name — state scope_mode = unscoped explicitly instead"
}

deny contains msg if {
	input.placement == "shared"
	input.scope_mode == "unscoped"
	msg := "shared placement must never be unscoped — a shared folder is not an estate view. Use placement = platform instead."
}

deny contains msg if {
	input.placement == "shared"
	input.scope_mode == "tag_filtered"
	tag_count == 0
	msg := "shared + tag_filtered needs at least one application_tag_values entry, otherwise every participating team would see the whole region"
}

# -----------------------------------------------------------------------------
# Table 2 — access fields per placement
# -----------------------------------------------------------------------------

deny contains msg if {
	input.placement == "team"
	object.get(input, "owner_team_id", 0) <= 0
	msg := "team placement requires owner_team_id > 0"
}

deny contains msg if {
	input.placement == "team"
	count(object.get(input, "viewer_team_ids", [])) > 0
	msg := "team placement must not set viewer_team_ids — the team folder IS the isolation boundary; use placement = shared for a cross-team view"
}

deny contains msg if {
	input.placement == "team"
	count(object.get(input, "editor_team_ids", [])) > 0
	msg := "team placement must not set editor_team_ids — same reasoning as viewer_team_ids"
}

deny contains msg if {
	input.placement == "team"
	object.get(input, "org_wide_read", false) == true
	msg := "team placement must not set org_wide_read — this would defeat the folder's isolation outright"
}

deny contains msg if {
	input.placement == "shared"
	object.get(input, "org_wide_read", false) == true
	msg := "shared placement must not set org_wide_read — a shared folder carries several applications' data on one page, so org-wide read hands every team a cross-application view"
}

deny contains msg if {
	input.placement == "shared"
	count(object.get(input, "editor_team_ids", [])) == 0
	count(object.get(input, "viewer_team_ids", [])) == 0
	msg := "shared placement needs at least one entry in editor_team_ids or viewer_team_ids — otherwise only the platform-operator teams could open it, which is almost always a forgotten team ID"
}

deny contains msg if {
	input.placement == "platform"
	object.get(input, "owner_team_id", 0) > 0
	msg := "platform placement must not set owner_team_id — a platform set has no single owning team"
}

# -----------------------------------------------------------------------------
# Naming conventions
# -----------------------------------------------------------------------------

deny contains msg if {
	not regex.match(`^[a-z0-9-]+$`, object.get(input, "team_name", ""))
	msg := sprintf("team_name must be lowercase alphanumeric with hyphens, got %q", [input.team_name])
}

deny contains msg if {
	not regex.match(`^[a-z0-9-]+$`, object.get(input, "app_name", ""))
	msg := sprintf("app_name must be lowercase alphanumeric with hyphens, got %q", [input.app_name])
}

# -----------------------------------------------------------------------------
# The injection sanity bound — see modules/resource-scope/main.tf for
# the actual fix. This policy rejects the same bound; the real fix (PromQL
# string escaping) lives in Terraform and is NOT duplicated here — this is a
# cheap pre-commit reject, not a substitute for that escaping.
# -----------------------------------------------------------------------------

deny contains msg if {
	some v in object.get(input, "application_tag_values", [])
	count(v) > 256
	msg := sprintf("application_tag_values entry %q is over 256 characters (AWS tag value limit)", [v])
}

deny contains msg if {
	some v in object.get(input, "application_tag_values", [])
	regex.match(`[\x00-\x1f]`, v)
	msg := sprintf("application_tag_values entry %q contains a control character, which is never valid in a real tag value", [v])
}
