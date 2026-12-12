#!/usr/bin/env bash
# Fail unless <dir> is an assembled NESTED did-schema set.
#
#   bash .github/scripts/check_nested_schema_set.sh <assembled schema dir>
#
# The tests behind ndi.unittest.flat.useNestedSchema and
# ndi.unittest.flat.useConfigurationSchema need a set whose did_schema_meta.json
# does not say "layout": "flat" and which keeps the configuration classes
# (acquisition_configuration, acquisition_reader, epoch_file_pattern,
# epoch_parameter_reader, clock_alignment_policy). When did-schema main
# became flat (did-schema #539), the workflows kept assembling main as the
# "nested" set and 27 tests errored in test-import-v2 run 49033093837
# ('useNestedSchema:notNested', 'useConfigurationSchema:noConfigurationSchema').
# This check stops that at the assemble step, naming the cause.
set -euo pipefail
d="${1:?usage: check_nested_schema_set.sh <assembled schema dir>}"
meta="$d/did_schema_meta.json"
[ -f "$meta" ] || { echo "::error::nested schema set $d has no did_schema_meta.json"; exit 1; }
if grep -Eq '"layout"[[:space:]]*:[[:space:]]*"flat"' "$meta"; then
  echo "::error::the nested schema set $d is FLAT (did_schema_meta.json says \"layout\": \"flat\"); pin the nested checkout to a nested did-schema commit"
  exit 1
fi
missing=""
for c in acquisition_configuration acquisition_reader epoch_file_pattern epoch_parameter_reader clock_alignment_policy; do
  [ -f "$d/$c.json" ] || missing="$missing $c"
done
if [ -n "$missing" ]; then
  echo "::error::the nested schema set $d lacks the configuration class(es):$missing"
  exit 1
fi
echo "nested schema set OK: $d is not flat and keeps the 5 configuration classes checked"
