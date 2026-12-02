function m = methodOf(container, p, block)
%METHODOF HOW a statement or relation was done: its method term and settings.
%
%   M = ndi.v2.methodOf(CONTAINER, P, BLOCK) reads the method of the document
%   whose properties are P (BLOCK is the block that declares it:
%   'interaction' for a statement, 'relation' for a relation). did-schema #88
%   (V_eta_method_plan.md, Jess Haley 2026-10-21): the method is ONE block,
%   `method: {term, parameters}`, carried inline OR as a standalone `method`
%   document named by the `method_id` edge -- never both. Both are read: the
%   inline block when present, else the document the edge names (fetched from
%   CONTAINER, an ndi.session / ndi.dataset; [] skips the edge).
%
%   M is a struct:
%     term        the {node, name} term, or [] when none
%     parameters  the settings, a struct array of entries (ndi.v2.entryValue
%                 reads one), or [] when none
%     name        the standalone document's protocol name ('' inline)
%     id          the standalone document's id ('' inline or none)
%     steps       {} unless `method_id` names a PIPELINE; then a 1-by-N cell
%                 of structs (term, parameters, name, id), one per member
%                 method in its `order`
%
%   A PIPELINE. [multi-step methods are pipelines] (Decided by Jess Haley,
%   2026-12-01, did-schema did_v2_go_forward_class_audit.md): "a method with
%   more than one step is a pipeline group entity whose member methods carry
%   their order on `member_of` ...; an interaction's `method_id` may name the
%   pipeline". When the edge names an `entity` of type Group whose `member
%   of` relations hold ordered `method` members (ndi.vintage.methodPipeline;
%   DID-matlab#568 writes this for a settings document with a filter), M.id
%   is the group's id, M.name its name, M.steps the members, and M.term and
%   M.parameters are [] (a pipeline has no one term or setting list). A
%   Group that is not that shape reads as no method, as before.

arguments
    container
    p
    block {mustBeText} = 'interaction'
end

m = struct('term', [], 'parameters', [], 'name', '', 'id', '', 'steps', {{}});
b = ndi.v2.blockOf(p, block, 'method', []);
if ~isstruct(b) || isempty(b)
    ids = ndi.v2.edgeIds(p, 'method_id');
    if isempty(ids) || isempty(container)
        return;
    end
    d = ndi.v2.getDocument(container, ids{1});
    if isempty(d)
        return;
    end
    q = ndi.v2.props(d);
    if strcmp(char(q.document_class.class_name), 'entity')
        % a pipeline group, or no method
        [group, steps] = ndi.vintage.methodPipeline(@(x) container.database_search(x), d);
        if ~isempty(group)
            m.id = ids{1};
            m.name = char(ndi.v2.blockOf(q, 'entity', 'name', ''));
            m.steps = cellfun(@stepOf, steps, 'UniformOutput', false);
        end
        return;
    end
    if ndi.v2.isFlatDocument(q)
        b = q;   % a flat method document: its fields are its top level
    elseif isfield(q, 'method') && isstruct(q.method)
        b = q.method;
    else
        return;
    end
    m.id = ids{1};
    if isfield(b, 'name') && ~isempty(b.name)
        m.name = char(b.name);
    end
end
b = b(1);
if isfield(b, 'term') && isstruct(b.term) && ~isempty(ndi.v2.termName(b.term))
    m.term = b.term;
end
if isfield(b, 'parameters') && ~isempty(b.parameters)
    m.parameters = b.parameters;
end
end

function st = stepOf(doc)
% one pipeline member method as {term, parameters, name, id}
st = struct('term', [], 'parameters', [], 'name', '', 'id', '');
q = ndi.v2.props(doc);
b = ndi.v2.blockStruct(q, 'method');   % either layout
if isfield(q, 'base') && isfield(q.base, 'id')
    st.id = char(q.base.id);
elseif isfield(q, 'id')
    st.id = char(q.id);
end
if ~isstruct(b) || isempty(b)
    return;
end
b = b(1);
if isfield(b, 'name') && ~isempty(b.name)
    st.name = char(b.name);
end
if isfield(b, 'term') && isstruct(b.term) && ~isempty(ndi.v2.termName(b.term))
    st.term = b.term;
end
if isfield(b, 'parameters') && ~isempty(b.parameters)
    st.parameters = b.parameters;
end
end
