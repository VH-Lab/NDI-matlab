function report = resolveStagedBindings(where, varargin)
%RESOLVESTAGEDBINDINGS Mark resolved, in one commit, the staged bindings the loaded binding registry admits.
%
%   REPORT = ndi.v2.writer.resolveStagedBindings(WHERE, 'Name', value, ...)
%   reads the staged-binding list of WHERE's v2 database
%   (did2.database.sqlitedb.stagedBindings) and, for each open (not
%   resolved) staged binding, asks ndi.v2.writer.bindingAdmitted whether the
%   binding registry the writer's schema has loaded now holds everything it
%   stages. Those it admits are marked resolved in ONE commitBatch
%   ('ResolvedBindings'), so a release no longer waits for them ([adding a
%   value to a fixed list is a widening], Jess Haley, 2026-12-21: "a release
%   waits for it like any staged term"). Only an accepted binding reaches
%   the registry ([only Jess Haley accepts terms into the registry]), so
%   the registry admitting it is the record of acceptance. Nothing is
%   written to a document: a staged binding changes no document.
%
%   It is the sibling of ndi.v2.writer.resolveStagedTerms. A staged
%   variable's binding is admitted only after its label is resolved (run
%   resolveStagedTerms first); a staged value is read by the node its label
%   was resolved to (ndi.v2.writer.resolvedLabelNodes).
%
%   Options:
%     'By'       who resolves (the commit's provenance); default:
%                the Writer.By setting (ndi.preferences)
%     'Preview'  true: report only, write nothing
%
%   REPORT (data), denominators first:
%     listed       how many bindings the staged-binding list holds
%     open         how many are not resolved (each one is checked)
%     admitted     how many open ones the registry admits
%     per_binding  one per open binding: `variable`, `field`, `kind`,
%                  `admitted`, `why` (what is not admitted yet; '' when
%                  admitted)
%     refusals     `key`, `code`, `sentence` (commitBatch's, when it ran)
%     committed    true only when the batch committed
%     database     commitBatch's own report, when it ran
%
%   Builder's choices: it reads and writes the dataset's own database, as
%   resolveStagedTerms does (ndi.v2.writer.context: the staged lists are
%   read from it); nothing is sent when no open binding is admitted.
%
%   See also ndi.v2.resolveStagedBindings, ndi.v2.writer.bindingAdmitted,
%   did2.database.sqlitedb.stagedBindingsInUse.

p = inputParser;
p.addParameter('By', '');
p.addParameter('Preview', false);
p.parse(varargin{:});
o = p.Results;
[ctx, db] = ndi.v2.writer.context(where);
if isempty(strtrim(char(o.By)))
    o.By = ctx.by;   % the Writer.By setting ([the writer's name is a setting])
end
if ~ismember('stagedBindingsInUse', methods(db))
    error('ndi:v2:writer:noStagedBindingResolution', ...
        ['This database cannot mark a staged binding resolved (DID-matlab without ' ...
         'did2.database.sqlitedb.stagedBindingsInUse and commitBatch''s ResolvedBindings).']);
end
list = db.stagedBindings();
labelNodes = ndi.v2.writer.resolvedLabelNodes(db);
report = struct('listed', list.listed, 'open', list.open, 'admitted', 0, ...
    'per_binding', struct('variable', {}, 'field', {}, 'kind', {}, 'admitted', {}, 'why', {}), ...
    'refusals', struct('key', {}, 'code', {}, 'sentence', {}), ...
    'committed', false, 'database', []);
send = struct('variable', {}, 'field', {});
for k = 1:numel(list.bindings)
    x = list.bindings(k);
    if ~isempty(x.resolved_at)
        continue;
    end
    [ok, why] = ndi.v2.writer.bindingAdmitted(ctx, x, labelNodes);
    report.per_binding(end+1) = struct('variable', x.variable, 'field', char(x.field), ...
        'kind', char(x.kind), 'admitted', logical(ok), 'why', why);
    if ok
        send(end+1) = struct('variable', x.variable, 'field', char(x.field)); %#ok<AGROW>
    end
end
report.admitted = numel(send);
if isempty(send) || logical(o.Preview)
    return;
end
prov = struct('by', char(o.By), 'software', 'NDI-matlab', 'software_version', ndiVersion(), ...
    'call', 'ndi.v2.resolveStagedBindings');
r = db.commitBatch({}, [], [], 'Provenance', prov, 'ResolvedBindings', send);
report.database = r;
report.committed = r.committed;
for k = 1:numel(r.refusals)
    report.refusals(end+1) = struct('key', r.refusals(k).id, 'code', r.refusals(k).code, ...
        'sentence', r.refusals(k).message);
end
end

function v = ndiVersion()
v = '';
try
    v = char(ndi.version());
catch
end
end
