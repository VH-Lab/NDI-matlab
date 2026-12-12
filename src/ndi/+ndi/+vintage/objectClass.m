function objClass = objectClass(ndi_document_obj, ndi_session_obj)
%OBJECTCLASS The MATLAB class to construct for a document, in EITHER vintage.
%
%   OBJCLASS = ndi.vintage.objectClass(NDI_DOCUMENT_OBJ, NDI_SESSION_OBJ)
%
%   v1 stores the answer in a field named after the class -- `daqsystem`
%   documents carry `daqsystem.ndi_daqsystem_class`. That field name is
%   CONSTRUCTED at the read site, which is why a literal grep for it finds
%   only the writer and reports it as unread.
%
%   V_eta has no such field. R1 folded every implementation class name into
%   a `software` ENTITY, referenced by an edge -- DID-matlab
%   +migrators_j/private/jSoftware.m is called with the implementation
%   class as its NAME argument, so the string is `software.name` on the
%   other end of `software_id`. So recovering the object class is a
%   one-hop lookup rather than a field read, and it needs the session.
%
%   Errors (all named, none silent -- an unconstructable object must not
%   come back as empty):
%       NDI:vintage:noObjectClassField  v1 document, field absent
%       NDI:vintage:noSoftwareEdge      V_eta document, no software_id
%       NDI:vintage:softwareNotFound    the edge names no readable document
%       NDI:vintage:softwareHasNoName   the software entity carries no name
%
%   See also: ndi.vintage.map, ndi.database.fun.ndi_document2ndi_object.

props = ndi_document_obj.document_properties;
className = props.document_class.class_name;

[entry, vintage] = ndi.vintage.entryFor(ndi_document_obj);

% did-schema #88 (T1): a v2 element is an `entity` (type device, cell or
% Group) rather than a `subject`, so the class map does not name it. Its
% MATLAB class is REBUILT from what it is (Decided by Jess Haley, 2026-10-27
% [ndi element class not kept], 2026-11-10 [element recognised by its
% links] and [ensemble has members], did-schema
% docs/plans/did_v2_go_forward_class_audit.md): its link kind
% (ndi.vintage.elementLinkKind) and its type give the class
% (ndi.vintage.elementClassOfKind: probetype2object.json for a probe,
% 'ndi.neuron' for a sorted unit, 'ndi.element.ensemble' for an ensemble),
% as ndi.vintage.elementFields rebuilds it, where no `ndi element class`
% assertion is about it. While that assertion is written it wins
% (Decided by Jess Haley, 2026-11-10 [assertion wins while written]).
% Since [element class not rebuilt is carried] (Decided by Jess Haley,
% 2026-12-11) migration never writes that assertion: an element whose class
% does not rebuild is carried whole as v1 (DID-matlab carry-063) and read by
% the v1 path below. Reading the assertion stays, for databases migrated
% before then (TestElementClassNotRebuiltIsCarried).
if isempty(entry) && strcmp(className, 'entity')
    elementEntry = ndi.vintage.entryFor('element');
    if ~isempty(ndi_session_obj) && ~isempty(ndi.vintage.elementLinkKind( ...
            ndi_document_obj, ndi_session_obj))
        f = ndi.vintage.elementFields(ndi_document_obj, ndi_session_obj);
        if ~isempty(f.ndi_element_class)
            objClass = char(f.ndi_element_class);
            return;
        end
        error('NDI:vintage:elementClassNotRebuilt', ...
            ['entity %s is an element by its links, but its class cannot be ' ...
             'rebuilt from its entity type and device kind (type "%s"), and ' ...
             'no "ndi element class" assertion is about it. Migration carries ' ...
             'such an element as v1 ([element class not rebuilt is carried]); ' ...
             'bring it to the team.'], ...
            char(ndi.document.idOf(props)), char(f.type));
    end
    if ~isempty(elementEntry) && ~isempty(elementEntry.object_assertion)
        objClass = assertionValue(ndi_document_obj, ndi_session_obj, ...
            elementEntry.object_assertion);
        return;
    end
