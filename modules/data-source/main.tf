# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Module: CloudWatch Data Source
# =============================================================================
# Default behaviour is ATTACH, not create. Grafana instances brought into this
# project almost always already have a CloudWatch data source — creating a second
# one by default would leave two competing sources, with no way for this module to
# confirm the new one points at the right account and Region or holds the right IAM
# role. Set manage = true only when a dedicated data source should be provisioned
# for this project specifically.
#
# THREE STATES, NOT TWO
# ----------------------
#   manage = true                                    CREATE a new, dedicated one
#   manage = false, uid or name given                 ATTACH to that existing one
#   manage = false, neither given                      SKIP — caller supplies the
#                                                        UID from elsewhere
# The third state matters: a root module may already have its own way of wiring a
# data source (for example Amazon Managed Grafana's own native CloudWatch source,
# configured outside this module entirely) and never needs this module to resolve
# a UID at all. Forcing a lookup in that case would fail on an empty uid/name where
# the caller never intended this module to produce a real value.
# =============================================================================

locals {
  attach = !var.manage && (var.existing_data_source_uid != "" || var.existing_data_source_name != "")
}

# --- ATTACH: look up a data source that already exists -----------------------

data "grafana_data_source" "existing" {
  count = local.attach ? 1 : 0

  # UID takes precedence when both are supplied — see variables.tf.
  uid  = var.existing_data_source_uid != "" ? var.existing_data_source_uid : null
  name = var.existing_data_source_uid == "" ? var.existing_data_source_name : null
}

# --- CREATE: provision a new, dedicated data source ---------------------------

resource "grafana_data_source" "cloudwatch" {
  count = var.manage ? 1 : 0

  type = "cloudwatch"
  name = "AWS CloudWatch (centralized)"

  json_data_encoded = jsonencode({
    defaultRegion = var.default_region
    authType      = var.assume_role_arn != "" ? "default" : "keys"
    assumeRoleArn = var.assume_role_arn
    externalId    = var.external_id

    # Custom namespace for your organization custom metrics (if any)
    customMetricsNamespaces = ""

    # Template variable support
    tracingDatasourceUid = ""
  })

  # With assume_role_arn set, Grafana calls sts:AssumeRole using its own
  # credentials (on Amazon Managed Grafana, the workspace IAM role); no
  # static keys are stored in secure_json_data.
}
