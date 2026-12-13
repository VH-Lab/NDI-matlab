function v = rootField(p, name, default)
%ROOTFIELD A root-class field of a document (its id, creation timestamp, ...), in either layout.
%
%   V = ndi.v2.rootField(P, NAME, DEFAULT) reads the root class's field NAME
%   from the document properties P (an ndi.document, a did2.document or a
%   struct; ndi.v2.props), DEFAULT ([] when not given) when P has none or it
%   is empty:
%     - a NESTED document (a `base` block: every did_v1 document, and a v2
%       body still built with blocks): P.base.(NAME);
%     - a FLAT v2 document (a top-level `id` and no `base` block, the shape
%       did2.document.idOf reads as flat): P.(NAME), the root's fields being
%       top-level fields (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%       Decided by Jess Haley, 2026-11-30 [flat document layout is the target]).
%   The creation timestamp is read under any of its names (creation_timestamp,
%   document_creation_timestamp, [document_creation_timestamp] 2026-12-01; and
%   v1's datestamp), whichever NAME asks for. It reads the document's own
%   shape, never the schema, as ndi.document.idOf does.
%   Waltham-Data-Science/did-schema#414.
%
%   See also ndi.document.idOf, ndi.v2.blockOf, ndi.v2.layoutBody.
arguments
    p
    name {mustBeTextScalar}
    default = []
end
v = default;
if isa(p, 'ndi.document') || isa(p, 'did2.document') || isa(p, 'did.document')
    if isa(p, 'did2.document'), p = p.documentProperties; else, p = p.document_properties; end
end
if ~isstruct(p) || ~isscalar(p)
    return;
end
name = char(name);
stamps = {'creation_timestamp', 'document_creation_timestamp', 'datestamp'};
names = {name};
if any(strcmp(name, stamps))
    names = [{name}, stamps(~strcmp(stamps, name))];
end
if ~isfield(p, 'base') && isfield(p, 'id')
    src = p;                         % flat: the root's fields are top-level
% serves carried did_v1 documents (did-schema#556): a v1 document keeps base.datestamp, base.session_id, base.name
elseif isfield(p, 'base') && isstruct(p.base) && isscalar(p.base)
    src = p.base;                    % nested
else
    return;
end
for k = 1:numel(names)
    if isfield(src, names{k}) && ~isempty(src.(names{k}))
        v = src.(names{k});
        return;
    end
end
end
