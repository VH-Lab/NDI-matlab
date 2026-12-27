function refuseV2Session(session, maker, writes, replacement)
%REFUSEV2SESSION A frozen v1 maker refuses a session whose database is v2.
%
%   refuseV2Session(SESSION, MAKER, WRITES, REPLACEMENT) errors with
%   NDI:NDIMaker:v2Session when SESSION is an ndi.session whose database is
%   v2 (ndi.session/writesV2, the test every v2-aware writer uses). The
%   message names the maker (MAKER), what it writes (WRITES, its v1
%   classes) and the v2 call to use instead (REPLACEMENT). Any other
%   SESSION passes, so a v1 session is written exactly as before.
%
%   Did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-18 [v2 writer design]: "the v1 makers are frozen, refuse
%   to write into a v2 dataset once the writer lands (naming the
%   replacement call), are rebuilt as recipes on the writer only where
%   still needed, and are removed in the release plan
%   (VH-Lab/NDI-matlab#788)". Part of the build tracked in
%   VH-Lab/NDI-matlab#1451.

if isa(session, 'ndi.session') && session.writesV2()
    error('NDI:NDIMaker:v2Session', ...
        ['ndi.setup.NDIMaker.%s writes v1 %s documents and does not write into a ' ...
         'v2 dataset or session (session %s): the v1 makers are frozen ' ...
         '([v2 writer design], 2026-12-18). Use %s.'], ...
        maker, writes, char(session.id()), replacement);
end
end
