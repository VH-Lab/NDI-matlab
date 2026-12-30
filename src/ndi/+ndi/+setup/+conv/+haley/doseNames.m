function m = doseNames(spec)
%DOSENAMES The term each formulation or strain key of the Haley spec reads as in a dose.
%
%   M = ndi.setup.conv.haley.doseNames(SPEC) maps each formulation and
%   strain key of the import spec SPEC (import_V2_spec.json, decoded) to the
%   term a dose's variable reads as: a formulation's `type` {node, name}, a
%   strain's {node (WormBase:WBStrain...), name}. It is the 'Names' option
%   of ndi.setup.conv.haley.manipulationDocuments.
%
%   Moved unchanged out of ndi.setup.conv.haley.import_V2 (its local
%   namesOf), so ndi.setup.conv.haley.writerImport gives stage 8 the same
%   names (VH-Lab/NDI-matlab#1463).
%
%   See also ndi.setup.conv.haley.manipulationDocuments, ndi.setup.conv.haley.import_V2.

arguments
    spec (1,1) struct
end
m = containers.Map();
for f = {'formulations', 'strains'}
    if ~isfield(spec, f{1}), continue; end
    e = spec.(f{1});
    if isstruct(e), e = num2cell(e); end
    for k = 1:numel(e)
        x = e{k};
        if isfield(x, 'type') && ~isempty(x.type)
            m(x.key) = asTerm(x.type);
        elseif isfield(x, 'name') && ~isempty(x.name)
            node = '';
            if isfield(x, 'node') && ~isempty(x.node), node = char(x.node); end
            m(x.key) = did2.build.term(node, char(x.name));
        end
    end
end
end

function t = asTerm(v)
% a spec term: {node, name}, or a name alone
arguments
    v
end
if isstruct(v)
    t = did2.build.term(char(v.node), char(v.name));
else
    t = did2.build.term('', char(v));
end
end
