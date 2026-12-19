function [tf, source] = bathHasNoClockRecord(v1Body, resolver)
%BATHHASNOCLOCKRECORD Whether a deferred stimulus_bath is carried for no clock.
%
%   [TF, SOURCE] = ndi.migrate.internal.bathHasNoClockRecord(V1BODY, RESOLVER)
%   is true for a stimulus_bath with an epoch string whose stimulator has no
%   clock for that epoch ([one-reading quick answers] Q2, Jess Haley,
%   2026-10-26): ndi.migrate.local's resolveDeferred carries such a bath as v1
%   (carry-157). A bath with no epoch string is not this case
%   (stimulusBathToBath mints it no anchor), nor one naming no stimulator (its
%   assembly refuses it, and it stays quarantined); SOURCE is then ''.
%
%   The clock is read in the order stimulus presentations read it: a clock
%   record, then the ingested epoch table of the daq system whose probe map
%   names the stimulator (Decided by Jess Haley, 2026-12-18 [bath clock from
%   the ingested epoch table], did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#701), as DID-matlab's resolveDeferredBaths reads it.
%   SOURCE is RESOLVER.epochClockOfElement's (ndi.migrate.internal.bodyResolver).
%   Moved out of ndi.migrate.local so it is unit-tested with a resolver alone.
    tf = false;
    source = '';
    epochId = '';
    if isfield(v1Body, 'epochid') && isstruct(v1Body.epochid) ...
            && isfield(v1Body.epochid, 'epochid')
        epochId = char(v1Body.epochid.epochid);
    end
    if isempty(epochId)
        return;
    end
    stimulatorId = char(ndi.migrate.internal.etaShape.edge(v1Body, 'stimulus_element_id'));
    if isempty(stimulatorId)
        return;
    end
    [~, source] = resolver.epochClockOfElement(stimulatorId, epochId, ...
        'IngestedEpochTable', true);
    tf = strcmp(source, 'none');
end
