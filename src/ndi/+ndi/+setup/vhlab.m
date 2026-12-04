function S = vhlab(ref, dirname, force)
    % ndi.setup.vhlab - initialize an ndi.session.dir with VHLAB devices
    %
    %  S = ndi.setup.vhlab(REF, DIRNAME, [FORCE])
    %
    %  Initializes an ndi.session.dir object for the directory
    %  DIRNAME with the standard compliment of VHLAB devices, as
    %  found in "ndi_common/daq_systems/vhlab".
    %
    %  If the devices are already added, they are not re-created unless
    %  FORCE is provided and is 1.

    if nargin < 3; force = 0; end

    S = ndi.session.dir(ref, dirname);
    S = ndi.setup.daq.addDaqSystems(S, 'vhlab', force);

    % update SYNCGRAPH
    % Default rule: match epochs whose underlying files share the same name.
    nsf = ndi.time.syncrule.filematch(struct('number_fullpath_matches',2));
    S.syncgraph_addrule(nsf);

    % Add the vhlab-specific synchronization rules (vhintan<->vhvis_spike2 and
    % vhtaste_sync<->vhtaste_bpod). These are defined declaratively in
    % ndi_common/sync_rules/vhlab so that ndi.setup.lab('vhlab',...) and
    % ndi.setup.vhlab(...) stay in sync from a single source of truth.
    S = ndi.setup.sync.addSyncRules(S, 'vhlab');

    % Synchronize vhneuropixelsGLX and vhajbpod_np. Both DAQ readers inherit
    % from the NDR neuropixelsGLX reader and share the per-epoch .nidq.meta
    % and .imec0.ap.meta files, so the default filematch rule (2 fullpath
    % matches) added above already groups their epochs. The vhajbpod_np
    % reader recovers event times directly from NI-DAQ digital input 1 of
    % the same SpikeGLX recording, so its mk1/mk2 events are already in the
    % NI-DAQ device-local time and no cross-clock mapping rule is needed.
    %
    % vhneuropixelsGLX_nidq reads the NI-DAQ stream (.nidq.bin) of the same
    % run so probes on NI-DAQ digital lines (e.g., an optogenetic fiber on
    % XD4 = di5) can be described in epochprobemap.txt. It shares the
    % .nidq.meta and epochprobemap.txt files with vhneuropixelsGLX, so the
    % default filematch rule also groups its epochs with the GLX epochs.
    %
    % vhneuropixelsGLX_spike2 is the Neuropixels rig used with the Spike2
    % visual stimulus setup. Its SpikeGLX runs keep the probe files in a
    % *_gN/*_gN_imecN subdirectory, which its file navigator
    % (ndi.setup.file.navigator.vhlab_np_imecdir) requires, so it never
    % claims runs of the vhneuropixelsGLX rig (probe files at the top of
    % *_gN) and vice versa. It shares the .nidq.meta and epochprobemap.txt
    % files with vhneuropixelsGLX_nidq, so the default filematch rule groups
    % their epochs.
    %
    % vhneuropixelsGLX_nidq and vhvis_spike2 are synchronized by the
    % ndi.time.syncrule.randomPulses rule in
    % ndi_common/sync_rules/vhlab/vhneuropixelsGLX_nidq2vhvis_spike2.json: an
    % irregular (random) sync pulse train is recorded on NI-DAQ digital input
    % 1 ('dep1') and on Spike2 analog channel 2 ('aep2_t1.5'), and the rule
    % matches the two pulse trains to map between the clocks. The Spike2
    % channel is read by the rule with ndi.daq.reader.mfdaq.cedspike2
    % (daqreader_ch2), so the vhvis_spike2 DAQ system and its reader are
    % unchanged. The rule only acts when vhneuropixelsGLX_nidq has epochs,
    % i.e., in Neuropixels sessions.
end
