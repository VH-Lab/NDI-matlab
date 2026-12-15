function info = readExperimentInfo(dirname)
% READEXPERIMENTINFO - Read the facts of a Fitzpatrick-lab two-photon experiment from its own files
%
% INFO = READEXPERIMENTINFO(DIRNAME)
%
% Reads the experiment file of the experiment directory DIRNAME (for
% example '/data/2012JNeurosciPaper/2008-06-18') that the original
% analysis (analyzetpstack) made, and returns what it recorded about the
% animal and about which recordings were analyzed. Nothing is written.
%
% INFO is a structure with the fields:
%
%   experimentDate : the name of the directory
%   numCells       : the number of cells in the experiment file
%   ferretNumber   : the 'Ferret number' of the first cell, as digits (for
%                  :    example "714"; a leading 'f' is removed). "" if it
%                  :    was not recorded.
%   ageDays        : 'Age' (postnatal days), or NaN
%   eyesOpen       : 'Eyes open': -1 means the eyes were closed and were
%                  :    opened by the experimenters; a positive number is
%                  :    the number of days since the eyes opened. NaN if
%                  :    it was not recorded.
%   darkReared     : 'Dark reared' (true or false; false if not recorded)
%   trainingDirection : 'Training direction' as recorded ([] if not)
%   stackName      : the analyzetpstack stack that most cells were saved
%                  :    from (their 'analyzetpstack name'). An experiment
%                  :    can have several stack files that are successive
%                  :    saves of the same field; this is the one the cells
%                  :    of the experiment file came from.
%   stackNames     : all stack names of the cells (string array)
%   stackCounts    : the number of cells from each of stackNames
%   stackFile      : the full path of the file of stackName ("" if it is
%                  :    not in 'analysis/scratch')
%   beforeEpochs   : the recordings (test directories) named by the 'Best
%                  :    orientation test' of the cells of stackName
%   afterEpochs    : those named by their 'Best OT recovery test'
%   afterFlashEpochs : those named by their 'Best Flash OT recovery test'
%   phaseEpochs    : those named by their 'Best phase test'
%
% The epoch lists are sorted string arrays (1 x N) and can be empty.
%
% This function requires vhlab-library-matlab (dirstruct,
% getexperimentfile, load2celllist, findassociate) on the Matlab path.
%
% See also: ndi.setup.conv.vhlab.vanHooser2012ExperimentTable

    arguments
        dirname (1,:) char {mustBeFolder}
    end

    needed = {'dirstruct', 'getexperimentfile', 'load2celllist', 'findassociate'};
    for i = 1:numel(needed)
        if isempty(which(needed{i}))
            error('ndi:setup:conv:vhlab:twophoton:readExperimentInfo:MissingTools', ...
                '%s (vhlab-library-matlab) must be on the path.', needed{i});
        end
    end

    if any(dirname(end) == '/\')
        dirname = dirname(1:end-1);
    end
    [~, expName] = fileparts(dirname);

    ds = dirstruct(dirname);
    cells = load2celllist(getexperimentfile(ds), 'cell*', '-mat');
    if isempty(cells)
        error('ndi:setup:conv:vhlab:twophoton:readExperimentInfo:NoCells', ...
            'The experiment file of %s has no cells.', dirname);
    end

    info.experimentDate = string(expName);
    info.numCells = numel(cells);

    number = assocData(cells{1}, 'Ferret number');
    if isnumeric(number)
        number = num2str(number);
    end
    info.ferretNumber = string(regexprep(strtrim(char(number)), '^[fF]', ''));
    info.ageDays = scalarOrNaN(assocData(cells{1}, 'Age'));
    info.eyesOpen = scalarOrNaN(assocData(cells{1}, 'Eyes open'));
    darkReared = scalarOrNaN(assocData(cells{1}, 'Dark reared'));
    info.darkReared = ~isnan(darkReared) && darkReared ~= 0;
    info.trainingDirection = assocData(cells{1}, 'Training direction');

    % --- the stack the cells were saved from ---

    stackOfCell = strings(numel(cells), 1);
    for i = 1:numel(cells)
        sn = assocData(cells{i}, 'analyzetpstack name');
        if ischar(sn) || isstring(sn)
            stackOfCell(i) = string(sn);
        end
    end
    names = unique(stackOfCell(stackOfCell ~= ""));
    counts = zeros(size(names));
    for i = 1:numel(names)
        counts(i) = sum(stackOfCell == names(i));
    end
    info.stackNames = names(:)';
    info.stackCounts = counts(:)';
    info.stackName = "";
    info.stackFile = "";
    if ~isempty(names)
        [~, best] = max(counts);
        info.stackName = names(best);
        f = fullfile(dirname, 'analysis', 'scratch', char(info.stackName + ".stack"));
        if isfile(f)
            info.stackFile = string(f);
        end
    end

    % --- the recordings that the cells of that stack were analyzed in ---

    mine = cells(stackOfCell == info.stackName);
    info.beforeEpochs = testsOf(mine, 'Best orientation test');
    info.afterEpochs = testsOf(mine, 'Best OT recovery test');
    info.afterFlashEpochs = testsOf(mine, 'Best Flash OT recovery test');
    info.phaseEpochs = testsOf(mine, 'Best phase test');
end

function d = assocData(cell, name)
    % ASSOCDATA - the data of an associate, or [] if the cell does not have it
    d = [];
    x = findassociate(cell, name, '', '');
    if ~isempty(x)
        d = x(1).data;
    end
end

function v = scalarOrNaN(x)
    % SCALARORNAN - a scalar double, or NaN if the value is missing
    v = NaN;
    if (isnumeric(x) || islogical(x)) && isscalar(x)
        v = double(x);
    end
end

function epochs = testsOf(cells, name)
    % TESTSOF - the test directories that an associate names, over all cells
    epochs = strings(1, 0);
    for i = 1:numel(cells)
        d = assocData(cells{i}, name);
        if ischar(d) && ~isempty(strtrim(d))
            epochs(end+1) = string(strtrim(d)); %#ok<AGROW>
        end
    end
    epochs = unique(epochs);
    epochs = epochs(:)';
end
