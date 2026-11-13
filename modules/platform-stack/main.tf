# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: Platform Stack
# =============================================================================
# The shared foundation for ONE environment: the folder hierarchy, the CloudWatch
# data source, and the permissions on the shared folders.
#
# Applied ONCE per environment by the platform team. Every dashboard-set stack then attaches
# to what this creates, using the folder UIDs and data source UID it outputs.
#
# WHY THIS IS SEPARATE FROM THE DASHBOARD SETS
# --------------------------------------------
# The four root folders and the data source are singletons. If each dashboard-set
# stack tried to create them, whichever applied second would either fail or take
# ownership of the first one's resources — and with hundreds of sets that race
# happens constantly. Splitting them means the foundation is created deliberately,
# once, and everything else is additive.
#
# It also draws the right ownership line: this stack is a platform change requiring
# review, whereas adding a dashboard set is a routine request.
# =============================================================================

module "folders" {
  source = "../folder"

  manage_shared_folders  = true
  folder_nesting         = var.folder_nesting
  root_parent_folder_uid = var.root_parent_folder_uid
  platform_folders       = var.platform_folders
  template_folders       = var.template_folders

  # One folder per TEAM, each holding that team's application subfolders. Owned here
  # because the folder is shared across all of a team's applications: several
  # per-application states creating it would contend for ownership on every apply.
  team_names                = var.team_names
  existing_team_folder_uids = var.existing_team_folder_uids

  # Dashboard sets create their own application folders in their own states, so this
  # stack creates only the structural and per-team parents.
  teams                   = {}
  platform_dashboard_sets = {}
  shared_dashboard_sets   = {}
}

module "data_source" {
  source = "../data-source"

  # Default is ATTACH to the CloudWatch data source that already exists in
  # Grafana, not create a new one — see modules/data-source/main.tf. Set
  # manage_data_source = true only to have this stack provision a dedicated one.
  manage                    = var.manage_data_source
  existing_data_source_name = var.existing_data_source_name
  existing_data_source_uid  = var.existing_data_source_uid

  assume_role_arn    = var.assume_role_arn
  external_id        = var.external_id
  default_region     = var.default_region
  additional_regions = var.additional_regions
}

# Permissions on the SHARED folders only. Per-set folder permissions belong to the
# set that owns them.
module "rbac" {
  source = "../rbac"
  count  = var.enable_rbac ? 1 : 0

  # In FLAT mode the structural folders are not created at all — they could hold
  # nothing — so there is nothing to permission. Passing true here would try to set
  # permissions on an empty folder UID and fail at the API.
  manage_shared_folders = var.folder_nesting == "nested"
  platform_folder_uid   = module.folders.platform_folder_uid
  template_folder_uid   = module.folders.template_folder_uid

  # The Teams/ and Shared/ CONTAINER folders must be permissioned even though they
  # hold no dashboards. Their default Viewer=View / Editor=Edit grants are inherited
  # by every team and application folder beneath them, which over-shared every
  # team's dashboards org-wide until these were managed.
  teams_root_folder_uid  = module.folders.teams_root_folder_uid
  shared_root_folder_uid = module.folders.shared_folder_uid

  admin_team_id = var.admin_team_id
  bau_team_id   = var.bau_team_id

  teams                   = {}
  team_folder_uids        = {}
  platform_dashboard_sets = {}
  shared_dashboard_sets   = {}
}

# =============================================================================
# Per-team folder permissions — granted ONCE, inherited by every application
# =============================================================================
# This is the payoff of the nested layout, and it is mostly an access-management
# win rather than a navigation one.
#
# A team with four applications previously needed four folder grants, all pointing
# at the same SSO distribution list. Grafana inherits folder permissions down the
# tree, so granting on Teams/<team>/ covers every application subfolder beneath it.
# Onboarding a team's fifth application then needs no permission change at all.
#
# That directly reduces the DL-to-Grafana-team mapping work the Platform Operations team raised as
# the main open item: one distribution list maps to one Grafana team, which gets one
# grant.
#
# Flat mode cannot do this — there is nothing to inherit from — so each application
# folder carries its own grant instead. modules/dashboard-set handles that.

locals {
  # Which teams get a MANAGED permission grant on their Teams/<team>/ folder:
  #   - every team this stack created the folder for (not in
  #     existing_team_folder_uids), plus
  #   - any attached team explicitly opted in via
  #     manage_permissions_for_existing_teams.
  # An attached team NOT opted in keeps whatever permissions its folder already
  # had — this stack never touches it.
  team_root_permission_keys = [
    for name in keys(var.team_grafana_team_ids) : name
    if !contains(keys(var.existing_team_folder_uids), name) ||
    contains(var.manage_permissions_for_existing_teams, name)
  ]
}

resource "grafana_folder_permission" "team_root" {
  for_each = (
    var.enable_rbac && var.folder_nesting == "nested"
    ? { for name in local.team_root_permission_keys : name => var.team_grafana_team_ids[name] }
    : {}
  )

  folder_uid = module.folders.team_root_folder_uids[each.key]

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }
  # The owning team, from its SSO distribution list. Inherited by every application
  # subfolder, so this is the only place a team's access is declared.
  permissions {
    team_id    = each.value
    permission = "Edit"
  }

  lifecycle {
    precondition {
      condition     = each.value > 0
      error_message = "team_grafana_team_ids[\"${each.key}\"] must be a real Grafana team ID backed by the team's SSO distribution list. Zero would create a folder nobody on the team can open."
    }
  }
}
