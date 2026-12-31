function varargout = folderLayout(action, varargin)
%FOLDERLAYOUT Where a template's CSV goes in a template folder, and which template a CSV is.
%
%   [SUB, STEM] = ndi.v2.writer.folderLayout('file', SPEC, LABEL)
%   SPEC = ndi.v2.writer.folderLayout('spec', SUB, STEM, COLUMNS)
%   SUBS = ndi.v2.writer.folderLayout('folders')
%
%   [The template folder on disk] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27;
%   VH-Lab/NDI-matlab#1509): "a template folder is one CSV per template
%   under `entities/`, `statements/` and `relations/`; `<table>.<list>.csv`
%   for a list sheet (conditions and the like), mirroring the writer's
%   input sheets (`readInput.m`); one `wiring.csv`; array side files under
%   `data/`; converted files in a separate `derived/` folder beside it".
%
%   Builder's choices (the decision does not say how a CSV names its
%   template, and was made before the further kinds of [the writer's
%   further kinds]):
%     * A table's file name (its STEM, no '.') names its template, so the
%       folder needs no other file:
%         entities/<entity type>.csv            ndi.v2.writer.kindSpec('entity', TYPE)
%                                               (entity.csv: entity_type columns)
%         statements/<direction>__<value kind>[__<variable>].csv
%                                               ('statement', DIRECTION, VALUEKIND,
%                                               'Variable', VARIABLE); a named
%                                               calculator that carries its own
%                                               value is <direction>.csv
%         relations/<relation>.csv              'relation' or, when RELATION is
%                                               one of undirected_relation's
%                                               terms, 'undirected_relation'
%                                               (relation.csv: relation columns)
%       A type, direction, value kind, relation or variable is written by
%       its exact name. The further kinds have folders of their own, each
%       file one table of that kind with a free STEM: times/
%       (time_reference), methods/, coordinate_systems/,
%       clock_alignments/.
%     * A statement table whose header has `@data` (or `@fill_value`) is
%       read with the `@data` column (kindSpec 'Data', true).
%   LABEL (for 'file') is the stem of a further kind's table (default: the
%   kind's name). A name that holds '.', '/', '\', ':', '*', '?', '"', '<',
%   '>', '|' or '__' (but between a statement's parts) cannot be a stem and
%   is refused (ndi:v2:writer:badStem).
%
%   See also ndi.v2.writer.readFolder, ndi.v2.writer.writeFolder.

switch action
    case 'file'
        [varargout{1}, varargout{2}] = fileOf(varargin{:});
    case 'spec'
        varargout{1} = specOf(varargin{:});
    case 'folders'
        varargout{1} = folders();
    otherwise
        error('ndi:v2:writer:folderLayout', 'folderLayout takes ''file'', ''spec'' or ''folders''.');
end
end

function f = folders()
% subfolder, kind
f = {'entities', 'entity'; 'statements', 'statement'; 'relations', 'relation'; ...
    'times', 'time_reference'; 'methods', 'method'; 'coordinate_systems', 'coordinate_system'; ...
    'clock_alignments', 'clock_alignment'};
end

function [sub, stem] = fileOf(spec, label)
if nargin < 2
    label = '';
end
f = folders();
kind = spec.kind;
if strcmp(kind, 'undirected_relation')
    kind = 'relation';
end
sub = f{strcmp(f(:, 2), kind), 1};
switch spec.kind
    case 'entity'
        stem = fixedName(spec, 'entity_type', 'entity');
    case 'statement'
        parts = {spec.className, spec.valueKind};
        v = fixedName(spec, 'variable', '');
        if ~isempty(v)
            parts{end+1} = v;
        end
        for k = 1:numel(parts)
            checkStem(parts{k}, true);
        end
        if isempty(spec.valueKind) && isempty(v)
            stem = spec.className;
        else
            stem = strjoin(parts, '__');
        end
        return;
    case 'relation'
        stem = fixedName(spec, 'relation', 'relation');
    case 'undirected_relation'
        stem = fixedName(spec, 'relation', 'undirected_relation');
    otherwise
        stem = label;
        if isempty(stem)
            stem = spec.kind;
        end
end
checkStem(stem, false);
end

function n = fixedName(spec, path, default)
n = default;
at = find(strcmp({spec.fixed.path}, path), 1);
if ~isempty(at) && isstruct(spec.fixed(at).value)
    n = char(spec.fixed(at).value.name);
    if isempty(n)
        n = char(spec.fixed(at).value.node);
    end
end
end

function checkStem(s, isPart)
bad = '.\/:*?"<>|';
if isempty(s) && isPart
    return;
end
if isempty(s) || any(ismember(s, bad)) || contains(s, '__')
    error('ndi:v2:writer:badStem', ['"%s" cannot name a template file: a name holds none of ' ...
        '%s and no "__" (ndi.v2.writer.folderLayout).'], s, bad);
end
end

function spec = specOf(sub, stem, columns)
if nargin < 3
    columns = {};
end
f = folders();
at = find(strcmp(f(:, 1), sub), 1);
if isempty(at)
    error('ndi:v2:writer:badFolder', '"%s" is not a folder of a template folder (%s).', ...
        sub, strjoin(f(:, 1)', ', '));
end
kind = f{at, 2};
switch kind
    case 'entity'
        if strcmp(stem, 'entity')
            spec = ndi.v2.writer.kindSpec('entity');
        else
            spec = ndi.v2.writer.kindSpec('entity', stem);
        end
    case 'statement'
        p = strsplit(stem, '__');
        if numel(p) > 3
            error('ndi:v2:writer:badStem', ['statements/%s.csv: a statement table is named ' ...
                '<direction>__<value kind>[__<variable>].'], stem);
        end
        p(end+1:3) = {''};
        data = any(ismember({'@data', '@fill_value'}, columns));
        spec = ndi.v2.writer.kindSpec('statement', p{1}, p{2}, 'Variable', p{3}, 'Data', data);
    case 'relation'
        if strcmp(stem, 'relation')
            spec = ndi.v2.writer.kindSpec('relation');
        elseif strcmp(stem, 'undirected_relation')
            spec = ndi.v2.writer.kindSpec('undirected_relation');
        else
            try
                spec = ndi.v2.writer.kindSpec('relation', stem);
            catch err
                if ~strcmp(err.identifier, 'ndi:v2:writer:unknownTerm')
                    rethrow(err);
                end
                spec = ndi.v2.writer.kindSpec('undirected_relation', stem);
            end
        end
    otherwise
        spec = ndi.v2.writer.kindSpec(kind);
end
end
