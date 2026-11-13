# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Terraform state backend (shared settings)
# =============================================================================
# The state KEY is deliberately absent. It is supplied per stack at init time, so
# one codebase produces many independent states:
#
#   platform stack   key=grafana/platform.tfstate
#   a team set       key=grafana/teams/team-alpha-payments.tfstate
#   a platform set   key=grafana/platform-sets/estate-health.tfstate
#   a shared set     key=grafana/shared-sets/order-to-cash.tfstate
#
# That is what keeps one request from locking or breaking another at scale.
#
#   terraform init -reconfigure \
#     -backend-config=../backend.hcl \
#     -backend-config="key=grafana/teams/team-alpha-payments.tfstate"
#
# STATE LOCKING IS S3-NATIVE (use_lockfile), NOT DYNAMODB.
# Terraform >= 1.11 can lock state directly in S3 via a ".tflock" companion
# object next to the state file — no DynamoDB table needed at all. This is
# why required_version is ">= 1.11.0" in every providers.tf in this
# repository (bumped from the Terraform-wide minimum of 1.5.0 specifically
# for this). DynamoDB-based locking (dynamodb_table) still works but is
# DEPRECATED by HashiCorp and scheduled for removal in a future Terraform
# minor version — do not add dynamodb_table here even as a belt-and-suspenders
# option; that argument path is explicitly on its way out. Source:
# https://developer.hashicorp.com/terraform/language/backend/s3 ("State
# Locking" section).
#
# Credentials are never read from this file. On a CI/CD agent, your pipeline's
# AWS role/service connection supplies them; on a workstation, your normal AWS
# credential chain (profile, env vars, SSO) does. See HOW_TO_USE.md "Step 1 —
# Configure the state backend" for the exact IAM policy the bucket needs
# (including the .tflock object permissions), and GETTING_STARTED.md for a
# fill-in-the-blanks first-run checklist.
# =============================================================================

bucket       = "<your-s3-bucket-for-terraform-state>"
region       = "<your-bucket-region>" # e.g. us-east-1
use_lockfile = true
encrypt      = true
