# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

# =============================================================================
# Tests for modules/resource-scope
# =============================================================================
# This module builds literal PromQL label matchers out of
# application_tag_value, which is supplied by the REQUESTING team at intake.
# A quoting mistake here would let a request widen its own dashboards past its
# tag, so the escaping cases below are the important ones.
#
#   cd modules/resource-scope && terraform init && terraform test
#
# command = plan throughout: this module has only locals and outputs.
# =============================================================================

run "unscoped_has_no_tag_matcher" {
  command = plan
  variables {
    scope_mode            = "unscoped"
    application_tag_key   = "Application"
    application_tag_value = ""
    accounts              = []
  }
  assert {
    condition     = output.promql_matchers == "\"@aws.account\"=~\"$${account_id}\""
    error_message = "unscoped mode must carry only the account matcher"
  }
  assert {
    condition     = output.scoping_enabled == false
    error_message = "scoping_enabled must be false when scope_mode is unscoped"
  }
}

run "tag_filtered_builds_the_expected_matchers" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "payments"
    accounts              = []
  }
  assert {
    condition     = output.promql_matchers == "\"@aws.tag.Application\"=\"payments\", \"@aws.account\"=~\"$${account_id}\""
    error_message = "a plain tag value must produce the documented matcher shape exactly"
  }
}

run "double_quote_in_tag_value_is_escaped_not_injected" {
  # The core security case. Unescaped, this value would close the label value
  # early and add a second matcher, "@aws.tag.Application"=~".*", that matches
  # every application. Escaped, the whole text is one inert string literal.
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "x\", \"@aws.tag.Application\"=~\".*"
    accounts              = []
  }
  assert {
    condition     = output.promql_matchers == "\"@aws.tag.Application\"=\"x\\\", \\\"@aws.tag.Application\\\"=~\\\".*\", \"@aws.account\"=~\"$${account_id}\""
    error_message = "a double quote in the tag value must be backslash-escaped and stay inside one string literal"
  }
}

run "backslash_is_escaped_before_quotes" {
  # A trailing backslash would otherwise escape the closing quote that this
  # module adds, which breaks the selector.
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "pay\\"
    accounts              = []
  }
  assert {
    condition     = output.promql_matchers == "\"@aws.tag.Application\"=\"pay\\\\\", \"@aws.account\"=~\"$${account_id}\""
    error_message = "a backslash must be doubled so it cannot escape the closing quote"
  }
}

run "apostrophe_in_a_legitimate_tag_value_needs_no_escaping" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "o'brien"
    accounts              = []
  }
  assert {
    condition     = output.promql_matchers == "\"@aws.tag.Application\"=\"o'brien\", \"@aws.account\"=~\"$${account_id}\""
    error_message = "a single quote is not special inside a double-quoted PromQL string"
  }
}

run "tag_key_with_special_characters_is_quoted" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "team:app-id"
    application_tag_value = "payments"
    accounts              = []
  }
  assert {
    condition     = output.promql_matchers == "\"@aws.tag.team:app-id\"=\"payments\", \"@aws.account\"=~\"$${account_id}\""
    error_message = "a tag key with ':' or '-' must be usable as a quoted label name"
  }
}

run "reject_tag_value_with_control_character" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "payments\nDROP"
    accounts              = []
  }
  expect_failures = [var.application_tag_value]
}

run "reject_tag_value_over_256_characters" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = join("", [for i in range(257) : "a"])
    accounts              = []
  }
  expect_failures = [var.application_tag_value]
}

run "reject_tag_key_over_128_characters" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = join("", [for i in range(129) : "a"])
    application_tag_value = "payments"
    accounts              = []
  }
  expect_failures = [var.application_tag_key]
}

run "account_values_and_all_regex" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "payments"
    accounts              = ["111122223333", "444455556666"]
  }
  assert {
    condition     = output.account_id_values == tolist(["111122223333", "444455556666"])
    error_message = "the dropdown must offer the configured accounts as plain IDs"
  }
  assert {
    condition     = output.account_id_all_value == "111122223333|444455556666"
    error_message = "All must resolve to an alternation of exactly the configured accounts"
  }
}

run "all_matches_every_account_when_none_configured" {
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "payments"
    accounts              = []
  }
  assert {
    condition     = output.account_id_all_value == ".+"
    error_message = "with no accounts configured, All must match any account"
  }
}

run "reject_account_that_is_not_a_12_digit_id" {
  # Option values are used verbatim in a regex matcher, so anything other
  # than a 12-digit ID is rejected rather than escaped.
  command = plan
  variables {
    scope_mode            = "tag_filtered"
    application_tag_key   = "Application"
    application_tag_value = "payments"
    accounts              = ["111122223333", ".*"]
  }
  expect_failures = [var.accounts]
}
