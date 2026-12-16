function n = syncConfigurationNames(mode)
%SYNCCONFIGURATIONNAMES The edge and label names a stored clock_alignment_configuration may use.
%
%   N = ndi.vintage.syncConfigurationNames('read') returns, for readers,
%   every spelling a stored `clock_alignment_configuration` may use for the
%   edges to its two rigs and the labels of its two trigger channels, newest
%   first:
%
%     N.inputEdges     {'input_id', 'from_acquisition_system_id'}
%     N.outputEdges    {'output_id', 'to_acquisition_system_id'}
%     N.inputChannels  {'input trigger channel', 'from trigger channel', 'daqsystem_ch1'}
%     N.outputChannels {'output trigger channel', 'to trigger channel', 'daqsystem_ch2'}
%
%   It touches neither the schema nor the term registry, so a reader does
%   not depend on which schema is loaded.
%
%   Decided by Jess Haley, 2026-11-10 [sync configuration edges are input
%   and output] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   `from_acquisition_system_id` / `to_acquisition_system_id` became
%   `input_id` / `output_id`, and the method parameters "from/to trigger
%   channel" became "input/output trigger channel". The direction is
%   unchanged: input is the rig whose clock is mapped (v1 daqsystem1),
%   output the rig it is mapped onto (v1 daqsystem2).
%
%   The 'write' mode (the names the loaded schema declares, for
%   ndi.time.syncrule/newdocumentV2) is gone with that writer: the
%   configuration shape was removed (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]).
%
%   See also: ndi.vintage.syncruleParameters.

arguments
    mode (1,:) char {mustBeMember(mode, {'read'})} = 'read'
end

n = struct();
n.inputEdges     = {'input_id', 'from_acquisition_system_id'};
n.outputEdges    = {'output_id', 'to_acquisition_system_id'};
n.inputChannels  = {'input trigger channel', 'from trigger channel', 'daqsystem_ch1'};
n.outputChannels = {'output trigger channel', 'to trigger channel', 'daqsystem_ch2'};
end
