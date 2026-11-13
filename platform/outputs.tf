# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

output "data_source_uid" {
  value = module.platform.data_source_uid
}

output "teams_root_folder_uid" {
  value = module.platform.teams_root_folder_uid
}

output "platform_folder_uid" {
  value = module.platform.platform_folder_uid
}

output "shared_folder_uid" {
  value = module.platform.shared_folder_uid
}

output "handoff_tfvars" {
  description = <<-EOT
    Paste-ready handoff for this environment:

      terraform output -raw handoff_tfvars > ../shared.auto.tfvars

    Every dashboard-set request then picks these up automatically, so no requester
    ever transcribes a folder UID by hand.
  EOT
  value       = module.platform.handoff_tfvars
}

output "team_root_folder_uids" {
  description = <<-EOT
    Map of team name to its Teams/<team>/ folder UID. Each dashboard set passes the
    entry for its own team as team_folder_uid. Empty in flat mode.
  EOT
  value       = module.platform.team_root_folder_uids
}

output "folder_nesting" {
  description = "Nesting mode applied. Every dashboard set in this environment must match it."
  value       = module.platform.folder_nesting
}
