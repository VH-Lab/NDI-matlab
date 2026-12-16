function body = withSessionId(body, sessionId)
%WITHSESSIONID Record a minted body's session; store it only on a did_v1 body.
%
%   BODY = ndi.migrate.internal.withSessionId(BODY, SESSIONID) is the one place
%   the second pass decides how a document it MINTS records its session.
%   Membership is stated (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-11-30 [session membership is stated, not stored]): the
%   loaded schema's root declares no session_id field or edge
%   (ndi.v2.sessionIsStated). SESSIONID is recorded for this migration run's
%   second pass (ndi.migrate.internal.bodySessions, read by sessionOf), and:
%     - a v2 body stores it nowhere: a base.session_id and a `session_id`
%       edge already on BODY are removed, and none is written. The
%       database's session index derives the session from what BODY states.
%     - a did_v1-stamped BODY (did2.schema.isV2Stamp false, a document
%       carried as v1) gets the base.session_id FIELD: a v1 document keeps
%       base.session_id on every schema (an existing one is overwritten in
%       place, so softwareDedup's dataset-level move does happen for a v1
%       body).
%
%   A run where no v2 schema can be loaded (no root class, `document` or
%   `base`), or whose schema root still declares session_id, is the error
%   ndi:migrate:withSessionId:sessionNotStated. The shapes that stored the
%   session on a v2 body (the base.session_id field of a nested v2 schema;
%   the `session_id` edge of the configuration set) are removed: did-schema
%   [configuration shape removed] and [no nested v2 governs stored
%   documents] (Jess Haley, 2026-12-15); did-schema#556.
%
%   Reading a session id goes through ndi.v2.sessionIdOf, which reads either.
%
%   See also ndi.v2.sessionIsStated, ndi.v2.sessionIdOf, ndi.document/set_session_id.

arguments
    body (1,1) struct
    sessionId
end

if isempty(sessionId)
    sessionId = '';
end
sessionId = char(sessionId);

if ~schemaLoaded() || ~ndi.v2.sessionIsStated()
    error('ndi:migrate:withSessionId:sessionNotStated', ...
        ['No v2 schema whose root states session membership is loaded (DID_SCHEMA_PATH ''%s''): ' ...
        'either no schema with a `document` or `base` root class can be loaded, or its root ' ...
        'declares session_id. A v2 document''s session is stated, never stored ' ...
        '(did-schema [session membership is stated, not stored]).'], getenv('DID_SCHEMA_PATH'));
end

% stored nowhere, but kept for this migration run's second pass
% (ndi.migrate.internal.bodySessions, read by sessionOf)
ndi.migrate.internal.bodySessions('record', body, sessionId);
if ~did2.schema.isV2Stamp(body)
    % a did_v1 body (a document carried as v1) keeps its v1 shape,
    % base.session_id included: stated membership is a v2 rule, and a
    % v1 document is checked against NDI's v1 templates.
    % serves carried did_v1 documents (did-schema#556): a did_v1 body keeps base.session_id
    if ~isfield(body, 'base') || ~isstruct(body.base)
        body.base = struct();
    end
    body.base.session_id = sessionId;
    return;
end

if isfield(body, 'base') && isstruct(body.base) && isfield(body.base, 'session_id')
    body.base = rmfield(body.base, 'session_id');
end

deps = struct('name', {}, 'value', {});
if isfield(body, 'depends_on') && ~isempty(body.depends_on)
    deps = body.depends_on;
    if iscell(deps)
        deps = [deps{:}];
    end
end
if isstruct(deps) && isfield(deps, 'name') && ~isempty(deps)
    deps = deps(~strcmp(arrayfun(@(d) char(d.name), deps, 'UniformOutput', false), 'session_id'));
end
body.depends_on = deps;
end

% -----------------------------------------------------------------------------
function tf = schemaLoaded()
%SCHEMALOADED True when the shared schema cache loads and holds a root class.
%   A cache over a folder with no class files answers sessionIsStated true
%   (no root declares session_id), so a missing schema is asked separately.
tf = false;
try
    c = did2.schema.cache.shared();
    tf = ~isempty(c) && (c.hasClass('document') || c.hasClass('base'));
catch
end
end
