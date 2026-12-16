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
            [parentdir,filename,ext] = fileparts(file);
            [ss,mti]=getstimscript(parentdir);
            parameters = cell(1, numStims(ss));
            for i=1:numStims(ss)
                parameters{i} = ndi.daq.metadatareader.NewStimStims.stimParameters(get(ss,i));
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

    end % methods

end % classdef
