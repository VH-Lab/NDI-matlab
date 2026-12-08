function results = importLi2008Study(parentDir, options)
% IMPORTLI2008STUDY - Import all two-photon experiments of Li et al. (2008) into NDI
%
% RESULTS = IMPORTLI2008STUDY(PARENTDIR, ...)
%
% Calls ndi.setup.conv.vhlab.importLi2008Experiment for each experiment of
% ndi.setup.conv.vhlab.li2008ExperimentTable, looking for the experiment
% directories (for example, '2006-11-30') in PARENTDIR. An error in one
% experiment does not stop the others.
%
% RESULTS is a table with the variables 'experimentDate', 'status' ("imported",
% "missing", or "error"), and 'message'.
%
% Name/value pairs are passed to importLi2008Experiment:
% 'ImportROIs' (true), 'Overwrite' (false).
%
% See also: ndi.setup.conv.vhlab.importLi2008Experiment

    arguments
        parentDir (1,:) char {mustBeFolder}
        options.ImportROIs (1,1) logical = true
        options.Overwrite (1,1) logical = false
    end

    T = ndi.setup.conv.vhlab.li2008ExperimentTable();
    experimentDate = T.experimentDate;
    status = strings(height(T), 1);
    message = strings(height(T), 1);

    for i = 1:height(T)
        dirname = fullfile(parentDir, char(experimentDate(i)));
        if ~isfolder(dirname)
            status(i) = "missing";
            continue;
        end
        try
            ndi.setup.conv.vhlab.importLi2008Experiment(dirname, ...
                'ImportROIs', options.ImportROIs, 'Overwrite', options.Overwrite);
            status(i) = "imported";
        catch ME
            status(i) = "error";
            message(i) = string(ME.message);
            warning('ndi:setup:conv:vhlab:importLi2008Study:ExperimentFailed', ...
                'Experiment %s failed: %s', experimentDate(i), ME.message);
        end
    end
    results = table(experimentDate, status, message);
end
