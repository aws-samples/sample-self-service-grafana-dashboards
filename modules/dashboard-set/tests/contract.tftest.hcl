# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Contract tests for modules/dashboard-set
# =============================================================================
# One case per cell of docs/MODULE_CONTRACT.md. Runs in seconds, makes NO AWS or
# Grafana API calls, and needs no credentials.
#
#   cd modules/dashboard-set && terraform init && terraform test
#
# WHY THESE EXIST
# ---------------
# Module correctness was previously provable only by a live apply to a real Grafana
# workspace: two applies, real cost, and a real AWS account. Nobody runs that
# before a small change, so module edits had no feedback at all.
#
# Every `expect_failures` case below corresponds to a combination that previously
# either produced a dashboard showing far more data than intended, or accepted a
# restriction and silently discarded it.
#
# `command = plan` throughout: preconditions are evaluated at plan time, so no
# REAL provider credentials or API calls are required — the dummy url/auth
# below are never dialed. They ARE still needed, though: the grafana provider
# (~> 4.x) requires a configured provider even to PLAN some resources (e.g.
# grafana_folder_permission), which older 2.x versions did not require. Without
# this block, several of the "valid" runs below fail with "The Grafana
# Provider is missing a configuration for the Grafana API" despite never
# calling it — confirmed when upgrading this repo's pinned provider version.
# =============================================================================

provider "grafana" {
  url  = "http://localhost:3000"
  auth = "test-token-never-used-command-is-plan-only"
}

# Placeholder folder UIDs. The module only checks they are non-empty; nothing is
# created because we never apply.
variables {
  data_source_uid = "ds-test"
  # A team set nests under its TEAM folder (Teams/<team>/), which is what lets the
  # team's grant be inherited instead of repeated per application.
  team_folder_uid       = "fld-team1"
  teams_root_folder_uid = "fld-teams"
  platform_folder_uid   = "fld-platform"
  shared_folder_uid     = "fld-shared"
  admin_team_id         = 1
  bau_team_id           = 2
  region                = "us-east-2"
  services              = ["ec2"]
  account_ids           = ["111122223333"]
}

# =============================================================================
# VALID CASES — Table 1
# =============================================================================

run "valid_team_one_application" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
  }
}

run "valid_platform_unscoped_estate_view" {
  command = plan
  variables {
    placement     = "platform"
    folder_name   = "Estate Health"
    team_name     = "platform"
    app_name      = "estate"
    scope_mode    = "unscoped"
    org_wide_read = true
  }
}

run "valid_platform_tag_scoped_to_a_group" {
  command = plan
  variables {
    placement              = "platform"
    folder_name            = "Tier-1 Services"
    team_name              = "platform"
    app_name               = "tier1"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "checkout"]
    org_wide_read          = true
  }
}

run "valid_shared_multi_application" {
  command = plan
  variables {
    placement              = "shared"
    folder_name            = "Order to Cash"
    team_name              = "programme"
    app_name               = "order-to-cash"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "inventory", "fulfilment"]
    viewer_team_ids        = [14, 15, 16]
    editor_team_ids        = [10]
  }
}

run "valid_shared_single_application" {
  # A single application's dashboards shared with the platform team and a programme office is
  # a real case, and differs from a team set in who may read it.
  command = plan
  variables {
    placement              = "shared"
    folder_name            = "Payments Platform"
    team_name              = "programme"
    app_name               = "payments-platform"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    viewer_team_ids        = [1, 10]
  }
}

run "valid_platform_operator_only" {
  # Security telemetry is account-level and cannot be tag-scoped, so it belongs at
  # platform level — but the panels expose account-level signal, so read goes to
  # named teams rather than the whole organisation.
  command = plan
  variables {
    placement       = "platform"
    folder_name     = "Security Posture"
    team_name       = "platform"
    app_name        = "security"
    services        = ["security"]
    scope_mode      = "unscoped"
    org_wide_read   = false
    viewer_team_ids = [3]
  }
}

run "valid_platform_with_editor_team" {
  # Previously accepted and SILENTLY DISCARDED. A network team maintaining
  # "Network Backbone" is legitimate, so the field now takes effect.
  command = plan
  variables {
    placement       = "platform"
    folder_name     = "Network Backbone"
    team_name       = "network"
    app_name        = "backbone"
    services        = ["vpc"]
    scope_mode      = "unscoped"
    editor_team_ids = [7]
  }
}

# =============================================================================
# REJECTED — Table 1: placement x scope_mode x tag values
# =============================================================================

run "reject_tag_resolved_removed" {
  # THE DEFECT this guards against reappearing: tag_resolved was the OLD scope
  # mode (resolve tag to resource IDs at provisioning time via
  # scripts/resolve_tagged_resources.py, inject as a CloudWatch SEARCH()
  # OR-set). It was replaced by tag_filtered (query-time tag matching) and
  # must be rejected, not silently accepted and misrouted.
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_resolved"
    application_tag_values = ["payments"]
    owner_team_id          = 14
  }
  expect_failures = [var.scope_mode]
}

