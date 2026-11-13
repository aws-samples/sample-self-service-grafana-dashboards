# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

variable "root_parent_folder_uid" {
  description = <<-EOT
    UID of an existing Grafana folder that the four structural root folders
    (Platform, Templates, Teams, Shared) should be created INSIDE, instead of
    at the Grafana organisation root.

    Default "" creates all four at the org root, as top-level siblings of
    anything else in the instance — the original behaviour. Set this to the
    UID of a pre-existing folder (e.g. a customer's own top-level container
    such as "Self_Service_Dashboards") to nest the entire hierarchy this
    module creates underneath it instead, so nothing this module provisions
    is visible at the org root at all.

    Nested mode only (folder_nesting = "nested") — in flat mode there are no
    structural root folders to parent in the first place (see
    create_structural in main.tf), so this is silently ignored when flat.

    This does NOT change how team folders, dashboard-set folders, or anything
    else nests — those already nest under Teams/, Platform/, or Shared/ via
    their own parent_folder_uid, transitively inheriting whatever this value
    does to the four roots. Only the four `resource "grafana_folder"` blocks
    with no existing parent (platform, templates, teams_root, shared) read
    this value.
  EOT
  type        = string
  default     = ""
}

variable "teams" {
  description = "Map of teams. Only the naming fields are used here."
  type = map(object({
    team_name             = string
    app_name              = string
    services              = list(string)
    account_ids           = list(string)
    region                = string
    team_id               = number
    application_tag_value = optional(string, "")
    application_tag_key   = optional(string)
    scope_mode            = optional(string)
    resource_ids          = optional(map(list(string)), {})
  }))
  default = {}
}

variable "platform_folders" {
  description = "Platform folder names"
  type        = list(string)
  default     = []
}

variable "template_folders" {
  description = "Template folder names"
  type        = list(string)
  default     = []
}

variable "manage_shared_folders" {
  description = <<-EOT
    Whether this stack creates the shared root folders. Exactly one stack in the
    Grafana org must set this true, otherwise per-team stacks contend for
    ownership of the same folders.
  EOT
  type        = bool
  default     = true
}

variable "teams_root_folder_uid" {
  description = "Existing 'Teams' folder UID. Required when manage_shared_folders = false."
  type        = string
  default     = ""
}

variable "platform_folder_uid_override" {
  description = "Existing 'Platform' folder UID, for a stack that does not own the hierarchy."
  type        = string
  default     = ""
}

variable "shared_folder_uid_override" {
  description = "Existing 'Shared' folder UID, for a stack that does not own the hierarchy."
  type        = string
  default     = ""
}

variable "platform_dashboard_sets" {
  description = <<-EOT
    Estate-wide dashboard sets placed under Platform/. One folder per set, so
    audiences with different needs can diverge on permissions later.
    Only folder_name is used here; the rest is consumed by the dashboard module.
  EOT
  type = map(object({
    folder_name = string
  }))
  default = {}
}

variable "shared_dashboard_sets" {
  description = <<-EOT
    Cross-team dashboard sets placed under Shared/. One folder per set.
  EOT
  type = map(object({
    folder_name = string
  }))
  default = {}
}

variable "folder_nesting" {
  description = <<-EOT
    nested | flat — whether Grafana subfolders are usable.

    Subfolders are GA in Grafana 11. On Grafana 10.x they require the `nestedFolders`
    feature toggle, and with it OFF a parent_folder_uid is silently not honoured:
    every folder lands at the root and permission inheritance does not happen.

      nested  Real hierarchy. Team permissions granted once on Teams/<team>/ and
              inherited by each application subfolder.
      flat    No hierarchy. Structural folders are not created (they could hold
              nothing) and the path is composed into each folder title instead.
              Permissions are granted per application folder.

    Verify the instance with ./scripts/check_folder_nesting.sh before choosing.
  EOT
  type        = string
  default     = "nested"

  validation {
    condition     = contains(["nested", "flat"], var.folder_nesting)
    error_message = "folder_nesting must be nested or flat."
  }
}

variable "team_names" {
  description = <<-EOT
    Team names for which a Teams/<team>/ folder is created, each holding that team's
    application subfolders and carrying the team's permission grant.

    Created here rather than by each dashboard set because the folder is shared
    across all of a team's applications, and several per-application states creating
    it would contend for ownership on every apply.

    Nested mode only.
  EOT
  type        = list(string)
  default     = []
}

variable "existing_team_folder_uids" {
  description = <<-EOT
    Map of team name to an ALREADY-EXISTING Teams/<team>/ folder UID, for teams
    whose folder was created outside this module (by hand in the Grafana console,
    a prior manual step, or migrated from elsewhere) and should be ATTACHED TO
    rather than recreated.

    A team listed here is skipped entirely by the grafana_folder.team_root
    resource below — no create, no ownership taken, nothing to conflict with
    whatever already manages that folder. Its UID is spliced into
    team_root_folder_uids as-is, so a dashboard-set request for that team behaves
    identically whether the folder was created by this stack or already existed.

    Keys here must ALSO appear in team_names — that list still drives the
    per-team RBAC grant in modules/platform-stack; this only changes whether the
    FOLDER itself is created or attached to. A key here that also has an entry
    with the same name resolved via terraform (i.e. exists in both team_names AND
    existing_team_folder_uids) uses the existing UID and creates nothing.
  EOT
  type        = map(string)
  default     = {}
}
