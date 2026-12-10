function tf = sessionIsStated()
%SESSIONISSTATED True when a v2 document's session is stated, never stored on it.
%
%   TF = ndi.v2.sessionIsStated() is true when the loaded v2 schema is flat
%   (ndi.v2.isFlat: did_schema_meta.json carries `"layout": "flat"`) AND its
%   root class (`base`, or `document` where the schema has no `base`)
%   declares no `session_id` field and no `session_id` edge. Then no NDI
%   writer puts a session id on a v2 document, and a session's documents are
%   found by stated membership (DID-matlab's session_membership index,
%   searched with `member_of_session`). did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley:
%   2026-11-30 [session membership is stated, not stored]; 2026-12-09
%   [session query is member_of_session]; Waltham-Data-Science/did-schema#414.
%
%   False with no layout key (did-schema `main`: nothing changes), and on a
%   flat schema that still declares the field or the edge (did2.build would
%   refuse a document without it). A did_v1 document carried whole keeps its
%   base.session_id on every schema; the index reads it.
%
%   DID-matlab's did2.schema.cache/sessionIsStated answers when the loaded
%   cache has that method (one rule, kept in DID); the logic below is the
%   fallback for a DID-matlab without it.
%
%   The answer is memoised per loaded schema: it is computed once for each
%   did2.schema.cache.shared() instance (setSchemaPath builds a new one, so
%   a change of schema path recomputes it).
%
%   See also ndi.v2.isFlat, ndi.v2.sessionIdIsEdge, ndi.v2.sessionMembers.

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
tf = compute();
if ~isempty(c)
    memoOwner = c;
    memoValue = tf;
end
end

function tf = compute()
tf = false;
c = [];
try
    c = did2.schema.cache.shared();
catch
end
if ~isempty(c) && ismethod(c, 'sessionIsStated')
    tf = logical(c.sessionIsStated());
    return;
end
if ~ndi.v2.isFlat() || isempty(c)
    return;
end
found = false;
roots = {'base', 'document'};
for k = 1:numel(roots)
    if ~c.hasClass(roots{k})
        continue;
    end
    found = true;
    d = c.getClass(roots{k});
    if declares(d, 'fields') || declares(d, 'depends_on')
        return;
    end
end
tf = found;
end

function tf = declares(classDef, listName)
% does CLASSDEF's FIELDS or DEPENDS_ON list declare `session_id`?
tf = false;
if ~isstruct(classDef) || ~isfield(classDef, listName) || isempty(classDef.(listName))
    return;
end
l = classDef.(listName);
if isstruct(l), l = num2cell(l); end
for k = 1:numel(l)
    if isstruct(l{k}) && isfield(l{k}, 'name') && strcmp(char(l{k}.name), 'session_id')
        tf = true;
        return;
    end
end
end
