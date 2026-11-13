# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Environment-wide values, shared by EVERY dashboard set
# =============================================================================
# Auto-loaded by Terraform (*.auto.tfvars), so a request file never repeats any of
# this. Owned by whoever operates this platform; a request never edits it.
#
# The four UID/handoff values come from the platform stack. Regenerate them with:
#
#   cd platform
#   terraform output -raw handoff_tfvars > ../shared.auto.tfvars.generated
#
# then merge into this file. Doing it that way stops anyone transcribing a folder
# UID by hand, which is the step people get wrong.
#
# NOTE: dashboard-set stacks are applied from ./dashboard-set, so this file must be
# passed explicitly from there:
#   terraform apply -var-file=../shared.auto.tfvars -var-file=../requests/...
# (auto-loading only applies to the working directory).
# =============================================================================

# --- Your Grafana instance ---------------------------------------------------
# *** CHANGE THIS *** — your real Grafana URL (Amazon Managed Grafana workspace
# endpoint, or your self-managed Grafana host).
grafana_url = "https://<your-grafana-host>"
# grafana_api_token comes from TF_VAR_grafana_api_token — never written to a file

# --- Handoff from the platform stack ----------------------------------------
data_source_uid       = "REPLACE_AFTER_PLATFORM_APPLY"
teams_root_folder_uid = "REPLACE_AFTER_PLATFORM_APPLY"
platform_folder_uid   = "REPLACE_AFTER_PLATFORM_APPLY"
shared_folder_uid     = "REPLACE_AFTER_PLATFORM_APPLY"

# --- Folder hierarchy -------------------------------------------------------
# MUST match the value the platform stack was applied with. Verify the instance with
# ./scripts/check_folder_nesting.sh — on Grafana 10.x without the nestedFolders
# toggle, parentUid is silently ignored and the hierarchy is fiction.
folder_nesting = "nested"

# team_folder_uid is NOT set here: it differs per request. Pass it explicitly on
# each dashboard-set apply (-var="team_folder_uid=..."), from the platform stack's
# team_root_folder_uids output, keyed by the request's team_name. An automation
# pipeline reads that output and injects it the same way.

# --- Estate conventions ------------------------------------------------------
default_region = "us-east-1"

# *** CHANGE THIS *** — set once for your organisation, never per request: it is
# an estate-wide standard, and letting each request pick its own key would make
# tag resolution unpredictable. Any tag key works (this module's own default is
# "Application") — the important part is picking ONE and using it consistently
# across every tagged resource.
application_tag_key = "Application"

# --- Access ------------------------------------------------------------------
enable_rbac   = true
admin_team_id = 1 # platform-team admin — *** CHANGE THIS to your real numeric team ID ***
bau_team_id   = 2 # platform-team operators — *** CHANGE THIS to your real numeric team ID ***
