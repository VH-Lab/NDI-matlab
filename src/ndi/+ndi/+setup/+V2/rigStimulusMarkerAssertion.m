function docs = rigStimulusMarkerAssertion(deviceId, sessionId)
%RIGSTIMULUSMARKERASSERTION A rig's "stimulus marker signal" assertion: active-low pulse on digital input 1.
%
%   DOCS = ndi.setup.V2.rigStimulusMarkerAssertion(DEVICEID, SESSIONID)
%   returns a 1x1 cell holding the assertion about the rig device DEVICEID
%   that its stimulus presentations are marked by an active-low pulse on one
%   digital input channel: variable "stimulus marker signal" (EMPTY:0000586),
%   value "active-low pulse" (EMPTY:0000587), one condition, variable
%   digital input channel (EMPTY:0000372), count 1. ndi.daq.system's
%   statedDocuments writes it for a rig read by
%   ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries ("Digital input
%   1 idles high (logical 1) and pulses low (logical 0) during a stimulus
%   presentation"), as the migration writes it for PRED's stimulus rig.
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [stimulus marker signal terms], [PRED rigs settled] (3).
%
%   See also ndi.daq.rigStimulusMarkers, ndi.daq.rigClasses.

arguments
    deviceId {mustBeTextScalar, mustBeNonzeroLengthText}
    sessionId {mustBeTextScalar} = ''
end

docs = {did2.build.statement('assertion', char(deviceId), ...
    ndi.setup.V2.registeredTerm('EMPTY:0000586', 'stimulus marker signal'), ...
    ndi.setup.V2.registeredTerm('EMPTY:0000587', 'active-low pulse'), ...
    'ValueKind', 'term', ...
    'Conditions', did2.build.condition( ...
        ndi.setup.V2.registeredTerm('EMPTY:0000372', 'digital input channel'), 'Count', 1), ...
    'SessionId', char(sessionId))};
end
