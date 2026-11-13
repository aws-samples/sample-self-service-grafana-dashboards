# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

variable "grafana_url" {
  description = <<-EOT
    Grafana instance URL for this environment.

    Not consumed inside this module — the Grafana Terraform provider takes its URL
    from the provider block in the ROOT module (platform/providers.tf),
    which is where var.grafana_url is actually used, via TF_VAR_grafana_url or the
    root module's own variable of the same name. Declared here only so the root
    module can pass it through without a "value for undeclared variable" error;
    kept for interface stability across environments.
  EOT
  type        = string
}

variable "manage_data_source" {
  description = <<-EOT
    Whether this stack CREATES a new CloudWatch data source (true), or ATTACHES to
    one that already exists in Grafana (false).

    Default is false. Most Grafana instances brought into this project already have
    a CloudWatch data source configured. Attaching to it is the safe default: this
    module cannot verify a newly created one would point at the right account and
    Region or hold the right IAM role, and a second, competing data source is rarely what
    is wanted. Set this true only to have this stack provision a dedicated one.

    When false, set existing_data_source_uid or existing_data_source_name.
  EOT
  type        = bool
  default     = false
}

variable "existing_data_source_name" {
  description = <<-EOT
    Name of the CloudWatch data source already configured in Grafana (Connections
    -> Data sources), used to attach to it when manage_data_source = false.
  EOT
  type        = string
  default     = ""
}

variable "existing_data_source_uid" {
  description = <<-EOT
    UID of the CloudWatch data source already configured in Grafana, used to attach
    to it when manage_data_source = false. Takes precedence over
    existing_data_source_name if both are set.
  EOT
  type        = string
  default     = ""
}

variable "assume_role_arn" {
  description = "IAM role ARN in the account that holds the centralized metrics. Only used when manage_data_source = true."
  type        = string
  default     = ""
}

variable "external_id" {
  description = "External ID for STS AssumeRole (confused-deputy protection)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "default_region" {
  description = "Default AWS region for the data source."
  type        = string
  default     = "us-east-1"
}

variable "additional_regions" {
  description = "Additional regions offered by the $region template variable."
  type        = list(string)
  default     = []
}

variable "root_parent_folder_uid" {
  description = <<-EOT
    UID of an existing Grafana folder that the four structural root folders
    (Platform, Templates, Teams, Shared) should nest inside, instead of being
    created at the Grafana organisation root. Default "" means the org root
    (original behaviour). See modules/folder/variables.tf for the full
    rationale — this just passes the value through.
  EOT
  type        = string
  default     = ""
}

variable "platform_folders" {
  description = "Structural placeholder folders under Platform/."
  type        = list(string)
  default     = []
}

variable "template_folders" {
  description = "Reference template folder names under Templates/."
  type        = list(string)
  default     = []
}

variable "enable_rbac" {
  description = "Apply permissions to the shared folders."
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

variable "folder_nesting" {
  description = <<-EOT
    nested | flat. Subfolders are GA in Grafana 11; on 10.x they need the
    `nestedFolders` feature toggle, and with it off a parent_folder_uid is silently
    ignored. Verify with ./scripts/check_folder_nesting.sh, then set this to match —
    and set the SAME value on every dashboard set.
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
    Teams to create a Teams/<team>/ folder for. One entry per consuming team —
    roughly 20 to 30 at your organization — each holding that team's application subfolders.

    Nested mode only; ignored when folder_nesting = "flat".
  EOT
  type        = list(string)
  default     = []
}

variable "team_grafana_team_ids" {
  description = <<-EOT
    Map of team name to the Grafana team ID backed by that team's SSO distribution
    list. The grant is applied ONCE on Teams/<team>/ and inherited by every
    application subfolder, so a team's access is declared in exactly one place.

    Keys must match team_names. Nested mode only.
  EOT
  type        = map(number)
  default     = {}
}

variable "existing_team_folder_uids" {
  description = <<-EOT
    Map of team name to an ALREADY-EXISTING Teams/<team>/ folder UID, for teams
    whose folder predates this deployment — for example because the customer's
    Grafana instance already has folder-per-team conventions from before this
    module was introduced.

    A team listed here is ATTACHED TO rather than created: this stack does not
    run grafana_folder on it and does not take ownership of it. Unless also
    listed in manage_permissions_for_existing_teams, its folder permissions are
    left exactly as they already are.

    Keys here must ALSO appear in team_names. Find a folder's UID in Grafana
    under the folder's settings; it is the last segment of the URL.
  EOT
  type        = map(string)
  default     = {}
}

variable "manage_permissions_for_existing_teams" {
  description = <<-EOT
    Subset of existing_team_folder_uids' keys for which this stack should ALSO
    manage (overwrite) folder permissions — granting Platform Admin, Grafana
    Platform Operations, and the owning team on that folder, exactly as it does for a folder it
    created.

    Default is empty: an attached folder's existing permissions are left exactly
    as they are. Opt a team in here only if you specifically want this module to
    take over (and thereafter enforce) that folder's permission list — doing so
    will remove any grant not declared by this module the next time it applies,
    since a Grafana permission write replaces the folder's entire grant list.
  EOT
  type        = list(string)
  default     = []
}
