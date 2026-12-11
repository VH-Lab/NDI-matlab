function [T, probes] = roiElement(S)
% ROIELEMENT - The ROI elements of a session and the imaging probe each one is on
%
% [T, PROBES] = ndi.fun.docTable.roiElement(S)
%
% PROBES is a cell array of the two-photon imaging probes of the ndi.session
% S. T has one row for each element of type 'roi' that is built on one of
% them, with the variables 'elementId', 'elementName', 'probeIndex' (the
% index of its probe in PROBES) and 'subjectId'.

    arguments
        S (1,1)
    end

    probes = S.getprobes('type', 'two-photon-imaging');
    probeIds = cellfun(@(p) p.id(), probes, 'UniformOutput', false);
    docs = S.database_search(ndi.query('', 'isa', 'element') & ...
        ndi.query('element.type', 'exact_string', 'roi'));
    elementId = strings(0,1); elementName = strings(0,1); probeIndex = zeros(0,1); subjectId = strings(0,1);
    for i = 1:numel(docs)
        k = find(strcmp(ndi.fun.doc.dependencyValue(docs{i}, 'underlying_element_id'), probeIds), 1);
        if ~isempty(k)
            elementId(end+1,1) = string(docs{i}.id()); %#ok<AGROW>
            elementName(end+1,1) = string(docs{i}.document_properties.element.name); %#ok<AGROW>
            probeIndex(end+1,1) = k; %#ok<AGROW>
            subjectId(end+1,1) = string(ndi.fun.doc.dependencyValue(docs{i}, 'subject_id')); %#ok<AGROW>
        end
    end
    T = table(elementId, elementName, probeIndex, subjectId);
end
