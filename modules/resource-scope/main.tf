# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: Resource Scope
# =============================================================================
# Turns an application TAG (key + value) and an optional account list into the
# PromQL label matchers every dashboard panel carries:
#
#   "@aws.tag.Application"="payments", "@aws.account"=~"${account_id}"
#
# WHERE THE LABELS COME FROM
# ---------------------------
# With OTel enrichment enabled (aws cloudwatch start-otel-enrichment, plus
# resource tags on telemetry), CloudWatch republishes AWS vended metrics as
# OpenTelemetry series that carry the resource's AWS tags as `@aws.tag.<key>`
# labels and the source account as `@aws.account`. A CloudWatch
# centralization rule copies those series into one destination account with
# the labels intact (verified live: two source accounts, one destination).
# The tag filter is therefore evaluated by CloudWatch at query time; nothing
# is resolved at provisioning time and a newly tagged resource appears on the
# next refresh.
#
# THIS IS VIEW SCOPING, NOT A SECURITY BOUNDARY
# ----------------------------------------------
# Anyone who can run their own query against the shared data source (Explore,
# panel edit) can read any metric the data source's IAM role can read. Folder
# permissions decide who can open a dashboard. See SECURITY.md, "Trust
# boundary".
#
# ESCAPING
# --------
# application_tag_value is supplied by the requesting team at intake, so it is
# untrusted input into a PromQL string literal. PromQL label values and quoted
# label names are double-quoted strings with backslash escapes: a backslash is
# written as \\ and a double quote as \". Escaping the backslash FIRST matters;
# otherwise the backslash added in front of a quote would itself be escaped.
# A value such as  x", "@aws.tag.Application"=~".*  therefore stays one inert
# string instead of closing the literal and adding a wildcard matcher.
# application_tag_key is operator-set but gets the same treatment, since it is
# rendered as a quoted label name.
#
# THE $account_id VARIABLE
# -------------------------
# Option values are plain 12-digit account IDs (validated in variables.tf),
# and the dashboard variable sets allowCustomValue = false. "All" resolves to
# a regex alternation of the configured accounts (`=~` is fully anchored in
# PromQL), or `.+` when no accounts were configured. This replaces the earlier
# design, where option values were SQL fragments interpolated with :raw and a
# viewer could rewrite the filter from the URL.
#
# SCOPE MODES
# -----------
#   tag_filtered  Default. Every panel carries the tag matcher.
#   unscoped      No tag matcher; every resource the account filter allows.
#                 Intended for platform-wide views, not application teams.
# =============================================================================

locals {
  scoping_enabled = var.scope_mode == "tag_filtered" && var.application_tag_value != ""

  safe_tag_value = replace(replace(var.application_tag_value, "\\", "\\\\"), "\"", "\\\"")
  safe_tag_key   = replace(replace(var.application_tag_key, "\\", "\\\\"), "\"", "\\\"")

  # Literal Grafana variable reference, resolved at query time. $${...} keeps
  # Terraform from interpolating it at plan time.
  account_matcher = "\"@aws.account\"=~\"$${account_id}\""

  promql_matchers = local.scoping_enabled ? format(
    "\"@aws.tag.%s\"=\"%s\", %s", local.safe_tag_key, local.safe_tag_value, local.account_matcher
  ) : local.account_matcher

  account_id_values    = var.accounts
  account_id_all_value = length(var.accounts) > 0 ? join("|", var.accounts) : ".+"
}
