# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Inputs for one dashboard set.
# =============================================================================
# Split by where the value comes from:
#
#   ../shared.auto.tfvars  environment-wide — set once by the platform team, auto-loaded
#   ../requests/**.tfvars  per request — one file per dashboard set
#   TF_VAR_* env vars      secrets, from the CI/CD variable group
# =============================================================================

# --- Environment-wide (../shared.auto.tfvars) --------------------------------

variable "grafana_url" {
  description = "Grafana instance URL for this environment"
  type        = string
}

variable "grafana_api_token" {
  description = "Grafana API token. From TF_VAR_grafana_api_token — never in a file."
  type        = string
  sensitive   = true
}

variable "data_source_uid" {
  description = "CloudWatch data source UID, from the platform stack output"
  type        = string
}


variable "folder_nesting" {
  description = <<-EOT
    nested | flat — whether this Grafana instance honours subfolders.

    Subfolders are GA in Grafana 11. On Grafana 10.x they need the `nestedFolders`
    feature toggle, and with it OFF the API accepts parentUid and SILENTLY IGNORES
    it: folders land at the root and permissions do not inherit. The apply succeeds
    either way, which is what makes it dangerous.

    Determine it, do not assume it:  ./scripts/check_folder_nesting.sh

    The platform stack and every dashboard set in an environment MUST use the same
    value.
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
    the team's grant, so this set declares no owner permission of its own.

    Required for placement = team in nested mode.
  EOT
  type        = string
  default     = ""
}

variable "teams_root_folder_uid" {
  description = "'Teams' folder UID, from the platform stack output"
  type        = string
  default     = ""
}

variable "platform_folder_uid" {
  description = "'Platform' folder UID, from the platform stack output"
  type        = string
  default     = ""
}

variable "shared_folder_uid" {
  description = "'Shared' folder UID, from the platform stack output"
  type        = string
  default     = ""
}

variable "default_region" {
  description = "Environment default region, used when a request omits one"
  type        = string
  default     = "us-east-1"
}

variable "application_tag_key" {
  description = <<-EOT
    Tag key identifying which application a resource belongs to. An estate-wide
    standard, so it is set per ENVIRONMENT and not per request — letting each
    request choose its own key would make the resolver unpredictable.

    Change it here if your organization's standard is not "Application" (AppID, app_name,
    pep:application, ...).
  EOT
  type        = string
  default     = "Application"
}

variable "enable_rbac" {
  type    = bool
  default = true
}

variable "admin_team_id" {
  description = "Grafana team ID for Platform Admins"
  type        = number
}

variable "bau_team_id" {
  description = "Grafana team ID for the Platform Operations team"
  type        = number
}

# --- Per request (../requests/**.tfvars) --------------------------------------

variable "set_key" {
  description = <<-EOT
    Unique key for this dashboard set. Must match the request filename and the
    Terraform state key, so a set's file, state and resolver output always line up.
    e.g. "team1-payments"
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.set_key))
    error_message = "set_key must be lowercase alphanumeric with hyphens."
  }
}

variable "placement" {
  description = "team | platform | shared"
  type        = string
  default     = "team"
}

variable "folder_name" {
  description = "Folder title for platform and shared placements. Ignored for team."
  type        = string
  default     = ""
}

variable "team_name" {
  description = "Owning team, lowercase-hyphenated"
  type        = string
}

variable "app_name" {
  description = "Application or set name, lowercase-hyphenated"
  type        = string
}

variable "services" {
  description = "Dashboards to create: ec2 rds lambda alb nlb (this sample ships 4 reference templates; the pattern extends to more services the same way)"
  type        = list(string)
}

variable "account_ids" {
  description = "AWS account IDs offered in the account selector"
  type        = list(string)
  default     = []
}

variable "region" {
  description = "Region for this set. Falls back to default_region when null."
  type        = string
  default     = null
}

variable "scope_mode" {
  description = "tag_filtered | unscoped. See docs/MODULE_CONTRACT.md — tag_resolved and tag_live were both removed."
  type        = string
  default     = "tag_filtered"
}

variable "additional_regions" {
  description = "Other regions this set's resources live in, besides `region`. Populates the $region dropdown alongside the primary region."
  type        = list(string)
  default     = []
}

variable "application_tag_values" {
  description = "Application tag values in scope. One for a team set, several for a shared set."
  type        = list(string)
  default     = []
}

variable "owner_team_id" {
  description = "Grafana team ID owning a TEAM set. Required for placement = team."
  type        = number
  default     = 0
}

variable "editor_team_ids" {
  description = "Teams granted Edit on a SHARED set"
  type        = list(number)
  default     = []
}

variable "viewer_team_ids" {
  description = "Teams granted read"
  type        = list(number)
  default     = []
}

variable "org_wide_read" {
  description = "PLATFORM placement only: read for every signed-in user"
  type        = bool
  default     = false
}
