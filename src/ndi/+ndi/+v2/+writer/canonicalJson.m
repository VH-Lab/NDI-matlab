function t = canonicalJson(x)
%CANONICALJSON JSON text with every object's keys sorted, for comparing documents.
%
%   T = ndi.v2.writer.canonicalJson(X) is the JSON of X (a struct, cell,
%   number, logical or char) with the fields of every struct written in
%   sorted order, so two documents that differ only in field order give the
%   same text (did-schema docs/plans/did_v2_writer_spec.md section 6.1:
%   "content changed" is a comparison in canonical JSON, keys sorted). A
%   scalar struct is an object; a struct array, or a cell, an array; numbers
%   are written by the JSON encoder. Used for the natural keys (section 4.1)
%   and the content comparison. Plain code: Python's json.dumps(x,
%   sort_keys=True, separators=(',', ':')) is the same rule.
%
%   See also ndi.v2.writer.plan.

if isstruct(x)
    if numel(x) ~= 1
        parts = arrayfun(@(e) ndi.v2.writer.canonicalJson(e), reshape(x, 1, []), 'UniformOutput', false);
        t = ['[' strjoin(parts, ',') ']'];
        return;
    end
    names = sort(fieldnames(x));
    parts = cell(1, numel(names));
    for k = 1:numel(names)
        parts{k} = [jsonencode(names{k}) ':' ndi.v2.writer.canonicalJson(x.(names{k}))];
    end
    t = ['{' strjoin(parts, ',') '}'];
elseif iscell(x)
    parts = cellfun(@(e) ndi.v2.writer.canonicalJson(e), reshape(x, 1, []), 'UniformOutput', false);
    t = ['[' strjoin(parts, ',') ']'];
elseif isstring(x)
    t = jsonencode(char(x));
else
    t = jsonencode(x);
end
end
