# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# Shared-folder UIDs are empty strings when this stack does not own them
# (manage_shared_folders = false). Consumers must tolerate that — the rbac module
# skips shared-folder permissions in that case.

output "platform_folder_uid" {
  description = "UID of the Platform folder ('' when not managed by this stack)"
  value       = try(grafana_folder.platform[0].uid, "")
}

output "template_folder_uid" {
  description = "UID of the Templates folder ('' when not managed by this stack)"
  value       = try(grafana_folder.templates[0].uid, "")
}

output "teams_root_folder_uid" {
  description = <<-EOT
    UID of the Teams root folder. Feed this into each per-team stack's
    teams_root_folder_uid so team folders nest under the shared hierarchy.
  EOT
  value       = local.teams_root_uid
}

output "shared_folder_uid" {
  description = "UID of the Shared folder ('' when not managed by this stack)"
  value       = try(grafana_folder.shared[0].uid, "")
}

output "team_folder_uids" {
  description = "Map of team key to folder UID"
  value = {
    for key, folder in grafana_folder.team : key => folder.uid
  }
}

output "platform_set_folder_uids" {
  description = "Map of platform dashboard set key to its folder UID under Platform/"
  value = {
    for key, folder in grafana_folder.platform_set : key => folder.uid
  }
}

output "shared_set_folder_uids" {
  description = "Map of shared dashboard set key to its folder UID under Shared/"
  value = {
    for key, folder in grafana_folder.shared_set : key => folder.uid
  }
}

output "team_root_folder_uids" {
  description = <<-EOT
    Map of team name to its Teams/<team>/ folder UID. Feed the relevant entry into
    each dashboard set as team_folder_uid so the application folder nests under its
    team and inherits the team's permissions. Empty in flat mode.

    Merges folders this stack CREATED (grafana_folder.team_root) with folders it
    ATTACHED TO via existing_team_folder_uids — a consumer of this output cannot
    tell, and does not need to, which one happened for a given team.
  EOT
  value = merge(
    { for name, folder in grafana_folder.team_root : name => folder.uid },
    local.nested ? var.existing_team_folder_uids : {}
  )
}

output "folder_nesting" {
  description = "The nesting mode this stack was applied with. Dashboard sets must match it."
  value       = var.folder_nesting
}
