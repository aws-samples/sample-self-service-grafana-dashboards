# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: Dashboard Set
# =============================================================================
# Provisions ONE dashboard set: its Grafana folder, its dashboards, its RBAC and
# its application scope. Exactly one set per Terraform state.
#
# WHY ONE SET PER STATE
# ---------------------
# your organization will end up with hundreds or thousands of dashboards. A single root
# module holding a map of every set would mean:
#   * one state file that every request has to serialise against
#   * a plan that touches every team's dashboards on every change
#   * one bad request blocking everyone
#   * a root module that grows with the estate
#
# With one set per state, the root module never grows. Scale comes from adding a
# tfvars file and a state key, not from editing code. That is also what makes an
# automated intake path safe: automation appends a FILE, it never edits shared
# Terraform.
#
# THREE PLACEMENTS, ONE MODULE
# ----------------------------
#   team      Teams/<team>-<app>/     one application, owning team only
#   platform  Platform/<folder>/      estate-wide, org-readable by default
#   shared    Shared/<folder>/       several applications, named teams only
#
# They share the folder + dashboard + scope plumbing and differ only in parent
# folder and RBAC, so one module with a `placement` switch is correct here. Three
# near-identical modules would drift.
#
# ONE DASHBOARD INSTANCE PER APPLICATION TAG VALUE, NOT ONE UNIONED QUERY
# --------------------------------------------------------------------------
# A shared or programme dashboard set spans several application tag values.
# Each tag value gets its own dashboards rather than one dashboard with a
# combined matcher, so every dashboard stays scoped to exactly one
# application and its title says which one. (PromQL could match several values
# with a regex; keeping one value per dashboard is a design choice, not an API
# limit.)
#
# This module keeps the "one request, one apply, one state" shape for a shared
# view by looping over application_tag_values with for_each: each tag value
# gets its OWN fully independent set of dashboards (its own resource-scope
# instance, its own dashboard module instance), all landing in the SAME folder
# this apply creates. A three-application "Order to Cash" shared set therefore
# produces three EC2 dashboards in one folder — "order-to-cash-payments",
# "order-to-cash-inventory", "order-to-cash-fulfilment" — rather than one EC2
# dashboard covering all three. RBAC is still applied exactly once, on the
# folder, regardless of how many tag values it holds.
# =============================================================================

locals {
  is_team     = var.placement == "team"
  is_platform = var.placement == "platform"
  is_shared   = var.placement == "shared"
  nested      = var.folder_nesting == "nested"

  # One dashboard-module instance per tag value. An unscoped set has no tag
  # values at all, so it gets exactly one instance under a sentinel key,
  # representing the single estate-wide view.
  tag_value_keys = length(var.application_tag_values) > 0 ? var.application_tag_values : ["__unscoped__"]

  # A single-tag-value set (every team set, and a shared/platform set scoped to
  # just one application) keeps the plain app_name for its dashboard titles.
  # Once a set spans several tag values, each one's dashboards need the tag
  # value suffixed so "EC2" in a shared folder doesn't collide three times over.
  multi_value = length(var.application_tag_values) > 1

  app_name_by_tag_value = {
    for tv in local.tag_value_keys :
    tv => local.multi_value ? "${var.app_name}-${tv}" : var.app_name
  }

  # FOLDER NAMING AND NESTING
  #
  # nested: a team's applications are subfolders of the team, Teams/<team>/<app>/, so
  #         the folder is titled with just the application name. Platform and shared
  #         folders carry a human-chosen title, because "Estate Health" reads better
  #         than "platform-estate".
  #
  # flat:   Grafana 10.x without the nestedFolders toggle ignores parent_folder_uid
  #         entirely, so every folder is root-level. The path is composed into the
  #         title instead, which keeps names unique and keeps the intended hierarchy
  #         legible even though it is not real.
  folder_title = (
    local.nested
    ? (local.is_team ? var.app_name : var.folder_name)
    : (local.is_team
      ? "Teams - ${var.team_name} - ${var.app_name}"
      : (local.is_platform
        ? "Platform - ${var.folder_name}"
    : "Shared - ${var.folder_name}"))
  )

  # A team set nests under its TEAM folder, not directly under Teams/, which is what
  # allows the team's permission grant to be inherited rather than repeated per
  # application.
  parent_folder_uid = (
    !local.nested ? null
    : local.is_team ? var.team_folder_uid
    : local.is_platform ? var.platform_folder_uid
    : var.shared_folder_uid
  )

  # In nested mode the owning team's Edit grant lives on Teams/<team>/ and is
  # inherited, so the application folder must NOT repeat it — repeating it is what
  # made a team with four applications need four identical grants.
  #
  # In flat mode there is nothing to inherit from, so the grant has to be applied
  # here.
  grant_owner_here = local.is_team && !local.nested
}

