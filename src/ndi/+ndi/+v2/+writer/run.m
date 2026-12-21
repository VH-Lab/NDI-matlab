function report = run(where, parts, varargin)
%RUN Preview or commit one v2 write call: the hidden batch writer.
%
%   REPORT = ndi.v2.writer.run(WHERE, PARTS, 'Name', value, ...) plans the
%   rows of PARTS (ndi.v2.writer.plan) against the v2 database WHERE names
%   (ndi.v2.writer.context) and, unless 'Preview' is true, commits what the
%   plan writes in ONE did2.database.sqlitedb.commitBatch: all of it, or
%   nothing ([v2 writer design], Jess Haley, 2026-12-18: "every call can be
%   previewed (`preview`, dry run) and commits all or nothing, recording
%   provenance"). A call with any refusal commits nothing.
%
%   People reach it through ndi.entity, ndi.statement and ndi.relation
%   (create, retract, preview) and ndi.v2.batch.
%
%   PARTS: a struct array, `label`, `spec` (ndi.v2.writer.kindSpec) and
%   `rows` (a table, a struct array or a sheet struct) with, optionally,
%   `sheets` (the list sheets: ndi.v2.writer.readInput's MORE).
%
%   Options:
%     'Mode'            'update' (default), 'create', 'retract'
%     'Reason', 'By'    of every new version and retraction (a row's
%                       @reason wins over Reason)
%     'StagedTerms'     terms not yet in the registry: a table or struct
%                       array with label and definition (and optional
%                       ontology, node, and the confirmations
%                       no_registered_match, no_ontology_match)
%     'StagedBindings'  bindings staged with them, or widening a
%                       registered one (ndi.v2.writer.stagedBindings)
%     'KeepDependents'  a retraction leaves the documents that point at it
%                       in place ([a retraction lists its dependents])
%     'Preview'         true: plan only, write nothing
%     'InputFile'       the file the rows were read from: its name and
%                       SHA-256 go into the commit log
%     'Call'            the call recorded in the commit log
%
%   THE COMMIT LOG ([every write records its provenance], Jess Haley,
%   2026-12-21): the commit's provenance (By, 'NDI-matlab' and its version,
%   InputFile's name and SHA-256, Call) is passed to commitBatch, which
%   writes one log row and links every version it writes to it.
%
%   STAGED TERMS (did-schema docs/plans/did_v2_writer_spec.md section 10):
%   the staged terms the plan uses (REPORT.staged_terms: label, definition,
%   ontology, node) go to commitBatch's 'StagedTerms', so the database's
%   staged-term list gains them, with who staged them and when, in the same
%   transaction; ndi.v2.suggestTerms reads the list. The staged bindings
%   the rows use (REPORT.staged_bindings with `commit` true) go to
%   commitBatch's 'StagedBindings' the same way.
%
%   REPORT is ndi.v2.writer.plan's, with `committed` true only when the
%   transaction committed, `commit_id`, and `database` (commitBatch's own
%   report, when it ran).
%
%   See also ndi.v2.writer.plan, ndi.v2.batch, ndi.entity.create.

p = inputParser;
p.addParameter('Mode', 'update');
p.addParameter('Reason', '');
p.addParameter('By', '');
p.addParameter('StagedTerms', struct('label', {}, 'definition', {}));
p.addParameter('StagedBindings', struct('variable', {}));
p.addParameter('KeepDependents', false);
p.addParameter('Preview', false);
p.addParameter('InputFile', '');
p.addParameter('Call', 'ndi.v2.batch');
p.parse(varargin{:});
o = p.Results;
[ctx, db] = ndi.v2.writer.context(where);
for k = 1:numel(parts)
    more = [];
    if isfield(parts, 'sheets')
        more = parts(k).sheets;
    end
    parts(k).sheets = ndi.v2.writer.readInput(parts(k).rows, more, parts(k).spec);
end
parts = rmfield(parts, 'rows');
popts = struct('Mode', o.Mode, 'Reason', char(o.Reason), 'By', char(o.By), ...
    'StagedTerms', o.StagedTerms, 'KeepDependents', logical(o.KeepDependents), ...
    'StagedBindings', o.StagedBindings);
[report, writes] = ndi.v2.writer.plan(parts, ctx, popts);
if logical(o.Preview) || ~isempty(report.refusals)
    return;
end
adds = cellfun(@(b) did2.document(b), writes.adds, 'UniformOutput', false);
ups = writes.updates;
for k = 1:numel(ups)
    ups(k).doc = did2.document(ups(k).doc);
end
prov = struct('by', char(o.By), 'software', 'NDI-matlab', 'software_version', ndiVersion(), ...
    'input_name', '', 'input_sha256', '', 'call', char(o.Call));
if ~isempty(o.InputFile)
    [~, n, e] = fileparts(char(o.InputFile));
    prov.input_name = [n e];
    prov.input_sha256 = ndi.v2.writer.sha256hex(char(o.InputFile), true);
end
batchArgs = {'Provenance', prov};
if ~isempty(report.staged_terms)
    % the staged terms go on the database's staged-term list in the same
    % transaction (did-schema docs/plans/did_v2_writer_spec.md section 10)
    if ~ismember('stagedTerms', methods(db))
        report.refusals(end+1) = struct('part', '', 'row', 0, 'sheet', '', 'column', 'StagedTerms', ...
            'value', strjoin({report.staged_terms.label}, ', '), 'code', 'no staged-term list', ...
            'sentence', ['This database keeps no staged-term list (DID-matlab without ' ...
                         'did2.database.sqlitedb.stagedTerms), so the staged terms cannot be recorded.']);
        return;
    end
    batchArgs = [batchArgs, {'StagedTerms', rmfield(report.staged_terms, ...
        {'listed', 'fields', 'rows', 'similar', 'ontology_search'})}];
end
sb = report.staged_bindings;
if ~isempty(sb)
    sb = sb([sb.commit]);
end
if ~isempty(sb)
    % the staged bindings rows use go on the database's staged-binding list
    % ([a staged variable stages its binding], [bindings can be staged])
    if ~ismember('stagedBindings', methods(db))
        report.refusals(end+1) = struct('part', '', 'row', 0, 'sheet', '', 'column', 'StagedBindings', ...
            'value', '', 'code', 'no staged-binding list', ...
            'sentence', ['This database keeps no staged-binding list (DID-matlab without ' ...
                         'did2.database.sqlitedb.stagedBindings), so the staged bindings cannot be recorded.']);
        return;
    end
    batchArgs = [batchArgs, {'StagedBindings', rmfield(sb, {'adds', 'listed', 'rows', 'commit'})}];
end
r = db.commitBatch(adds, ups, writes.retracts, batchArgs{:});
report.database = r;
report.committed = r.committed;
report.commit_id = r.commit_id;
for k = 1:numel(r.refusals)
    report.refusals(end+1) = struct('part', '', 'row', 0, 'sheet', '', 'column', '', ...
        'value', r.refusals(k).id, 'code', r.refusals(k).code, 'sentence', r.refusals(k).message);
end
end

function v = ndiVersion()
v = '';
try
    v = char(ndi.version());
catch
end
end
