# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 4.49"
    }
  }

  # PARTIAL backend. The state key is supplied at init time, so the platform
  # stack and every dashboard set keep separate states from the same code:
  #   terraform init -backend-config=../backend.hcl \
  #                  -backend-config="key=grafana/platform.tfstate"
  backend "s3" {}
}

provider "grafana" {
  url  = var.grafana_url
  auth = var.grafana_api_token

  # The Grafana API rate-limits under bulk folder and dashboard creation.
  retries = 3
}
