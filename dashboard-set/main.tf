# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Dashboard set stack (root module)
# =============================================================================
# Applies ONE dashboard set into your Grafana instance. Run it once per request,
# with that request's tfvars file and its own state key:
#
#   cd dashboard-set
#   terraform init -reconfigure \
#     -backend-config=../backend.hcl \
#     -backend-config="key=grafana/teams/team-alpha-payments.tfstate"
#   terraform apply -var-file=../requests/teams/team-alpha/payments.tfvars
#
# WHY THIS FILE NEVER GROWS
# -------------------------
# The estate will reach hundreds or thousands of dashboards. Nothing here changes
# as that happens: a new request is a new FILE under ../requests/ and a new state
# key. No shared Terraform is edited, so:
#   * one request cannot break another
#   * a plan shows only that request's dashboards
#   * requests apply concurrently instead of queueing on one state lock
#   * automation appends a file, which is a safe thing for a pipeline to do
#
# ../shared.auto.tfvars is loaded automatically and carries the environment-wide
# values (Grafana URL, folder UIDs, data source UID, tag key, team IDs), so a
# request file only has to describe the request itself.
# =============================================================================

module "set" {
  source = "../modules/dashboard-set"

  placement   = var.placement
  folder_name = var.folder_name

  team_name   = var.team_name
  app_name    = var.app_name
  services    = var.services
  account_ids = var.account_ids
  region      = coalesce(var.region, var.default_region)

  scope_mode             = var.scope_mode
  application_tag_key    = var.application_tag_key
  application_tag_values = var.application_tag_values
  additional_regions     = var.additional_regions

  # Handoff from the platform stack, via ../shared.auto.tfvars
  folder_nesting  = var.folder_nesting
  data_source_uid = var.data_source_uid

  # A team set nests under its TEAM folder, which is what lets the team's grant be
  # inherited rather than repeated for each of its applications.
  team_folder_uid       = var.team_folder_uid
  teams_root_folder_uid = var.teams_root_folder_uid
  platform_folder_uid   = var.platform_folder_uid
  shared_folder_uid     = var.shared_folder_uid

  enable_rbac     = var.enable_rbac
  admin_team_id   = var.admin_team_id
  bau_team_id     = var.bau_team_id
  owner_team_id   = var.owner_team_id
  editor_team_ids = var.editor_team_ids
  viewer_team_ids = var.viewer_team_ids
  org_wide_read   = var.org_wide_read
}
