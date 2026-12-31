function report = batch(where, rows, varargin)
%BATCH Write rows of several kinds (entities, statements, relations, times) in one transaction.
%
%   REPORT = ndi.v2.batch(WHERE, ROWS, 'Name', value, ...) writes, with the
%   v2 batch writer, every row of ROWS into the v2 database of WHERE (an
%   ndi.dataset or an ndi.session; only where to write: membership comes
%   from relations and time), all of it or nothing ([v2 writer design], Jess
%   Haley, 2026-12-18: "ndi.v2.batch for imports that write several kinds in
%   one transaction"; did-schema docs/plans/did_v2_writer_spec.md).
%
%   ROWS is a struct with any of the fields `entities`, `statements`,
%   `relations`, `time_references`. Each is a filled-in template table (ndi.entity.template,
%   ndi.statement.template, ndi.relation.template; for times
%   ndi.v2.writer.template(ndi.v2.writer.kindSpec('time_reference'))), a cell array of them
%   (one per template: statements of several value kinds), or a struct
%   with `rows`, and optionally `sheets` (the list sheets) and `spec`. A row
%   may point at an entity another row of the same call creates, by its
%   local_identifier (an organism and its species assertion together).
%   `time_references` rows write standalone time_reference documents, a
%   moment many records share, keyed by frame, origin, origin_relation and
%   reading ([a relation carries its own time], Jess Haley, 2026-12-27); a
%   relation or statement row names one by its `time_reference_id`, the
%   id the report (or a preview) gives the time row: an id minted from its
%   key, so the same time has the same id on every run.
%   `undirected_relations`, `methods`, `coordinate_systems` and
%   `clock_alignments` rows write those documents ([the writer's further
%   kinds], Jess Haley, 2026-12-27; ndi.v2.writer.kindSpec says how each is
%   keyed); a row names one by its id, as it names a time. `values` rows
%   write standalone value documents (each item a template table, or a
%   struct with `spec`: ndi.v2.writer.kindSpec('value', VALUEKIND)), keyed
%   by their value kind and canonical value.
%
%   Options: 'Mode', 'Reason', 'By', 'StagedTerms', 'KeepDependents',
%   'Preview', 'InputFile', 'Inputs' (every input file of the write: its
%   provenance), as ndi.v2.writer.run.
%
%   REPORT (data; its look is mockups to Jess Haley): denominators first,
%   then outcomes, per_row, refusals, staged_terms, documents, committed,
%   and warnings (one entry per warning, which refuses nothing: did-schema
%   docs/plans/did_v2_writer_spec.md section 7.2; ndi.v2.writer.plan).
%
%   Example (spec section 13):
%     T = ndi.entity.template('organism');
%     T = [T; {'m1', '', 'mouse_0001', 'Mouse 1', ''}];
%     S = ndi.statement.template('assertion', 'term', 'Variable', 'species');
%     ...
%     r = ndi.v2.batch(ds, struct('entities', T, 'statements', S), 'Preview', true);
%     r.outcomes, r.refusals
%
%   See also ndi.entity.create, ndi.statement.create, ndi.relation.create,
%   ndi.v2.writer.run.

kinds = {'entities', 'entity'; 'statements', 'statement'; 'relations', 'relation'; ...
    'time_references', 'time_reference'; 'undirected_relations', 'undirected_relation'; ...
    'methods', 'method'; 'coordinate_systems', 'coordinate_system'; 'clock_alignments', 'clock_alignment'; ...
    'values', 'value'};
parts = [];
f = fieldnames(rows);
for k = 1:numel(f)
    at = find(strcmp(kinds(:, 1), f{k}), 1);
    if isempty(at)
        error('ndi:v2:batch:badRows', 'ROWS has a field "%s"; it takes %s.', f{k}, strjoin(kinds(:, 1)', ', '));
    end
    items = rows.(f{k});
    if ~iscell(items)
        items = {items};
    end
    for m = 1:numel(items)
        it = items{m};
        args = {};
        if isstruct(it) && isfield(it, 'rows')
            if isfield(it, 'sheets'), args = [args, {'Sheets', it.sheets}]; end %#ok<AGROW>
            if isfield(it, 'spec'), args = [args, {'Spec', it.spec}]; end %#ok<AGROW>
            it = it.rows;
        end
        label = f{k};
        if numel(items) > 1
            label = sprintf('%s{%d}', f{k}, m);
        end
        p = ndi.v2.writer.part(kinds{at, 2}, label, it, args{:});
        if isempty(parts)
            parts = p;
        else
            parts(end+1) = p; %#ok<AGROW>
        end
    end
end
if isempty(parts)
    error('ndi:v2:batch:noRows', 'ROWS holds no rows of %s.', strjoin(kinds(:, 1)', ', '));
end
report = ndi.v2.writer.run(where, parts, 'Call', 'ndi.v2.batch', varargin{:});
end
