function report = importStackRegistration(S, stackFile, options)
% IMPORTSTACKREGISTRATION - Import the depth, offset and drift of each recording of an analyzetpstack stack
%
% REPORT = IMPORTSTACKREGISTRATION(S, STACKFILE, ...)
%
% For each recording (test directory) of the analyzetpstack file STACKFILE
% (for example '/data/2006-11-30/analysis/scratch/site1.stack'), writes one
% 'imageFieldRegistration' document to the ndi.session.dir S with:
%
%   - the depth that was entered for the recording in analyzetpstack;
%   - the x/y offset of its imaging location in the stack (the offset of the
%     reference recording of that location; ANALYZETPSTACK_GETXYOFFSET);
%   - the drift of its first frame (the 'driftcorrect' file of the recording;
%     ANALYZETPSTACK_GETDIRDRIFT).
%
% The outlines of the cells ('imageROI' documents) of a recording include its
% offset and initial drift. So a cell at X in a recording is at
% X - initial_drift_x in the first frame of the recording, and at
% X - initial_drift_x - offset_x in the coordinates of the stack.
%
% Recordings that already have such a document are skipped unless
% 'Overwrite' is true. Depths are recorded in micrometers, the convention of
% the lab; the stack file does not name the units.
%
% REPORT is a table with one row per recording, with the variables
% 'epochid', 'referenceEpochid', 'depth', 'offsetX', 'offsetY',
% 'initialDriftX', 'initialDriftY', 'hasDriftCorrection' and 'status'
% ("made", "exists" or "no probe").
%
% This function requires vhlab-TwoPhoton-matlab on the Matlab path.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'Overwrite' (false)   | Replace documents that are already there.          |
% | 'Verbose' (true)      | Show the report on the command line.               |
% |-----------------------|----------------------------------------------------|
%
% See also: ndi.setup.conv.vhlab.twophoton.importStackROIs

    arguments
        S (1,1) ndi.session.dir
        stackFile (1,:) char {mustBeFile}
        options.Overwrite (1,1) logical = false
        options.Verbose (1,1) logical = true
    end

    if isempty(which('analyzetpstack_getxyoffset')) || isempty(which('analyzetpstack_getdirdrift'))
        error('ndi:setup:conv:vhlab:twophoton:importStackRegistration:MissingTwoPhoton', ...
            'analyzetpstack_getxyoffset and analyzetpstack_getdirdrift (vhlab-TwoPhoton-matlab) must be on the path.');
    end

    sessionPath = S.getpath();
    tpstack = load(stackFile, '-mat');
    [~, stackName] = fileparts(stackFile);
    % a stand-in for the userdata of the analyzetpstack window
    ud = struct('ds', dirstruct(sessionPath), 'slicelist', tpstack.slicelist);

    n = numel(tpstack.slicelist);
    epochid = strings(n,1); referenceEpochid = strings(n,1); depth = NaN(n,1);
    offsetX = NaN(n,1); offsetY = NaN(n,1); initialDriftX = NaN(n,1); initialDriftY = NaN(n,1);
    hasDriftCorrection = false(n,1); status = strings(n,1);
    newDocs = {};

    for i = 1:n
        dirname = strtrim(tpstack.slicelist(i).dirname);
        epochid(i) = string(dirname);
        d = tpstack.slicelist(i).depth;
        if ischar(d) || isstring(d)
            d = str2double(d);
        end
        if isempty(d)
            d = NaN;
        end
        depth(i) = d(1);
        referenceEpochid(i) = string(strtrim(analyzetpstack_getrefdirname(ud, dirname)));
        xyoffset = analyzetpstack_getxyoffset(ud, dirname);
        offsetX(i) = xyoffset(1);
        offsetY(i) = xyoffset(2);

        % is there a drift correction? (analyzetpstack_getdirdrift warns and gives 0 if not)
        acq = dir(fullfile(sessionPath, [dirname '-*']));
        acq = sort({acq([acq.isdir]).name});
        hasDriftCorrection(i) = ~isempty(acq) && isfile(fullfile(sessionPath, acq{1}, 'driftcorrect'));
        drift = [0 0];
        if hasDriftCorrection(i)
            drift = analyzetpstack_getdirdrift(ud, dirname);
        end
        initialDriftX(i) = drift(1);
        initialDriftY(i) = drift(2);

        refStruct = vlt.file.loadStructArray(fullfile(sessionPath, dirname, 'reference.txt'));
        p = S.getprobes('name', refStruct(1).name, 'reference', refStruct(1).ref, 'type', 'two-photon-imaging');
        if numel(p) ~= 1
            status(i) = "no probe";
            continue;
        end
        old = S.database_search(ndi.query('', 'isa', 'imageFieldRegistration') & ...
            ndi.query('', 'depends_on', 'image_element_id', p{1}.id()) & ...
            ndi.query('epochid.epochid', 'exact_string', dirname));
        if ~isempty(old)
            if ~options.Overwrite
                status(i) = "exists";
                continue;
            end
            S.database_rm(old);
        end
        doc = S.newdocument('imageFieldRegistration', ...
            'imageFieldRegistration.group_name', stackName, ...
            'imageFieldRegistration.reference_epochid', char(referenceEpochid(i)), ...
            'imageFieldRegistration.depth', depth(i), ...
            'imageFieldRegistration.depth_units', 'micrometer', ...
            'imageFieldRegistration.offset_x', offsetX(i), ...
            'imageFieldRegistration.offset_y', offsetY(i), ...
            'imageFieldRegistration.initial_drift_x', initialDriftX(i), ...
            'imageFieldRegistration.initial_drift_y', initialDriftY(i), ...
            'imageFieldRegistration.has_drift_correction', double(hasDriftCorrection(i)), ...
            'imageFieldRegistration.coord_units', 'pixel', ...
            'epochid.epochid', dirname);
        doc = doc.set_dependency_value('image_element_id', p{1}.id());
        newDocs{end+1} = doc; %#ok<AGROW>
        status(i) = "made";
    end

    if ~isempty(newDocs)
        S.database_add(newDocs);
    end

    report = table(epochid, referenceEpochid, depth, offsetX, offsetY, initialDriftX, initialDriftY, ...
        hasDriftCorrection, status);
    if options.Verbose
        disp(report);
    end
end
