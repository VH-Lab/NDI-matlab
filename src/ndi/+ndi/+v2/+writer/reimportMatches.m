function [matches, refusals] = reimportMatches(report, parts, reimport, ctx)
%REIMPORTMATCHES Per template, how many rows match a stored document and how many are new.
%
%   [MATCHES, REFUSALS] = ndi.v2.writer.reimportMatches(REPORT, PARTS,
%   REIMPORT, CTX) counts, for each part (template) of a planned call
%   (REPORT from ndi.v2.writer.plan), its rows and how many matched a stored
%   document and how many are new ([a re-import matches migrated
%   identifiers], did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-27: "a re-import over a migrated dataset uses the
%   migrated `local_identifier`s; the preview reports matched and new
%   counts per template; zero matches is refused; a partial match is
%   shown, not refused"; VH-Lab/NDI-matlab#1509).
%
%   MATCHES is a struct array, one per part, the denominator first:
%     part     the part's label
%     rows     its rows
%     matched  rows that found a stored document (unchanged, new version,
%              retract)
%     new      rows that create one
%     refused  rows refused
%   It is computed for every call: a first import reads 0 matched.
%
%   REFUSALS is a refusal list (ndi.v2.writer.refusal): with REIMPORT true
%   (run's 'Reimport' option: the call says it re-imports over the
%   dataset), on a dataset that holds migrated documents (CTX.holdsMigration:
%   a `migration` record), each entity template with rows that match no
%   stored entity while the dataset holds stored entities of its type
%   (CTX.entitiesOf) is refused, code 'no match': its identifiers are not
%   the migrated ones, and writing it would mint duplicates. A partial match
%   is not refused; MATCHES shows it.
%
%   Builder's choices: the call says it is a re-import ('Reimport'),
%   because adding a new session to a migrated dataset matches nothing
%   and is not wrong; "a dataset that holds migrated entities" is read as
%   a database that holds a `migration` record; "zero matches" is read per
%   entity template, since a statement template can be new to a dataset
%   (a variable it never held) while its entities match. Without
%   CTX.holdsMigration or CTX.entitiesOf the check cannot run and the call
%   is refused ('not measured'), never passed.
%
%   See also ndi.v2.writer.run, ndi.v2.writer.readFolder.

matches = struct('part', {}, 'rows', {}, 'matched', {}, 'new', {}, 'refused', {});
refusals = ndi.v2.writer.refusal();
perRow = report.per_row;
labels = {};
if ~isempty(perRow)
    labels = {perRow.part};
end
for p = 1:numel(parts)
    lab = parts(p).label;
    mine = perRow(strcmp(labels, lab));
    out = {};
    if ~isempty(mine)
        out = {mine.outcome};
    end
    matches(end+1) = struct('part', lab, 'rows', numel(mine), ...
        'matched', sum(ismember(out, {'unchanged', 'new version', 'retract'})), ...
        'new', sum(strcmp(out, 'create')), 'refused', sum(strcmp(out, 'refused'))); %#ok<AGROW>
end
if ~logical(reimport)
    return;
end
if ~isfield(ctx, 'holdsMigration') || ~isfield(ctx, 'entitiesOf')
    refusals(end+1) = ndi.v2.writer.refusal('', 0, '', 'Reimport', '', 'not measured', ...
        ['A re-import is checked against the migrated documents, and this database cannot be ' ...
         'asked for them (no holdsMigration or entitiesOf): nothing is written.']);
    return;
end
if ~ctx.holdsMigration()
    return;
end
for p = 1:numel(parts)
    spec = parts(p).spec;
    m = matches(p);
    if ~strcmp(spec.kind, 'entity') || m.rows == 0 || m.matched > 0
        continue;
    end
    at = find(strcmp({spec.fixed.path}, 'entity_type'), 1);
    held = true;
    name = 'entities';
    if ~isempty(at)
        t = spec.fixed(at).value;
        held = ~isempty(ctx.entitiesOf(char(t.node), ''));
        name = sprintf('%s entities', char(t.name));
    end
    if held
        refusals(end+1) = ndi.v2.writer.refusal(m.part, 0, 'main', 'local_identifier', '', 'no match', ...
            sprintf(['This re-import''s %d %s match none of the dataset''s migrated %s: a re-import ' ...
                     'uses the migrated local_identifiers, or it would write every one again as a ' ...
                     'new document ([a re-import matches migrated identifiers]).'], m.rows, ...
                     ternary(m.rows == 1, 'row', 'rows'), name)); %#ok<AGROW>
    end
end
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
