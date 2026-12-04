function docs = probeLocationV2(S, probeId, ontologyName, name)
%PROBELOCATIONV2 The v2 record of a probe's location, for a v2 database.
%
%   DOCS = ndi.fun.doc.probe.probeLocationV2(S, PROBEID, ONTOLOGYNAME, NAME)
%   returns {observation, time reference} as ndi.document objects for the
%   session S (whose database is v2, ndi.session/writesV2): the shape
%   DID-matlab's +migrators_j/probe_location.m gives a v1 `probe_location`
%   document (confirmed by the team, did-schema
%   did_v2_go_forward_class_audit.md [confirm sheet 2026-08-17]):
%
%     an `observation` with value kind `term` about the probe (`entity_id`
%       PROBEID), variable NCIT:C13717 "Anatomic Site", value the location
%       term (node ONTOLOGYNAME, name NAME, as the term registry writes it,
%       ndi.setup.V2.registeredTerm), pointing at
%     a `relative_time_reference` "during the session" (referent the session,
%       relation intervalDuring), as the migrator's session anchor.
%
%   THE TIME MODEL (did-schema #306; did2.convert.timeModel): on a schema that
%   declares it, the time is the session's one shared time instead
%   (did2.convert.sessionTime: framed by the session, origin_relation
%   RO:0002092 "happens during", no reading), as DID-matlab's migration
%   writes v1's "during the session" ([no epoch is during the session],
%   [origin relations are RO and BFO terms]). Its id is derived from the
%   session ([shared times have content-derived ids]), so it is returned only
%   when the session's database does not hold it yet: DOCS is then
%   {observation}.
%
%   did2.build refuses a location term the term registry does not hold
%   (tenet T19).
%
%   Jess Haley's decisions of 2026-11-03 [writers are given the session] and
%   [v2 line reads and writes both] (did-schema
%   did_v2_go_forward_class_audit.md): a tool learns the version from the
%   session's database.
%
%   See also ndi.fun.doc.probe.probeLocations4probes, ndi.session/writesV2.

arguments
    S (1,1) ndi.session
    probeId {mustBeTextScalar, mustBeNonzeroLengthText}
    ontologyName {mustBeTextScalar, mustBeNonzeroLengthText}
    name {mustBeTextScalar} = ''
end

sid = S.id();
if did2.convert.timeModel()
    anchor = did2.convert.sessionTime(sid);
    held = ~isempty(S.database_search(ndi.query('base.id', 'exact_string', did2.document.idOf(anchor), '')));
else
    anchor = did2.build.relativeTimeReference(sid, 'Relation', 'intervalDuring', ...
        'SessionId', sid);
    held = false;
end
obs = did2.build.statement('observation', char(probeId), ...
    ndi.setup.V2.registeredTerm('NCIT:C13717', 'Anatomic Site'), ...
    ndi.setup.V2.registeredTerm(char(ontologyName), char(name)), ...
    'TimeReferenceIds', {anchor.base.id}, 'SessionId', sid, 'ValueKind', 'term');
out = {obs, anchor};
if held
    out = {obs};
end
docs = cellfun(@(x) ndi.document(x), out, 'UniformOutput', false);
end
