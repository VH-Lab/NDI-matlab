classdef NewStimStims < ndi.daq.metadatareader
    % NDI_DAQMETADATAREADER_NEWSTIMSTIMS - a class for reading NewStim metadata
    %
    %

    properties (GetAccess=public, SetAccess=protected)
    end
    properties (Access=private)
    end

    methods

        function obj = NewStimStims(varargin)
            % ndi.daq.metadatareader.NewStimStims - Create a new multifunction DAQ object
            %
            %  D = ndi.daq.metadatareader.NewStimStims()
            %  or
            %  D = ndi.daq.metadatareader(TSVFILE_REGEXPRESSION)
            %
            %  Creates a new ndi.daq.metadatareader object. If TSVFILE_REGEXPRESSION
            %  is given, it indicates a regular expression to use to search EPOCHFILES
            %  for a tab-separated-value text file that describes stimulus parameters.
            %
            obj = obj@ndi.daq.metadatareader(varargin{:});
        end % ndi_daqmetadatareader_NewStimStim

        function parameters = readmetadatafromfile(ndi_daqmetadatareader_newstimstims_obj, file)
            % READMETADATAFROMFILE - read in metadata from the file that is identified
            %
            % PARAMETERS = READMETADATAFROMFILE(NDI_DAQMETADATAREADER_NEWSTIMSTIMS_OBJ, FILE)
            %
            % Given a file that matches the metadata search criteria for an ndi.daq.metadatareader.NewStimStims
            % document, this function loads in the metadata.
            %
            % FILE is usually 'stims.mat', which is read with GETSTIMSCRIPT. Any
            % other file (for example 'stims_alt.mat', saved by a second, projector
            % stimulus computer) is loaded directly and its 'saveScript' is used.
            %
            % Stimuli that show an image file (a 'dirname' parameter, as in
            % flashimageseqstim) also get the parameters encoded in the file name;
            % see ndi.daq.metadatareader.NewStimStims.imageNameParameters.
            [parentdir,filename,ext] = fileparts(file);
            if strcmp([filename ext], 'stims.mat')
                ss = getstimscript(parentdir);
            else
                g = load(file, '-mat');
                ss = g.saveScript;
            end
            parameters = cell(1, numStims(ss));
            for i=1:numStims(ss)
                p = ndi.daq.metadatareader.NewStimStims.stimParameters(get(ss,i));
                p = ndi.daq.metadatareader.NewStimStims.nestedStimulusParameters(p);
                if isstruct(p) && isfield(p, 'dirname') && ischar(p.dirname)
                    q = ndi.daq.metadatareader.NewStimStims.imageNameParameters(p.dirname);
                    fn = fieldnames(q);
                    for k = 1:numel(fn)
                        if ~isfield(p, fn{k})
                            p.(fn{k}) = q.(fn{k});
                        end
                    end
                end
                parameters{i} = p;
            end
        end % readmetadatafromfile()

    end % methods

    methods (Static)

        function p = stimParameters(stim)
            % STIMPARAMETERS - the parameters of a NewStim stimulus, also for stale objects
            %
            % P = ndi.daq.metadatareader.NewStimStims.stimParameters(STIM)
            %
            % Returns GETPARAMETERS(STIM). Stimulus objects saved by an older
            % version of NewStim can lack fields that the current class's
            % GETPARAMETERS reads (for example, 'imageType'), so it fails on
            % them. In that case the parameters are read directly from the
            % saved object: the first structure-valued field with more than
            % 3 fields (for example, PSparams of a periodicstim).
            try
                p = getparameters(stim);
            catch ME
                p = [];
                warnState = warning('off', 'MATLAB:structOnObject');
                restoreWarning = onCleanup(@() warning(warnState));
                s = struct(stim);
                fn = fieldnames(s);
                for k = 1:numel(fn)
                    v = s.(fn{k});
                    if isstruct(v) && isscalar(v) && numel(fieldnames(v)) > 3
                        p = v;
                        break;
                    end
                end
                if isempty(p)
                    rethrow(ME);
                end
                warning('ndi:daq:metadatareader:NewStimStims:StaleStimulus', ...
                    'getparameters failed for a %s stimulus (%s); read its saved parameters instead.', ...
                    class(stim), ME.message);
            end
        end % stimParameters()

        function p = nestedStimulusParameters(p)
            % NESTEDSTIMULUSPARAMETERS - replace stimulus objects inside parameters by their parameters
            %
            % P = ndi.daq.metadatareader.NewStimStims.nestedStimulusParameters(P)
            %
            % Some NewStim stimuli hold another stimulus in a parameter: a plaid
            % is a periodicstim whose 'ps_add' parameter is a second periodicstim
            % (the added grating). An object cannot be stored in an NDI document,
            % so each scalar field of P that holds an object is replaced by that
            % object's parameters (see stimParameters), and the same is done inside
            % them. For a plaid, P.ps_add.angle and P.ps_add.contrast are then the
            % second grating's angle and contrast.
            if ~isstruct(p) || ~isscalar(p)
                return;
            end
            fn = fieldnames(p);
            for k = 1:numel(fn)
                v = p.(fn{k});
                if isobject(v) && isscalar(v) && ~isstring(v) && ~isdatetime(v) && ~isduration(v)
                    try
                        v = ndi.daq.metadatareader.NewStimStims.stimParameters(v);
                    catch
                        warnState = warning('off', 'MATLAB:structOnObject');
                        v = struct(v);
                        warning(warnState);
                    end
                    p.(fn{k}) = ndi.daq.metadatareader.NewStimStims.nestedStimulusParameters(v);
                elseif isstruct(v) && isscalar(v)
                    p.(fn{k}) = ndi.daq.metadatareader.NewStimStims.nestedStimulusParameters(v);
                end
            end
        end % nestedStimulusParameters()

        function q = imageNameParameters(imageFile)
            % IMAGENAMEPARAMETERS - parameters encoded in the name of a stimulus image file
            %
            % Q = ndi.daq.metadatareader.NewStimStims.imageNameParameters(IMAGEFILE)
            %
            % Returns a structure with the field 'imageFile' (the file name, without
            % its folder) and, for each NAME_VALUE pair in the file name whose value is
            % a number, a field 'image_NAME' with that number. For example,
            % '/Volumes/remote/2017-05-19/ChR2Masks/Center_90_PreferredC_0_OrthoC_10_OriRange_15_.bmp'
            % gives imageFile = 'Center_90_PreferredC_0_OrthoC_10_OriRange_15_.bmp',
            % image_Center = 90, image_PreferredC = 0, image_OrthoC = 10 and
            % image_OriRange = 15.
            arguments
                imageFile (1,:) char
            end
            % the folder can be a path from another computer, so split on both separators
            parts = regexp(imageFile, '[\\/]', 'split');
            q = struct('imageFile', parts{end});
            [~, stem] = fileparts(parts{end});
            tokens = regexp(stem, '([A-Za-z][A-Za-z0-9]*)_(-?\d+(?:\.\d+)?)(?=_|$)', 'tokens');
            for k = 1:numel(tokens)
                name = ['image_' tokens{k}{1}];
                if isvarname(name)
                    q.(name) = str2double(tokens{k}{2});
                end
            end
        end % imageNameParameters()

    end % methods

end % classdef
