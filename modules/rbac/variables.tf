# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

variable "teams" {
  description = "Map of teams. team_id must reference a Grafana team backed by an SSO group."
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

variable "team_folder_uids" {
  description = "Map of team key to folder UID"
  type        = map(string)
}

variable "platform_folder_uid" {
  description = "UID of the Platform folder. Empty string skips the grant."
  type        = string
  default     = ""
}

variable "template_folder_uid" {
  description = "UID of the Templates folder. Empty string skips the grant."
  type        = string
  default     = ""
}

variable "teams_root_folder_uid" {
  description = <<-EOT
    UID of the Teams/ CONTAINER folder (the grandparent of Teams/<team>/<app>/).

    This must be permissioned even though it holds no dashboards itself. Grafana
    creates a folder with default grants of Viewer=View and Editor=Edit, and with
    nested folders those grants are INHERITED by every descendant. Leaving the
    container unmanaged therefore gives every signed-in user read access to every
    team's dashboards, silently defeating the per-team isolation that the grants on
    Teams/<team>/ are there to provide.

    Verified on AMG 10.4: with this folder unmanaged, a Viewer service account
    belonging to no team could see all 18 dashboards across all teams.

    Empty string skips the grant.
  EOT
  type        = string
  default     = ""
}

variable "shared_root_folder_uid" {
  description = <<-EOT
    UID of the Shared/ CONTAINER folder. Same reasoning as teams_root_folder_uid:
    its inherited default grants would expose every cross-application shared
    dashboard org-wide, which is exactly what the explicit participating-team lists
    on each shared set exist to prevent.

    Empty string skips the grant.
  EOT
  type        = string
  default     = ""
}

variable "admin_team_id" {
  description = "Grafana team ID for Platform Admins"
  type        = number
}

variable "bau_team_id" {
  description = "Grafana team ID for the Platform Operations team"
  type        = number
}

variable "manage_shared_folders" {
  description = "Whether this stack owns the shared folders, and therefore their permissions."
  type        = bool
  default     = true
}

variable "platform_dashboard_sets" {
  description = "Platform dashboard sets. Only the access fields are used here."
  type = map(object({
    org_wide_read   = optional(bool, true)
    viewer_team_ids = optional(list(number), [])
  }))
  default = {}
}

variable "platform_set_folder_uids" {
  description = "Map of platform set key to folder UID"
  type        = map(string)
  default     = {}
}

variable "shared_dashboard_sets" {
  description = "Shared dashboard sets. Only the access fields are used here."
  type = map(object({
    editor_team_ids = optional(list(number), [])
    viewer_team_ids = optional(list(number), [])
  }))
  default = {}
}

variable "shared_set_folder_uids" {
  description = "Map of shared set key to folder UID"
  type        = map(string)
  default     = {}
}
