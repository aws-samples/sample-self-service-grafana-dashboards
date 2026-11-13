# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Provider Requirements
# Declares the Grafana provider source so this module resolves grafana/grafana
# (not the non-existent hashicorp/grafana) when consumed by a root module.
# =============================================================================

terraform {
  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 4.49"
    }
  }
}