run "reject_team_unscoped" {
  # THE DEFECT: an application team receiving an estate-wide view.
  command = plan
  variables {
    placement     = "team"
    team_name     = "team1"
    app_name      = "payments"
    scope_mode    = "unscoped"
    owner_team_id = 14
  }
  expect_failures = [grafana_folder.this]
}

run "reject_team_no_tag_values" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = []
    owner_team_id          = 14
  }
  expect_failures = [grafana_folder.this]
}

run "reject_team_multiple_applications" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "inventory"]
    owner_team_id          = 14
  }
  expect_failures = [grafana_folder.this]
}

run "reject_shared_unscoped" {
  command = plan
  variables {
    placement       = "shared"
    folder_name     = "Order to Cash"
    team_name       = "programme"
    app_name        = "order-to-cash"
    scope_mode      = "unscoped"
    viewer_team_ids = [14, 15]
  }
  expect_failures = [grafana_folder.this]
}

run "reject_shared_no_tag_values" {
  command = plan
  variables {
    placement              = "shared"
    folder_name            = "Order to Cash"
    team_name              = "programme"
    app_name               = "order-to-cash"
    scope_mode             = "tag_filtered"
    application_tag_values = []
    viewer_team_ids        = [14, 15]
  }
  expect_failures = [grafana_folder.this]
}

run "reject_platform_unscoped_with_tag_values" {
  # Contradictory: unscoped ignores tag values, so the requester's restriction
  # would vanish without a trace.
  command = plan
  variables {
    placement              = "platform"
    folder_name            = "Estate Health"
    team_name              = "platform"
    app_name               = "estate"
    scope_mode             = "unscoped"
    application_tag_values = ["payments"]
  }
  expect_failures = [grafana_folder.this]
}

run "reject_platform_tag_filtered_no_tag_values" {
  command = plan
  variables {
    placement              = "platform"
    folder_name            = "Tier-1 Services"
    team_name              = "platform"
    app_name               = "tier1"
    scope_mode             = "tag_filtered"
    application_tag_values = []
  }
  expect_failures = [grafana_folder.this]
}

# =============================================================================
# REJECTED — Table 2: access fields per placement
# =============================================================================

run "reject_team_without_owner_team_id" {
  # Without it the folder exists but nobody on the requesting team can open it.
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 0
  }
  expect_failures = [grafana_folder.this]
}

run "reject_team_with_viewer_team_ids" {
  # THE DEFECT: viewer_team_ids was applied unconditionally, so a hand-written
  # tfvars could silently open a team's folder to arbitrary other teams.
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
    viewer_team_ids        = [99]
  }
  expect_failures = [grafana_folder.this]
}

run "reject_team_with_editor_team_ids" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
    editor_team_ids        = [99]
  }
  expect_failures = [grafana_folder.this]
}

run "reject_team_org_wide_read" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
    org_wide_read          = true
  }
  expect_failures = [grafana_folder.this]
}

run "reject_shared_org_wide_read" {
  # A shared dashboard carries several applications' data on one page, so org-wide
  # read would hand every team a cross-application view.
  command = plan
  variables {
    placement              = "shared"
    folder_name            = "Order to Cash"
    team_name              = "programme"
    app_name               = "order-to-cash"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "inventory"]
    viewer_team_ids        = [14, 15]
    org_wide_read          = true
  }
  expect_failures = [grafana_folder.this]
}

run "reject_shared_with_no_audience" {
  command = plan
  variables {
    placement              = "shared"
    folder_name            = "Order to Cash"
    team_name              = "programme"
    app_name               = "order-to-cash"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "inventory"]
    viewer_team_ids        = []
    editor_team_ids        = []
  }
  expect_failures = [grafana_folder.this]
}

run "reject_platform_with_owner_team_id" {
  command = plan
  variables {
    placement     = "platform"
    folder_name   = "Estate Health"
    team_name     = "platform"
    app_name      = "estate"
    scope_mode    = "unscoped"
    owner_team_id = 14
  }
  expect_failures = [grafana_folder.this]
}

# =============================================================================
# REJECTED — Table 3: platform-stack handoff
# =============================================================================

run "reject_platform_without_parent_folder_uid" {
  command = plan
  variables {
    placement           = "platform"
    folder_name         = "Estate Health"
    team_name           = "platform"
    app_name            = "estate"
    scope_mode          = "unscoped"
    platform_folder_uid = ""
  }
  expect_failures = [grafana_folder.this]
}

run "reject_shared_without_parent_folder_uid" {
  command = plan
  variables {
    placement              = "shared"
    folder_name            = "Order to Cash"
    team_name              = "programme"
    app_name               = "order-to-cash"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "inventory"]
    viewer_team_ids        = [14]
    shared_folder_uid      = ""
  }
  expect_failures = [grafana_folder.this]
}

