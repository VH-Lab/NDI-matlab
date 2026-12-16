function report = makeStimulusPresentationDocs(S, options)
% MAKESTIMULUSPRESENTATIONDOCS - make stimulus_presentation and control_stimulus_ids documents for a session
%
% REPORT = ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs(S, ...)
%
% Runs the first two steps of the NDI stimulus analysis chain for every
% epoch of the stimulator probe of the session S:
%
%   1. ndi.app.stimulus.decoder/parse_stimuli makes one
%      'stimulus_presentation' document per epoch (the stimulus parameters,
%      the presentation order and the presentation times);
%   2. ndi.app.stimulus.tuning_response/control_stimulus makes one
%      'control_stimulus_ids' document per stimulus_presentation document,
%      naming the control ("blank") presentation that goes with each
%      stimulus presentation.
%
% These are the documents that stimulus_response_scalar and
% stimulus_tuningcurve documents depend on.
%
% Each epoch is handled on its own, so that a recording with a damaged
% stimulus record does not stop the others. Epochs that already have the
% documents are left alone unless Overwrite is true. An epoch with no
% stimulus presentations (for example, a recording whose stimulus triggers
% were not recorded) gets no documents.
%
% REPORT is a table with one row per stimulator epoch and the columns
% epochid, numStimuli (stimuli in the script), numPresentations,
% numControlStimuli (stimuli in the script that are controls),
% presentationStatus and controlStatus ("made", "exists", "no stimuli",
% "no control stimulus", or "error: ...").
%
% This function takes name/value pairs:
% -------------------------------------------------------------------------
% | Parameter (default)     | Description                                 |
% |-------------------------|---------------------------------------------|
% | Epochs ({})             | Epoch ids to work on (empty means all)      |
% | Overwrite (false)       | Remove and re-make existing documents       |
% | ControlStimMethod       | Passed to control_stimulus as               |
% |   ('pseudorandom')      |   'control_stim_method'                     |
% | ControlID ('isblank')   | Stimulus parameter that marks a control     |
% | ControlIDValue (1)      | Value of ControlID for a control stimulus   |
% | Verbose (true)          | Print the report                            |
% | StimulatorName ('')     | The name of the stimulator probe to use     |
% |                         | (e.g., 'vhvis_spike2'). Default: the first  |
% |                         | stimulator probe of the session.            |
% -------------------------------------------------------------------------
%
% Example:
%   S = ndi.session.dir('2007-03-01', '/path/to/2007-03-01');
%   report = ndi.setup.conv.vhlab.twophoton.makeStimulusPresentationDocs(S);
%
% See also: ndi.app.stimulus.decoder, ndi.app.stimulus.tuning_response

    arguments
        S (1,1) ndi.session
        options.Epochs (1,:) cell = {}
        options.Overwrite (1,1) logical = false
        options.ControlStimMethod (1,:) char = 'pseudorandom'
        options.ControlID (1,:) char = 'isblank'
        options.ControlIDValue (1,1) double = 1
        options.Verbose (1,1) logical = true
        options.StimulatorName (1,:) char = ''
    end

    if isempty(options.StimulatorName)
        stim = S.getprobes('type', 'stimulator');
    else
        stim = S.getprobes('type', 'stimulator', 'name', options.StimulatorName);
    end
    if isempty(stim)
        error('ndi:setup:conv:vhlab:twophoton:makeStimulusPresentationDocs:NoStimulator', ...
            'The session has no stimulator probe.');
    end
    if numel(stim) > 1
        warning('ndi:setup:conv:vhlab:twophoton:makeStimulusPresentationDocs:ManyStimulators', ...
            'The session has %d stimulator probes; using the first.', numel(stim));
    end
    stim = stim{1};

    decoderApp = ndi.app.stimulus.decoder(S);
    tuningApp = ndi.app.stimulus.tuning_response(S);

    et = stim.epochtable();
    epochs = {et.epoch_id};
    if ~isempty(options.Epochs)
        epochs = intersect(epochs, options.Epochs, 'stable');
    end

    n = numel(epochs);
    epochid = string(epochs(:));
    numStimuli = nan(n, 1);
    numPresentations = nan(n, 1);
    numControlStimuli = nan(n, 1);
    presentationStatus = strings(n, 1);
    controlStatus = strings(n, 1);

    qPresentation = ndi.query('', 'isa', 'stimulus_presentation') & ...
        ndi.query('', 'depends_on', 'stimulus_element_id', stim.id());
    qControl = ndi.query('', 'isa', 'control_stimulus_ids');

    for i = 1:n

        % --- step 1: stimulus_presentation ---

        presDoc = [];
        try
            [newDocs, oldDocs] = decoderApp.parse_stimuli(stim, double(options.Overwrite), epochs(i));
            if ~isempty(newDocs)
                presDoc = newDocs{1};
                presentationStatus(i) = "made";
            else
                for j = 1:numel(oldDocs)
                    if strcmp(oldDocs{j}.document_properties.epochid.epochid, epochs{i})
                        presDoc = oldDocs{j};
                        presentationStatus(i) = "exists";
                        break;
                    end
                end
            end
        catch ME
            presentationStatus(i) = "error: " + string(ME.message);
            controlStatus(i) = "";
            continue;
        end
        if isempty(presDoc)
            presentationStatus(i) = "error: no document was made";
            continue;
        end

        sp = presDoc.document_properties.stimulus_presentation;
        numStimuli(i) = numel(sp.stimuli);
        numPresentations(i) = numel(sp.presentation_order);

        if numPresentations(i) == 0
            % nothing was shown (or nothing was recorded): leave no documents
            oldControl = S.database_search(qControl & ...
                ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id()));
            if ~isempty(oldControl)
                S.database_rm(oldControl);
            end
            presDocInDb = S.database_search(qPresentation & ndi.query('base.id', 'exact_string', presDoc.id()));
            if ~isempty(presDocInDb)
                S.database_rm(presDocInDb);
            end
            presentationStatus(i) = "no stimuli";
            controlStatus(i) = "no stimuli";
            continue;
        end

        isControl = false(1, numStimuli(i));
        for k = 1:numStimuli(i)
            isControl(k) = vlt.data.fieldsearch(sp.stimuli(k).parameters, ...
                struct('field', options.ControlID, 'operation', 'exact_number', ...
                'param1', options.ControlIDValue, 'param2', []));
        end
        numControlStimuli(i) = sum(isControl);

        % --- step 2: control_stimulus_ids ---

        try
            oldControl = S.database_search(qControl & ...
                ndi.query('', 'depends_on', 'stimulus_presentation_id', presDoc.id()));
            if ~isempty(oldControl) && ~options.Overwrite
                controlStatus(i) = "exists";
            else
                if ~isempty(oldControl)
                    S.database_rm(oldControl);
                end
                tuningApp.control_stimulus(presDoc, ...
                    'control_stim_method', options.ControlStimMethod, ...
                    'controlid', options.ControlID, ...
                    'controlid_value', options.ControlIDValue);
                controlStatus(i) = "made";
            end
            if numControlStimuli(i) == 0
                controlStatus(i) = controlStatus(i) + " (no control stimulus)";
            end
        catch ME
            controlStatus(i) = "error: " + string(ME.message);
        end
    end

    report = table(epochid, numStimuli, numPresentations, numControlStimuli, ...
        presentationStatus, controlStatus);

    if options.Verbose
        disp(report);
    end
end