resource "grafana_folder" "this" {
  title             = local.folder_title
  parent_folder_uid = local.parent_folder_uid

  # ---------------------------------------------------------------------------
  # CONTRACT ENFORCEMENT — see docs/MODULE_CONTRACT.md
  # ---------------------------------------------------------------------------
  # Governing rule: NO INPUT IS EVER SILENTLY IGNORED. For a given placement every
  # field either takes effect or is rejected with a message naming the correct
  # alternative.
  #
  # That rule is not pedantry. Three defects were found by enumerating these
  # combinations, and all three were silently-ignored inputs: the requester set a
  # restriction, the plan looked clean, and the dashboard showed the whole estate.
  # A rejected field is a five-second fix; an ignored one is a data-exposure bug
  # nobody notices.
  lifecycle {
    precondition {
      condition     = contains(["team", "platform", "shared"], var.placement)
      error_message = "placement must be one of: team, platform, shared."
    }

    precondition {
      # data_source_uid comes from the platform stack's handoff (see
      # docs/MODULE_CONTRACT.md Table 3). It is empty if the platform stack was
      # never applied, or if it was applied with manage_data_source = false and
      # neither existing_data_source_uid nor existing_data_source_name set — the
      # "caller supplies it from elsewhere" state described in
      # modules/data-source/main.tf. Every dashboard needs a real data source UID
      # to query anything, so failing the plan here is far cheaper than discovering
      # it from a dashboard with no data source attached at all.
      condition     = var.data_source_uid != ""
      error_message = "data_source_uid is empty. Apply the platform stack first and paste its handoff_tfvars into shared.auto.tfvars (see HOW_TO_USE.md Step 2), or if it was applied with manage_data_source = false, confirm it was also given existing_data_source_uid or existing_data_source_name so it could attach to your existing CloudWatch data source."
    }

    precondition {
      # Nested mode only. A missing parent UID would put the folder at the org root,
      # outside the governed hierarchy and outside the permission model — and for a
      # team set it would also lose the inherited team grant, leaving a folder
      # nobody can open. Flat mode has no parents by definition.
      # NOT coalesce(): it treats "" as absent and raises "no non-null,
      # non-empty-string arguments" when every argument is empty, so the precondition
      # would error out instead of evaluating to false — reporting a function-call
      # failure rather than the actionable message below.
      condition = (
        var.folder_nesting != "nested" ||
        (local.parent_folder_uid != null && local.parent_folder_uid != "")
      )
      error_message = "No parent folder UID for placement '${var.placement}' in nested mode. Apply the platform stack first, then pass team_folder_uid (from its team_root_folder_uids output) for a team set, or platform_folder_uid / shared_folder_uid for the others."
    }

    precondition {
      condition     = contains(["nested", "flat"], var.folder_nesting)
      error_message = "folder_nesting must be nested or flat, and must match the value the platform stack was applied with."
    }

    # --- Table 1: placement x scope_mode x tag values ------------------------

    precondition {
      # tag_resolved was REMOVED — query-time tag matching replaced the
      # resolve-then-bake step. See var.scope_mode's description.
      condition     = contains(["tag_filtered", "unscoped"], var.scope_mode)
      error_message = "scope_mode must be tag_filtered or unscoped. tag_resolved was removed — see var.scope_mode's description."
    }

    precondition {
      condition     = !local.is_team || var.scope_mode == "tag_filtered"
      error_message = "A team dashboard set must use scope_mode = \"tag_filtered\". An unscoped team dashboard would show every resource in the region, not the team's application. For an estate-wide view use placement = \"platform\"."
    }

    precondition {
      condition     = !local.is_team || length(var.application_tag_values) == 1
      error_message = "A team dashboard set needs exactly ONE application_tag_values entry, got ${length(var.application_tag_values)}. For a view spanning several applications use placement = \"shared\"."
    }

    precondition {
      condition     = !local.is_shared || var.scope_mode == "tag_filtered"
      error_message = "A shared dashboard set must use scope_mode = \"tag_filtered\". A shared folder is a cross-application view, not an estate view — for the latter use placement = \"platform\"."
    }

    precondition {
      condition     = !local.is_shared || length(var.application_tag_values) >= 1
      error_message = "A shared dashboard set needs at least one application_tag_values entry, otherwise every participating team would see the whole region."
    }

    precondition {
      # Contradictory input. unscoped ignores tag values entirely, so accepting
      # both would make the requester's restriction vanish without a trace.
      condition = (
        !local.is_platform || var.scope_mode != "unscoped" ||
        length(var.application_tag_values) == 0
      )
      error_message = "scope_mode = \"unscoped\" ignores application_tag_values, so supplying both is contradictory. Either drop the tag values, or set scope_mode = \"tag_filtered\" to genuinely limit this platform view to those applications."
    }

    precondition {
      condition = (
        !local.is_platform || var.scope_mode != "tag_filtered" ||
        length(var.application_tag_values) >= 1
      )
      error_message = "A platform set with scope_mode = \"tag_filtered\" needs at least one application_tag_values entry, otherwise it resolves to no filter and is unscoped in all but name. State scope_mode = \"unscoped\" explicitly instead."
    }

    # --- Table 2: access fields per placement --------------------------------

    precondition {
      # Without an owning Grafana team the folder exists but nobody on the
      # requesting team can open it — a silent failure that surfaces days later as
      # a support ticket.
      condition     = !local.is_team || var.owner_team_id > 0
      error_message = "A team dashboard set requires owner_team_id (the Grafana team backed by the requesting team's SSO distribution list)."
    }

    precondition {
      condition     = local.is_team || var.owner_team_id == 0
      error_message = "owner_team_id applies only to placement = \"team\". For a platform or shared set use editor_team_ids and viewer_team_ids."
    }

    precondition {
      # The team folder IS the isolation boundary. If another team needs read
      # access the correct answer is a shared set, which is scoped to the union of
      # both applications and is visible in the folder tree as a cross-team
      # artefact. Quietly widening a team folder hides that from everyone.
      condition = (
        !local.is_team ||
        (length(var.viewer_team_ids) == 0 && length(var.editor_team_ids) == 0)
      )
      error_message = "A team dashboard set must not grant editor_team_ids or viewer_team_ids — the team folder is the isolation boundary. To share this application's dashboards with another team, create a placement = \"shared\" set instead."
    }

    precondition {
      # On a team folder this defeats isolation outright. On a shared folder it is
      # worse than it looks: the dashboard carries several applications' data on
      # one page, so org-wide read hands every team a cross-application view.
      condition     = local.is_platform || !var.org_wide_read
      error_message = "org_wide_read applies only to placement = \"platform\". On a team folder it defeats isolation; on a shared folder it would expose a multi-application view to every team in the organisation."
    }

    precondition {
      # A shared set nobody can open has no audience, and in practice this is
      # always a forgotten team ID rather than a decision.
      condition = (
        !local.is_shared ||
        length(var.viewer_team_ids) > 0 ||
        length(var.editor_team_ids) > 0
      )
      error_message = "A shared dashboard set must grant access to at least one team via viewer_team_ids or editor_team_ids, otherwise only Platform Admin and Platform Operations can open it."
    }
  }
}

