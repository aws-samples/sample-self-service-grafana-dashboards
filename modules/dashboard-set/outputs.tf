# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

output "folder_uid" {
  description = "UID of this set's Grafana folder"
  value       = grafana_folder.this.uid
}

output "folder_title" {
  description = "Title of this set's Grafana folder"
  value       = grafana_folder.this.title
}

output "dashboard_urls" {
  description = <<-EOT
    Map of "<tag value>/<service>" to dashboard URL. Returned on the ticket by
    the pipeline. A single-application set's keys are prefixed with its one
    tag value (or "__unscoped__" for an unscoped platform set) for a
    consistent shape regardless of how many applications this set covers.
  EOT
  value = merge([
    for tv, mod in module.dashboards : {
      for svc, url in mod.dashboard_urls : "${tv}/${svc}" => url
    }
  ]...)
}

output "dashboard_uids" {
  description = "Map of \"<tag value>/<service>\" to dashboard UID. See dashboard_urls for the key shape."
  value = merge([
    for tv, mod in module.dashboards : {
      for svc, uid in mod.dashboard_uids : "${tv}/${svc}" => uid
    }
  ]...)
}

output "scope" {
  description = <<-EOT
    What this set is actually scoped to. Surface it on the ticket: "scoped to
    tag X in (a, b)" is the most useful thing a requester can be told. One
    entry per application_tag_values entry (or a single "__unscoped__" entry
    for an unscoped set) — each tag value now gets its own fully independent
    query, not a unioned one, so there is no combined resource count to report
    the way the old resolved-resource-ID design could.
  EOT
  value = {
    placement = var.placement
    tag_key   = var.application_tag_key
    by_tag_value = {
      for tv, mod in module.scope : tv => {
        enabled = mod.scoping_enabled
      }
    }
  }
}

output "access" {
  description = "Effective access, for review in the plan output and on the ticket."
  value = {
    admin_team_id   = var.admin_team_id
    bau_team_id     = var.bau_team_id
    owner_team_id   = local.is_team ? var.owner_team_id : null
    editor_team_ids = var.editor_team_ids
    viewer_team_ids = var.viewer_team_ids
    org_wide_read   = local.is_platform ? var.org_wide_read : false
  }
}
