# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: Dashboard Provisioning
# =============================================================================
# Creates Grafana dashboards from JSON templates for one team/application.
#
# Each requested service maps to a template file. Every template is rendered with
# the same variable contract (see locals.template_vars), so the Platform Operations team
# can author new templates without touching Terraform: drop a .tpl in
# templates/reference_templates/,
# add one line to service_template_map, and the existing variables are available.
#
# QUERY MODEL
# ------------
# Every panel is a PromQL target against the Amazon CloudWatch data source,
# querying OTel-enriched AWS vended metrics (see tools/generate_templates.py).
# Requires Grafana 13+ on Amazon Managed Grafana for the PromQL query type.
#
# `$region` picks the CloudWatch Region the dashboard queries. With a
# CloudWatch centralization rule, that is the destination Region, which holds
# every source account's and Region's metrics.
#
# APPLICATION SCOPING
# --------------------
# promql_matchers carries both the tag matcher and the $account_id matcher
# (built in modules/resource-scope), so a template only consumes the one
# combined fragment and never assembles the tag filter itself.
# =============================================================================

locals {
  service_template_map = {
    ec2    = "ec2.json.tpl"
    rds    = "rds.json.tpl"
    lambda = "lambda.json.tpl"
    alb    = "alb-nlb.json.tpl"
    nlb    = "alb-nlb.json.tpl"
  }

  # Only requested services that actually have a template. An unknown service in
  # a request is ignored rather than failing the whole apply, so one bad catalog
  # entry cannot block a team's other dashboards.
  dashboards_to_create = {
    for svc in var.services :
    svc => local.service_template_map[svc]
    if contains(keys(local.service_template_map), svc)
  }

  # Naming convention: <Service>-<Team>-<App>-<Region>
  dashboard_titles = {
    for svc, _ in local.dashboards_to_create :
    svc => "${upper(svc)}-${var.team_name}-${var.app_name}-${var.region}"
  }

  # Stable, deterministic UID so re-applies update in place instead of
  # regenerating the dashboard identity (which would break bookmarked links).
  #
  # Grafana enforces a 40-character limit on dashboard UIDs. The natural name
  # overflows it easily once shared and programme dashboards appear — for example
  # "ec2-programme-payments-platform-us-east-1" is 41 characters and fails the API
  # with "uid too long, max 40 characters".
  #
  # When it overflows, truncate and append a hash of the FULL name. That keeps the
  # UID inside the limit, still readable at a glance, deterministic across applies,
  # and unique — two long names that share the first 31 characters get different
  # hashes rather than colliding and overwriting each other's dashboard.
  dashboard_uids_raw = {
    for svc, _ in local.dashboards_to_create :
    svc => lower("${svc}-${var.team_name}-${var.app_name}-${var.region}")
  }

  dashboard_uids = {
    for svc, uid in local.dashboard_uids_raw :
    svc => length(uid) <= 40 ? uid : format(
      "%s-%s", substr(uid, 0, 31), substr(md5(uid), 0, 8)
    )
  }

  # All regions this dashboard's $region dropdown should offer, primary first.
  all_regions = distinct(concat([var.region], var.additional_regions))

  # JSON-ESCAPE the PromQL matchers before handing them to the template. They
  # contain double quotes (PromQL string literals), which must be escaped to
  # sit inside a JSON string; jsonencode() does that, and the substr() strips
  # the surrounding quotes jsonencode() adds.
  promql_matchers_escaped = substr(jsonencode(var.promql_matchers), 1, length(jsonencode(var.promql_matchers)) - 2)
  account_all_escaped     = substr(jsonencode(var.account_id_all_value), 1, length(jsonencode(var.account_id_all_value)) - 2)

  # The tag key and value are also rendered as plain text (the scope note
  # panel). They are free text, so they get the same JSON escaping; without
  # it a tag value containing a double quote produced invalid dashboard JSON
  # and failed the apply.
  tag_key_escaped   = substr(jsonencode(var.application_tag_key), 1, length(jsonencode(var.application_tag_key)) - 2)
  tag_value_escaped = substr(jsonencode(var.application_tag_value), 1, length(jsonencode(var.application_tag_value)) - 2)

  # Single variable contract shared by every template.
  template_vars = {
    title           = "PLACEHOLDER"
    uid             = "PLACEHOLDER"
    team_name       = var.team_name
    app_name        = var.app_name
    account_ids     = jsonencode(var.account_ids)
    account_ids_csv = join(",", var.account_ids)
    region          = var.region
    regions_csv     = join(",", local.all_regions)
    data_source_uid = var.data_source_uid

    # --- application scoping ---
    scope_mode            = var.scope_mode
    application_tag_key   = local.tag_key_escaped
    application_tag_value = local.tag_value_escaped
    promql_matchers       = local.promql_matchers_escaped

    # --- $account_id dropdown ---
    # Grafana's `type: custom` variable takes a comma-separated `query` string
    # of option values; "All" (includeAll) resolves to account_id_all_value.
    account_id_query     = join(",", var.account_id_values)
    account_id_all_value = local.account_all_escaped
  }
}

resource "grafana_dashboard" "service" {
  for_each = local.dashboards_to_create

  folder    = var.folder_uid
  overwrite = true

  config_json = templatefile(
    "${path.module}/../../templates/reference_templates/${each.value}",
    merge(local.template_vars, {
      title = local.dashboard_titles[each.key]
      uid   = local.dashboard_uids[each.key]
    })
  )
}
