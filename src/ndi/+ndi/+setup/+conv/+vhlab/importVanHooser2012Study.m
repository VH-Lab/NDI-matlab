function results = importVanHooser2012Study(parentDir, nameValuePairs)
% IMPORTVANHOOSER2012STUDY - Import two-photon experiments of Van Hooser et al. (2012) into NDI
%
% RESULTS = IMPORTVANHOOSER2012STUDY(PARENTDIR, ...)
%
% Imports the experiments of
% ndi.setup.conv.vhlab.vanHooser2012ExperimentTable whose directories (for
% example, '2008-06-18') are in PARENTDIR. It is
% ndi.setup.conv.vhlab.importLi2008Study with 'Study' set to
% "VanHooser2012", and takes the same name/value pairs and returns the same
% table; see there.
%
% The 5 animals of Li et al. (2008) that are part of the light-reared
% comparison group of the 2012 paper are not imported here: they are in
% the dataset of that paper.
%
% Example:
%   D = ndi.dataset.dir('VanHooser2012', '/data/2012JNeurosciPaper/ds');
%   results = ndi.setup.conv.vhlab.importVanHooser2012Study('/data/2012JNeurosciPaper/flat', ...
%       'Dataset', D);
%
% See also: ndi.setup.conv.vhlab.importLi2008Study,
%   ndi.setup.conv.vhlab.vanHooser2012ExperimentTable

    arguments
        parentDir (1,:) char {mustBeFolder}
    end
    arguments (Repeating)
        nameValuePairs
    end

    results = ndi.setup.conv.vhlab.importLi2008Study(parentDir, nameValuePairs{:}, ...
        'Study', "VanHooser2012");
end
