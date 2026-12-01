function [rows, measured] = bathUnmappedChemicals(v1Body)
%BATHUNMAPPEDCHEMICALS The mixture chemicals of a v1 stimulus_bath that no table maps and the registry does not hold.
%
%   [ROWS, MEASURED] = ndi.migrate.internal.bathUnmappedChemicals(V1BODY)
%   reads the bath's `stimulus_bath.mixture_table` (a CSV with the header
%   ontologyName,name,value,ontologyUnit,unitName, names possibly quoted) and
%   returns, as 'name (node)', each ingredient row's chemical that is in
%   neither of DID-matlab's did2.convert.bathTermCorrections tables and is
%   not a registered term. MEASURED is false when the schema in use has no
%   term registry (did2.schema.termIndex `present` false): then nothing can
%   be checked, and ROWS is {} ("not measured", never "none").
%
%   Decided by Jess Haley, 2026-11-30 [NDI's bath converter carries an
%   unmapped chemical] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#486): a bath with a chemical that is not a ChEBI-mapped
%   NCIm node, not one of the registered NCIm-only nodes, and not already a
%   registered term is carried whole as v1 by ndi.migrate.local, as DID-matlab
%   did2.convert.resolveDeferredBaths carries it (its term check refuses the
%   chemical; carry-180).
%
%   A row is read as ndi.migrate.internal.stimulusBathToBath reads it: a row
%   with neither node nor name is skipped, and a pH, osm or osmolarity row
%   with a finite number is the formulation's own field, not a chemical. A
%   ChEBI-mapped NCIm node (the CHEMICALS table) is mapped whatever the
%   registry holds; any other chemical is written as
%   bathTermCorrections('chemical', ...) gives it (an NCIm-only node under
%   the registry's name for it) and is checked with did2.schema.termRegistered,
%   the check DID-matlab's builder makes (did2.build checkTerm).
%
%   See also ndi.migrate.local, ndi.migrate.internal.stimulusBathToBath,
%            ndi.migrate.internal.bathUnreadUnitRows,
%            did2.convert.bathTermCorrections, did2.schema.termRegistered.

rows = {};
measured = false;
ix = did2.schema.termIndex();
if ~(isstruct(ix) && isfield(ix, 'present') && ix.present)
    return;
end
measured = true;
if ~(isstruct(v1Body) && isfield(v1Body, 'stimulus_bath') && isstruct(v1Body.stimulus_bath) ...
        && isfield(v1Body.stimulus_bath, 'mixture_table'))
    return;
end
raw = v1Body.stimulus_bath.mixture_table;
if ~(ischar(raw) || (isstring(raw) && isscalar(raw)))
    return;
end
T = did2.convert.bathTermCorrections('tables');
mappedKeys = cellfun(@keyOf, {T.chemicals.v1_node}, 'UniformOutput', false);
lines = regexp(char(raw), '\r?\n', 'split');
for i = 1:numel(lines)
    line = strtrim(lines{i});
    if isempty(line); continue; end
    cols = csvFields(line);
    if numel(cols) < 5 || isempty(cols{1}); continue; end
    if strcmpi(cols{1}, 'ontologyName'); continue; end      % the header row
    node = strtrim(cols{1});
    name = strtrim(cols{2});
    if isempty(node) && isempty(name); continue; end
    value = str2double(cols{3});
    if any(strcmpi(name, {'pH', 'osm', 'osmolarity'})) && isfinite(value)
        continue;      % the formulation's own ph / osmolarity
    end
    if ~isempty(regexp(node, ':.+$', 'once')) && any(strcmp(keyOf(node), mappedKeys))
        continue;      % a ChEBI-mapped NCIm node ([bath chemicals take ChEBI])
    end
    t = did2.convert.bathTermCorrections('chemical', node, name);
    if ~did2.schema.termRegistered(struct('node', char(t.node), 'name', char(t.name)), ix)
        rows{end+1} = sprintf('%s (%s)', name, node); %#ok<AGROW>
    end
end
end

function k = keyOf(node)
node = strtrim(char(node));
try
    k = char(did2.schema.curieKey(node));
catch
    k = lower(node);
end
end

function cols = csvFields(line)
% split one CSV line on commas outside double quotes ("" inside is one ")
cols = {};
cur = '';
inQuote = false;
k = 1;
while k <= numel(line)
    ch = line(k);
    if inQuote
        if ch == '"'
            if k < numel(line) && line(k + 1) == '"'
                cur(end+1) = '"'; %#ok<AGROW>
                k = k + 1;
            else
                inQuote = false;
            end
        else
            cur(end+1) = ch; %#ok<AGROW>
        end
    elseif ch == '"'
        inQuote = true;
    elseif ch == ','
        cols{end+1} = strtrim(cur); %#ok<AGROW>
        cur = '';
    else
        cur(end+1) = ch; %#ok<AGROW>
    end
    k = k + 1;
end
cols{end+1} = strtrim(cur);
end
