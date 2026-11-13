# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

variable "team_name" {
  description = "Team name (lowercase, no spaces)"
  type        = string
}

variable "app_name" {
  description = "Application name (lowercase, hyphenated)"
  type        = string
}

variable "services" {
  description = "List of AWS services to create dashboards for"
  type        = list(string)
}

variable "account_ids" {
  description = "AWS account IDs to monitor"
  type        = list(string)
}

variable "region" {
  description = <<-EOT
    Primary AWS Region the dashboard queries, and the default of its `$region`
    dropdown. With a CloudWatch centralization rule, set this to the
    destination Region: it holds the metrics of every source account and
    Region the rule covers, so one Region shows them all.
  EOT
  type        = string
}

variable "additional_regions" {
  description = <<-EOT
    Other Regions offered by the `$region` dropdown. Only needed when metrics
    are not centralized into one Region.
  EOT
  type        = list(string)
  default     = []
}

variable "folder_uid" {
  description = "Grafana folder UID to place dashboards in"
  type        = string
}

variable "data_source_uid" {
  description = "CloudWatch data source UID"
  type        = string
}

# --- Application scoping -----------------------------------------------------

variable "scope_mode" {
  description = "tag_filtered | unscoped. See docs/MODULE_CONTRACT.md."
  type        = string
  default     = "tag_filtered"
}

variable "application_tag_key" {
  description = "Tag key identifying the application. Never hardcoded — your organization's key may differ."
  type        = string
  default     = "Application"
}

variable "application_tag_value" {
  description = "Tag value for this dashboard's application. One value only — see modules/resource-scope's application_tag_value description for why a dashboard cannot span several."
  type        = string
  default     = ""
}

variable "promql_matchers" {
  description = <<-EOT
    PromQL label matchers from modules/resource-scope's `promql_matchers`
    output (tag matcher plus the $account_id matcher, or just the account
    matcher when unscoped). Every panel's selector embeds this one fragment.
  EOT
  type        = string
  default     = "\"@aws.account\"=~\"$${account_id}\""
}

variable "account_id_values" {
  description = "Plain account IDs offered by the $account_id variable, from modules/resource-scope."
  type        = list(string)
  default     = []
}

variable "account_id_all_value" {
  description = "Regex the $account_id variable resolves to when All is selected, from modules/resource-scope."
  type        = string
  default     = ".+"
}
