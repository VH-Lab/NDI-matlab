function T = imageROI(S, probe, epoch)
% IMAGEROI - The position and outline of the cells of an imaging probe in a recording
%
% T = ndi.fun.docTable.imageROI(S, PROBE, EPOCH)
%
% Reads the 'imageROI' documents of the imaging probe PROBE of the
% ndi.session S. T has one row per ROI element, with the variables
% 'elementId', 'x' and 'y' (the centre, in pixels; x is the column and y is
% the row), 'verticesX' and 'verticesY' (the outline), 'present', and
% 'fromEpoch'. The position is that in the recording EPOCH if the cell has
% an 'imageROI' document for it, and otherwise that in another recording;
% 'fromEpoch' says which.

    arguments
        S (1,1)
        probe (1,1)
        epoch (1,:) char
    end

    docs = S.database_search(ndi.query('', 'isa', 'imageROI') & ...
        ndi.query('', 'depends_on', 'image_element_id', probe.id()));
    row = containers.Map('KeyType', 'char', 'ValueType', 'double');
    elementId = strings(0,1); x = []; y = []; verticesX = {}; verticesY = {};
    present = []; fromEpoch = strings(0,1);
    for i = 1:numel(docs)
        id = ndi.fun.doc.dependencyValue(docs{i}, 'element_id');
        epochHere = docs{i}.document_properties.epochid.epochid;
        if isKey(row, id)
            k = row(id);
            if ~strcmp(epochHere, epoch) || fromEpoch(k) == string(epoch)
                continue; % keep what we have
            end
        else
            k = numel(elementId) + 1;
            row(id) = k;
        end
        r = docs{i}.document_properties.imageROI;
        elementId(k,1) = string(id);
        x(k,1) = r.centroid_x;
        y(k,1) = r.centroid_y;
        verticesX{k,1} = r.vertices_x(:);
        verticesY{k,1} = r.vertices_y(:);
        present(k,1) = r.present;
        fromEpoch(k,1) = string(epochHere);
    end
    T = table(elementId, x, y, verticesX, verticesY, present, fromEpoch);
end