run "reject_empty_data_source_uid" {
  # THE DEFECT THIS GUARDS AGAINST: the platform stack now defaults to
  # manage_data_source = false (attach to your organization's existing CloudWatch data
  # source rather than create a new one). If existing_data_source_uid /
  # existing_data_source_name were never set, the handoff's data_source_uid is
  # empty, and every dashboard in the set would be provisioned with no data source
  # at all. Catch that at plan time, not by opening a blank dashboard.
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
    data_source_uid        = ""
  }
  expect_failures = [grafana_folder.this]
}

# =============================================================================
# REJECTED — naming conventions
# =============================================================================

run "reject_uppercase_team_name" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "Team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
  }
  expect_failures = [var.team_name]
}

run "reject_invalid_placement" {
  command = plan
  variables {
    placement              = "departmental"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
  }
  expect_failures = [var.placement]
}

# =============================================================================
# FLAT MODE — Grafana 10.x with the nestedFolders toggle OFF
# =============================================================================
# With the toggle off, parent_folder_uid is silently ignored: every folder lands at
# the root and permissions do not inherit. Flat mode composes the path into the
# folder title and grants the owning team on each application folder, because there
# is nothing to inherit from.
#
# These cases exist because the failure mode with the toggle off is invisible — the
# apply succeeds and the hierarchy is simply fiction.

run "valid_flat_team_needs_no_parent_uid" {
  command = plan
  variables {
    folder_nesting         = "flat"
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
    team_folder_uid        = ""
    teams_root_folder_uid  = ""
  }
}

run "valid_flat_platform_needs_no_parent_uid" {
  command = plan
  variables {
    folder_nesting      = "flat"
    placement           = "platform"
    folder_name         = "Estate Health"
    team_name           = "platform"
    app_name            = "estate"
    scope_mode          = "unscoped"
    org_wide_read       = true
    platform_folder_uid = ""
  }
}

run "valid_flat_shared_needs_no_parent_uid" {
  command = plan
  variables {
    folder_nesting         = "flat"
    placement              = "shared"
    folder_name            = "Order to Cash"
    team_name              = "programme"
    app_name               = "order-to-cash"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments", "inventory"]
    viewer_team_ids        = [14, 15]
    shared_folder_uid      = ""
  }
}

run "reject_invalid_folder_nesting" {
  command = plan
  variables {
    folder_nesting         = "hierarchical"
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
  }
  expect_failures = [var.folder_nesting]
}

run "reject_nested_team_without_team_folder_uid" {
  # In nested mode this is the grant-bearing parent. Without it the folder lands at
  # the org root AND loses the inherited team grant, so nobody can open it.
  command = plan
  variables {
    folder_nesting         = "nested"
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    scope_mode             = "tag_filtered"
    application_tag_values = ["payments"]
    owner_team_id          = 14
    team_folder_uid        = ""
  }
  expect_failures = [grafana_folder.this]
}

# =============================================================================
# REJECTED — malicious/malformed application tag values
# =============================================================================
# application_tag_values is supplied by the REQUESTING team at intake, and
# modules/resource-scope builds literal PromQL label matchers out of each
# entry (quote and backslash characters are escaped there — see
# that module's main.tf and its own tests). These two cases are the sanity
# bound enforced at THIS module's boundary: not a substitute for the
# escaping, but a cheap reject for an entry that could never be a real tag
# value regardless of escaping.

run "reject_application_tag_value_with_control_character" {
  command = plan
  variables {
    placement = "team"
    team_name = "team1"
    app_name  = "payments"
    # A newline embedded in a tag value has no legitimate purpose and could
    # otherwise smuggle extra lines into generated PromQL/JSON.
    application_tag_values = ["payments\nDROP"]
    owner_team_id          = 14
  }
  expect_failures = [var.application_tag_values]
}

run "reject_application_tag_value_over_256_characters" {
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    application_tag_values = [join("", [for i in range(257) : "a"])]
    owner_team_id          = 14
  }
  expect_failures = [var.application_tag_values]
}

run "valid_application_tag_value_containing_a_quote" {
  # A real-world tag value CAN legitimately contain an apostrophe (e.g. an
  # application named after a person's name). This must still be ACCEPTED —
  # modules/resource-scope escapes it rather than rejecting it, so the fix
  # for the injection risk must not reject ordinary legitimate input.
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    application_tag_values = ["o'brien"]
    owner_team_id          = 14
  }
}

run "valid_application_tag_value_containing_a_double_quote" {
  # A double quote is the PromQL string delimiter. modules/resource-scope
  # escapes it; the request itself must still be accepted.
  command = plan
  variables {
    placement              = "team"
    team_name              = "team1"
    app_name               = "payments"
    application_tag_values = ["pay\"ments"]
    owner_team_id          = 14
  }
}