end

if isempty(entry) || strcmp(vintage, 'v1')
    % THE ORIGINAL PATH, unchanged. `obj_parent_string` strips a legacy
    % `ndi_document_` prefix exactly as ndi_document2ndi_object always did.
    blockName = className;
    idx = strfind(blockName, 'ndi_document_');
    if ~isempty(idx)
        blockName = blockName(idx + numel('ndi_document_'):end);
    end
    if ~isfield(props, blockName)
        error('NDI:vintage:noObjectClassField', ...
            ['document of class "%s" has no "%s" block, so the object ' ...
             'class cannot be read'], className, blockName);
    end
    blk = props.(blockName);
    fieldName = ['ndi_' blockName '_class'];
    if ~isstruct(blk) || ~isfield(blk, fieldName)
        error('NDI:vintage:noObjectClassField', ...
            ['document of class "%s" has no "%s.%s", so there is no ' ...
             'MATLAB class to construct'], className, blockName, fieldName);
    end
    objClass = blk.(fieldName);
    return;
end

% V_eta, KEY LOCATION 3: an INBOUND term_assertion. Used by `element`,
% whose class name did not fold into a software entity -- it became a
% statement ABOUT the element-subject, pointing back at it by subject_id.
% So the lookup runs the other way round from the software case: search
% for the assertion, do not follow an edge off this document.
if ~isempty(entry.object_assertion)
    objClass = assertionValue(ndi_document_obj, ndi_session_obj, ...
        entry.object_assertion);
    return;
end

% A MAPPED CLASS THAT IS NOT AN NDI OBJECT AT ALL. `element_epoch` has a
% map row so the three sites that index its block by v1 name can find it,
% and v1 stores no `ndi_*_class` on it -- there is no object to build and
% never was. Refused by NAME here rather than falling through to the
% software hop, which would ask for `dependency_value('')` and report a
% missing edge, blaming the document for an absence that is a property of
% the concept.
if isempty(entry.object_field) && isempty(entry.object_edge)
    error('NDI:vintage:notAnObjectConcept', ...
        ['"%s" (v1 "%s") is not an NDI object type -- ndi.vintage.map ' ...
         'carries it for its class rename only, and v1 stored no ' ...
         'implementation class on it. There is nothing to construct.'], ...
        className, entry.v1_class);
end

% V_eta: one hop to the software entity.
swId = ndi_document_obj.dependency_value(entry.object_edge, 'ErrorIfNotFound', 0);
if isempty(swId)
    error('NDI:vintage:noSoftwareEdge', ...
        ['"%s" document %s carries no "%s", so the implementation class ' ...
         'v1 stored in "%s" was not preserved and no object can be built. ' ...
         'The migrator leaves this edge empty only when the source named ' ...
         'no class (+migrators_j/daqsystem.m: jSoftware returns [] for an ' ...
         'empty name).'], ...
        className, ndi.document.idOf(props), entry.object_edge, entry.object_field);
end

% The software entity may be DATASET-level: identical software is one entity
% at the dataset (Decided by Jess Haley, 2026-10-21 [shared entities at
% dataset level]; ndi.migrate.internal.softwareDedup), so its session_id is the
% dataset's, not this session's. Look in the session first, then without the
% session restriction (ndi.session/database_search_with_dataset).
% Both are read by the documents table's key where the session can
% (ndi.session/database_read_id: the answers of the two searches, with no
% query to compile -- each acquisition system's reader and navigator objects
% ask this; NDI-matlab run 42355599591), else by the searches.
q = ndi.query('base.id', 'exact_string', swId, '');
swDocs = [];
if isa(ndi_session_obj, 'ndi.session')
    d = ndi_session_obj.database_read_id(swId);
    if isempty(d)
        % in the session's database under any session: the first part of
        % database_search_with_dataset, whose dataset part adds no document
        % with an id it already holds
        d = ndi_session_obj.database_read_id(swId, 'AnySession', true);
    end
    if ~isempty(d)
        swDocs = {d};
    end
