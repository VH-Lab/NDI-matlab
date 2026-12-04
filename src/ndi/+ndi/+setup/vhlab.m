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
    % vhspike2_sync is a second logical DAQ system on the Spike2 file of a
    % visual stimulus epoch (t0000N/spike2data.smr). It has an epoch only
    % where the experimenter declares the Spike2 channel that carries the
    % irregular (random) sync pulse train in t0000N/epochprobemap.txt, e.g.
    %   sync  1  sync  vhspike2_sync:ai2  <subject>
    % so the channel can change from day to day without editing any rule.
    % It shares reference.txt and spike2data.smr with vhvis_spike2, so the
    % default filematch rule puts the two on the same clock; the
    % vhvis_spike2 DAQ system and its reader are unchanged.
    %
    % vhneuropixelsGLX_nidq and vhspike2_sync are synchronized by the
    % ndi.time.syncrule.randomPulses rule in
    % ndi_common/sync_rules/vhlab/vhneuropixelsGLX_nidq2vhspike2_sync.json:
    % the pulse train on NI-DAQ digital line di2 ('dep2'; SpikeGLX XD1, as
    % NDR numbers the NI-DAQ digital lines from 1) is matched against
    % the pulses on the first logical channel of vhspike2_sync ('aep_t1.5',
    % no channel number: the channel named in the epoch's probe map). The
    % rule only acts when both DAQ systems have epochs, i.e., in Neuropixels
    % sessions with a declared sync channel.
end
