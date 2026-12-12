#!/usr/bin/env bash
# Fail unless <dir> is an assembled did-schema set that keeps the
# configuration classes.
#
#   bash .github/scripts/check_configuration_schema_set.sh <assembled schema dir>
#
# The tests behind ndi.unittest.flat.useConfigurationSchema (DID-matlab's
# did2.unittest.helpers.useConfigurationSchema too) need a set that keeps the
# configuration classes (acquisition_configuration, acquisition_reader,
# epoch_file_pattern, epoch_parameter_reader, clock_alignment_configuration,
# clock_alignment_policy) as persist classes. did-schema main retires them
# ([DAQ setup is statements about the rig], [clock alignment setup is
# statements about the rigs]), so the workflows read did-schema at 8f79be1d.
# The set has no `layout` key ([no nested v2; layout switch is temporary]:
# every v2 set is read flat). Until the nested-v2 code was removed
# (did-schema #414) this was .github/scripts/check_nested_schema_set.sh, which also
# refused a set saying "layout": "flat".
set -euo pipefail
d="${1:?usage: check_configuration_schema_set.sh <assembled schema dir>}"
[ -d "$d" ] || { echo "::error::configuration schema set $d is not a folder"; exit 1; }
missing=""
n=0
for c in acquisition_configuration acquisition_reader epoch_file_pattern epoch_parameter_reader clock_alignment_configuration clock_alignment_policy; do
  n=$((n+1))
  [ -f "$d/$c.json" ] || missing="$missing $c"
done
if [ -n "$missing" ]; then
  echo "::error::the configuration schema set $d lacks the configuration class(es):$missing"
  exit 1
fi
meta="$d/class_disposition_meta.json"
if [ -f "$meta" ] && grep -Eq '"class_name"[[:space:]]*:[[:space:]]*"acquisition_configuration"' "$meta" \
    && python3 - "$meta" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
rows = m.get("retired") or []
sys.exit(0 if any(r.get("class_name") == "acquisition_configuration" for r in rows if isinstance(r, dict)) else 1)
PY
then
  echo "::error::the configuration schema set $d retires acquisition_configuration"
  exit 1
fi
echo "configuration schema set OK: $d keeps the $n configuration classes checked"
