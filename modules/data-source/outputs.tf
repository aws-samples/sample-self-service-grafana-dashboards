# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

output "data_source_uid" {
  description = <<-EOT
    UID of the CloudWatch data source: newly created (manage = true), the existing
    one attached to (manage = false with existing_data_source_uid/_name set), or
    empty string when neither applies — the caller is expected to supply a UID
    from elsewhere in that case (see main.tf "THREE STATES, NOT TWO").
  EOT
  value = (
    var.manage
    ? grafana_data_source.cloudwatch[0].uid
    : (local.attach ? data.grafana_data_source.existing[0].uid : "")
  )
}

output "data_source_id" {
  description = "Numeric ID of the data source. Empty string when this module neither created nor attached to one — see data_source_uid."
  value = (
    var.manage
    ? grafana_data_source.cloudwatch[0].id
    : (local.attach ? data.grafana_data_source.existing[0].id : "")
  )
}