end
if ~iscell(swDocs)
    swDocs = ndi_session_obj.database_search(q);
    if isempty(swDocs) && isa(ndi_session_obj, 'ndi.session')
        swDocs = ndi_session_obj.database_search_with_dataset(q);
    end
end
if numel(swDocs) ~= 1
    error('NDI:vintage:softwareNotFound', ...
        ['"%s".%s names software document %s and %d document(s) match; ' ...
         'the object class lives on that document'], ...
        className, entry.object_edge, swId, numel(swDocs));
end

swProps = swDocs{1}.document_properties;
% the `software` block, or from 2026-10-08 an `entity` of type software
objClass = ndi.v2.blockOf(swProps, 'software', 'name');
if isempty(objClass)
    error('NDI:vintage:softwareHasNoName', ...
        ['software document %s carries no `name`, and `name` is where ' ...
         'jSoftware puts the implementation class string'], swId);
end
objClass = char(objClass);
end

function v = assertionValue(ndi_document_obj, ndi_session_obj, label)
%ASSERTIONVALUE Read a kind assertion pointing AT this document.
%   The migrator writes one `term_assertion` per kind fact, carrying
%   `subject_statement.variable.name = <label>` and the answer in
%   `term.value.name`, with `subject_id` pointing back at the subject
%   (DID-matlab +migrators_j/element.m, kindAssertion).
docId = ndi.document.idOf(ndi_document_obj.document_properties);
% the call's cache (ndi.vintage.prefetchElementFields) holds the element
% class assertions it read; exactly one is the answer, anything else is
% asked again below so the same error is raised
if strcmp(label, ndi.vintage.elementLabel('class'))
    [c, hit] = ndi.vintage.elementFieldsScope('get', ...
        ['c|' char(ndi_session_obj.id()) '|' char(docId)]);
    if hit && c.count == 1 && ~isempty(c.value)
        v = c.value;
        return;
    end
end
% the element class variable is found by its node EMPTY:0000401 "software
% class" first, or by the old name the map row holds ('ndi element class',
% which migrated databases hold): ndi.vintage.elementClassQuery, Decided by
% Jess Haley, 2026-11-19 [variable terms batch 1]
% The class name is a term (term.value.name) or, since [fixture terms
% F17-F20] F19 (Decided by Jess Haley, 2026-12-01; VH-Lab/DID-matlab#568),
% text (text.value.text): both are read (ndi.vintage.elementClassStatementQuery,
% ndi.vintage.elementClassValue).
if strcmp(label, ndi.vintage.elementLabel('class'))
    statementQuery = ndi.vintage.elementClassStatementQuery();
else
    statementQuery = ndi.v2.statementQuery('assertion', 'term') & ...
        ndi.v2.fieldQuery({'statement', 'variable.name'}, 'exact_string', label);
end
q = statementQuery & ndi.v2.entityQuery(docId);
docs = ndi_session_obj.database_search(q);
if numel(docs) ~= 1
    error('NDI:vintage:assertionNotFound', ...
        ['subject %s carries %d assertion(s) labelled "%s"; exactly ' ...
         'one holds the MATLAB class to construct. Zero means this ' ...
         'subject was never an element (or the element carried no class ' ...
         'name, which the migrator skips) -- it is not an object NDI can ' ...
         'rebuild.'], docId, numel(docs), label);
end
v = ndi.vintage.elementClassValue(docs{1});
if isempty(v)
    error('NDI:vintage:assertionHasNoValue', ...
        ['the "%s" assertion on subject %s carries no term.value.name ' ...
         'and no text.value.text'], label, docId);
end
end
