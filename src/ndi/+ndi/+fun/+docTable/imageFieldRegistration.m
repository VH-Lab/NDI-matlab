function T = imageFieldRegistration(S)
% IMAGEFIELDREGISTRATION - The depth, offset and initial drift of each imaging recording of a session
%
% T = ndi.fun.docTable.imageFieldRegistration(S)
%
% Reads the 'imageFieldRegistration' documents of the ndi.session S. T has
% one row per document, with the variables 'probeId' (the imaging probe),
% 'epochid', 'groupName' (the stack), 'referenceEpochid', 'depth',
% 'offsetX', 'offsetY', 'driftX', 'driftY' (the initial drift) and
% 'hasDriftCorrection'.
%
% A cell at X in the 'imageROI' documents of a recording is at X - driftX in
% the first frame of that recording, and at X - driftX - offsetX in the
% coordinates of the stack.
%
% T has no rows if the session has no such documents, or if the document
% type is not installed.

    arguments
        S (1,1)
    end

    docs = {};
    try
        docs = S.database_search(ndi.query('', 'isa', 'imageFieldRegistration'));
    catch
    end
    n = numel(docs);
    probeId = strings(n,1); epochid = strings(n,1); groupName = strings(n,1);
    referenceEpochid = strings(n,1); depth = NaN(n,1); offsetX = NaN(n,1); offsetY = NaN(n,1);
    driftX = NaN(n,1); driftY = NaN(n,1); hasDriftCorrection = false(n,1);
    for i = 1:n
        r = docs{i}.document_properties.imageFieldRegistration;
        probeId(i) = string(ndi.fun.doc.dependencyValue(docs{i}, 'image_element_id'));
        epochid(i) = string(docs{i}.document_properties.epochid.epochid);
        groupName(i) = string(r.group_name);
        referenceEpochid(i) = string(r.reference_epochid);
        depth(i) = r.depth;
        offsetX(i) = r.offset_x;
        offsetY(i) = r.offset_y;
        driftX(i) = r.initial_drift_x;
        driftY(i) = r.initial_drift_y;
        hasDriftCorrection(i) = logical(r.has_drift_correction);
    end
    T = table(probeId, epochid, groupName, referenceEpochid, depth, offsetX, offsetY, ...
        driftX, driftY, hasDriftCorrection);
end
