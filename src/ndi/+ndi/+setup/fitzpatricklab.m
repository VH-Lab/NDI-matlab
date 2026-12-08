function S = fitzpatricklab(ref, dirname, options)
    % ndi.setup.fitzpatricklab - initialize an ndi.session.dir for Van Hooser's Fitzpatrick lab era data
    %
    %  S = ndi.setup.fitzpatricklab(REF, DIRNAME, ...)
    %
    %  Initializes an ndi.session.dir object for the directory DIRNAME with the
    %  devices found in "ndi_common/daq_systems/fitzpatricklab" and the
    %  synchronization rules found in "ndi_common/sync_rules/fitzpatricklab".
    %
    %  These experiments (two-photon imaging with a PrairieView microscope and
    %  visual stimulation with NewStim and Spike2, 2005-2010) are organized like
    %  VH lab experiments (test directories t00001, t00002, ... with
    %  'reference.txt', 'stimtimes.txt' and 'stims.mat', and the PrairieView
    %  images in t00001-001, ...), with these differences:
    %
    %    - There is no 'verticalblanking.txt' and 'spike2data.smr' may be an
    %      empty stub, so the stimulus system 'vhvis_spike2' is defined here
    %      with only 'reference.txt', 'stimtimes.txt' and 'stims.mat', and it
    %      uses a reader that does not open the Spike2 file
    %      (ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2nosmr).
    %    - The time of each two-photon frame, in the units of the stimulus
    %      clock, is in 'twophotontimes.txt' rather than 'frametrigger.txt'.
    %      ndi.setup.conv.vhlab.twophoton.writeFrameSyncFiles converts it to the
    %      file 'vhprairieview2vhvis_spike2time.txt' that the sync rule reads.
    %
    %  The DAQ systems keep the names 'vhvis_spike2' and 'vhprairieview'
    %  because ndi.setup.epoch.epochprobemap_daqsystem_vhlab refers to these
    %  names. For this reason a session should be set up with either
    %  ndi.setup.vhlab or ndi.setup.fitzpatricklab, never both.
    %
    %  This function takes name/value pairs that modify its behavior:
    %  |-----------------------|------------------------------------------------|
    %  | 'forceUpdate' (false) | Remove and re-create DAQ systems that exist.   |
    %  |-----------------------|------------------------------------------------|
    %
    %  See also: ndi.setup.lab, ndi.setup.vhlab

    arguments
        ref (1,:) char
        dirname (1,:) char {mustBeFolder}
        options.forceUpdate (1,1) logical = false
    end

    S = ndi.setup.lab('fitzpatricklab', ref, dirname, 'forceUpdate', options.forceUpdate);
end
