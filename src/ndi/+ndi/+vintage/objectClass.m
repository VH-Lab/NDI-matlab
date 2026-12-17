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
%   V_eta has no such field. A migrated element's class is read from the
%   "ndi element class" assertion about it. The one-hop lookup to a
%   `software` entity named by `software_id` (the rig and clock
%   configuration classes') is gone with those classes (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]).
%
%   Errors (all named, none silent -- an unconstructable object must not
%   come back as empty):
%       NDI:vintage:noObjectClassField  v1 document, field absent
%       NDI:vintage:notAnObjectConcept  a mapped class that is no NDI object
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

% A MAPPED CLASS THAT IS NOT AN NDI OBJECT AT ALL. `element_epoch` and
% `epochfiles_ingested` have map rows for their class renames, and v1 stores
% no `ndi_*_class` on them -- there is no object to build and never was.
error('NDI:vintage:notAnObjectConcept', ...
    ['"%s" (v1 "%s") is not an NDI object type -- ndi.vintage.map ' ...
     'carries it for its class rename only, and v1 stored no ' ...
     'implementation class on it. There is nothing to construct.'], ...
    className, entry.v1_class);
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
