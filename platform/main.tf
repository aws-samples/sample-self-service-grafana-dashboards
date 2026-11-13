# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Platform stack (root module)
# =============================================================================
# Creates the shared foundation in your Grafana instance: folder hierarchy,
# CloudWatch data source, shared-folder permissions.
#
# Apply ONCE, by the platform team. Then capture the outputs into ../shared.auto.tfvars so
# every dashboard-set request can attach without looking anything up.
#
#   terraform init -backend-config=../backend.hcl \
#                  -backend-config="key=grafana/platform.tfstate"
#   terraform apply
#   terraform output -raw handoff_tfvars > ../shared.auto.tfvars
#
# This file is deliberately thin. All logic lives in ../modules/platform-stack,
# so this root module stays a thin wrapper over the shared implementation.
# =============================================================================

module "platform" {
  source = "../modules/platform-stack"

  grafana_url = var.grafana_url

  manage_data_source        = var.manage_data_source
  existing_data_source_name = var.existing_data_source_name
  existing_data_source_uid  = var.existing_data_source_uid
  assume_role_arn           = var.assume_role_arn
  external_id               = var.external_id
  default_region            = var.default_region
  additional_regions        = var.additional_regions

  folder_nesting         = var.folder_nesting
  root_parent_folder_uid = var.root_parent_folder_uid
  platform_folders       = var.platform_folders
  template_folders       = var.template_folders

  # One Teams/<team>/ folder per consuming team, each carrying that team's grant and
  # inherited by every application subfolder beneath it.
  team_names                            = var.team_names
  team_grafana_team_ids                 = var.team_grafana_team_ids
  existing_team_folder_uids             = var.existing_team_folder_uids
  manage_permissions_for_existing_teams = var.manage_permissions_for_existing_teams

  enable_rbac   = var.enable_rbac
  admin_team_id = var.admin_team_id
  bau_team_id   = var.bau_team_id
}
