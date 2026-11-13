#!/usr/bin/env python3
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: MIT-0

"""
Minimal *.tfvars -> JSON renderer, so dashboard_request.rego has something to
run against. This is deliberately NOT a general HCL parser — it only
understands the handful of top-level assignment shapes
scripts/new_request.py itself ever writes (quoted strings, numbers,
booleans, and single-line string/number lists). A real CI integration
would likely reach for a proper HCL-to-JSON library instead; this exists
so the example in this directory is runnable with nothing beyond the
Python standard library.

Usage:
    python3 render_request.py ../requests/teams/team1/payments.tfvars.example
    opa eval -i <(python3 render_request.py path/to/request.tfvars) \
        -d dashboard_request.rego "data.dashboard_request.deny"
"""
import json
import re
import sys

ASSIGN = re.compile(r'^\s*([a-zA-Z_][a-zA-Z0-9_]*)\s*=\s*(.+?)\s*$')


def parse_value(raw):
    raw = raw.strip()
    if raw.startswith('"') and raw.endswith('"'):
        return raw[1:-1]
    if raw in ("true", "false"):
        return raw == "true"
    if re.match(r'^-?\d+$', raw):
        return int(raw)
    if raw.startswith("[") and raw.endswith("]"):
        inner = raw[1:-1].strip()
        if not inner:
            return []
        items = [v.strip() for v in inner.split(",") if v.strip()]
        return [parse_value(v) for v in items]
    return raw


def main():
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <request.tfvars>", file=sys.stderr)
        sys.exit(1)

    result = {}
    with open(sys.argv[1]) as f:
        for line in f:
            line = line.split("#", 1)[0]
            m = ASSIGN.match(line)
            if not m:
                continue
            key, raw_value = m.groups()
            result[key] = parse_value(raw_value)

    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
