function [sys, setup] = rigSystem(S, device)
%RIGSYSTEM The ndi.daq.system a rig's statements describe.
%
%   [SYS, SETUP] = ndi.daq.rigSystem(S, DEVICE) builds, in memory, the
%   ndi.daq.system for the rig `device` entity DEVICE (an ndi.document, or
%   its id) of the session S from the rig's assertions and its `read by`
%   software (ndi.daq.rigSetup, returned as SETUP):
%
%     navigator   SETUP.navigatorClass(S, recordingPatterns, probeMapClass,
%                 probeMapPatterns); its id the recording-file-pattern
%                 assertion's (the v1 `filenavigator` id)
%     reader      SETUP.readerClass(readerArgs{:}) (ndi.daq.readerClassFor);
%                 its id the recording-file-format assertion's (the v1
%                 `daqreader` id)
%     metadata    one reader per stimulus-parameter-file-format assertion,
%     readers     class(pattern); its id that assertion's (the v1
%                 `daqmetadatareader` id)
%     system      SETUP.systemClass(name, navigator, reader, metadata
%                 readers); its id the device's (the v1 `daqsystem` id)
%
%   No class name is read from the documents: each class comes from NDI's
%   table, by the format, the reading software and the grouping (Decided by
%   Jess Haley, 2026-12-10 [DAQ setup is statements about the rig],
%   did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414).
%
%   S is passed to the navigator when it is an ndi.session (a test's fake
%   session, which only answers searches, builds a navigator with no
%   session).
%
%   See also ndi.daq.rigSetup, ndi.daq.rigSystems, ndi.daq.readerClassFor.

arguments
    S
    device
end

setup = ndi.daq.rigSetup(S, device);

navSession = [];
if isa(S, 'ndi.session')
    navSession = S;
end
probeMapPatterns = [];
if ~isempty(setup.probeMapPatterns)
    probeMapPatterns = setup.probeMapPatterns;
end
nav = feval(setup.navigatorClass, navSession, setup.recordingPatterns, ...
    setup.probeMapClass, probeMapPatterns);
nav = nav.setIdentifier(setup.navigatorId);

reader = feval(setup.readerClass, setup.readerArgs{:});
reader = reader.setIdentifier(setup.readerId);

meta = {};
for k = 1:numel(setup.stimulus)
    st = setup.stimulus(k);
    m = feval(st.class, st.args{:}, st.pattern);
    meta{end+1} = m.setIdentifier(st.id); %#ok<AGROW>
end

sys = feval(setup.systemClass, setup.name, nav, reader, meta);
sys = sys.setIdentifier(setup.deviceId);
end
