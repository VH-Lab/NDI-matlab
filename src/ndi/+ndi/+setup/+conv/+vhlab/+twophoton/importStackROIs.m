function [elementNames, report] = importStackROIs(S, stackFile, options)
% IMPORTSTACKROIS - Import the cells of an analyzetpstack stack as ROI elements
%
% [ELEMENTNAMES, REPORT] = IMPORTSTACKROIS(S, STACKFILE, ...)
%
% Imports the cells of the analyzetpstack file STACKFILE (for example
% '/data/2006-11-30/analysis/scratch/site1.stack') into the ndi.session.dir S.
% The session must have been set up with ndi.setup.fitzpatricklab or
% ndi.setup.vhlab, so that it has a two-photon imaging probe for each
% reference location (the name and reference in the 'reference.txt' file of
% each test directory).
%
% For each cell of the stack this function creates:
%
%   1. One ndi.element.timeseries of type 'roi' named 'cell_INDEX_ref_DIRNAME'
%      (the analyzetpstack name 'cell INDEX ref DIRNAME' with underscores),
%      with reference INDEX, built on the imaging probe where the cell was
%      drawn.
%   2. One epoch of that element for each recording (test directory) in which
%      the cell is present and for which raw data were saved by analyzetpstack
%      (the file STACK_DIRNAME_raw). The data are the raw fluorescence of the
%      cell. The saved times are in the units of the stimulus clock; they are
%      converted to the units of the microscope's clock with the file
%      'vhprairieview2vhvis_spike2time.txt' written by
%      ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles.
%   3. One 'imageROI' document for each recording at the reference location of
%      the cell, with the outline, pixel indexes and presence of the cell in
%      that recording. A cell that the user moved or marked as not present in a
%      later recording therefore has a different 'imageROI' document for each
%      recording.
%
% Cells that already have an element of type 'roi' with the same name in the
% session are skipped, so the function can be run again safely.
%
% ELEMENTNAMES is a cell array of the names of the elements that were made.
% REPORT is a table with one row per cell and recording, with the variables
% 'elementName', 'epochid', 'present', and 'hasData'.
%
% This function requires vhlab-TwoPhoton-matlab (tpStackCellInfo,
% tpStackSavedFilenames) on the Matlab path.
%
% This function takes name/value pairs that modify its behavior:
% |-----------------------|----------------------------------------------------|
% | 'ImageSize' ([])      | The size [rows columns] of the frames, recorded in |
% |                       | the 'imageROI' documents.                          |
% | 'Epochs' ({})         | Only import recordings (test directories) with     |
% |                       | these names. Default is all of the stack. Cells    |
% |                       | with no recording among them are not imported.     |
% | 'FillMissingFrameTimes' (false) | The saved analysis can have frames with  |
% |                       | no time (NaN), for example if part of a recording  |
% |                       | was not analyzed. If false, those frames are left  |
% |                       | out, as in the original analysis. If true, their   |
% |                       | times are computed from the recording.             |
% | 'MarkValidIntervals' (false) | For each recording that has frames with no |
% |                       | time in the saved analysis, mark the stretch that  |
% |                       | does have times as the valid interval of that      |
% |                       | recording on its imaging probe (a 'valid_interval' |
% |                       | document of ndi.app.markgarbage). ROI elements     |
% |                       | inherit it from the probe. Only frames that have   |
% |                       | no time in any cell count. Valid intervals that    |
% |                       | are already on those probes are removed first.     |
% | 'Verbose' (true)      | Report progress on the command line.               |
% |-----------------------|----------------------------------------------------|
%
% See also: ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles, tpStackCellInfo

    arguments
        S (1,1) ndi.session.dir
        stackFile (1,:) char {mustBeFile}
        options.ImageSize double = []
        options.Epochs cell = {}
        options.FillMissingFrameTimes (1,1) logical = false
        options.MarkValidIntervals (1,1) logical = false
        options.Verbose (1,1) logical = true
    end

    if isempty(which('tpStackCellInfo')) || isempty(which('tpStackSavedFilenames'))
        error('ndi:setup:conv:vhlab:twophoton:importStackROIs:MissingTwoPhoton', ...
            'tpStackCellInfo and tpStackSavedFilenames (vhlab-TwoPhoton-matlab) must be on the path.');
    end

    syncFilename = 'vhprairieview2vhvis_spike2time.txt';
    sessionPath = S.getpath();

    cells = tpStackCellInfo(stackFile, sessionPath);

    % --- information about each recording: probe, time conversion, raw data ---

    recNames = {};
    for i = 1:numel(cells)
        recNames = union(recNames, {cells(i).recordings.dirname});
    end
    recNames = union(recNames, {cells.dirname});
    rec = struct('probe', {}, 'shift', {}, 'scale', {}, 'raw', {});
    validRange = containers.Map('KeyType', 'char', 'ValueType', 'any'); % recording -> [t0 t1], microscope clock
    recMap = containers.Map('KeyType', 'char', 'ValueType', 'double');
    for k = 1:numel(recNames)
        recMap(recNames{k}) = k;
        refStruct = vlt.file.loadStructArray(fullfile(sessionPath, recNames{k}, 'reference.txt'));
        p = S.getprobes('name', refStruct(1).name, 'reference', refStruct(1).ref);
        if numel(p) ~= 1
            error('ndi:setup:conv:vhlab:twophoton:importStackROIs:NoProbe', ...
                'Expected 1 probe named %s with reference %d for %s but found %d.', ...
                refStruct(1).name, refStruct(1).ref, recNames{k}, numel(p));
        end
        rec(k).probe = p{1};
        rec(k).shift = NaN;
        rec(k).scale = NaN;
        acq = dir(fullfile(sessionPath, [recNames{k} '-*']));
        acq = sort({acq([acq.isdir]).name});
        if ~isempty(acq) && isfile(fullfile(sessionPath, acq{1}, syncFilename))
            v = load(fullfile(sessionPath, acq{1}, syncFilename), '-ascii');
            rec(k).shift = v(1);
            rec(k).scale = v(2);
        end
        rec(k).raw = [];
        if isempty(options.Epochs) || any(strcmp(recNames{k}, options.Epochs))
            [~, rawFile] = tpStackSavedFilenames(stackFile, recNames{k}, sessionPath);
            if ~isempty(rawFile)
                rec(k).raw = load(rawFile, '-mat');
                % Was part of the recording left out of the analysis? Then there
                % are frames that have no time in any cell. (Single cells can
                % also lack times for some frames; that is not an exclusion.)
                numSamples = cellfun(@numel, rec(k).raw.t);
                if ~isempty(numSamples) && all(numSamples == numSamples(1)) && ~isnan(rec(k).scale)
                    allT = NaN(numSamples(1), numel(rec(k).raw.t));
                    for c = 1:numel(rec(k).raw.t)
                        allT(:,c) = rec(k).raw.t{c}(:);
                    end
                    frameKnown = any(~isnan(allT), 2);
                    if any(frameKnown) && any(~frameKnown)
                        v = [min(allT(:), [], 'omitnan') max(allT(:), [], 'omitnan')];
                        validRange(recNames{k}) = (v - rec(k).shift) / rec(k).scale;
                        if options.Verbose
                            fprintf('%s: %d of %d frames have no time in any cell (left out of the original analysis).\n', ...
                                recNames{k}, sum(~frameKnown), numel(frameKnown));
                        end
                    end
                end
            end
        end
    end

    % --- build the specifications of the elements, grouped by imaging probe ---

    elementNames = cell(1, numel(cells));
    rElement = strings(0,1); rEpoch = strings(0,1); rPresent = []; rHasData = [];
    homeRec = zeros(1, numel(cells));
    specs = struct('name', {}, 'reference', {}, 'type', {}, 'epochs', {}, 'extra_documents', {}, 'probe_id', {});

    frameTimeCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
    reportedNaN = containers.Map('KeyType', 'char', 'ValueType', 'logical');

    existingDocs = S.database_search(ndi.query('', 'isa', 'element') & ...
        ndi.query('element.type', 'exact_string', 'roi'));
    existingNames = cellfun(@(d) d.document_properties.element.name, existingDocs, 'UniformOutput', false);
    isNew = true(1, numel(cells));

    for i = 1:numel(cells)
        elementNames{i} = strrep(cells(i).name, ' ', '_');
        homeRec(i) = recMap(cells(i).dirname);
        if any(strcmp(elementNames{i}, existingNames))
            isNew(i) = false; % already imported; do not make it again
        end
        probeHere = rec(homeRec(i)).probe;
        epochs = struct('epoch_id', {}, 'epoch_clock', {}, 't0_t1', {}, 'timepoints', {}, 'datapoints', {});
        docs = {};
        for j = 1:numel(cells(i).recordings)
            r = cells(i).recordings(j);
            if ~isempty(options.Epochs) && ~any(strcmp(r.dirname, options.Epochs))
                continue;
            end
            k = recMap(r.dirname);
            hasData = false;
            if r.present && ~isempty(rec(k).raw)
                index = find(strcmp(cells(i).name, rec(k).raw.listofcellnames), 1);
                if ~isempty(index)
                    if isnan(rec(k).scale)
                        error('ndi:setup:conv:vhlab:twophoton:importStackROIs:NoSync', ...
                            ['No ' syncFilename ' for ' r.dirname '; run ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles first.']);
                    end
                    t = (rec(k).raw.t{index}(:) - rec(k).shift) / rec(k).scale; % microscope clock
                    d = rec(k).raw.data{index}(:);
                    if any(isnan(t)) && ~options.FillMissingFrameTimes && options.Verbose && ~isKey(reportedNaN, r.dirname)
                        reportedNaN(r.dirname) = true;
                        fprintf(['%s: some cells have frames with no time in the raw data, which are left out ' ...
                            '(first such cell: %s, %d of %d frames).\n'], ...
                            r.dirname, cells(i).name, sum(isnan(t)), numel(t));
                    end
                    if any(isnan(t)) && options.FillMissingFrameTimes
                        % The saved analysis has frames with no time. Fill them in
                        % from the frame times of the recording, if they can be read.
                        if ~isKey(frameTimeCache, r.dirname)
                            frameTimeCache(r.dirname) = frameTimesOnStimulusClock(fullfile(sessionPath, r.dirname));
                            if options.Verbose
                                if isempty(frameTimeCache(r.dirname))
                                    fprintf('%s: frames with no time in the raw data are left out.\n', r.dirname);
                                else
                                    fprintf('%s: some cells have frames with no time in the raw data; filling them in.\n', r.dirname);
                                end
                            end
                        end
                        tFrame = (frameTimeCache(r.dirname) - rec(k).shift) / rec(k).scale;
                        known = ~isnan(t);
                        if numel(tFrame) == numel(t) && any(known)
                            % each cell is sampled at a fixed delay after the frame starts
                            delay = median(t(known) - tFrame(known));
                            t(~known) = tFrame(~known) + delay;
                        end
                    end
                    good = ~isnan(t); % frames without a time cannot be placed
                    t = t(good);
                    d = d(good);
                    if ~isempty(t)
                        epochs(end+1) = struct('epoch_id', r.dirname, 'epoch_clock', 'dev_local_time', ...
                            't0_t1', [min(t) max(t)], 'timepoints', t, ...
                            'datapoints', d); %#ok<AGROW>
                        hasData = true;
                    end
                end
            end
            roiDoc = S.newdocument('imageROI', ...
                'imageROI.label', cells(i).name, ...
                'imageROI.present', double(r.present), ...
                'imageROI.n_vertices', numel(r.xi), ...
                'imageROI.vertices_x', r.xi(:), ...
                'imageROI.vertices_y', r.yi(:), ...
                'imageROI.centroid_x', r.x, ...
                'imageROI.centroid_y', r.y, ...
                'imageROI.pixel_indexes', r.pixelinds(:), ...
                'imageROI.image_size', options.ImageSize, ...
                'epochid.epochid', r.dirname);
            roiDoc = roiDoc.set_dependency_value('image_element_id', rec(k).probe.id());
            docs{end+1} = roiDoc; %#ok<AGROW>
            rElement(end+1,1) = string(elementNames{i}); %#ok<AGROW>
            rEpoch(end+1,1) = string(r.dirname); %#ok<AGROW>
            rPresent(end+1,1) = r.present; %#ok<AGROW>
            rHasData(end+1,1) = hasData; %#ok<AGROW>
        end
        if isempty(docs)
            isNew(i) = false; % no recording of this cell was requested
        end
        specs(i).name = elementNames{i};
        specs(i).reference = cells(i).index;
        specs(i).type = 'roi';
        specs(i).epochs = epochs;
        specs(i).extra_documents = docs;
        specs(i).probe_id = probeHere.id();
    end

    report = table(rElement, rEpoch, rPresent, rHasData, ...
        'VariableNames', {'elementName', 'epochid', 'present', 'hasData'});

    if options.MarkValidIntervals
        garbageApp = ndi.app.markgarbage(S);
        % start from a clean slate on the probes of the recordings that were read
        clearedIds = {};
        for k = 1:numel(rec)
            if ~isempty(rec(k).raw) && ~any(strcmp(rec(k).probe.id(), clearedIds))
                garbageApp.clearvalidinterval(rec(k).probe);
                clearedIds{end+1} = rec(k).probe.id(); %#ok<AGROW>
            end
        end
        marked = keys(validRange);
        for m = 1:numel(marked)
            probeHere = rec(recMap(marked{m})).probe;
            v = validRange(marked{m});
            timeref = ndi.time.timereference(probeHere, ndi.time.clocktype('dev_local_time'), marked{m}, 0);
            garbageApp.markvalidinterval(probeHere, v(1), timeref, v(2), timeref); % does nothing if already marked
            if options.Verbose
                fprintf('%s: marked %.3f to %.3f s (microscope clock) as the valid interval on %s.\n', ...
                    marked{m}, v(1), v(2), probeHere.elementstring());
            end
        end
    end

    specs = specs(isNew);
    homeRec = homeRec(isNew);
    elementNames = elementNames(isNew);
    if isempty(specs)
        return;
    end

    probeIds = {specs.probe_id};
    [uniqueProbeIds, ~, group] = unique(probeIds);
    specs = rmfield(specs, 'probe_id');
    for g = 1:numel(uniqueProbeIds)
        members = find(group == g);
        probeHere = rec(homeRec(members(1))).probe;
        if options.Verbose
            fprintf('Adding %d ROI elements to probe %s...\n', numel(members), probeHere.elementstring());
        end
        ndi.element.timeseries.addMultiple(S, probeHere, specs(members), ...
            'element_class', 'ndi.element.timeseries');
    end
end

function t = frameTimesOnStimulusClock(testDir)
% FRAMETIMESONSTIMULUSCLOCK - the time of each frame of a recording, or [] if not available
    t = [];
    if isempty(which('tpcorrecttptimes')) || isempty(which('tpdirnames')) || isempty(which('tpreadconfig'))
        return;
    end
    try
        acqPaths = tpdirnames(testDir);
        params = cell(1, numel(acqPaths));
        for a = 1:numel(acqPaths)
            params{a} = tpreadconfig(acqPaths{a});
        end
        t = tpcorrecttptimes(params, testDir);
        t = t(:);
    catch
        t = [];
    end
end
