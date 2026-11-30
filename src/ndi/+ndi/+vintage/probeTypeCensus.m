function out = probeTypeCensus(varargin)
%PROBETYPECENSUS Count the linked devices whose v1 type has no probetype row.
%
%   R = ndi.vintage.probeTypeCensus(SESSION) reads SESSION's v2 elements as
%   ndi.session/getelements reads them (ndi.vintage.elementSubjectDocs,
%   ndi.vintage.prefetchElementFields, ndi.vintage.rebuildableElements, in
%   one call's scope) and returns, denominator first:
%       sessions_examined     1
%       elements_examined     the v2 elements found (by their links, or by
%                             an "ndi element class" assertion)
%       devices_examined      of those, the entities of type device
%       left_out              the elements whose class cannot be rebuilt
%       devices_no_probetype  of the devices, those left out: their v1
%                             type has no row in probetype2object.json
%       types                 struct array (type, count), the left-out
%                             devices by type ('' is a device with no type)
%   The read-time warning (NDI:vintage:elementClassNotRebuilt) is not
%   raised here (rebuildableElements 'Warn', false): the caller reports the
%   count instead.
%
%   R = ndi.vintage.probeTypeCensus('empty') is the same struct with every
%   count 0 (sessions_examined 0), for a caller to add sessions into.
%   R = ndi.vintage.probeTypeCensus('add', R, R1) adds R1 into R (types
%   merged by name, first-seen order).
%   T = ndi.vintage.probeTypeCensus('text', TYPES) is 'type (n), ...', with
%   '(no type)' for '', or 'none'.
%
%   Jess Haley, 2026-11-30 ("B. A", did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [devices with no probetype
%   row are counted]): a linked device (an element by its links) whose v1
%   type has no row in probetype2object.json, which v1-style getelements
%   leaves out with only a warning, is counted in the migration report: how
%   many, and which types, each with its count, devices examined first.
%   ndi.vintage.epochIndexBuild runs it on each session it opens, and
%   ndi.migrate.local prints and returns the total (RESULT.probeTypes).
%
%   See also ndi.vintage.rebuildableElements, ndi.vintage.elementClassOfKind.

if nargin >= 1 && (ischar(varargin{1}) || (isstring(varargin{1}) && isscalar(varargin{1})))
    switch char(varargin{1})
        case 'empty'
            out = emptyReport();
        case 'add'
            out = addReport(varargin{2}, varargin{3});
        case 'text'
            out = typesText(varargin{2});
        otherwise
            error('NDI:vintage:probeTypeCensus:badAction', ...
                'Unknown action "%s".', char(varargin{1}));
    end
    return;
end

S = varargin{1};
scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
docs = ndi.vintage.elementSubjectDocs(S);
ndi.vintage.prefetchElementFields(S, docs);
% not raised at all ('Warn', false): a warning turned off is still
% recorded as the last warning, so switching it off would not keep the
% census silent (No Cloud run 46465689212)
[~, ~, r] = ndi.vintage.rebuildableElements(S, docs, 'Warn', false);
out = addReport(emptyReport(), r);
out.sessions_examined = 1;
end

function R = emptyReport()
R = struct('sessions_examined', 0, 'elements_examined', 0, ...
    'devices_examined', 0, 'left_out', 0, 'devices_no_probetype', 0, ...
    'types', struct('type', {}, 'count', {}));
end

function R = addReport(R, R1)
for f = {'sessions_examined', 'elements_examined', 'devices_examined', ...
        'left_out', 'devices_no_probetype'}
    if isfield(R1, f{1})
        R.(f{1}) = R.(f{1}) + R1.(f{1});
    end
end
for k = 1:numel(R1.types)
    i = find(strcmp({R.types.type}, R1.types(k).type), 1);
    if isempty(i)
        R.types(end+1) = struct('type', R1.types(k).type, 'count', R1.types(k).count);
    else
        R.types(i).count = R.types(i).count + R1.types(k).count;
    end
end
end

function t = typesText(types)
if isempty(types)
    t = 'none';
    return;
end
parts = cell(1, numel(types));
for k = 1:numel(types)
    name = char(types(k).type);
    if isempty(name)
        name = '(no type)';
    end
    parts{k} = sprintf('%s (%d)', name, types(k).count);
end
t = strjoin(parts, ', ');
end
