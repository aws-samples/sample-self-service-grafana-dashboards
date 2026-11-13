# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

variable "manage" {
  description = <<-EOT
    Whether this module CREATES a new CloudWatch data source (true), or ATTACHES to
    one that already exists in Grafana (false).

    Default is false. Most Grafana instances already have a CloudWatch data source
    configured — creating a second, competing one is rarely what's wanted, and
    nothing here can verify the new one would point at the right account and
    Region or have the right IAM role. Attaching to what's already there is the safer
    default; set this true only when you specifically want this module to
    provision a dedicated data source of its own.
  EOT
  type        = bool
  default     = false
}

variable "existing_data_source_name" {
  description = <<-EOT
    Name of the CloudWatch data source ALREADY configured in Grafana, used to look
    it up when manage = false. Find it in Grafana under Connections -> Data sources.

    Either this or existing_data_source_uid must be set when manage = false and a
    real data source UID is needed downstream (every dashboard set requires one).
    Name is usually easier to obtain than UID, since it's what's visible in the UI.
  EOT
  type        = string
  default     = ""
}

variable "existing_data_source_uid" {
  description = <<-EOT
    UID of the CloudWatch data source ALREADY configured in Grafana, used to look it
    up when manage = false. Visible in the data source's settings URL
    (.../datasources/edit/<uid>) or via GET /api/datasources.

    Takes precedence over existing_data_source_name if both are set. Prefer this
    when you have it — a UID lookup cannot match the wrong data source of the same
    name.
  EOT
  type        = string
  default     = ""
}

variable "assume_role_arn" {
  description = "IAM Role ARN to assume for CloudWatch access. Only used when manage = true."
  type        = string
  default     = ""
}

variable "external_id" {
  description = "External ID for AssumeRole. Only used when manage = true."
  type        = string
  default     = ""
}

variable "default_region" {
  description = "Default AWS region for a newly created data source. Only used when manage = true."
  type        = string
  default     = "us-east-1"
}

variable "additional_regions" {
  description = "Additional regions for the template variable, on a newly created data source. Only used when manage = true."
  type        = list(string)
  default     = []
}
