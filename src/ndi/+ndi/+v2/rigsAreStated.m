function tf = rigsAreStated()
%RIGSARESTATED True when the loaded schema retires the DAQ and clock configuration classes.
%
%   TF = ndi.v2.rigsAreStated() is true when the did-schema in use retires
%   `acquisition_configuration` (its class_disposition_meta.json lists it;
%   did2.schema.retiredIndex). DID-matlab asks the same of the schema
%   (did2.convert.rigsAreStated).
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10
%   [DAQ setup is statements about the rig] and [clock alignment setup is
%   statements about the rigs]: `acquisition_configuration`,
%   `acquisition_reader`, `epoch_file_pattern`, `epoch_parameter_reader`,
%   `clock_alignment_configuration` and `clock_alignment_policy` retire in one
%   did-schema change. A rig is then its `device` entity with "epoch file
%   format" assertions (ndi.daq.statedRigs builds it in code), its ingestion
%   manifests name the device by `acquisition_system_id`, and the rigs'
%   clocks are related by "temporally aligned with" (EMPTY:0000440)
%   relations (ndi.time.deviceAlignmentRules). NDI reads both shapes; it
%   writes the configuration classes only while the schema does not retire
%   them (CLAUDE.md section 3: readers first, then writers, then the schema).
%
%   See also ndi.v2.sessionIsStated, ndi.daq.statedRigs.

persistent memoOwner memoValue
c = [];
try
    c = did2.schema.cache.shared();
catch
end
if ~isempty(c) && ~isempty(memoOwner) && isvalid(memoOwner) && memoOwner == c
    tf = memoValue;
    return;
end
tf = false;
try
    ix = did2.schema.retiredIndex();
    tf = ix.present && isKey(ix.byName, 'acquisition_configuration');
catch
end
if ~isempty(c)
    memoOwner = c;
    memoValue = tf;
end
end
