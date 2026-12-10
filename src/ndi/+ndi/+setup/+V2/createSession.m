function [session, docs] = createSession(path, reference, options)
%CREATESESSION Create a new NDI session whose database is v2 (did2).
%
%   [SESSION, DOCS] = ndi.setup.V2.createSession(PATH, REFERENCE) creates a
%   session in directory PATH, backed by a did2 database
%   (PATH/.ndi/did_v2.sqlite) instead of the legacy one, and opens it as an
%   ordinary ndi.session.dir. REFERENCE becomes the session's
%   `local_identifier` (the object's `reference` property).
%
%   WHY THIS EXISTS. ndi.session.dir can OPEN a v2 session -- it tries each
%   entry of the database hierarchy and `did_v2.sqlite` is entry 2 -- but it
%   can only CREATE a legacy one: only entry 1 (didsqlite) has creation code
%   (ndi.database.fun.databasehierarchyinit). This function does the creating
%   and leaves ndi.session.dir unchanged, so nothing that makes or opens a
%   legacy session behaves any differently (backwards compatible).
%
%   It writes exactly one document before opening, the v2 `session` document
%   built with did2.build, so that ndi.session.dir's own lookup (the oldest
%   `isa session` document) finds it and takes the session id and reference
%   from it.
%
%   Options:
%     'SessionId'   the session id (default: a new ndi.ido id)
%     'Name'        the session's display name (session.name)
%     'Description' free text about the session (its entity's `notes`)
%     'StudyIds'    the studies this session is filed under (a relation
%                   document each, stored in this session): `included_in`.
%                   A cellstr, one id as char or string, or a table cell
%                   holding either (cell2table unwraps a one-id cell to char)
%     'SessionDocId' base.id of the session document. session_id is an edge
%                   (did-schema V_eta_relation_inheritance_plan.md), so the
%                   session document's id IS the session id: this defaults to
%                   it and any other value is an error
%                   (ndi:setup:V2:sessionDocId).
%     'TimeReferenceId' the session's own time reference
%                   (session.time_reference_id), e.g. its UTC extent
%     'Documents'   cell array of further documents (structs, built with the
%                   same SessionId) written in the same transaction, before
%                   the session is opened
%     'Overwrite'   default false. When false, PATH must not already hold an
%                   NDI database of either kind. When true, an existing
%                   PATH/.ndi is DELETED first.
%     'BatchSize', 'Validate', 'Progress'  passed to
%                   ndi.setup.V2.writeDocuments (defaults 2000, true, false)
%
%   DOCS returns the documents written (the session document, any relations
%   and 'Documents'), as structs.
%
%   Errors ndi:setup:V2:sessionExists when PATH already has a database and
%   'Overwrite' is false.
%
%   See also ndi.session.dir, did2.build.document, ndi.setup.conv.haley.import_V2.

arguments
    path (1,:) char {mustBeFolder}
    reference (1,:) char {mustBeNonzeroLengthText}
    options.SessionId (1,:) char = ''
    options.Name (1,:) char = ''
    options.Description (1,:) char = ''
    options.StudyIds = {}
    options.SessionDocId (1,:) char = ''
    options.TimeReferenceId (1,:) char = ''
    options.Documents = {}
    options.Overwrite (1,1) logical = false
    options.BatchSize (1,1) double {mustBePositive, mustBeInteger} = 2000
    options.Validate (1,1) logical = true
    options.Progress (1,1) logical = false
end

sid = options.SessionId;
if isempty(sid)
    sid = ndi.ido.unique_id();
end
docId = options.SessionDocId;
% the session entity's base.id IS its session id: every document's
% session_id edge, its own included, points at it
if ~isempty(docId) && ~strcmp(docId, sid)
    error('ndi:setup:V2:sessionDocId', ['''SessionDocId'' %s is not the session id ' ...
        '%s: the session document''s id is the session id.'], docId, sid);
end
docId = sid;

ndiDir = fullfile(path, '.ndi');
if isfolder(ndiDir)
    existing = [dir(fullfile(ndiDir, '*.sqlite')); dir(fullfile(ndiDir, '*.json'))];
    if ~isempty(existing) && ~options.Overwrite
        error('ndi:setup:V2:sessionExists', ...
            ['%s already holds an NDI database (%s). Pass ''Overwrite'', true to ' ...
             'replace it.'], ndiDir, strjoin({existing.name}, ', '));
    end
    if options.Overwrite
        rmdir(ndiDir, 's');
    end
end
mkdir(ndiDir);

% the session entity and its `included_in` relations: the same builder
% ndi.setup.V2.writeDataset checks a linked session's record with
docs = sessionRecord(reference, sid, 'Name', options.Name, ...
    'Description', options.Description, 'TimeReferenceId', options.TimeReferenceId, ...
    'StudyIds', options.StudyIds, 'Id', docId);

docs = [docs, reshape(options.Documents, 1, [])];
stated = ndi.v2.sessionIsStated();
for k = 1:numel(docs)
    if stated && isempty(storedSessionId(docs{k})) && did2.schema.isV2Stamp(docs{k})
        continue;   % membership is stated: a v2 document stores no session id
    end
    if ~strcmp(ndi.v2.sessionIdOf(docs{k}), sid)
        error('ndi:setup:V2:wrongSession', ...
            'Document %d (%s) has session_id %s, not this session''s %s.', ...
            k, docs{k}.document_class.class_name, ndi.v2.sessionIdOf(docs{k}), sid);
    end
end

ndi.setup.V2.writeDocuments(fullfile(ndiDir, ...
    ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()), docs, ...
    'BatchSize', options.BatchSize, 'Validate', options.Validate, ...
    'Progress', options.Progress, 'Label', [reference ' documents']);

% ndi.session.dir scopes EVERY search to its session id (ndi.session/
% database_search ANDs base.session_id, which DID answers from the field or
% the edge), and on a one-argument open it takes
% that id from .ndi/unique_reference.txt -- or, if the file is absent, makes a
% provisional random one, which then finds nothing and fails "Could not load
% the REFERENCE field". So the two files ndi.session.dir itself writes are
% written here first (CI run 36752118828 found this).
vlt.file.str2text(fullfile(ndiDir, 'unique_reference.txt'), sid);
vlt.file.str2text(fullfile(ndiDir, 'reference.txt'), reference);

session = ndi.session.dir(path);
if ~strcmp(session.id(), sid)
    error('ndi:setup:V2:sessionMismatch', ...
        'The session opened with id %s, not the id just written (%s).', session.id(), sid);
end
end

function sid = storedSessionId(doc)
% the session id DOC STORES: its base.session_id field, else its session_id
% edge; '' when it stores none. Unlike ndi.v2.sessionIdOf, a session or
% dataset entity's own id is not read as a stored id: where membership is
% stated (ndi.v2.sessionIsStated) a v2 document stores none, and the entity
% names itself, which is not a stored session id.
p = ndi.v2.props(doc);
sid = '';
if isfield(p, 'base') && isstruct(p.base) && isscalar(p.base) && isfield(p.base, 'session_id')
    sid = char(p.base.session_id);
    return;
end
ids = ndi.v2.edgeIds(p, 'session_id');
if ~isempty(ids)
    sid = char(ids{1});
end
end
