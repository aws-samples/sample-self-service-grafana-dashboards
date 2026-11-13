# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: Grafana Folder Structure
# =============================================================================
#   Platform/            admin-only, estate-wide dashboards
#   Templates/           read-only reference copies of each template
#   Teams/<team>/<app>/   one folder per team, one subfolder per application
#   Shared/               cross-team read
#
# root_parent_folder_uid: THE FOUR STRUCTURAL ROOTS CAN NEST TOO
# ----------------------------------------------------------------
# Platform/, Templates/, Teams/, and Shared/ are created at the Grafana
# organisation root by default (no parent_folder_uid) — top-level siblings of
# everything else in the instance. Set var.root_parent_folder_uid to an
# existing folder's UID (e.g. a customer-provided container such as
# "Self_Service_Dashboards") to nest all four INSIDE it instead, so this
# module's entire footprint lives under one customer-chosen folder rather
# than appearing at the org root. Every other folder this module creates
# (team folders, application folders, dashboard-set folders) already nests
# under one of these four via its own parent_folder_uid, so setting this one
# value re-parents the whole hierarchy transitively — nothing else to change.
#
# NAMED WITHOUT A LEADING UNDERSCORE, DELIBERATELY
# -------------------------------------------------
# An earlier version used "_Platform" and "_Templates", intending the underscore to
# sort those two folders to the top of the list. Current Grafana documentation
# states folder titles cannot contain underscores or percent signs
# (https://grafana.com/docs/grafana/latest/administration/roles-and-permissions/folder-access-control/),
# and Grafana 13 moves folder storage to a new unified-storage/App Platform backend
# (see "Unified storage for folders and dashboards" in Grafana's release notes),
# which is a plausible place for that constraint to start being enforced even
# though it was accepted without error on Grafana 12.4.3 when this was tested.
#
# The sort-order goal was not even being achieved: nothing in Grafana guarantees a
# leading underscore sorts before "S" or "T", and it was observed NOT sorting the
# two folders together in a live customer screenshot. Removing it costs the
# cosmetic ordering (which was not reliably happening anyway) and removes a
# documented incompatibility risk on an unwritten code path. If sort order at the
# top of the list matters, achieve it with a numeric prefix instead ("00-Platform"),
# which is unambiguously permitted.
#
# NESTING IS A GRAFANA VERSION DEPENDENCY
# --------------------------------------
# Subfolders became generally available in Grafana 11. On Grafana 10.x they sit
# behind the `nestedFolders` feature toggle, and with the toggle OFF a
# parent_folder_uid is simply not honoured — every folder lands at the root and the
# hierarchy becomes fiction, including permission inheritance.
#
# your organization runs a self-managed Grafana Enterprise instance whose version and toggle
# state are not yet confirmed, so `folder_nesting` supports both:
#
#   nested  Real hierarchy. Team permissions are granted once on Teams/<team>/ and
#           INHERITED by every application subfolder beneath it.
#   flat    No hierarchy. Structural folders are not created at all — they would be
#           empty containers — and the path is composed into each folder's title
#           instead: "Teams - team1 - payments". Permissions must then be granted
#           per application folder, because there is nothing to inherit from.
#
# Verify with: ./scripts/check_folder_nesting.sh
# =============================================================================

locals {
  manage = var.manage_shared_folders
  nested = var.folder_nesting == "nested"

  # In flat mode the structural folders are deliberately NOT created. They can hold
  # nothing, so they would be four empty folders implying a hierarchy that does not
  # exist — worse than having none.
  create_structural = local.manage && local.nested
}

# --- Root-level structural folders (owned by ONE stack, nested mode only) ---

resource "grafana_folder" "platform" {
  count             = local.create_structural ? 1 : 0
  title             = "Platform"
  parent_folder_uid = var.root_parent_folder_uid != "" ? var.root_parent_folder_uid : null
}

resource "grafana_folder" "templates" {
  count             = local.create_structural ? 1 : 0
  title             = "Templates"
  parent_folder_uid = var.root_parent_folder_uid != "" ? var.root_parent_folder_uid : null
}

resource "grafana_folder" "teams_root" {
  count             = local.create_structural ? 1 : 0
  title             = "Teams"
  parent_folder_uid = var.root_parent_folder_uid != "" ? var.root_parent_folder_uid : null
}

resource "grafana_folder" "shared" {
  count             = local.create_structural ? 1 : 0
  title             = "Shared"
  parent_folder_uid = var.root_parent_folder_uid != "" ? var.root_parent_folder_uid : null
}

