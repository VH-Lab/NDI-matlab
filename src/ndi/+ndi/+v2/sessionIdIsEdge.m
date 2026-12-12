function tf = sessionIdIsEdge()
%SESSIONIDISEDGE True when the v2 schema in use stores a document's session as an edge.
%
%   TF = ndi.v2.sessionIdIsEdge() is true when DID_SCHEMA_PATH holds a v2
%   schema whose root (`base`; `document` after the flat switch,
%   ndi.v2.rootSchemaFile) declares no `session_id` field: did-schema
%   V_eta_relation_inheritance_plan.md (#88), where every document has a
%   required `session_id` edge to the session or dataset entity it is stored
%   with, and that entity's base.id IS the session id. False on a schema whose
%   `base` keeps the field (every V_eta schema before #88, e.g. v_eta-pre73)
%   and when no v2 schema is set. On a schema whose root is `document`
%   (did-schema #414), true only when that root declares a `session_id`
%   edge.
%
%   Only the v1 -> V_eta second pass asks (ndi.migrate.internal.withSessionId),
%   so the pass follows the schema in use; every NDI-matlab workflow that
%   checks out did-schema sets DID_SCHEMA_REF to #88's branch, where this is
%   true. Documents built with did2.build always carry the edge. Asked by
%   file, so it works before the schema cache is loaded.
%
%   See also ndi.v2.sessionIdOf.

p = getenv('DID_SCHEMA_PATH');
f = ndi.v2.rootSchemaFile(p);   % base.json, or document.json after the switch (did-schema #414)
tf = false;
if isempty(p) || ~isfile(f)
    return;
end
d = jsondecode(fileread(f));
[~, stem] = fileparts(f);
if strcmp(stem, 'document')
    % the renamed root (did-schema #414): the edge only where it declares
    % one; a root declaring neither states membership (ndi.v2.sessionIsStated)
    % and stores the session nowhere
    tf = declaresSessionEdge(d);
    return;
end
tf = true;
if isfield(d, 'fields')
    fields = d.fields;
    for k = 1:numel(fields)
        if iscell(fields), x = fields{k}; else, x = fields(k); end
        if isfield(x, 'name') && strcmp(x.name, 'session_id')
            tf = false;
            return;
        end
    end
end
end

function tf = declaresSessionEdge(d)
tf = false;
if ~isstruct(d) || ~isfield(d, 'depends_on') || isempty(d.depends_on)
    return;
end
deps = d.depends_on;
for k = 1:numel(deps)
    if iscell(deps), x = deps{k}; else, x = deps(k); end
    if isstruct(x) && isfield(x, 'name') && strcmp(char(x.name), 'session_id')
        tf = true;
        return;
    end
end
end
