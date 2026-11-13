# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# One dashboard set. Every field a request needs, and nothing more.
# =============================================================================

variable "placement" {
  description = <<-EOT
    Where the dashboards live, and therefore how they are scoped and shared.

      team      Teams/<team>-<app>/   one application, owning team only
      platform  Platform/<folder>/    estate-wide, org-readable by default
      shared    Shared/<folder>/      several applications, named teams only
  EOT
  type        = string

  validation {
    condition     = contains(["team", "platform", "shared"], var.placement)
    error_message = "placement must be team, platform, or shared."
  }
}

variable "folder_name" {
  description = <<-EOT
    Folder title for platform and shared placements, e.g. "Estate Health".
    Ignored for team placement, which is named "<team_name>-<app_name>".
  EOT
  type        = string
  default     = ""
}

# --- Identity ----------------------------------------------------------------

variable "team_name" {
  description = "Owning team, lowercase-hyphenated. Used in folder and dashboard names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.team_name))
    error_message = "team_name must be lowercase alphanumeric with hyphens."
  }
}

variable "app_name" {
  description = <<-EOT
    Application or set name, lowercase-hyphenated.

    For a team set (one application_tag_values entry) this is the dashboard
    name in full, e.g. "payments". For a shared or platform set with several
    application_tag_values entries, each entry's dashboards are titled
    "<app_name>-<tag value>" so a folder holding several applications' EC2
    dashboards can tell them apart, e.g. "order-to-cash-payments",
    "order-to-cash-inventory".
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.app_name))
    error_message = "app_name must be lowercase alphanumeric with hyphens."
  }
}

# --- Content -----------------------------------------------------------------

variable "services" {
  description = "Dashboards to create: ec2 rds lambda alb nlb (this sample ships 4 reference templates; the pattern extends to more services the same way)"
  type        = list(string)
}

variable "account_ids" {
  description = "AWS account IDs offered in the $account_id selector."
  type        = list(string)
  default     = []
}

variable "region" {
  description = "Default AWS region for the $region selector."
  type        = string
}

variable "additional_regions" {
  description = <<-EOT
    Other Regions offered by the $region dropdown, besides `region`. Only
    needed when metrics are not centralized: with a CloudWatch centralization
    rule, `region` is the destination Region and already holds every source
    Region's metrics.
  EOT
  type        = list(string)
  default     = []
}

# --- Application scoping -----------------------------------------------------

variable "scope_mode" {
  description = <<-EOT
    tag_filtered | unscoped.

    tag_filtered is REQUIRED for team and shared sets. Platform sets are usually
    unscoped, because aggregating across applications is their purpose.

    tag_resolved was REMOVED. Resolving the tag to resource IDs at provisioning
    time (scripts/resolve_tagged_resources.py) required an org-wide inventory
    dependency and went stale between runs. Query-time PromQL tag matching
    replaces it. See docs/MODULE_CONTRACT.md.
  EOT
  type        = string
  default     = "tag_filtered"

  # Validated at THIS module's boundary, not only in the child resource-scope
  # module. A module should reject its own bad input: relying on a child's
  # validation makes the error surface with a confusing path, and it becomes
  # untestable from here because a test can only assert on this module's own
  # checkable objects.
  validation {
    condition     = contains(["tag_filtered", "unscoped"], var.scope_mode)
    error_message = "scope_mode must be tag_filtered or unscoped. tag_resolved was removed — see this variable's description."
  }
}

variable "application_tag_key" {
  description = "Tag key identifying the application. Set once per environment."
  type        = string
  default     = "Application"
}

