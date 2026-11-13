# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: RBAC Permissions
# =============================================================================
# Folder-level permissions per the design doc RBAC matrix:
#   Platform:       Admin=the platform team, Editor=Platform Operations, Viewer=org
#   Templates:      Admin=the platform team, Editor=Platform Operations, Viewer=org
#   Teams/<own>:    Admin=the platform team, Editor=Platform Operations + owning team
#   Teams/<other>:  no grant at all  -> isolation
#
# HOW A TEAM'S MEMBERSHIP IS ACTUALLY DECIDED
# -------------------------------------------
# team_id points at a Grafana team, and Grafana team membership is driven by SSO
# group membership (a your organization distribution list). So onboarding a person is a DL
# change, not a Grafana change, and offboarding happens automatically when they
# leave the DL. Terraform never manages individual users — that would drift the
# moment someone joined or left.
#
# The corollary is an onboarding prerequisite: a DL and a matching Grafana team
# must exist BEFORE a team stack is applied, and team_id must be supplied. That
# ordering is why the Platform Operations team owns DL-to-team mapping in the task split.
#
# Two layers of defence, deliberately:
#   1. this RBAC grant controls who can OPEN the dashboard
#   2. the tag scope filter inside each panel's query controls what DATA it
#      returns, so even a user with folder access sees only their application
# Neither alone is sufficient — RBAC does not filter metrics, and query scoping
# does not stop someone browsing another team's folder.
# =============================================================================

# --- Shared folders: only when this stack owns them ---

resource "grafana_folder_permission" "platform" {
  # count must be statically determinable. It previously also tested
  # `var.platform_folder_uid != ""`, but on a FIRST apply that UID is known-only-
  # after-apply, so Terraform refused to plan with:
  #   "The count value depends on resource attributes that cannot be determined
  #    until apply"
  #
  # This blocked the very first platform-stack apply — the one every environment
  # starts with. manage_shared_folders is a static input, and when it is true the
  # folders exist by construction, so the UID check was redundant as well as harmful.
  count      = var.manage_shared_folders ? 1 : 0
  folder_uid = var.platform_folder_uid

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }

  # No org-wide Viewer grant on the Platform CONTAINER, deliberately.
  #
  # It used to be here, and it made the per-set org_wide_read = false opt-out a lie:
  # nested folders inherit, so a platform set marked operator-only (a cost or
  # account-name dashboard) was still readable by every signed-in user via this
  # grant. The opt-out appeared to work and did nothing.
  #
  # Org-wide read is now decided per set by grafana_folder_permission.platform_set,
  # where org_wide_read defaults to true. Default behaviour is unchanged — estate
  # views stay readable org-wide — but switching a set to false now actually holds.
}

resource "grafana_folder_permission" "templates" {
  count      = var.manage_shared_folders ? 1 : 0
  folder_uid = var.template_folder_uid

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }
  # Reference templates are readable org-wide on purpose: a team should be able to
  # see what a standard dashboard looks like before requesting one.
  permissions {
    role       = "Viewer"
    permission = "View"
  }
}

# --- Container folders: Teams/ and Shared/ ----------------------------------
#
# These hold no dashboards, which is exactly why they were missed — and why the
# isolation was not actually working.
#
# Grafana creates every folder with default grants of Viewer=View and Editor=Edit.
# With nested folders those grants are INHERITED by all descendants. So while the
# `team` resource below carefully withholds org-wide read from Teams/<team>/, the
# unmanaged Teams/ CONTAINER above it was handing that access out anyway, and
# inheritance carried it down to every application folder.
#
# Measured on AMG 10.4 with enable_rbac = true: a Viewer service account in no team
# could open all 18 dashboards belonging to all four teams. Reading the permissions
# of a team folder did not reveal it, because the folder's own grant list looked
# correct — the over-share came from above. tools/check_rbac_isolation.py in the test
# harness probes effective visibility as a real Viewer, which is the only way to see
# this class of defect.
#
# Declaring a grant list here REPLACES the defaults. Admin and Platform Operations only: no built-in
# role grant, so nothing is inherited by the team subtrees.
#
# Removing read access to the container does NOT hide a team's own folder from them.
# Grafana allows access to a subfolder without access to its parent — the subfolder
# still appears in Browse for anyone holding a grant on it (or inherited from
# Teams/<team>/). Verify with tools/check_rbac_isolation.py after changing this.

