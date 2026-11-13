# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

output "promql_matchers" {
  description = <<-EOT
    The PromQL label matchers every panel's selector carries: the tag matcher
    (when scope_mode = tag_filtered and application_tag_value is set) and the
    $account_id matcher, comma-separated. Raw PromQL, not JSON-escaped; the
    dashboard module JSON-escapes it before rendering the template.
  EOT
  value       = local.promql_matchers
}

output "application_tag_value" {
  description = "The application tag value this scope covers. Empty when unscoped."
  value       = var.application_tag_value
}

output "scoping_enabled" {
  description = "True when tag scoping is actually being applied."
  value       = local.scoping_enabled
}

output "account_id_values" {
  description = "Plain account IDs offered by the $account_id dashboard variable (besides All)."
  value       = local.account_id_values
}

output "account_id_all_value" {
  description = "Regex the $account_id variable resolves to when All is selected: the configured accounts joined with |, or .+ when none are configured."
  value       = local.account_id_all_value
}
