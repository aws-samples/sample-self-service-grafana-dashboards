# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# HANDOFF VALUES
# =============================================================================
# Every dashboard-set stack needs these four. Capture them once after applying the
# platform stack and put them in the environment's shared tfvars — the pipeline
# does exactly that, so a request never has to look them up.
# =============================================================================

output "data_source_uid" {
  description = <<-EOT
    CloudWatch data source UID. Required by every dashboard-set stack.

    Either the UID of the data source this stack created (manage_data_source =
    true), or the UID of the existing data source it attached to (the default,
    manage_data_source = false) via existing_data_source_uid /
    existing_data_source_name.
  EOT
  value       = module.data_source.data_source_uid
}

output "teams_root_folder_uid" {
  description = "'Teams' folder UID. Parent for placement = team."
  value       = module.folders.teams_root_folder_uid
}

output "platform_folder_uid" {
  description = "'Platform' folder UID. Parent for placement = platform."
  value       = module.folders.platform_folder_uid
}

output "shared_folder_uid" {
  description = "'Shared' folder UID. Parent for placement = shared."
  value       = module.folders.shared_folder_uid
}

output "template_folder_uid" {
  description = "'Templates' folder UID."
  value       = module.folders.template_folder_uid
}

output "handoff_tfvars" {
  description = <<-EOT
    The four handoff values as tfvars lines, ready to paste into the environment's
    shared.auto.tfvars. Saves transcribing UIDs by hand, which is the step people
    get wrong.
  EOT
  value = join("\n", [
    format("data_source_uid       = %q", module.data_source.data_source_uid),
    format("teams_root_folder_uid = %q", module.folders.teams_root_folder_uid),
    format("platform_folder_uid   = %q", module.folders.platform_folder_uid),
    format("shared_folder_uid     = %q", module.folders.shared_folder_uid),
  ])
}

output "team_root_folder_uids" {
  description = <<-EOT
    Map of team name to its Teams/<team>/ folder UID. Each dashboard set passes the
    entry for its own team as team_folder_uid, so the application folder nests under
    the team and inherits the team's permission grant. Empty in flat mode.
  EOT
  value       = module.folders.team_root_folder_uids
}

output "folder_nesting" {
  description = "Nesting mode this environment was applied with. Every dashboard set must match it."
  value       = var.folder_nesting
}