variable "application_tag_values" {
  description = <<-EOT
    Application tag values in scope. One for a team set; several for a shared
    or programme set.

    These are NOT combined into one query. This module creates ONE fully
    independent set of dashboards PER tag value, all landing in the same
    folder, so each dashboard is scoped to exactly one application — see main.tf's `for_each` over
    application_tag_values. A shared "Order to Cash" folder with three tag
    values therefore gets three EC2 dashboards ("order-to-cash-payments",
    "order-to-cash-inventory", "order-to-cash-fulfilment"), not one unioned
    EC2 dashboard.
  EOT
  type        = list(string)
  default     = []

  # Validated at THIS module's boundary too, same reasoning as scope_mode
  # above: application_tag_values reaches modules/resource-scope, which
  # builds literal PromQL label matchers out of each entry (escaped there — see
  # that module's main.tf) — but a bad entry should be rejected with a
  # message that names THIS module's variable, not surface as an error deep
  # inside a child module for_each key.
  validation {
    condition = alltrue([
      for v in var.application_tag_values :
      length(v) <= 256 && !can(regex("[[:cntrl:]]", v))
    ])
    error_message = "Every entry in application_tag_values must be at most 256 characters (AWS tag value limit) and must not contain control characters."
  }
}

# --- Platform-stack handoff --------------------------------------------------
# Supplied from the platform stack's outputs. Only the one matching `placement`
# needs a value.

variable "data_source_uid" {
  description = "CloudWatch data source UID, from the platform stack."
  type        = string
}

variable "folder_nesting" {
  description = <<-EOT
    nested | flat. MUST match the value the platform stack was applied with.

    Subfolders are GA in Grafana 11; on 10.x they need the `nestedFolders` feature
    toggle, and with it off a parent_folder_uid is silently ignored — folders land at
    the root and permissions do not inherit.

      nested  Teams/<team>/<app>/. The team's grant lives on Teams/<team>/ and is
              inherited, so this folder carries no owner grant.
      flat    Root-level folder titled "Teams - <team> - <app>", carrying its own
              owner grant because there is nothing to inherit from.

    Verify with ./scripts/check_folder_nesting.sh.
  EOT
  type        = string
  default     = "nested"

  validation {
    condition     = contains(["nested", "flat"], var.folder_nesting)
    error_message = "folder_nesting must be nested or flat."
  }
}

variable "team_folder_uid" {
  description = <<-EOT
    UID of this team's Teams/<team>/ folder, from the platform stack's
    team_root_folder_uids output. The application folder nests under it and inherits
    the team's permission grant.

    Required for placement = team in NESTED mode. Unused in flat mode.
  EOT
  type        = string
  default     = ""
}

variable "teams_root_folder_uid" {
  description = <<-EOT
    'Teams' folder UID. Only used by the central-stack model, where sets are created
    directly under Teams/. The per-set model nests under team_folder_uid instead.
  EOT
  type        = string
  default     = ""
}

variable "platform_folder_uid" {
  description = "'Platform' folder UID. Required for placement = platform."
  type        = string
  default     = ""
}

variable "shared_folder_uid" {
  description = "'Shared' folder UID. Required for placement = shared."
  type        = string
  default     = ""
}

# --- Access ------------------------------------------------------------------

variable "enable_rbac" {
  description = "Apply folder permissions. Disable only for a sandbox dry run."
  type        = bool
  default     = true
}

variable "admin_team_id" {
  description = "Grafana team ID for Platform Admins."
  type        = number
}

variable "bau_team_id" {
  description = "Grafana team ID for the Platform Operations team."
  type        = number
}

variable "owner_team_id" {
  description = <<-EOT
    Grafana team ID that owns a TEAM set and gets Edit on its folder. Backed by the
    requesting team's SSO distribution list.

    Required for placement = team. Without it the folder exists but nobody on the
    team can open it.
  EOT
  type        = number
  default     = 0
}

variable "editor_team_ids" {
  description = "Grafana team IDs granted Edit on a SHARED set, typically the programme owner."
  type        = list(number)
  default     = []
}

variable "viewer_team_ids" {
  description = <<-EOT
    Grafana team IDs granted read. The access mechanism for shared sets, and the
    fallback for a platform set that should not be org-readable.
  EOT
  type        = list(number)
  default     = []
}

variable "org_wide_read" {
  description = <<-EOT
    PLATFORM placement only: grant read to every signed-in user.

    Correct for aggregate estate views. Ignored for team and shared placements,
    where org-wide read would defeat the isolation model.
  EOT
  type        = bool
  default     = false
}
