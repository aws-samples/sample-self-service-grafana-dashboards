# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Tests for attach-vs-create team folders (existing_team_folder_uids)
# =============================================================================
# Covers the case where a team's Teams/<team>/ folder (and often its Grafana
# team too) already exists in the customer's Grafana instance before this
# module is ever applied — the module must attach to it, not try to create a
# duplicate, and must not touch its permissions unless explicitly told to.
#
# `command = plan` throughout: this only exercises the resource graph and
# preconditions, no provider credentials or API calls needed.
#
#   cd modules/platform-stack && terraform init && terraform test
#
# The grafana ~> 4.x provider requires an explicit, configured provider block
# even to PLAN some resources (e.g. grafana_folder_permission) — confirmed
# when this repo upgraded its pinned provider version (see
# modules/dashboard-set/tests/contract.tftest.hcl's identical note). Without
# this block every run below fails with "The Grafana Provider is missing a
# configuration for the Grafana API" despite never actually calling it.
# =============================================================================

provider "grafana" {
  url  = "http://localhost:3000"
  auth = "test-token-never-used-command-is-plan-only"
}

variables {
  grafana_url       = "https://example.invalid"
  grafana_api_token = "test-token"
  data_source_uid   = "" # unused by this module directly; data-source module handles it
  admin_team_id     = 1
  bau_team_id       = 2
  folder_nesting    = "nested"
}

run "all_new_teams_creates_every_folder" {
  # Baseline: no existing_team_folder_uids at all — every team's folder is
  # created, matching pre-existing behaviour exactly. team_root_folder_uids
  # (known only after apply here, since neither team's folder pre-exists) is
  # the module's own output, so we can only assert the plan succeeds and both
  # keys appear in the RESOURCE that would create them — checked via the
  # permission resource instead, which is at THIS module's root and therefore
  # directly referenceable.
  command = plan
  variables {
    team_names            = ["team1", "team2"]
    team_grafana_team_ids = { team1 = 14, team2 = 15 }
  }

  assert {
    condition     = contains(keys(grafana_folder_permission.team_root), "team1") && contains(keys(grafana_folder_permission.team_root), "team2")
    error_message = "expected both teams to get a managed permission grant when neither is marked as existing"
  }
}

run "existing_team_folder_is_attached_not_created" {
  # team4's folder already exists (e.g. created by hand, or migrated) — it
  # must be excluded from the create set entirely, and the module's own
  # team_root_folder_uids output must echo back the SAME uid we supplied
  # (bfwj0xfgs27swc), proving it was attached rather than replaced by a
  # newly-created folder with a different (unknown-until-apply) uid.
  command = plan
  variables {
    team_names                = ["team1", "team4"]
    team_grafana_team_ids     = { team1 = 14, team4 = 7 }
    existing_team_folder_uids = { team4 = "bfwj0xfgs27swc" }
  }

  assert {
    condition     = contains(keys(grafana_folder_permission.team_root), "team1")
    error_message = "team1 (not marked existing) should still get a managed permission grant"
  }
  assert {
    condition     = !contains(keys(grafana_folder_permission.team_root), "team4")
    error_message = "team4 is marked as existing_team_folder_uids and must NOT get a managed permission grant by default"
  }
  assert {
    condition     = output.team_root_folder_uids["team4"] == "bfwj0xfgs27swc"
    error_message = "team4's folder uid must be the EXISTING one supplied, not a newly-created folder's uid"
  }
}

run "existing_team_permissions_left_alone_by_default" {
  # Without manage_permissions_for_existing_teams, an attached team's folder
  # permission resource must not be planned at all — its existing grants stay
  # exactly as they are.
  command = plan
  variables {
    team_names                = ["team4"]
    team_grafana_team_ids     = { team4 = 7 }
    existing_team_folder_uids = { team4 = "bfwj0xfgs27swc" }
  }

  assert {
    condition     = !contains(keys(grafana_folder_permission.team_root), "team4")
    error_message = "an attached team not opted into manage_permissions_for_existing_teams must get no managed permission resource"
  }
}

run "existing_team_permissions_managed_when_opted_in" {
  # With the explicit opt-in, the module DOES manage (and will enforce) that
  # folder's permissions going forward.
  command = plan
  variables {
    team_names                            = ["team4"]
    team_grafana_team_ids                 = { team4 = 7 }
    existing_team_folder_uids             = { team4 = "bfwj0xfgs27swc" }
    manage_permissions_for_existing_teams = ["team4"]
  }

  assert {
    condition     = contains(keys(grafana_folder_permission.team_root), "team4")
    error_message = "an attached team opted into manage_permissions_for_existing_teams should get a managed permission resource"
  }
}
