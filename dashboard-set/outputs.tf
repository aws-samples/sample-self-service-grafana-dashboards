# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

output "folder_title" {
  description = "Grafana folder this set landed in"
  value       = module.set.folder_title
}

output "dashboard_urls" {
  description = "Dashboard URLs. The pipeline returns these on the ticket."
  value       = module.set.dashboard_urls
}

output "scope" {
  description = <<-EOT
    What this set is scoped to: placement, tag key, and whether scoping is
    enabled for each tag value. Matching happens at query time, so there is no
    resource count here; run tools/verify_dashboards.py after an apply to see
    what each dashboard actually returns.
  EOT
  value       = module.set.scope
}

output "access" {
  description = "Effective folder access, for review on the ticket"
  value       = module.set.access
}