# --- Application scope --------------------------------------------------------
# One resource-scope instance per tag value (see locals.tag_value_keys). Each
# produces its own PromQL matchers and account_id dropdown values; there is
# nothing to union across instances, by design — see this file's header.

module "scope" {
  source   = "../resource-scope"
  for_each = toset(local.tag_value_keys)

  scope_mode            = var.scope_mode
  application_tag_key   = var.application_tag_key
  application_tag_value = each.value == "__unscoped__" ? "" : each.value
  accounts              = var.account_ids
}

# --- Dashboards ----------------------------------------------------------------
# One dashboard module instance per tag value, each producing its own full set
# of per-service dashboards, all landing in this set's one folder.

module "dashboards" {
  source   = "../dashboard"
  for_each = toset(local.tag_value_keys)

  team_name          = var.team_name
  app_name           = local.app_name_by_tag_value[each.value]
  services           = var.services
  account_ids        = var.account_ids
  region             = var.region
  additional_regions = var.additional_regions
  folder_uid         = grafana_folder.this.uid
  data_source_uid    = var.data_source_uid

  scope_mode            = var.scope_mode
  application_tag_key   = var.application_tag_key
  application_tag_value = each.value == "__unscoped__" ? "" : each.value

  promql_matchers      = module.scope[each.value].promql_matchers
  account_id_values    = module.scope[each.value].account_id_values
  account_id_all_value = module.scope[each.value].account_id_all_value
}

