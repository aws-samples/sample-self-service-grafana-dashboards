# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

variable "scope_mode" {
  description = <<-EOT
    How dashboard panels are scoped to an application's resources.

      tag_filtered  (default) Every panel's PromQL selector carries the
                    application tag matcher, for example
                    "@aws.tag.Application"="payments". Evaluated by CloudWatch
                    at query time against OTel-enriched metrics, so a newly
                    tagged resource appears on the next refresh.
      unscoped      No tag matcher. Platform-wide views only.

    tag_resolved was REMOVED (it resolved the tag to resource IDs at
    provisioning time and went stale between runs). See docs/MODULE_CONTRACT.md.
  EOT
  type        = string
  default     = "tag_filtered"

  validation {
    condition     = contains(["tag_filtered", "unscoped"], var.scope_mode)
    error_message = "scope_mode must be tag_filtered or unscoped. tag_resolved was removed — see this variable's description."
  }
}

variable "application_tag_key" {
  description = <<-EOT
    Tag KEY that identifies which application a resource belongs to.

    Deliberately a variable: your organization's key may not be "Application"
    (it could be AppID, app_name, team:application, ...). Changing it here
    changes every dashboard query's tag matcher.

    Enriched metrics expose AWS resource tags as "@aws.tag.<key>" labels only
    when resource tags on telemetry and OTel enrichment are enabled in the
    source account and Region. See HOW_TO_USE.md, "Before you begin".
  EOT
  type        = string
  default     = "Application"

  validation {
    # AWS's own tag KEY limit is 128 Unicode characters. Control characters
    # (including newlines) have no legitimate use in a tag key and could
    # otherwise smuggle extra lines into the generated PromQL/JSON.
    condition     = length(var.application_tag_key) <= 128 && !can(regex("[[:cntrl:]]", var.application_tag_key))
    error_message = "application_tag_key must be at most 128 characters (AWS tag key limit) and must not contain control characters."
  }
}

variable "application_tag_value" {
  description = <<-EOT
    Tag VALUE for this dashboard's application, e.g. "payments".
    Empty string disables tag scoping (equivalent to scope_mode = "unscoped").

    One value per dashboard. A shared view across several applications is
    modelled as one dashboard per tag value in the same Shared/ folder (see
    modules/dashboard-set), which keeps each dashboard independently scoped.
  EOT
  type        = string
  default     = ""

  validation {
    # AWS's own tag VALUE limit is 256 Unicode characters. Control characters
    # (including newlines) have no legitimate use in a tag value and are
    # rejected outright, on top of the escaping main.tf applies.
    condition     = length(var.application_tag_value) <= 256 && !can(regex("[[:cntrl:]]", var.application_tag_value))
    error_message = "application_tag_value must be at most 256 characters (AWS tag value limit) and must not contain control characters."
  }
}

variable "accounts" {
  description = <<-EOT
    AWS account IDs this application's resources live in, offered by the
    $account_id dropdown. Optional: leave empty and the dropdown offers only
    "All", which then matches every account the data source can see.

    Plain 12-digit account IDs (e.g. "111122223333"). They are used verbatim
    as variable option values and as a regex alternation for "All", so the
    format is enforced here.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.accounts : can(regex("^[0-9]{12}$", a))])
    error_message = "Every entry in accounts must be a 12-digit AWS account ID."
  }
}