resource "grafana_folder_permission" "teams_root" {
  # Guarded by the STATIC input only, never by the UID. The UID is known-only-
  # after-apply on a first apply, and testing it in count reproduces the
  # "count value depends on resource attributes that cannot be determined until
  # apply" error that previously blocked every environment's first platform apply
  # (see grafana_folder_permission.platform). Teams/ is created under the same
  # condition as Platform, so when manage_shared_folders is true it exists.
  count      = var.manage_shared_folders ? 1 : 0
  folder_uid = var.teams_root_folder_uid

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }
}

resource "grafana_folder_permission" "shared_root" {
  # Static guard only — same known-after-apply reasoning as teams_root above.
  count      = var.manage_shared_folders ? 1 : 0
  folder_uid = var.shared_root_folder_uid

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }
}

# --- Per-team folders ---
#
# No "role = Viewer" grant here. Adding one would give every Grafana user read
# access to every team's folder and quietly defeat the isolation this module
# exists to provide.
#
# NOTE: withholding it here is necessary but NOT sufficient. See the container
# folder grants above — inherited permissions from Teams/ defeated this entirely
# until those were managed.

resource "grafana_folder_permission" "team" {
  for_each = var.teams

  folder_uid = var.team_folder_uids[each.key]

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }
  permissions {
    team_id    = each.value.team_id
    permission = "Edit"
  }
}

# --- Platform dashboard folders ---------------------------------------------
#
# Estate-wide views. the platform team owns them, Platform Operations maintains them, and everyone can
# READ — an application team benefits from seeing overall platform health, and
# nothing here is application-confidential because these dashboards are
# deliberately unscoped aggregates.
#
# `role = "Viewer"` grants the org-wide Viewer BASIC ROLE, i.e. every signed-in
# user, which is the intent here and precisely what must NOT appear on a team
# folder.
#
# Note the asymmetry with the data: platform dashboards are unscoped, so read
# access does expose resource names across applications. That is a conscious
# decision for aggregate operational views, and it is why an application's
# detailed dashboards stay in its own folder rather than being promoted here.

resource "grafana_folder_permission" "platform_set" {
  for_each = var.platform_dashboard_sets

  folder_uid = var.platform_set_folder_uids[each.key]

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }

  # Opt-out for a platform set that should stay operator-only, e.g. one carrying
  # account names or cost data.
  dynamic "permissions" {
    for_each = each.value.org_wide_read ? [1] : []
    content {
      role       = "Viewer"
      permission = "View"
    }
  }

  # Additional teams granted read where org-wide read is off.
  dynamic "permissions" {
    for_each = toset(each.value.viewer_team_ids)
    content {
      team_id    = permissions.value
      permission = "View"
    }
  }
}

# --- Shared dashboard folders -----------------------------------------------
#
# A view spanning several applications — a value stream, or a programme covering
# payments + inventory + fulfilment. The distinguishing feature is that read
# access is an EXPLICIT LIST of participating teams, not the whole org.
#
# That matters: a shared dashboard carries several applications' data at once, so
# granting org-wide read would hand every team a cross-application view they were
# never entitled to. Enumerating the participating teams keeps the blast radius
# equal to the set of applications actually on the dashboard.

resource "grafana_folder_permission" "shared_set" {
  for_each = var.shared_dashboard_sets

  folder_uid = var.shared_set_folder_uids[each.key]

  permissions {
    team_id    = var.admin_team_id
    permission = "Admin"
  }
  permissions {
    team_id    = var.bau_team_id
    permission = "Edit"
  }

  # Teams that may EDIT — typically the programme or value-stream owner.
  dynamic "permissions" {
    for_each = toset(each.value.editor_team_ids)
    content {
      team_id    = permissions.value
      permission = "Edit"
    }
  }

  # Participating teams that may READ.
  dynamic "permissions" {
    for_each = toset(each.value.viewer_team_ids)
    content {
      team_id    = permissions.value
      permission = "View"
    }
  }

  lifecycle {
    precondition {
      # A shared folder with no reader is dead weight, and almost always means a
      # missing team ID rather than a deliberate choice. Fail loudly rather than
      # provision a dashboard nobody can open.
      condition = (
        length(each.value.viewer_team_ids) > 0 ||
        length(each.value.editor_team_ids) > 0
      )
      error_message = "Shared dashboard set '${each.key}' grants no team access. Add at least one entry to viewer_team_ids or editor_team_ids, otherwise only Platform Admin and Platform Operations can open it."
    }
  }
}
