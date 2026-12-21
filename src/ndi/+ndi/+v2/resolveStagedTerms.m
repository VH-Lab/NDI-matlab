function report = resolveStagedTerms(where, map, varargin)
%RESOLVESTAGEDTERMS Write staged terms again with their registered nodes, in one transaction.
%
%   REPORT = ndi.v2.resolveStagedTerms(WHERE, MAP, 'Name', value, ...) takes
%   MAP (staged label to registered node: a struct array or table with
%   `label` and `node`, or a containers.Map) and writes a new version of
%   every current document of WHERE's v2 database (an ndi.dataset or an
%   ndi.session) that holds one of the labels as a staged term, with the
%   registered term in its place and the reason "staged term <label>
%   registered as <node>", all in one transaction (did-schema
%   docs/plans/did_v2_writer_spec.md section 10). Options: 'By', 'Preview'.
%   REPORT and the refusals: ndi.v2.writer.resolveStagedTerms.
%
%   Example:
%     r = ndi.v2.resolveStagedTerms(ds, struct('label', 'my odd mouse', ...
%         'node', 'EMPTY:0000999'), 'Preview', true);
%
%   See also ndi.v2.writer.resolveStagedTerms, ndi.v2.suggestTerms.

report = ndi.v2.writer.resolveStagedTerms(where, map, varargin{:});
end
