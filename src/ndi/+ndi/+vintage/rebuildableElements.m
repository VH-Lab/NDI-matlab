function [docs, left, report] = rebuildableElements(S, docs, options)
%REBUILDABLEELEMENTS The v2 element entities whose class can be rebuilt.
%
%   [DOCS, LEFT] = ndi.vintage.rebuildableElements(SESSION, DOCS) keeps, of
%   DOCS (a column cell of ndi.document, as ndi.vintage.elementSubjectDocs
%   returns), those whose `ndi_element_class` ndi.vintage.elementFields can
%   give: rebuilt from the entity type and device kind, or read from an
%   "ndi element class" assertion where one is present. LEFT holds the ids
%   of the others, and a warning (NDI:vintage:elementClassNotRebuilt) names
%   them and their types.
%
%   [DOCS, LEFT, REPORT] = ... also returns what was examined and left out,
%   denominator first:
%       elements_examined     numel(DOCS) as given
%       devices_examined      of those, the entities of type device
%       left_out              numel(LEFT)
%       devices_no_probetype  of the devices, those left out: a linked
%                             device whose v1 type has no row in
%                             probetype2object.json (or that has no type)
%       types                 struct array (type, count): the left-out
%                             devices by their v1 type, in first-seen order
%                             ('' is a device with no type)
%   Every field is present, 0 or empty, when nothing is left out.
%
%   [...] = ndi.vintage.rebuildableElements(SESSION, DOCS, 'Warn', false)
%   does not raise the warning (ndi.vintage.probeTypeCensus, which reports
%   the count instead). Turning the warning off would not do: MATLAB still
%   records a disabled warning as the last warning (lastwarn).
%
%   Decided by Jess Haley, 2026-10-27 [ndi element class not kept]: "an
%   element whose class cannot be rebuilt that way is brought to the team".
%   Such an element (an entity with a recording or a wiring relation whose
%   type has no row in probetype2object.json) is not constructed by
%   getprobes / getelements, which would otherwise stop at it; the warning
%   is how it is brought up at read time. Jess Haley, 2026-11-30 ("B. A",
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [devices with no
%   probetype row are counted]): such a device is also counted in the
%   migration report, how many and which types, devices examined first
%   (ndi.vintage.probeTypeCensus, ndi.vintage.epochIndexBuild,
%   ndi.migrate.local). A row is added to probetype2object.json only when a
%   dataset has one. Whether it should be skipped is Proposed (not decided).
%
%   See also ndi.vintage.elementClassOfKind, ndi.session/getprobes,
%   ndi.vintage.probeTypeCensus.

arguments
    S
    docs
    options.Warn (1,1) logical = true
end

left = {};
report = struct('elements_examined', numel(docs), 'devices_examined', 0, ...
    'left_out', 0, 'devices_no_probetype', 0, ...
    'types', struct('type', {}, 'count', {}));
if isempty(docs)
    return;
end
keep = true(size(docs));
for k = 1:numel(docs)
    isDevice = strcmp(ndi.vintage.elementEntityType(docs{k}), 'device');
    report.devices_examined = report.devices_examined + isDevice;
    f = ndi.vintage.elementFields(docs{k}, S);
    if isempty(f.ndi_element_class)
        keep(k) = false;
        left{end+1} = char(docs{k}.id()); %#ok<AGROW>
        if isDevice
            report.devices_no_probetype = report.devices_no_probetype + 1;
            t = char(f.type);
            i = find(strcmp({report.types.type}, t), 1);
            if isempty(i)
                report.types(end+1) = struct('type', t, 'count', 1);
            else
                report.types(i).count = report.types(i).count + 1;
            end
        end
    end
end
report.left_out = numel(left);
docs = docs(keep);
if ~isempty(left) && options.Warn
    warning('NDI:vintage:elementClassNotRebuilt', ...
        ['%d element(s) recognised by their links have a class that cannot be ' ...
         'rebuilt from their entity type and device kind, and no "ndi element ' ...
         'class" assertion; they are left out ([ndi element class not kept]); ' ...
         'of %d device(s) examined, %d have a type with no probetype2object.json ' ...
         'row (%s): %s'], ...
        numel(left), report.devices_examined, report.devices_no_probetype, ...
        ndi.vintage.probeTypeCensus('text', report.types), strjoin(left, ', '));
end
end
