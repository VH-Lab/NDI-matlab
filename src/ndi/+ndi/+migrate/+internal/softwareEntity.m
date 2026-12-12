function [docs, swId, key] = softwareEntity(name, version, url, sessionId, datestamp)
%SOFTWAREENTITY A program NAME at VERSION as a `software` entity plus its
%   version assertion: DID-matlab's private jSoftware, built with did2.build.
%
%   [DOCS, SWID, KEY] = ndi.migrate.internal.softwareEntity(NAME, VERSION, ...
%       URL, SESSIONID, DATESTAMP)
%     DOCS{1}  an `entity`, type `software`: name, local_identifier
%              NAME@VERSION (NAME without a version), global_identifier {URL}
%     DOCS{2}  when VERSION is given: a text `assertion` about it, variable
%              IAO:0000129 'version number'
%   SWID is the entity's id; KEY its local_identifier. DOCS is {}, SWID and
%   KEY '' when NAME or SESSIONID is empty (no identity, or no session).
%   Duplicates are merged later by ndi.migrate.internal.softwareDedup.

docs = {};
swId = '';
key = '';
name = char(name); version = char(version); url = char(url);
sessionId = char(sessionId);
if isempty(name) || isempty(sessionId)
    return;
end
% The T19 TermRegistry check is left as the caller set it (armed by default):
% every term built here is registered (VH-Lab/NDI-matlab#1399).
% `entity_type` on a flat schema (ndi.v2.flatFieldName)
ent = struct(ndi.v2.flatFieldName('entity', 'type'), did2.build.term('', 'software'), 'name', name, ...
    'local_identifier', name);
if ~isempty(version)
    ent.local_identifier = [name '@' version];
end
if ~isempty(url)
    ent.(ndi.v2.fieldName('global_identifier')) = {url};   % global_identifiers on a flat schema
end
opts = {'SessionId', sessionId, 'CreationTimestamp', char(datestamp), 'Validate', false};
e = did2.build.document('entity', ent, opts{:});
swId = ndi.document.idOf(e);
key = ent.local_identifier;
docs = {e};
if ~isempty(version)
    docs{end+1} = did2.build.statement('assertion', swId, ...
        did2.build.term('IAO:0000129', 'version number'), ...
        did2.build.valueCell('text', {version}, 'Canonical', 'text'), ...
        'ValueKind', 'text', opts{:});
end
% where membership is stated, did2.build stores no session: kept for this run
ndi.migrate.internal.bodySessions('record', docs, sessionId);
end
