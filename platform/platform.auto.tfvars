# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# DEV — platform stack values
# =============================================================================
# Auto-loaded because this IS the platform stack's working directory.
# Secrets (grafana_api_token, external_id) come from the CI/CD variable group as
# TF_VAR_* and are never written here.
#
# *** MUST EDIT BEFORE YOUR FIRST APPLY ***
#   grafana_url                              -> your real dev Grafana host
#   existing_data_source_uid  (or _name)     -> your real, already-configured
#                                                CloudWatch data source
# Neither has a value this file can guess correctly. Leaving either as shown below
# will fail the apply or point dashboards at the wrong (or a newly duplicated)
# data source. See HOW_TO_USE.md "Before your first apply".
# =============================================================================

# *** CHANGE THIS *** — the placeholder below is illustrative only, not a real host.
grafana_url = "https://<your-dev-grafana-host>"

# --- CloudWatch data source (shared by every team) ---------------------------
# Points at the account and Region that hold the centralized, OTel-enriched
# metrics (the CloudWatch centralization rule's destination). One shared data
# source is why per-application scoping happens inside the queries.
#
# Default is to ATTACH to the CloudWatch data source your organization already has configured
# in Grafana, not create a new one. Find its UID in Grafana under Connections ->
# Data sources -> (the data source) -> its settings URL ends in /datasources/edit/<uid>.
# UID is preferred over name — a name lookup can silently match the wrong data
# source if two share a name. Name is provided below only as a fallback.
manage_data_source        = false
existing_data_source_uid  = "<your-existing-cloudwatch-datasource-uid>"
existing_data_source_name = "" # fallback only, used if existing_data_source_uid is blank

# The following three apply ONLY if you set manage_data_source = true above, to
# have this stack provision its OWN dedicated CloudWatch data source instead of
# attaching to the existing one. Leave as-is (or delete) when manage_data_source
# stays false.
assume_role_arn    = "arn:aws:iam::<DEV_HUB_ACCOUNT_ID>:role/<your-grafana-cloudwatch-read-role>"
default_region     = "us-east-2"
additional_regions = ["us-east-1", "eu-west-1", "ap-southeast-1", "eu-central-1", "ap-south-1"]

# --- Structural folders ------------------------------------------------------
# Empty containers under Platform/ and Templates/. Actual dashboards are created
# by dashboard-set stacks, not here.
platform_folders = ["AWS Health Events", "Centralized Metrics Overview", "Cross-Account Summary"]
template_folders = ["EC2-Overview", "RDS-Overview", "Lambda-Overview",
"ALB-NLB-GWLB-Overview", "VPC-Networking", "Security", "End-to-End-Flow"]

# --- Access ------------------------------------------------------------------
enable_rbac   = true
admin_team_id = 1 # Platform Admin
bau_team_id   = 2 # Platform Operations

# --- Folder hierarchy -------------------------------------------------------
# DETERMINE THIS, DO NOT ASSUME IT:  ./scripts/check_folder_nesting.sh
#
# Subfolders are GA in Grafana 11. On Grafana 10.x they need the `nestedFolders`
# feature toggle, and with it OFF the API accepts parentUid and silently ignores it —
# folders land at the root, permissions do not inherit, and the apply still succeeds.
folder_nesting = "nested"

# *** CHANGE THIS *** — UID of your organization's existing "Self_Service_Dashboards"
# folder (POC_RUNBOOK.md Step 4.1). Without this, Platform/, Templates/,
# Teams/, and Shared/ are created at the Grafana ORG ROOT, visible org-wide
# as siblings of Self_Service_Dashboards rather than nested inside it. Look
# up the UID via the folder's settings URL, or:
#   curl -s -H "Authorization: Bearer $TF_VAR_grafana_api_token" #     "$GRAFANA_URL/api/search?query=Self_Service_Dashboards&type=dash-folder"
root_parent_folder_uid = "<Self_Service_Dashboards-folder-uid>"

# --- Teams ------------------------------------------------------------------
# One Teams/<team>/ folder per consuming team. Roughly 20 to 30 at your organization, each
# owning several applications, which appear as subfolders.
#
# The grant below is applied ONCE per team and inherited by every one of that team's
# application folders. A team's fifth application needs no permission change at all —
# which is the bulk of the DL-to-Grafana-team mapping problem solved.
team_names = [
  "platform",
  "team1",
  "team2",
  "team3",
  "network",
]

# team name -> Grafana team ID backed by that team's SSO distribution list.
# Keys must match team_names.
team_grafana_team_ids = {
  platform = 1
  team1    = 14
  team2    = 15
  team3    = 16
  network  = 7
}

# --- Teams whose folder (and often team) ALREADY EXISTS in Grafana -----------
# Common in practice: a team's Teams/<team>/ folder was created by hand before
# this module was introduced, or migrated from a prior tool. List it here to
# ATTACH to that folder instead of creating a duplicate. The team's name must
# still appear in team_names above, and its Grafana team ID must still appear
# in team_grafana_team_ids above — this block only changes whether the FOLDER
# is created or attached to.
#
# Find a folder's UID in Grafana: open the folder, the UID is the last segment
# of the URL (Settings, or the address bar).
#
# Example — team3's folder already exists, so it is attached to, not created:
#   existing_team_folder_uids = {
#     team3 = "<team3s-existing-folder-uid>"
#   }
existing_team_folder_uids = {}

# By default an attached team's EXISTING folder permissions are left exactly as
# they are — this module never touches them. List a team name here only if you
# specifically want this module to take over (and thereafter enforce) that
# folder's permission grants going forward. Doing so replaces the folder's
# entire permission list with Platform Admin + Platform Operations + the owning team on
# the very next apply, discarding anything else currently granted there.
manage_permissions_for_existing_teams = []
