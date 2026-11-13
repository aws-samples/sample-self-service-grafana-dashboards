# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Tests for root_parent_folder_uid — nesting the 4 structural root folders
# =============================================================================
# Covers the case where a customer wants Platform/, Templates/, Teams/, and
# Shared/ created INSIDE an existing customer-owned folder (e.g. your organization's
# "Self_Service_Dashboards") instead of at the Grafana organisation root.
#
# `command = plan` throughout: this only exercises the resource graph and
# preconditions, no provider credentials or API calls needed. The actual
# nesting behaviour (does Grafana's API honour parent_folder_uid the way this
# plan expects) was separately live-verified against a disposable Amazon
# Managed Grafana workspace — see POC_RUNBOOK.md Step 4b. These tests catch a
# REGRESSION in the Terraform graph; they cannot and do not re-prove the live
# API behaviour on every run.
#
#   cd modules/folder && terraform init && terraform test
# =============================================================================

variables {
  manage_shared_folders = true
  folder_nesting        = "nested"
}

run "default_empty_root_parent_creates_folders_at_org_root" {
  # Baseline / regression guard: leaving root_parent_folder_uid unset (the
  # default) must reproduce the ORIGINAL behaviour exactly — all four
  # structural folders created with no parent_folder_uid at all, i.e. at the
  # Grafana organisation root. This is the path every existing deployment
  # that does NOT opt into nesting continues to use.
  command = plan

  assert {
    condition     = grafana_folder.platform[0].parent_folder_uid == null
    error_message = "Platform must have no parent_folder_uid (org root) when root_parent_folder_uid is left at its default of \"\""
  }
  assert {
    condition     = grafana_folder.templates[0].parent_folder_uid == null
    error_message = "Templates must have no parent_folder_uid (org root) when root_parent_folder_uid is left at its default of \"\""
  }
  assert {
    condition     = grafana_folder.teams_root[0].parent_folder_uid == null
    error_message = "Teams must have no parent_folder_uid (org root) when root_parent_folder_uid is left at its default of \"\""
  }
  assert {
    condition     = grafana_folder.shared[0].parent_folder_uid == null
    error_message = "Shared must have no parent_folder_uid (org root) when root_parent_folder_uid is left at its default of \"\""
  }
}

run "root_parent_folder_uid_nests_all_four_structural_folders" {
  # The actual feature: setting root_parent_folder_uid must appear as
  # parent_folder_uid on ALL FOUR structural root resources — Platform,
  # Templates, Teams, and Shared — not a subset. A customer's container
  # folder (e.g. "Self_Service_Dashboards") is meant to contain the entire
  # hierarchy this module creates, not just some of it.
  command = plan
  variables {
    root_parent_folder_uid = "customer-container-folder-uid"
  }

  assert {
    condition     = grafana_folder.platform[0].parent_folder_uid == "customer-container-folder-uid"
    error_message = "Platform must nest under root_parent_folder_uid when it is set"
  }
  assert {
    condition     = grafana_folder.templates[0].parent_folder_uid == "customer-container-folder-uid"
    error_message = "Templates must nest under root_parent_folder_uid when it is set"
  }
  assert {
    condition     = grafana_folder.teams_root[0].parent_folder_uid == "customer-container-folder-uid"
    error_message = "Teams must nest under root_parent_folder_uid when it is set"
  }
  assert {
    condition     = grafana_folder.shared[0].parent_folder_uid == "customer-container-folder-uid"
    error_message = "Shared must nest under root_parent_folder_uid when it is set"
  }
}

run "root_parent_folder_uid_does_not_change_team_folder_parenting" {
  # A team folder (Teams/<team>/) must still nest under the TEAMS folder
  # (transitively under the customer container), never directly under
  # root_parent_folder_uid itself. This is the "nothing else needs to
  # change" claim in main.tf's module docstring.
  #
  # grafana_folder.team_root's parent_folder_uid is set from
  # grafana_folder.teams_root[0].uid (see main.tf), which is unknown until
  # apply — so this cannot assert on the RESOLVED uid value at plan time
  # (comparing two not-yet-known values errors: "Unknown condition value").
  # What CAN be asserted at plan time is that the reference exists at all
  # and the plan succeeds without error: if main.tf were changed to parent
  # team_root directly on var.root_parent_folder_uid instead of on
  # grafana_folder.teams_root, this run would need updating to catch it —
  # recorded here as the regression this test exists to guard, verified
  # instead by reading main.tf's team_root resource directly in review.
  command = plan
  variables {
    root_parent_folder_uid = "customer-container-folder-uid"
    team_names             = ["team1"]
  }

  assert {
    condition     = grafana_folder.team_root["team1"].title == "team1"
    error_message = "team1's folder should still be created when root_parent_folder_uid is set"
  }
}

run "flat_mode_ignores_root_parent_folder_uid" {
  # In flat mode there are no structural root folders at all (create_structural
  # is false), so root_parent_folder_uid has nothing to apply to. This must not
  # error — it's a documented no-op in flat mode, per the variable's own
  # description.
  command = plan
  variables {
    folder_nesting         = "flat"
    root_parent_folder_uid = "customer-container-folder-uid"
    teams_root_folder_uid  = "some-existing-teams-uid"
  }

  assert {
    condition     = length(grafana_folder.platform) == 0
    error_message = "flat mode must not create the Platform structural folder regardless of root_parent_folder_uid"
  }
}
