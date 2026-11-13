# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

output "dashboard_urls" {
  description = "Map of service to dashboard URL path"
  value = {
    for svc, dash in grafana_dashboard.service :
    svc => dash.url
  }
}

output "dashboard_uids" {
  description = "Map of service to dashboard UID"
  value = {
    for svc, dash in grafana_dashboard.service :
    svc => dash.uid
  }
}
