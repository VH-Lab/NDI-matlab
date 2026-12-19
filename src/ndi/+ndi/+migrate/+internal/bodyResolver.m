function resolver = bodyResolver(bodies)
%BODYRESOLVER Session/element lookups over a set of v1 document bodies.
%
%   RESOLVER = ndi.migrate.internal.bodyResolver(BODIES) indexes the cell
%   array BODIES of did_v1 document body structs and returns a struct of
%   function handles that answer the session-aware questions the
%   context-dependent migrators need but a single document cannot:
%
%     resolver.subjectOfElement(elementId)
%         The subject_id an element resolves to. Reads the element's
%         depends_on `subject_id`; if the element is derived (its own
%         subject is empty) it follows `underlying_element_id` up the
%         chain until a subject is found. Errors if none can be reached.
%
%     [clock, source] = resolver.epochClockOfElement(elementId, epochId)
%         The ndi.time.clocktype string for an element's epoch, used as
%         the `epoch_clock` of an epoch_bounded_reference. Reads the
%         matching `element_epoch` document (depends_on element_id +
%         epochid; SOURCE 'element_epoch'), else any `epochclocktimes`
%         document for the epoch (favouring 'dev_local_time'; SOURCE
%         'epochclocktimes'). With NO clock record it returns '' and SOURCE
%         'none': it no longer defaults to 'dev_local_time'. Decided by Jess
%         Haley, 2026-10-26 [one-reading quick answers] Q2 and [no invented
%         values] (did-schema did_v2_go_forward_class_audit.md), built here
%         on her decision of 2026-11-26 (audit batch 2 (b)): a bath epoch
%         with no clock record is carried as v1 (carry-157; ndi.migrate.local
%         resolveDeferred), as DID-matlab's resolveDeferredBaths carries it.
%         Each caller decides what an empty clock means for it.
%
%     [clock, source] = resolver.epochClockOfElement(elementId, epochId, ...
%             'IngestedEpochTable', true)
%         The same, and with no clock record it next reads the ingested
%         epoch table (SOURCE 'ingested_epochtable'): the daq system whose
%         `epochfiles_ingested.epochprobemap` for that epoch, in the
%         element's own session, has a row with the element's name,
%         reference and type -> that system's `daqreader_id` -> the
%         `daqreader_*_epochdata_ingested` document of that reader for the
%         epoch -> `daqreader_epochdata_ingested.epochtable.epochclock`.
%         This is where v1 NDI itself reads it (+daq/reader.m). When the
%         tables found name 'dev_local_time' that is the clock; else a single
%         clock they all name; else none. Jess Haley's decision of 2026-12-18
%         [stimulator clock from the ingested epoch table] (did-schema
%         did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1452): the
%         stimulator's clock is read from a clock record, then the ingested
%         epoch table, then presentation_time.bin (ndi.migrate.local
%         resolveStimulusPresentations reads the file). The presentation
%         caller asks for it, and so do the bath callers (stimulusBathToBath
%         and resolveDeferred's carry-157 check): Jess Haley's decision of
%         2026-12-18 [bath clock from the ingested epoch table]
%         (VH-Lab/DID-matlab#701), as DID-matlab's resolveDeferredBaths
%         reads it.
%
%     systemId = resolver.acquisitionSystemOfElement(elementId, epochId)
%         The id of the ONE v1 daqsystem whose `epochfiles_ingested`
%         epochprobemap for that epoch, in the element's own session, has a
%         row with the element's name, reference and type (the same walk as
%         the ingested epoch table above, stopping at the daqsystem); '' when
%         none or several do. Once rigs are stated the daqsystem's id is its
%         device's, the owner of that system's clock on the epoch ([device
%         clocks on one epoch], Jess Haley, 2026-10-26; [a rig's clock
%         belongs to its device], 2026-11-19), so ndi.migrate.local hands it
%         to the epoch anchor fold with a presentation's clock.
%
%     resolver.subjectsForPresentation(presentationId)
%         The animal subject_id(s) a stimulus_presentation was shown to,
%         reached through the response link (stimulus_response carries both
%         stimulus_presentation_id and the responding element_id -> its
%         subject). A stimulus_presentation only names the stimulator, so
%         this is how the second pass puts the stimulus manipulation on the
%         animal. Returns a de-duplicated cell of subject_ids.
%
%         WIDENED 2026-08-17 FROM AN EXACT NAME MATCH TO THE IS-A RELATION,
%         because the exact match could not fire on production data. It read
%         `strcmp(classNameOf(b), 'stimulus_response')`, and the production
%         writer mints the SUBCLASS: `+ndi/+app/+stimulus/tuning_response.m`
%         writes `stimulus_response_scalar`. Measured on the 20211116 corpus
%         (1220 documents read): 0 named `stimulus_response`, 273 named
%         `stimulus_response_scalar`, all 273 carrying BOTH
%         `stimulus_presentation_id` and `element_id`, covering all 11
%         presentations and resolving to 1 subject each.
%
%         The IS-A is read from the DOCUMENT'S OWN `document_class.
%         superclasses`, not from a hard-coded list of names: a real
%         stimulus_response_scalar body carries
%         `{definition: '$NDIDOCUMENTPATH/base.json'},
%          {definition: '$NDIDOCUMENTPATH/stimulus/stimulus_response.json'}`,
%         which is the v1 template's own declaration
%         (ndi_common/database_documents/stimulus/stimulus_response_scalar.json).
%         A future subclass therefore needs no edit here, and a class that
%         merely SOUNDS like a response is not swept in.
%
%     resolver.subjectsViaStimulator(presentationId)
%         The animal reached through the presentation's OWN
%         `stimulus_element_id` edge: presentation -> the stimulator element ->
%         that element's v1 subject (subjectOfElement, the same element ->
%         subject resolution used everywhere else here; ids are preserved).
%         Only elements stored in the presentation's OWN session are followed.
%         The third route, after the response link and the session-scoped
%         epoch (fork 1). Decided by Jess Haley 2026-10-21 (NDI-matlab PR
%         #1021) for presentations whose epoch records no element. Returns a
%         de-duplicated cell of subject_ids.
%
%   This lives in the NDI layer because only here is the whole body set
%   (the session/element graph) available; the per-document DID converter
%   defers anything that needs it (see
%   ndi.migrate.internal.stimulusBathToBath and
%   did2.convert.migrators_e.stimulus_bath).
%
%   STATUS: scaffold. Authored without local MATLAB and exercised only in
%   NDI CI alongside ndi.migrate.local's second pass.
%
%   See also: ndi.migrate.local, ndi.migrate.internal.stimulusBathToBath.

arguments
    bodies cell
end

% The v1 readers (did2.convert.readers.sqliteV1 / dumbJsonV1) return raw
% JSON char bodies, while the idempotent re-run path passes decoded structs.
% Normalise to a cell of scalar structs so the lookups below can index by
% field regardless of which path produced the body set.
bodies = normaliseBodies(bodies);

byId = indexById(bodies);

% Pre-index the two session-graph lookups that would otherwise linear-scan
% ALL bodies on EVERY call -- O(N) per call, hence O(N^2) across a corpus,
% invisible at ~1e3 documents and pathological at ~1e5. One O(N) pass builds
% the maps; the readers below then answer in O(1)/O(matches). The ordering
% and first-match semantics of the old scans are preserved exactly: each map
% stores its bodies in body order and the readers stop at the first hit.
[responsesByPresentation, elementEpochByKey, clocktimesByEpoch, elementsByEpoch, ...
    elementsBySessionEpoch, ingested] = indexGraph(bodies);

resolver = struct();
resolver.subjectOfElement   = @(elementId) subjectOfElement(byId, elementId);
resolver.epochClockOfElement = @(elementId, epochId, varargin) ...
    epochClockOfElement(elementEpochByKey, clocktimesByEpoch, byId, ingested, ...
    elementId, epochId, varargin{:});
resolver.acquisitionSystemOfElement = @(elementId, epochId) ...
    acquisitionSystemOfElement(byId, ingested, elementId, epochId);
resolver.subjectsForPresentation = @(presentationId) ...
    subjectsForPresentation(responsesByPresentation, byId, presentationId);
resolver.subjectsViaEpoch = @(presentationId) ...
    subjectsViaEpoch(byId, elementsByEpoch, presentationId);
resolver.subjectsViaEpochScoped = @(presentationId) ...
    subjectsViaEpochScoped(byId, elementsBySessionEpoch, presentationId);
resolver.subjectsViaEpochSibling = @(presentationId) ...
    subjectsViaEpochSibling(byId, elementsByEpoch, elementsBySessionEpoch, presentationId);
resolver.subjectsViaStimulator = @(presentationId) ...
    subjectsViaStimulator(byId, presentationId);
resolver.epochElementCountUnscoped = @(presentationId) ...
    epochElementCountUnscoped(byId, elementsByEpoch, presentationId);
resolver.epochElementCountScoped = @(presentationId) ...
    epochElementCountScoped(byId, elementsBySessionEpoch, presentationId);
resolver.subjectsRecordedInSession = @(sessionId) ...
    subjectsRecordedInSession(byId, elementsBySessionEpoch, sessionId);
end

% ===================== graph index (one O(N) pass) =======================

function [responsesByPresentation, elementEpochByKey, clocktimesByEpoch, elementsByEpoch, ...
        elementsBySessionEpoch, ingested] = indexGraph(bodies)
% Build, in a single pass over BODIES and in body order:
%   responsesByPresentation : stimulus_presentation_id -> cell of the
%                             stimulus_response bodies that name it
%   elementEpochByKey       : '<element_id>|<epoch_id>' -> cell of the
%                             element_epoch bodies for that pair
%   clocktimesByEpoch       : epoch_id -> cell of the epochclocktimes bodies
%   elementsByEpoch         : epoch_id -> cell of the element_ids recorded in
%                             that epoch (the inverse of elementEpochByKey's
%                             element half), for the epoch->element->subject
%                             fallback (subjectsViaEpoch).
%   elementsBySessionEpoch  : '<session_id>|<epoch_id>' -> cell of element_ids.
%                             The SESSION-SCOPED elementsByEpoch: because a v1
%                             `epochid` is an epoch NAME that repeats across
%                             sessions, the bare-epoch map pools elements from
%                             different sessions/subjects. Scoping by the
%                             element_epoch's own base.session_id keeps a
%                             presentation's epoch attribution inside its own
%                             session (subjectsViaEpochScoped).
%   ingested                : the ingested epoch table chain
%                             ([stimulator clock from the ingested epoch
%                             table], Jess Haley, 2026-12-18), a struct of
%       .probeMapsBySessionEpoch  '<session_id>|<epoch_id>' -> cell of the
%                                 epochfiles_ingested bodies of that epoch
%       .readersByNavigator       filenavigator_id -> cell of the daqreader_ids
%                                 of the daqsystem documents naming it
%       .systemsByNavigator       filenavigator_id -> cell of the ids of the
%                                 daqsystem documents naming it
%       .tablesByReaderEpoch      '<daqreader_id>|<epoch_id>' -> cell of the
%                                 daqreader_*_epochdata_ingested bodies
% Each holds exactly the subset the old per-call scans would have visited, in
% the same order, so the readers reproduce the old first-match results.
responsesByPresentation = containers.Map('KeyType', 'char', 'ValueType', 'any');
elementEpochByKey        = containers.Map('KeyType', 'char', 'ValueType', 'any');
clocktimesByEpoch        = containers.Map('KeyType', 'char', 'ValueType', 'any');
elementsByEpoch          = containers.Map('KeyType', 'char', 'ValueType', 'any');
elementsBySessionEpoch   = containers.Map('KeyType', 'char', 'ValueType', 'any');
probeMapsBySessionEpoch  = containers.Map('KeyType', 'char', 'ValueType', 'any');
readersByNavigator       = containers.Map('KeyType', 'char', 'ValueType', 'any');
systemsByNavigator       = containers.Map('KeyType', 'char', 'ValueType', 'any');
tablesByReaderEpoch      = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(bodies)
    b = bodies{k};
    if isaStimulusResponse(b)
        pid = dependencyValue(b, 'stimulus_presentation_id');
        if ~isempty(pid)
            responsesByPresentation = appendToMap(responsesByPresentation, pid, b);
        end
    end
    cls = classNameOf(b);
    if strcmp(cls, 'element_epoch')
        eid = dependencyValue(b, 'element_id');
        ep  = epochIdOf(b);
        if ~isempty(eid) && ~isempty(ep)
            elementEpochByKey = appendToMap(elementEpochByKey, [eid '|' ep], b);
            elementsByEpoch   = appendToMap(elementsByEpoch, ep, eid);
            sid = ndi.migrate.internal.sessionOf(b);
            if ~isempty(sid)
                elementsBySessionEpoch = ...
                    appendToMap(elementsBySessionEpoch, [sid '|' ep], eid);
            end
        end
    elseif strcmp(cls, 'epochclocktimes')
        ep = epochIdOf(b);
        if ~isempty(ep)
            clocktimesByEpoch = appendToMap(clocktimesByEpoch, ep, b);
        end
    elseif strcmp(cls, 'epochfiles_ingested')
        ep  = subField(b, 'epochfiles_ingested', 'epoch_id');
        sid = ndi.migrate.internal.sessionOf(b);
        if ~isempty(ep) && ~isempty(sid)
            probeMapsBySessionEpoch = appendToMap(probeMapsBySessionEpoch, [sid '|' ep], b);
        end
    elseif isstruct(b) && isfield(b, 'daqsystem')
        nav = dependencyValue(b, 'filenavigator_id');
        rd  = dependencyValue(b, 'daqreader_id');
        if ~isempty(nav) && ~isempty(rd)
            readersByNavigator = appendToMap(readersByNavigator, nav, rd);
        end
        sysId = baseId(b);
        if ~isempty(nav) && ~isempty(sysId)
            systemsByNavigator = appendToMap(systemsByNavigator, nav, sysId);
        end
    elseif isstruct(b) && isfield(b, 'daqreader_epochdata_ingested')
        rd = dependencyValue(b, 'daqreader_id');
        ep = epochIdOf(b);
        if ~isempty(rd) && ~isempty(ep)
            tablesByReaderEpoch = appendToMap(tablesByReaderEpoch, [rd '|' ep], b);
        end
    end
end
ingested = struct('probeMapsBySessionEpoch', probeMapsBySessionEpoch, ...
    'readersByNavigator', readersByNavigator, ...
    'systemsByNavigator', systemsByNavigator, ...
    'tablesByReaderEpoch', tablesByReaderEpoch);
end

function map = appendToMap(map, key, value)
if isKey(map, key)
    lst = map(key);
else
    lst = {};
end
lst{end+1} = value; %#ok<AGROW>
map(key) = lst;
end

% ===================== normalisation ======================================

function out = normaliseBodies(raw)
out = {};
for k = 1:numel(raw)
    b = raw{k};
    if ischar(b) || (isstring(b) && isscalar(b))
        try
            b = jsondecode(char(b));
        catch
            continue;   % unparseable body: not useful for resolution
        end
    end
    if isstruct(b) && isscalar(b)
        out{end+1} = b; %#ok<AGROW>
    end
end
end

% ===================== index ==============================================

function map = indexById(bodies)
map = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(bodies)
    b = bodies{k};
    id = baseId(b);
    if ~isempty(id)
        map(id) = b;   % last writer wins; ids are unique in practice
    end
end
end

% ===================== subject resolution =================================

function subjectId = subjectOfElement(byId, elementId)
% Follow underlying_element_id up the derivation chain until a non-empty
% subject_id is found. Guard against cycles with a visited set.
visited = containers.Map('KeyType', 'char', 'ValueType', 'logical');
cur = char(elementId);
while ~isempty(cur) && ~isKey(visited, cur)
    visited(cur) = true;
    if ~isKey(byId, cur)
        break;
    end
    body = byId(cur);
    sid = dependencyValue(body, 'subject_id');
    if ~isempty(sid)
        subjectId = sid;
        return;
    end
    cur = dependencyValue(body, 'underlying_element_id');
end
error('NDI:migrate:noSubjectForElement', ...
    'Could not resolve a subject_id for element "%s".', char(elementId));
end

% ===================== stimulus animal resolution ========================

function subs = subjectsForPresentation(responsesByPresentation, byId, presentationId)
% The animal subject(s) a stimulus_presentation was shown to. A presentation only
% names the STIMULATOR, so the animal is reached through the response link:
% stimulus_response carries both stimulus_presentation_id and element_id (the
% responding element), so presentation <- stimulus_response -> element ->
% subjectOfElement -> the animal. Returns a de-duplicated cell of subject_ids
% (usually one; empty if nothing responded / no element resolves).
%
% RESPONSESBYPRESENTATION (from indexGraph) already holds exactly the
% stimulus_response bodies that name this presentation, in body order, so the
% de-dup below yields the same subject_ids in the same order as the old scan.
presentationId = char(presentationId);
subs = {};
if ~isKey(responsesByPresentation, presentationId)
    return;
end
responses = responsesByPresentation(presentationId);
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(responses)
    b = responses{k};
    elementId = dependencyValue(b, 'element_id');
    if isempty(elementId)
        continue;
    end
    try
        sid = subjectOfElement(byId, elementId);
    catch
        continue;   % element does not resolve to a subject -> skip
    end
    if ~isempty(sid) && ~isKey(seen, sid)
        seen(sid) = true;
        subs{end+1} = sid; %#ok<AGROW>
    end
end
end

function subs = subjectsViaEpoch(byId, elementsByEpoch, presentationId)
% The animal subject(s) reachable from a presentation's EPOCH rather than
% through a stimulus_response. A stimulus_presentation carries the `epochid`
% superclass, and the elements recorded in that epoch (element_epoch docs)
% resolve to their subjects -- so a presentation with NO response document
% (the non-tuning case: an opto/bath ephys experiment computes no per-stimulus
% response) can still name the animal it was shown to, because that animal is
% the one being recorded in the same epoch. Returns a de-duplicated cell of
% subject_ids (empty if the presentation has no epoch, no element is recorded
% in it, or no element resolves to a subject).
%
% USED REPORT-ONLY TODAY: the second pass calls this to MEASURE how many
% response-less presentations the epoch path would attribute (0 / 1 / many),
% and emits nothing from it. It is the resolver a fork-1 build ("attribute via
% the epoch's recorded subject") would reuse unchanged.
presentationId = char(presentationId);
subs = {};
if ~isKey(byId, presentationId)
    return;
end
epochId = epochIdOf(byId(presentationId));
if isempty(epochId) || ~isKey(elementsByEpoch, epochId)
    return;
end
elementIds = elementsByEpoch(epochId);
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(elementIds)
    try
        sid = subjectOfElement(byId, elementIds{k});
    catch
        continue;   % element does not resolve to a subject -> skip
    end
    if ~isempty(sid) && ~isKey(seen, sid)
        seen(sid) = true;
        subs{end+1} = sid; %#ok<AGROW>
    end
end
end

function subs = subjectsViaEpochScoped(byId, elementsBySessionEpoch, presentationId)
% subjectsViaEpoch, SCOPED TO THE PRESENTATION'S OWN SESSION. A v1 `epochid` is
% an epoch NAME that repeats across sessions, so the bare-epoch fallback pools
% elements from every session that reused the name and reports several subjects
% for what is one animal per session. This keys the epoch by the presentation's
% base.session_id so only the elements recorded in THAT session's epoch are
% considered. Same return contract as subjectsViaEpoch (de-duplicated cell of
% subject_ids; empty if no epoch / session / recorded element / subject).
presentationId = char(presentationId);
subs = {};
if ~isKey(byId, presentationId)
    return;
end
pres = byId(presentationId);
epochId   = epochIdOf(pres);
sessionId = ndi.migrate.internal.sessionOf(pres);
if isempty(epochId) || isempty(sessionId)
    return;
end
key = [sessionId '|' epochId];
if ~isKey(elementsBySessionEpoch, key)
    return;
end
elementIds = elementsBySessionEpoch(key);
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(elementIds)
    try
        sid = subjectOfElement(byId, elementIds{k});
    catch
        continue;   % element does not resolve to a subject -> skip
    end
    if ~isempty(sid) && ~isKey(seen, sid)
        seen(sid) = true;
        subs{end+1} = sid; %#ok<AGROW>
    end
end
end

function subs = subjectsViaEpochSibling(byId, elementsByEpoch, elementsBySessionEpoch, presentationId)
% FORK 2 (proposed, not signed): the animal subject(s) reachable from the
% presentation's bare epoch NAME in OTHER sessions, EXCLUDING the presentation's
% own session. This is the last-resort widening for the SESSION-ID-GAP case that
% subjectsViaEpochScoped (fork 1) leaves refused: the presentation's own session
% recorded no element in its epoch, but the epoch NAME carries a recording
% element in a sibling session (epochElementCountUnscoped > 0 while
% epochElementCountScoped == 0). The caller attributes ONLY when this resolves
% to exactly one subject; more than one is ambiguous across sibling sessions and
% the caller refuses. Same return contract as the other resolvers (a
% de-duplicated cell of subject_ids).
%
% CROSS-SESSION, AND THAT IS THE WHOLE RISK: fork 1 keeps attribution inside one
% session by construction and is safe; this reaches ACROSS a session boundary on
% the hypothesis that the empty own-session epoch is a linkage gap (the same
% experiment written under two session_ids), not a genuine epoch-name collision
% between unrelated animals. The exactly-one-subject guard is what makes that
% hypothesis testable rather than assumed: if the bare epoch name were reused
% across several animals, this would resolve to several subjects and refuse. Own-
% session elements are excluded explicitly so the resolver is correct even if
% called when the own session does have (non-resolving) elements, though the
% caller only invokes it when the scoped element count is 0.
presentationId = char(presentationId);
subs = {};
if ~isKey(byId, presentationId)
    return;
end
pres = byId(presentationId);
epochId   = epochIdOf(pres);
sessionId = ndi.migrate.internal.sessionOf(pres);
if isempty(epochId) || ~isKey(elementsByEpoch, epochId)
    return;
end
allElements = elementsByEpoch(epochId);
ownSet = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if ~isempty(sessionId)
    ownKey = [sessionId '|' epochId];
    if isKey(elementsBySessionEpoch, ownKey)
        ownElements = elementsBySessionEpoch(ownKey);
        for k = 1:numel(ownElements)
            ownSet(char(ownElements{k})) = true;
        end
    end
end
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(allElements)
    eid = char(allElements{k});
    if isKey(ownSet, eid)
        continue;   % this element is recorded in the presentation's OWN session
    end
    try
        sid = subjectOfElement(byId, eid);
    catch
        continue;   % element does not resolve to a subject -> skip
    end
    if ~isempty(sid) && ~isKey(seen, sid)
        seen(sid) = true;
        subs{end+1} = sid; %#ok<AGROW>
    end
end
end

function subs = subjectsViaStimulator(byId, presentationId)
% THE STIMULATOR ROUTE (Jess Haley, 2026-10-21, NDI-matlab PR #1021). The third
% route to the animal, which the fold uses only when no stimulus_response names
% the presentation AND its own session-epoch records no element (fork 1 found
% nothing to follow). A v1 stimulus_presentation names its stimulator through
% `stimulus_element_id`, and a v1 stimulator probe/element carries the animal it
% stimulates as its own `subject_id` -- so presentation -> stimulator element ->
% subjectOfElement reaches the animal without any epoch or response document.
%
% Measured on the Dab corpus (27,561 documents read, 1242 presentations): the
% 68 presentations fork 1 cannot attribute are recorded epochs in which spike
% sorting assigned no unit (Dab writes element_epoch only for sorted units).
% The stimulator route resolves all 68 to a real subject document, and on the
% 1174 presentations fork 1 DOES attribute it names the same subject in
% 1174/1174. Every one of Dab's 13 presentation sessions has elements naming
% exactly one subject.
%
% SESSION-SCOPED, LIKE FORK 1: a stimulator element stored in a different
% session from the presentation is not followed. Cross-session attribution is
% fork 2's risk, and fork 2 stays disarmed (it gives the wrong animal for all
% 68 on Dab).
%
% Every `stimulus_element_id` entry is followed, so a presentation whose
% stimulator edges reach two different subjects returns both and the caller
% refuses as ambiguous. Same return contract as the other resolvers (a
% de-duplicated cell of subject_ids; empty if the presentation has no session,
% no stimulator edge, the element is absent or in another session, or it
% resolves to no subject).
presentationId = char(presentationId);
subs = {};
if ~isKey(byId, presentationId)
    return;
end
pres = byId(presentationId);
sessionId = ndi.migrate.internal.sessionOf(pres);
if isempty(sessionId)
    return;
end
stimulatorIds = dependencyValues(pres, 'stimulus_element_id');
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(stimulatorIds)
    eid = stimulatorIds{k};
    if ~isKey(byId, eid)
        continue;   % the stimulator element is not in the body set
    end
    if ~strcmp(ndi.migrate.internal.sessionOf(byId(eid)), sessionId)
        continue;   % stored in another session: never followed (fork 2's risk)
    end
    try
        sid = subjectOfElement(byId, eid);
    catch
        continue;   % element does not resolve to a subject -> skip
    end
    if ~isempty(sid) && ~isKey(seen, sid)
        seen(sid) = true;
        subs{end+1} = sid; %#ok<AGROW>
    end
end
end

function subs = subjectsRecordedInSession(byId, elementsBySessionEpoch, sessionId)
% The animals recorded in SESSIONID: every element any of its epochs records
% (element_epoch, session-scoped), resolved to its subject. This is the
% membership of the session's COHORT (stimulus plan, decision 2 of
% 2026-10-21: "a standing group (the animals recorded together in that
% session)"). Same return contract as the other resolvers: a de-duplicated
% cell of subject ids, in body order; empty when nothing resolves.
sessionId = char(sessionId);
subs = {};
if isempty(sessionId)
    return;
end
prefix = [sessionId '|'];
keys = elementsBySessionEpoch.keys();
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(keys)
    if ~startsWith(keys{k}, prefix)
        continue;
    end
    elementIds = elementsBySessionEpoch(keys{k});
    for e = 1:numel(elementIds)
        try
            sid = subjectOfElement(byId, elementIds{e});
        catch
            continue;
        end
        if ~isempty(sid) && ~isKey(seen, sid)
            seen(sid) = true;
            subs{end+1} = sid; %#ok<AGROW>
        end
    end
end
end

function n = epochElementCountScoped(byId, elementsBySessionEpoch, presentationId)
% How many elements are recorded in the presentation's own session-epoch,
% regardless of whether they resolve to a subject. Lets a caller distinguish
% "the epoch has NO recorded element" (n == 0) from "it has element(s) but none
% resolve to a subject" (n > 0 while subjectsViaEpochScoped is empty) when
% characterising a presentation the epoch fallback could not attribute.
n = 0;
presentationId = char(presentationId);
if ~isKey(byId, presentationId)
    return;
end
pres = byId(presentationId);
epochId   = epochIdOf(pres);
sessionId = ndi.migrate.internal.sessionOf(pres);
if isempty(epochId) || isempty(sessionId)
    return;
end
key = [sessionId '|' epochId];
if isKey(elementsBySessionEpoch, key)
    n = numel(elementsBySessionEpoch(key));
end
end

function n = epochElementCountUnscoped(byId, elementsByEpoch, presentationId)
% How many elements are recorded under the presentation's BARE epoch NAME
% across ALL sessions. Paired with epochElementCountScoped, it characterises a
% presentation whose OWN session-epoch has no recorded element (scoped == 0):
% unscoped > 0 means the epoch NAME carries recording elements in another
% session; unscoped == 0 means the epoch name carries none anywhere.
%
% unscoped > 0 IS NOT EVIDENCE OF A SESSION-ID GAP. A v1 epoch name (t000NN)
% repeats across animals. On Dab all 68 presentations with scoped == 0 have
% unscoped > 0, and searching across sessions finds 2-12 different subjects for
% every one of them and the true animal for none (research 2026-10-21). They
% are recorded epochs with no sorted unit, not linkage gaps.
n = 0;
presentationId = char(presentationId);
if ~isKey(byId, presentationId)
    return;
end
epochId = epochIdOf(byId(presentationId));
if isempty(epochId)
    return;
end
if isKey(elementsByEpoch, epochId)
    n = numel(elementsByEpoch(epochId));
end
end

% ===================== epoch clock resolution ============================

function [clock, source] = epochClockOfElement(elementEpochByKey, clocktimesByEpoch, ...
        byId, ingested, elementId, epochId, options)
arguments
    elementEpochByKey
    clocktimesByEpoch
    byId
    ingested
    elementId
    epochId
    options.IngestedEpochTable (1,1) logical = false
end
elementId = char(elementId);
epochId   = char(epochId);

% 1) element_epoch document for this element + epoch -- the first one (in body
%    order) carrying a non-empty epoch_clock, exactly as the old scan chose.
key = [elementId '|' epochId];
if isKey(elementEpochByKey, key)
    matches = elementEpochByKey(key);
    for k = 1:numel(matches)
        c = subField(matches{k}, 'element_epoch', 'epoch_clock');
        if ~isempty(c)
            clock = c;
            source = 'element_epoch';
            return;
        end
    end
end

% 2) any epochclocktimes for this epoch; prefer the device-local clock.
fallback = '';
if isKey(clocktimesByEpoch, epochId)
    matches = clocktimesByEpoch(epochId);
    for k = 1:numel(matches)
        c = subField(matches{k}, 'epochclocktimes', 'clocktype');
        if strcmp(c, 'dev_local_time')
            clock = c;
            source = 'epochclocktimes';
            return;
        elseif isempty(fallback) && ~isempty(c)
            fallback = c;
        end
    end
end
if ~isempty(fallback)
    clock = fallback;
    source = 'epochclocktimes';
    return;
end

% 3) the ingested epoch table of the daq system whose probe map names the
%    element, when the caller asks for it. [stimulator clock from the
%    ingested epoch table] (Jess Haley, 2026-12-18; VH-Lab/NDI-matlab#1452).
if options.IngestedEpochTable
    c = ingestedEpochClock(byId, ingested, elementId, epochId);
    if ~isempty(c)
        clock = c;
        source = 'ingested_epochtable';
        return;
    end
end

% 4) no clock record. [one-reading quick answers] Q2 / [no invented values]
%    (Jess Haley, 2026-10-26; built 2026-11-26, audit batch 2 (b)): no
%    'dev_local_time' is assumed; the caller carries or decides.
clock = '';
source = 'none';
end

function clock = ingestedEpochClock(byId, ingested, elementId, epochId)
%INGESTEDEPOCHCLOCK The clock the ingested epoch table gives the element's
%   epoch, '' when none does. element -> its session -> the epochfiles_ingested
%   of that epoch in that session whose epochprobemap has a row with the
%   element's name, reference and type (how a v1 probe finds its epochs) ->
%   the daqsystem documents naming that filenavigator -> their daqreader ->
%   that reader's daqreader_*_epochdata_ingested for the epoch ->
%   epochtable.epochclock. Of the clocks found: 'dev_local_time' if named
%   (as the epochclocktimes reader prefers it), else the one clock if all
%   name only one, else '' (several other clocks give no one clock).
clock = '';
if isempty(elementId) || isempty(epochId) || ~isKey(byId, elementId)
    return;
end
el = byId(elementId);
if ~isstruct(el) || ~isfield(el, 'element') || ~isstruct(el.element)
    return;
end
name = scalarText(fieldOr(el.element, 'name'));
ref  = scalarText(fieldOr(el.element, 'reference'));
typ  = scalarText(fieldOr(el.element, 'type'));
sid  = char(ndi.migrate.internal.sessionOf(el));
if isempty(name) || isempty(sid)
    return;
end
key = [sid '|' epochId];
if ~isKey(ingested.probeMapsBySessionEpoch, key)
    return;
end
found = {};
maps = ingested.probeMapsBySessionEpoch(key);
for k = 1:numel(maps)
    m = maps{k};
    if ~probeMapNames(m.epochfiles_ingested, name, ref, typ)
        continue;
    end
    nav = dependencyValue(m, 'filenavigator_id');
    if isempty(nav) || ~isKey(ingested.readersByNavigator, nav)
        continue;
    end
    readers = ingested.readersByNavigator(nav);
    for r = 1:numel(readers)
        tkey = [readers{r} '|' epochId];
        if ~isKey(ingested.tablesByReaderEpoch, tkey)
            continue;
        end
        tables = ingested.tablesByReaderEpoch(tkey);
        for t = 1:numel(tables)
            found = [found, epochTableClocks(tables{t})]; %#ok<AGROW>
        end
    end
end
found = unique(found(~cellfun(@isempty, found)));
if any(strcmp(found, 'dev_local_time'))
    clock = 'dev_local_time';
elseif isscalar(found)
    clock = found{1};
end
end

function systemId = acquisitionSystemOfElement(byId, ingested, elementId, epochId)
%ACQUISITIONSYSTEMOFELEMENT The id of the one v1 daqsystem whose ingested
%   epoch probe map names the element for that epoch, '' when none or several
%   do. element -> its session -> the epochfiles_ingested of that epoch in that
%   session whose epochprobemap has a row with the element's name, reference
%   and type -> the daqsystem documents naming that filenavigator.
systemId = '';
elementId = char(elementId);
epochId = char(epochId);
if isempty(elementId) || isempty(epochId) || ~isKey(byId, elementId)
    return;
end
el = byId(elementId);
if ~isstruct(el) || ~isfield(el, 'element') || ~isstruct(el.element)
    return;
end
name = scalarText(fieldOr(el.element, 'name'));
ref  = scalarText(fieldOr(el.element, 'reference'));
typ  = scalarText(fieldOr(el.element, 'type'));
sid  = char(ndi.migrate.internal.sessionOf(el));
if isempty(name) || isempty(sid)
    return;
end
key = [sid '|' epochId];
if ~isKey(ingested.probeMapsBySessionEpoch, key)
    return;
end
found = {};
maps = ingested.probeMapsBySessionEpoch(key);
for k = 1:numel(maps)
    m = maps{k};
    if ~probeMapNames(m.epochfiles_ingested, name, ref, typ)
        continue;
    end
    nav = dependencyValue(m, 'filenavigator_id');
    if isempty(nav) || ~isKey(ingested.systemsByNavigator, nav)
        continue;
    end
    found = [found, ingested.systemsByNavigator(nav)]; %#ok<AGROW>
end
found = unique(found(~cellfun(@isempty, found)));
if isscalar(found)
    systemId = found{1};
end
end

function tf = probeMapNames(block, name, ref, typ)
% True when an epochprobemap (v1 text: a tab-separated table whose header
% names the columns, as ndi.epoch.epochprobemap_daqsystem writes it; or a
% struct array with name / reference / type fields) has a row for the probe.
tf = false;
if ~isfield(block, 'epochprobemap')
    return;
end
pm = block.epochprobemap;
if isstruct(pm)
    for k = 1:numel(pm)
        if strcmp(scalarText(fieldOr(pm(k), 'name')), name) ...
                && strcmp(scalarText(fieldOr(pm(k), 'reference')), ref) ...
                && strcmp(scalarText(fieldOr(pm(k), 'type')), typ)
            tf = true;
            return;
        end
    end
    return;
end
if ~(ischar(pm) || (isstring(pm) && isscalar(pm)))
    return;
end
lines = regexp(char(pm), '\r?\n', 'split');
lines = lines(~cellfun(@(x) isempty(strtrim(x)), lines));
if numel(lines) < 2
    return;
end
header = strtrim(strsplit(lines{1}, sprintf('\t')));
iName = find(strcmp(header, 'name'), 1);
iRef  = find(strcmp(header, 'reference'), 1);
iType = find(strcmp(header, 'type'), 1);
if isempty(iName) || isempty(iRef) || isempty(iType)
    return;
end
for k = 2:numel(lines)
    cols = strtrim(strsplit(lines{k}, sprintf('\t')));
    if numel(cols) < max([iName iRef iType])
        continue;
    end
    if strcmp(cols{iName}, name) && strcmp(cols{iRef}, ref) && strcmp(cols{iType}, typ)
        tf = true;
        return;
    end
end
end

function clocks = epochTableClocks(body)
% The clock names in a daqreader_*_epochdata_ingested body's epochtable, as a
% row cell of char (jsondecode gives a cell for a JSON string array).
clocks = {};
blk = body.daqreader_epochdata_ingested;
if ~isstruct(blk) || ~isfield(blk, 'epochtable') || ~isstruct(blk.epochtable) ...
        || ~isfield(blk.epochtable, 'epochclock')
    return;
end
raw = blk.epochtable.epochclock;
if ischar(raw)
    clocks = {raw};
elseif isstring(raw)
    clocks = cellstr(raw(:)');
elseif iscell(raw)
    for k = 1:numel(raw)
        if ischar(raw{k}) || (isstring(raw{k}) && isscalar(raw{k}))
            clocks{end+1} = char(raw{k}); %#ok<AGROW>
        end
    end
end
end

function v = fieldOr(s, name)
v = [];
if isstruct(s) && isscalar(s) && isfield(s, name)
    v = s.(name);
end
end

function t = scalarText(v)
% A probe-map cell or element field as text: char/string as is, a number as
% num2str (an element's reference is a number; the probe map's is text).
t = '';
if ischar(v) || (isstring(v) && isscalar(v))
    t = strtrim(char(v));
elseif isnumeric(v) && isscalar(v)
    t = num2str(v);
end
end

% ===================== body field helpers ================================

function id = baseId(body)
id = '';
if isstruct(body) && ~isempty(ndi.document.idOf(body))
    id = char(ndi.document.idOf(body));
end
end

function tf = isaStimulusResponse(body)
%ISASTIMULUSRESPONSE True for `stimulus_response` and for any document whose
%   OWN document_class declares it as a superclass.
%
%   Both spellings of a superclass entry are read, because both occur in the
%   body sets this resolver is handed:
%     v1     {definition: '$NDIDOCUMENTPATH/stimulus/stimulus_response.json'}
%     V_eta  {class_name: 'stimulus_response'}
%   The v1 form is matched on the FILE STEM rather than the whole path, so a
%   `$NDIDOCUMENTPATH` that expands differently, or a template that moves
%   folder, still matches. Only ONE hop is walked -- v1 templates declare the
%   full ancestor list on every class (stimulus_response_scalar names base AND
%   stimulus_response), so there is no chain to climb and climbing one would
%   need the template set, which a body set does not carry.
tf = false;
if strcmp(classNameOf(body), 'stimulus_response')
    tf = true;
    return;
end
if ~isstruct(body) || ~isfield(body, 'document_class') ...
        || ~isstruct(body.document_class) ...
        || ~isfield(body.document_class, 'superclasses')
    return;
end
supers = body.document_class.superclasses;
if isstruct(supers)
    items = num2cell(supers(:)');
elseif iscell(supers)
    items = supers(:)';
else
    return;
end
for k = 1:numel(items)
    s = items{k};
    if ~isstruct(s) || ~isscalar(s)
        continue;
    end
    if isfield(s, 'class_name') && strcmp(char(s.class_name), 'stimulus_response')
        tf = true;
        return;
    end
    if isfield(s, 'definition')
        [~, stem] = fileparts(char(s.definition));
        if strcmp(stem, 'stimulus_response')
            tf = true;
            return;
        end
    end
end
end

function name = classNameOf(body)
name = '';
if isstruct(body) && isfield(body, 'document_class') ...
        && isstruct(body.document_class) ...
        && isfield(body.document_class, 'class_name')
    name = char(body.document_class.class_name);
end
end

function e = epochIdOf(body)
e = '';
if isstruct(body) && isfield(body, 'epochid') && isstruct(body.epochid) ...
        && isfield(body.epochid, 'epochid')
    e = char(body.epochid.epochid);
end
end

function v = subField(body, block, name)
v = '';
if isstruct(body) && isfield(body, block) && isstruct(body.(block)) ...
        && isfield(body.(block), name)
    raw = body.(block).(name);
    if ischar(raw) || (isstring(raw) && isscalar(raw))
        v = char(raw);
    end
end
end

function vals = dependencyValues(body, name)
% Every non-empty value of the depends_on entries named NAME, in order, as a
% cell of char. dependencyValue returns only the first.
vals = {};
if ~isstruct(body) || ~isfield(body, 'depends_on')
    return;
end
deps = body.depends_on;
for k = 1:numel(deps)
    if iscell(deps)
        d = deps{k};
    else
        d = deps(k);
    end
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(d.name, name)
        continue;
    end
    v = '';
    if isfield(d, 'value') && ~isempty(d.value)
        v = char(d.value);
    elseif isfield(d, 'document_id') && ~isempty(d.document_id)
        v = char(d.document_id);
    end
    if ~isempty(v)
        vals{end+1} = v; %#ok<AGROW>
    end
end
end

function v = dependencyValue(body, name)
v = '';
if ~isstruct(body) || ~isfield(body, 'depends_on')
    return;
end
deps = body.depends_on;
for k = 1:numel(deps)
    d = deps(k);
    if isfield(d, 'name') && strcmp(d.name, name)
        if isfield(d, 'value') && ~isempty(d.value)
            v = char(d.value);
        elseif isfield(d, 'document_id') && ~isempty(d.document_id)
            v = char(d.document_id);
        end
        return;
    end
end
end