# --- RBAC --------------------------------------------------------------------
#
# Two independent controls, both required:
#   this permission  -> who may OPEN the dashboard
#   the scope filter -> what DATA it returns
# RBAC does not filter metrics, and query scoping does not stop somebody browsing
# to another folder.
#
# Applied exactly ONCE per folder, never per tag value — a shared set spanning
# three application tag values still has one folder and one permission set.

resource "grafana_folder_permission" "this" {
  # NESTED + TEAM: no permission resource at all.
  #
  # Everything this folder would grant — Platform Admin, Platform Operations, and the owning
  # team — is already granted on Teams/<team>/ and inherited. Creating it anyway
  # would reproduce exactly the duplication the nested layout exists to remove: a
  # team with four applications would carry four identical permission sets.
  #
  # Platform and shared folders are not under a team folder, so they do declare their
  # own. Flat mode declares its own for everything, because nothing inherits.
  count      = var.enable_rbac && !(local.nested && local.is_team) ? 1 : 0
  folder_uid = grafana_folder.this.uid

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }

  # Team placement, FLAT mode only: the owning team edits its own folder.
  #
  # In nested mode this grant lives on Teams/<team>/ in the platform stack and is
  # inherited, so repeating it here would recreate the very duplication the nested
  # layout removes — one identical grant per application.
  dynamic "permissions" {
    for_each = local.grant_owner_here ? [var.owner_team_id] : []
    content {
      team_id    = permissions.value
      permission = "Edit"
    }
  }

  # Platform and shared placements: a named team maintains the set. For shared that
  # is the programme or value-stream owner; for platform it is a team that owns the
  # domain, e.g. the network team maintaining "Network Backbone".
  #
  # This previously applied to shared only, so editor_team_ids on a platform set was
  # accepted and silently discarded. A precondition now rejects it for team
  # placement and it takes effect for the other two — no field is accepted and
  # ignored.
  dynamic "permissions" {
    for_each = local.is_team ? toset([]) : toset(var.editor_team_ids)
    content {
      team_id    = permissions.value
      permission = "Edit"
    }
  }

  # Platform placement only: org-wide read via the Viewer basic role. This is
  # deliberate for aggregate estate views and must NEVER appear on a team or
  # shared folder — a shared folder carries several applications' data at once, so
  # org-wide read would expose a cross-application view to every team.
  dynamic "permissions" {
    for_each = (local.is_platform && var.org_wide_read) ? [1] : []
    content {
      role       = "Viewer"
      permission = "View"
    }
  }

  # Named reader teams. The access mechanism for shared sets, and the fallback for
  # a platform set that should stay operator-only.
  #
  # Guarded on placement: this was previously unconditional, so a hand-written
  # tfvars could add viewer_team_ids to a TEAM set and silently open that team's
  # folder to arbitrary other teams. A precondition now rejects that case, and this
  # guard means the field cannot take effect even if the precondition were relaxed.
  dynamic "permissions" {
    for_each = local.is_team ? toset([]) : toset(var.viewer_team_ids)
    content {
      team_id    = permissions.value
      permission = "View"
    }
  }
}
