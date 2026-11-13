# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Tests for dashboard_request.rego — run with: opa test .
# =============================================================================
package dashboard_request_test

import data.dashboard_request
import rego.v1

valid_team := {
	"placement": "team",
	"team_name": "team-alpha",
	"app_name": "payments",
	"scope_mode": "tag_filtered",
	"application_tag_values": ["payments"],
	"owner_team_id": 14,
	"editor_team_ids": [],
	"viewer_team_ids": [],
	"org_wide_read": false,
}

test_valid_team_is_not_denied if {
	count(dashboard_request.deny) == 0 with input as valid_team
}

test_team_unscoped_is_denied if {
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"scope_mode": "unscoped"})
}

test_team_with_two_tag_values_is_denied if {
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"application_tag_values": ["payments", "inventory"]})
}

test_team_with_viewer_team_ids_is_denied if {
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"viewer_team_ids": [99]})
}

test_team_without_owner_is_denied if {
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"owner_team_id": 0})
}

test_uppercase_team_name_is_denied if {
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"team_name": "Team-Alpha"})
}

test_platform_unscoped_is_valid if {
	req := {"placement": "platform", "team_name": "platform", "app_name": "estate", "scope_mode": "unscoped"}
	count(dashboard_request.deny) == 0 with input as req
}

test_platform_unscoped_with_tag_values_is_denied if {
	req := {"placement": "platform", "team_name": "platform", "app_name": "estate", "scope_mode": "unscoped", "application_tag_values": ["payments"]}
	count(dashboard_request.deny) > 0 with input as req
}

test_shared_with_no_audience_is_denied if {
	req := {"placement": "shared", "team_name": "programme", "app_name": "o2c", "scope_mode": "tag_filtered", "application_tag_values": ["payments", "inventory"]}
	count(dashboard_request.deny) > 0 with input as req
}

test_shared_with_viewer_is_valid if {
	req := {"placement": "shared", "team_name": "programme", "app_name": "o2c", "scope_mode": "tag_filtered", "application_tag_values": ["payments", "inventory"], "viewer_team_ids": [14, 15]}
	count(dashboard_request.deny) == 0 with input as req
}

# The security case: an injection sanity bound. This policy rejects the
# same sanity bound the Terraform module and intake script enforce; the
# actual injection fix (PromQL string escaping) lives in Terraform, not here.
test_tag_value_with_control_character_is_denied if {
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"application_tag_values": ["payments\nDROP"]})
}

test_tag_value_over_256_chars_is_denied if {
	long_value := concat("", ["a" | some i in numbers.range(1, 257)])
	count(dashboard_request.deny) > 0 with input as object.union(valid_team, {"application_tag_values": [long_value]})
}

# A legitimate apostrophe in a tag value must NOT be denied by this policy —
# escaping it is Terraform's job (modules/resource-scope), not a reason to
# reject the request outright.
test_tag_value_with_apostrophe_is_not_denied if {
	count(dashboard_request.deny) == 0 with input as object.union(valid_team, {"application_tag_values": ["o'brien"]})
}