locals {
  # Per-team stacks receive the parent UIDs from the platform stack's outputs.
  # In flat mode these are intentionally empty: a dashboard set then composes the
  # path into its own title and attaches to no parent.
  teams_root_uid = (
    local.nested
    ? (local.manage ? grafana_folder.teams_root[0].uid : var.teams_root_folder_uid)
    : ""
  )

  platform_uid = (
    local.nested
    ? (local.manage ? grafana_folder.platform[0].uid : var.platform_folder_uid_override)
    : ""
  )

  shared_uid = (
    local.nested
    ? (local.manage ? grafana_folder.shared[0].uid : var.shared_folder_uid_override)
    : ""
  )
}

# --- Platform sub-folders ---

resource "grafana_folder" "platform_sub" {
  for_each = local.create_structural ? toset(var.platform_folders) : toset([])

  title             = each.value
  parent_folder_uid = grafana_folder.platform[0].uid
}

# --- Template sub-folders ---

resource "grafana_folder" "template_sub" {
  for_each = local.create_structural ? toset(var.template_folders) : toset([])

  title             = each.value
  parent_folder_uid = grafana_folder.templates[0].uid
}

# --- Per-TEAM folders -------------------------------------------------------
#
# One folder per team, holding a subfolder per application. This is where a team's
# permissions are granted, ONCE, and inherited by all its applications.
#
# Created here rather than by each dashboard set because it is shared between all of
# that team's applications: several per-application states creating the same
# Teams/<team>/ folder would contend for ownership on every apply — the same
# singleton problem the structural folders have.
#
# Nested mode only. In flat mode there is nothing to nest under, so each application
# folder carries its own permissions.

locals {
  # Teams whose folder this stack actually creates: every name in team_names
  # EXCEPT the ones with an existing_team_folder_uids entry, which are attached
  # to instead. See existing_team_folder_uids in variables.tf.
  team_names_to_create = [
    for n in var.team_names : n
    if !contains(keys(var.existing_team_folder_uids), n)
  ]
}

# existing_team_folder_uids is documented as requiring its keys be a subset of
# team_names (see variables.tf) but that was previously enforced only by
# convention. Enforce it here: a stray key is most likely a typo'd team name,
# and failing the plan with a clear message is cheaper than silently ignoring
# an attach that was never wired up.
check "existing_team_folder_uids_keys_are_known_teams" {
  assert {
    condition = length([
      for n in keys(var.existing_team_folder_uids) : n
      if !contains(var.team_names, n)
    ]) == 0
    error_message = format(
      "existing_team_folder_uids has key(s) not present in team_names: %s. Every existing_team_folder_uids key must also appear in team_names.",
      join(", ", [for n in keys(var.existing_team_folder_uids) : n if !contains(var.team_names, n)])
    )
  }
}

resource "grafana_folder" "team_root" {
  for_each = local.nested && local.manage ? toset(local.team_names_to_create) : toset([])

  title             = each.value
  parent_folder_uid = grafana_folder.teams_root[0].uid
}

# --- Legacy per-team-and-app folders ---
#
# Retained for the central-stack model, where the whole estate is described in one
# `teams` map. The per-set model (one state per dashboard set) does not use this:
# each set creates its own folder in modules/dashboard-set.

resource "grafana_folder" "team" {
  for_each = var.teams

  title = (
    local.nested
    ? "${each.value.team_name}-${each.value.app_name}"
    : "Teams - ${each.value.team_name} - ${each.value.app_name}"
  )
  parent_folder_uid = local.nested ? local.teams_root_uid : null
}

# --- Platform and shared dashboard-set folders (central-stack model) ---

resource "grafana_folder" "platform_set" {
  for_each = var.platform_dashboard_sets

  title             = local.nested ? each.value.folder_name : "Platform - ${each.value.folder_name}"
  parent_folder_uid = local.nested ? local.platform_uid : null

  lifecycle {
    precondition {
      # Nested mode without a parent UID would put the folder at the org root,
      # outside the governed structure and outside the permission model. Fail the
      # plan with the reason rather than creating a stray folder.
      condition     = !local.nested || local.platform_uid != ""
      error_message = "platform_dashboard_sets requires the Platform folder in nested mode. Set manage_shared_folders = true (platform stack), or pass platform_folder_uid_override from the platform stack's output."
    }
  }
}

resource "grafana_folder" "shared_set" {
  for_each = var.shared_dashboard_sets

  title             = local.nested ? each.value.folder_name : "Shared - ${each.value.folder_name}"
  parent_folder_uid = local.nested ? local.shared_uid : null

  lifecycle {
    precondition {
      condition     = !local.nested || local.shared_uid != ""
      error_message = "shared_dashboard_sets requires the Shared folder in nested mode. Set manage_shared_folders = true (platform stack), or pass shared_folder_uid_override from the platform stack's output."
    }
  }
}
