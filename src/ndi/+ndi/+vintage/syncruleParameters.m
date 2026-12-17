function params = syncruleParameters(ruleDoc, ndi_session_obj, objClass) %#ok<INUSD>
%SYNCRULEPARAMETERS The `parameters` struct of a v1 `syncrule` document.
%
%   PARAMS = ndi.vintage.syncruleParameters(RULEDOC, NDI_SESSION_OBJ, OBJCLASS)
%   is RULEDOC.document_properties.syncrule.parameters, the v1 read
%   ndi.time.syncrule's constructor makes. NDI_SESSION_OBJ and OBJCLASS are
%   not read; they are kept so the caller's signature does not change.
%
%   The V_eta rebuild of these parameters from a `clock_alignment_configuration`
%   (and its rigs, by `input_id` / `output_id` or `acquisition_channels`) is
%   gone with that class (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-15 [configuration shape removed]): a rig's clock
%   alignment is a "temporally aligned with" relation between the rigs'
%   devices, and no syncrule object is rebuilt from a v2 document.
%
%   See also: ndi.time.syncrule.

params = ruleDoc.document_properties.syncrule.parameters;
end
