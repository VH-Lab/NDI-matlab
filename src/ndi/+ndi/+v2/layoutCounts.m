function C = layoutCounts(docs)
%LAYOUTCOUNTS How many of DOCS are stored in each document layout.
%
%   C = ndi.v2.layoutCounts(DOCS) counts the documents DOCS (a cell array of
%   ndi.document, did2.document or property structs; what a search returns)
%   by the layout each is stored in. did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley:
%   [flat document layout is the target] (2026-11-30: "one translation layer
%   for both layouts with counts by layout"); [no nested v2; layout switch is
%   temporary] (2026-12-01: "a document is did_v1 nested or did_v2 flat");
%   [a query may join v1 and v2 documents] (2026-12-02). Waltham-Data-Science/did-schema#414.
%
%   A document is counted by its own shape and stamp, never by the schema:
%     v1_nested   stamped 'did_v1', or with no schema_version stamp (a v1
%                 template document); its fields in class blocks, its id at
%                 base.id
%     v2_flat     a v2 stamp (did2.schema.v2Stamps, else 'did_v2'), no `base`
%                 block and a top-level `id`
%     v2_nested   a v2 stamp and a `base` block: every v2 document until
%                 did-schema switches layout; none after it
%     other       anything else (a stamp neither v1 nor v2, a v2 stamp with
%                 neither shape, or not a document)
%   The four sum to C.total, the denominator, which is reported first.
%
%   C.report is one line, the denominator first, e.g.
%     '12 matched: 0 did_v2 flat, 9 did_v2 nested, 3 did_v1 nested'
%   with ', N other' added only when N > 0.
%
%   No query runs: it reads the documents already returned.
%
%   See also ndi.session/database_search, ndi.v2.carriedV1Census,
%   ndi.document.idOf, ndi.v2.isFlatDocument.

arguments
    docs
end

if ~iscell(docs)
    if isempty(docs)
        docs = {};
    else
        docs = {docs};
    end
end
stamps = {'did_v2'};
try
    stamps = cellstr(did2.schema.v2Stamps());
catch
    % no did2 package: 'did_v2' is the v2 stamp
end

C = struct('total', numel(docs), 'v1_nested', 0, 'v2_flat', 0, ...
    'v2_nested', 0, 'other', 0, 'report', '');
for k = 1:numel(docs)
    p = propsOf(docs{k});
    if ~isstruct(p) || ~isscalar(p)
        C.other = C.other + 1;
        continue;
    end
    stamp = stampOf(p);
    hasBase = isfield(p, 'base');
    if isempty(stamp) || strcmp(stamp, 'did_v1')
        if hasBase
            C.v1_nested = C.v1_nested + 1;
        else
            C.other = C.other + 1;
        end
    elseif any(strcmp(stamp, stamps))
        if ~hasBase && isfield(p, 'id')
            C.v2_flat = C.v2_flat + 1;
        elseif hasBase
            C.v2_nested = C.v2_nested + 1;
        else
            C.other = C.other + 1;
        end
    else
        C.other = C.other + 1;
    end
end
C.report = sprintf('%d matched: %d did_v2 flat, %d did_v2 nested, %d did_v1 nested', ...
    C.total, C.v2_flat, C.v2_nested, C.v1_nested);
if C.other > 0
    C.report = sprintf('%s, %d other', C.report, C.other);
end
end

function p = propsOf(d)
if isa(d, 'did.document')
    p = d.document_properties;
elseif isa(d, 'did2.document')
    p = d.documentProperties;
else
    p = d;
end
end

function s = stampOf(p)
% document_class.schema_version as char ('' when absent)
s = '';
if isfield(p, 'document_class') && isstruct(p.document_class) && isscalar(p.document_class) ...
        && isfield(p.document_class, 'schema_version')
    v = p.document_class.schema_version;
    if ischar(v) || (isstring(v) && isscalar(v))
        s = char(v);
    end
end
end
