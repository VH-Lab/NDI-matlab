function r = v2Read(S, probeId)
%V2READ A probe's Kilosort sorting runs and their units, read from a v2 session.
%
%   R = ndi.fun.probe.import.kilosort.v2Read(S, PROBEID) reads what the v2
%   Kilosort import (ndi.fun.probe.import.kilosort.v2Rows), or DID-matlab's
%   migration of a v1 `kilosort_clusters` and its `neuron_extracellular`
%   documents, wrote about the probe entity PROBEID in the session S: the
%   v2 reader of what the v1 importer read from `kilosort_clusters` (is this
%   curation already imported?) and `neuron_extracellular` (each unit's
%   cluster index and quality). Builds VH-Lab/NDI-matlab#1265.
%
%   A SORTING RUN is a `calculation` with value kind `label`, variable
%   OBI:0000648 "clustered data set", about the probe, whose software is
%   Kilosort's: its `software_id` names a `software` entity whose name or
%   local_identifier holds "kilosort" (any case), the pipeline the v2
%   import writes or the program the migration made from v1's `app` block
%   ("Kilosort2.5 to phy to ndi.fun.probe.import.kilosort"). Builder's
%   choice: the software decides, because a Kiasort run is the same
%   calculation about the same probe.
%
%   R, a struct:
%     inspected   the label calculations about the probe that were read
%                 (the denominator)
%     runs        struct array, one per Kilosort run: id, md5 (its data
%                 body's MD5 content_hash, lower case; '' when none),
%                 software_id, units
%     each run's units: struct array, one per unit entity a calculation
%                 with that run as input is about: entity_id,
%                 local_identifier, name, cluster_index (text, '' when
%                 none), quality_label, quality_number (NaN when none),
%                 waveform_id (the mean waveform calculation's id, '' when
%                 none)
%
%   See also ndi.fun.probe.import.kilosort.probe,
%   ndi.fun.probe.import.kilosort.v2Rows.

arguments
    S
    probeId (1,:) char
end

r = struct('inspected', 0, 'runs', struct('id', {}, 'md5', {}, 'software_id', {}, 'units', {}));
q = ndi.v2.statementQuery('calculation', 'label') & ...
    ndi.query('', 'depends_on', 'entity_id', probeId);
cands = S.database_search(q);
r.inspected = numel(cands);
for k = 1:numel(cands)
    p = cands{k}.document_properties;
    if ~strcmp(variableNode(p), 'OBI:0000648')
        continue;
    end
    sw = ndi.v2.edgeIds(p, 'software_id');
    if isempty(sw) || ~isKilosort(S, sw{1})
        continue;
    end
    id = char(ndi.document.idOf(p));
    r.runs(end+1) = struct('id', id, 'md5', bodyMd5(S, id), 'software_id', sw{1}, ...
        'units', unitsOf(S, id));
end
end

% ---------------------------------------------------------------------

function n = variableNode(p)
n = '';
v = ndi.v2.blockOf(p, 'statement', 'variable', []);
if isstruct(v) && isfield(v, 'node')
    n = char(v.node);
end
end

function tf = isKilosort(S, softwareId)
tf = false;
d = S.database_search(ndi.v2.idQuery('exact_string', softwareId, ''));
if isempty(d)
    return;
end
p = d{1}.document_properties;
words = [char(ndi.v2.blockOf(p, 'entity', 'name', '')) ' ' ...
    char(ndi.v2.blockOf(p, 'entity', 'local_identifier', ''))];
tf = contains(lower(words), 'kilosort');
end

function m = bodyMd5(S, ownerId)
% the MD5 of the run's data body ('' when it has none, or another hash)
m = '';
bodies = S.database_search(ndi.query('', 'depends_on', 'owner_id', ownerId));
for k = 1:numel(bodies)
    p = bodies{k}.document_properties;
    alg = char(ndi.v2.blockOf(p, 'data_body', 'hash_algorithm', ''));
    h = char(ndi.v2.blockOf(p, 'data_body', 'content_hash', ''));
    if strcmpi(strtrim(alg), 'MD5') && ~isempty(h)
        m = lower(strtrim(h));
        return;
    end
end
end

function U = unitsOf(S, runId)
U = struct('entity_id', {}, 'local_identifier', {}, 'name', {}, 'cluster_index', {}, ...
    'quality_label', {}, 'quality_number', {}, 'waveform_id', {});
calcs = S.database_search(ndi.query('', 'isa', 'calculation', '') & ...
    ndi.query('', 'depends_on', 'input_id', runId));
at = containers.Map();
for k = 1:numel(calcs)
    p = calcs{k}.document_properties;
    e = ndi.v2.edgeIds(p, 'entity_id');
    if isempty(e)
        continue;
    end
    e = e{1};
    if ~isKey(at, e)
        U(end+1) = struct('entity_id', e, 'local_identifier', '', 'name', '', ... %#ok<AGROW>
            'cluster_index', '', 'quality_label', '', 'quality_number', NaN, 'waveform_id', '');
        at(e) = numel(U);
    end
    i = at(e);
    chain = ndi.v2.classChain(p);
    switch variableNode(p)
        case 'AFO:AFR_0003339'
            U(i).cluster_index = labelOf(p);
        case 'EMPTY:0000446'
            if any(strcmp(chain, 'score'))
                U(i).quality_number = scoreOf(p);
            else
                U(i).quality_label = labelOf(p);
            end
        case 'EMPTY:0000447'
            U(i).waveform_id = char(ndi.document.idOf(p));
    end
end
for i = 1:numel(U)
    d = S.database_search(ndi.v2.idQuery('exact_string', U(i).entity_id, ''));
    if ~isempty(d)
        p = d{1}.document_properties;
        U(i).local_identifier = char(ndi.v2.blockOf(p, 'entity', 'local_identifier', ''));
        U(i).name = char(ndi.v2.blockOf(p, 'entity', 'name', ''));
    end
end
end

function t = labelOf(p)
% the `label` value cell's text (ndi.v2.valueCell: either layout)
t = '';
v = ndi.v2.valueCell(p, 'label');
if isstruct(v) && isfield(v, 'label') && (ischar(v.label) || isstring(v.label))
    t = char(v.label);
end
end

function x = scoreOf(p)
% the `score` value cell's number
x = NaN;
v = ndi.v2.valueCell(p, 'score');
if isstruct(v) && isfield(v, 'score') && isnumeric(v.score) && isscalar(v.score)
    x = double(v.score);
end
end
