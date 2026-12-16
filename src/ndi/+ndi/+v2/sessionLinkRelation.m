function doc = sessionLinkRelation(entityId, parentId, linked, pathname, datasetSessionId)
%SESSIONLINKRELATION The relation that puts a session in a v2 dataset, with HOW it joined.
%
%   DOC = ndi.v2.sessionLinkRelation(ENTITYID, PARENTID, LINKED, PATHNAME,
%   DATASETSESSIONID) builds (did2.build.directedRelation) the one
%   session -> dataset `included_in` relation whose method records how the
%   session is in the dataset (did-schema V_eta_go_forward_class_audit.md,
%   Jess Haley 2026-10-29 [linked session link on a direct dataset relation],
%   [linked session link details], [linked session pathname]):
%
%     LINKED true   method term "database linking" (EMPTY:0000400); its
%                   parameter Pathname (NCIT:C47922) = PATHNAME, the session's
%                   folder as ndi.v2.linkPath writes it (relative to the
%                   dataset's folder, with '/', when inside it; absolute
%                   otherwise)
%     LINKED false  method term "database ingestion" (EMPTY:0000399), no
%                   parameters
%
%   No "software class" (EMPTY:0000401) parameter is written: every session
%   of a v2 dataset opens with ndi.session.dir (Decided by Jess Haley,
%   2026-12-16, did-schema did_v2_go_forward_class_audit.md [session
%   membership stores no software class], which amends [session opener
%   inputs] and the "software class" part of [linked session link details]
%   (3)). A relation written before that holds one still reads
%   (ndi.v2.sessionLinkOf).
%
%   ENTITYID is the session's `session` entity document; PARENTID the
%   dataset's `dataset` entity document (or, where the dataset holds none, the
%   study the session is filed under). The relation is written in the
%   dataset's database, with session id DATASETSESSIONID. It replaces the
%   withdrawn `linked_session` document ([linked_session withdrawn],
%   V_eta_linked_session_plan.md). Converting a session between linked and
%   ingested replaces this relation with a new one; it is never edited.
%   An empty PATHNAME writes no Pathname parameter.
%
%   See also ndi.v2.sessionLinkOf, ndi.v2.linkPath, ndi.v2.datasetSessions.

arguments
    entityId (1,:) char {mustBeNonzeroLengthText}
    parentId (1,:) char {mustBeNonzeroLengthText}
    linked (1,1) logical
    pathname (1,:) char
    datasetSessionId (1,:) char {mustBeNonzeroLengthText}
end

params = {};
if linked
    method = ndi.setup.V2.registeredTerm('EMPTY:0000400', 'database linking');
    if ~isempty(pathname)
        params{end+1} = did2.build.parameter( ...
            ndi.setup.V2.registeredTerm('NCIT:C47922', 'Pathname'), 'Text', pathname);
    end
else
    method = ndi.setup.V2.registeredTerm('EMPTY:0000399', 'database ingestion');
end
opts = {'Method', method, 'SessionId', datasetSessionId};
if ~isempty(params)
    opts = [opts, {'MethodParameters', did2.build.list(params{:})}];
end
doc = did2.build.directedRelation(entityId, parentId, ...
    ndi.v2.vocabTerm('relation', 'included_in'), opts{:});
end
