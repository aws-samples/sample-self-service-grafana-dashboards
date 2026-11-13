# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# Inputs for the platform stack. Values come from platform.auto.tfvars in this
# directory; secrets come from the CI/CD variable group as TF_VAR_* and are never
# written to a file.

variable "grafana_url" {
  description = "Grafana instance URL for this environment"
  type        = string
}

variable "grafana_api_token" {
  description = "Grafana API token — service account with Admin role. From TF_VAR_grafana_api_token."
  type        = string
  sensitive   = true
}

variable "manage_data_source" {
  description = <<-EOT
    false (default): ATTACH to the CloudWatch data source that already exists in
    this Grafana instance — set existing_data_source_uid or
    existing_data_source_name below.
    true: CREATE a new, dedicated CloudWatch data source instead — set
    assume_role_arn.
  EOT
  type        = bool
  default     = false
}

variable "existing_data_source_name" {
  description = "Name of the CloudWatch data source already configured in Grafana (Connections -> Data sources). Used when manage_data_source = false."
  type        = string
  default     = ""
}

variable "existing_data_source_uid" {
  description = "UID of the CloudWatch data source already configured in Grafana. Used when manage_data_source = false. Takes precedence over existing_data_source_name."
  type        = string
  default     = ""
}

variable "assume_role_arn" {
  description = "IAM role ARN in the account that holds the centralized metrics. Only used when manage_data_source = true."
  type        = string
  default     = ""
}

variable "external_id" {
  type      = string
  default   = ""
  sensitive = true
}

variable "default_region" {
  type    = string
  default = "us-east-1"
}

variable "additional_regions" {
  type    = list(string)
  default = []
}

variable "root_parent_folder_uid" {
  description = <<-EOT
    UID of an existing Grafana folder that Platform/, Templates/, Teams/, and
    Shared/ should be created INSIDE, instead of at the Grafana organisation
    root. Default "" (org root) is the original behaviour.

    Set this to nest the entire hierarchy this deliverable creates underneath
    a customer-provided container folder (e.g. "Self_Service_Dashboards")
    instead of appearing at the top level of the instance. Find the UID in
    Grafana under the folder's settings — the last segment of its URL.
  EOT
  type        = string
  default     = ""
}

variable "platform_folders" {
  type    = list(string)
  default = []
}

variable "template_folders" {
  type    = list(string)
  default = []
}

variable "enable_rbac" {
  type    = bool
  default = true
}

variable "admin_team_id" {
  type = number
}

variable "bau_team_id" {
  type = number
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

variable "team_names" {
  description = <<-EOT
    Teams to create a Teams/<team>/ folder for — roughly 20 to 30 at your organization, each
    owning several applications. Each folder carries that team's permission grant,
    inherited by all of its application subfolders.

    Adding a team's FIFTH application needs no change here and no permission change
    at all. Nested mode only.
  EOT
  type        = list(string)
  default     = []
}

variable "team_grafana_team_ids" {
  description = <<-EOT
    Map of team name to the Grafana team ID backed by that team's SSO distribution
    list. Keys must match team_names.

    This is where a team's access is declared, once. Nested mode only.
  EOT
  type        = map(number)
  default     = {}
}

variable "existing_team_folder_uids" {
  description = <<-EOT
    Map of team name to an ALREADY-EXISTING Teams/<team>/ folder UID, for teams
    whose folder (and often whose Grafana team) predate this deployment. Attach
    to it instead of creating a duplicate. Keys must also appear in team_names.

    Find a folder's UID in Grafana under the folder's settings — it is the last
    segment of the URL.
  EOT
  type        = map(string)
  default     = {}
}

variable "manage_permissions_for_existing_teams" {
  description = <<-EOT
    Subset of existing_team_folder_uids' keys for which this stack should ALSO
    take over folder permissions (Platform Admin, Platform Operations, owning team),
    instead of leaving the folder's existing permissions untouched (the
    default). Opting in means a future apply will overwrite anything not
    declared here, since a Grafana permission write replaces the entire list.
  EOT
  type        = list(string)
  default     = []
}
