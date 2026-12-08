classdef vhlabvisspike2nosmr < ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2
    % NDI.SETUP.DAQ.READER.MFDAQ.STIMULUS.VHLABVISSPIKE2NOSMR - VH lab visual stimulus reader for epochs without a Spike2 data file
    %
    % This reader is the same as ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2
    % except that it does not need the Spike2 data file ('spike2data.smr') of the
    % epoch. It is for older experiments where the Spike2 file was not kept
    % (or is an empty stub) but the text files that the Spike2 script wrote
    % ('stimtimes.txt') and the stimulus record ('stims.mat') exist.
    %
    % The only information the parent class takes from the Spike2 file is the
    % duration of the recording. Here, the epoch begins at time 0 and ends at
    % the latest time found in 'stimtimes.txt' (stimulus and frame times, and
    % the time that the last stimulus was cleared according to 'stims.mat')
    % and in 'twophotontimes.txt', if that file is in the epoch directory.

    methods
        function obj = vhlabvisspike2nosmr(varargin)
            % VHLABVISSPIKE2NOSMR - create a new reader object
            %
            % OBJ = VHLABVISSPIKE2NOSMR(...)
            %
            % Takes the same arguments as ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2.
            obj = obj@ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2(varargin{:});
        end % vhlabvisspike2nosmr()

        function t0t1 = t0_t1(obj, epochfiles) %#ok<INUSL>
            % T0_T1 - return the t0_t1 (beginning and end) epoch times for an epoch
            %
            % T0T1 = T0_T1(OBJ, EPOCHFILES)
            %
            % Returns {[0 T1]}, where T1 is the latest time in the text
            % records of the epoch (see the class documentation). The Spike2
            % data file is not read.
            pathname = fileparts(epochfiles{1});
            [~, stimtimes, frametimes] = read_stimtimes_txt(pathname);
            t1 = max([0; stimtimes(:)]);
            for i = 1:numel(frametimes)
                t1 = max([t1; frametimes{i}(:)]);
            end
            try
                [~, mti] = getstimscript(pathname);
                if ~isempty(mti) && numel(mti) == numel(stimtimes)
                    timeshift = stimtimes(end) - mti{end}.startStopTimes(2);
                    t1 = max(t1, mti{end}.startStopTimes(4) + timeshift);
                end
            catch
                % the stimulus record is not needed to find the duration
            end
            twophotonfile = fullfile(pathname, 'twophotontimes.txt');
            if isfile(twophotonfile)
                tp = load(twophotonfile, '-ascii');
                t1 = max([t1; tp(:)]);
            end
            t0t1 = {[0 t1]};
        end % t0_t1()
    end % methods
end
