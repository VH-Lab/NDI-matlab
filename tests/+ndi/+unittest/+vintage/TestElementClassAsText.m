classdef TestElementClassAsText < matlab.unittest.TestCase
%TESTELEMENTCLASSASTEXT A kept element class is read as a term AND as text.
%
%   Decided by Jess Haley, 2026-12-01, [fixture terms F17-F20] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md):
%     F19  "a kept element class name is a text assertion": VH-Lab/DID-matlab#568
%          (+migrators_j/element.m) writes the class under EMPTY:0000401
%          "software class" as `text.value(1).text`; every element migrated
%          before holds it as `term.value(1).name`.
%     F20  "no `element type` for an ensemble": an ensemble whose class is
%          kept has no `element type` assertion; its `member_of` relations
%          say it is an ensemble ([ensemble has members]).
%   A database migrated before #568 is not migrated again for this, so every
%   reader of the class reads both value kinds (ndi.vintage.elementClassValue,
%   ndi.vintage.elementClassStatementQuery, ndi.vintage.elementClassValueQuery).
%
%   The session is ndi.unittest.vintage.FakeSearchSession, which EVALUATES
%   each query against the documents (as TestElementClassByNode), so a reader
%   that still asks for a term assertion only finds nothing for the text one
%   and fails here.
%
%   UNVERIFIED: written without MATLAB; CI is the first run.

    methods (Test)

        function testTheValueIsReadInBothKinds(testCase)
            v = @ndi.vintage.elementClassValue;
            testCase.verifyEqual(v(textAssertion('a', 'e', 'ndi.probe.timeseries.mfdaq')), ...
                'ndi.probe.timeseries.mfdaq', 'text (since #568)');
            testCase.verifyEqual(v(termAssertion('a', 'e', 'ndi.neuron')), 'ndi.neuron', ...
                'a term (before #568)');
            testCase.verifyEqual(v(ndi.document(textAssertion('a', 'e', 'x.y'))), 'x.y', ...
                'an ndi.document');
            t = textAssertion('a', 'e', 'x.y');
            t = ndi.v2.setBlockField(t, 'text', 'value', {struct('text', {{'x.y'}}, 'language', '')});
            testCase.verifyEqual(v(t), 'x.y', 'a cell value and a cell text (a JSON round trip)');
            testCase.verifyEqual(v(device('e')), '', 'no value');
        end

        function testTheQueryMatchesBothKinds(testCase)
            q = ndi.vintage.elementClassStatementQuery();
            testCase.verifyTrue(matches(textAssertion('a', 'e', 'c'), q.searchstructure, false), 'text');
            testCase.verifyTrue(matches(termAssertion('a', 'e', 'c'), q.searchstructure, false), 'term');
            testCase.verifyFalse(matches(otherTextAssertion('a', 'e', 'c'), q.searchstructure, false), ...
                'a text assertion under another variable');
            f = ndi.vintage.elementClassValueQuery('contains_string', 'probe');
            testCase.verifyTrue(matches(textAssertion('a', 'e', 'ndi.probe.x'), f.searchstructure, false));
            testCase.verifyTrue(matches(termAssertion('a', 'e', 'ndi.probe.x'), f.searchstructure, false));
            testCase.verifyFalse(matches(textAssertion('a', 'e', 'ndi.neuron'), f.searchstructure, false));
        end

        function testATextClassIsRead(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
            S = session();
            testCase.verifyEqual(ndi.vintage.elementAssertionIds(S), ...
                {'el_text', 'el_term', 'ens', 'multi'});
            testCase.verifyEqual(ndi.vintage.elementAssertionIds(S, 'mfdaq'), {'el_text'}, ...
                'filtered by the class the text assertion names');
            testCase.verifyEqual(ndi.vintage.elementAssertionIds(S, 'ndi.probe'), {'el_text', 'el_term'}, ...
                'filtered by what both classes hold');
            testCase.verifyEqual(ndi.vintage.elementAssertionIds(S, 'stimulator'), {'el_term'}, ...
                'filtered by the class the term assertion names');
            textDoc = ndi.document(device('el_text'));
            testCase.verifyTrue(ndi.vintage.isEtaElement(textDoc, S));
            f = ndi.vintage.elementFields(textDoc, S);
            testCase.verifyEqual(char(f.ndi_element_class), 'ndi.probe.timeseries.mfdaq');
            testCase.verifyEqual(char(ndi.vintage.objectClass(textDoc, S)), ...
                'ndi.probe.timeseries.mfdaq');
        end

        function testATermClassIsStillRead(testCase)
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
            S = session();
            termDoc = ndi.document(device('el_term'));
            testCase.verifyTrue(ndi.vintage.isEtaElement(termDoc, S));
            f = ndi.vintage.elementFields(termDoc, S);
            testCase.verifyEqual(char(f.ndi_element_class), 'ndi.probe.timeseries.stimulator');
            testCase.verifyEqual(char(ndi.vintage.objectClass(termDoc, S)), ...
                'ndi.probe.timeseries.stimulator');
        end

        function testAKeptEnsembleIsReadByItsMembers(testCase)
            % F20: no `element type` assertion; the member_of relation says it
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set (ndi.v2.vocabQuery reads it)');
            S = session();
            f = ndi.vintage.elementFields(ndi.document(group('ens')), S);
            testCase.verifyEqual(char(f.ndi_element_class), 'lab.ensemble.custom');
            testCase.verifyEqual(char(f.type), 'ensemble');
            % a Group with no members stays one multi-unit
            f = ndi.vintage.elementFields(ndi.document(group('multi')), S);
            testCase.verifyEqual(char(f.ndi_element_class), 'lab.unit.custom');
            testCase.verifyEqual(char(f.type), 'spikes');
        end

    end
end

% ===================== the session =========================================

function S = session()
% two devices with no recording and no wiring (so the links say nothing),
% one with a text class assertion (since #568) and one with a term class
% assertion (before #568), and two Groups with a kept text class and no
% `element type` assertion, one of them with a member
docs = {device('el_text'), device('el_term'), group('ens'), group('multi'), cellEntity('u1'), ...
    textAssertion('a_text', 'el_text', 'ndi.probe.timeseries.mfdaq'), ...
    termAssertion('a_term', 'el_term', 'ndi.probe.timeseries.stimulator'), ...
    textAssertion('a_ens', 'ens', 'lab.ensemble.custom'), ...
    textAssertion('a_multi', 'multi', 'lab.unit.custom'), ...
    memberOf('r1', 'u1', 'ens')};
held = cellfun(@(p) ndi.document(p), docs, 'UniformOutput', false);
S = ndi.unittest.vintage.FakeSearchSession(@(q) answer(q, held));
end

function d = answer(q, held)
% the documents the query matches, in the order held
ss = q.searchstructure;
pick = cellfun(@(x) matches(x.document_properties, ss, false), held);
d = held(pick);
end

function tf = matches(p, ss, fieldsOnly)
% ss is a search-structure array (ANDed). isa, depends_on and or are
% evaluated here; every other operation by did.datastructures.fieldsearch.
% FIELDSONLY: P is a bare block (no document_class), for the query test.
tf = true;
for k = 1:numel(ss)
    e = ss(k);
    op = char(e.operation);
    neg = startsWith(op, '~');
    base = op(1 + neg:end);
    switch base
        case 'or'
            r = matches(p, e.param1, fieldsOnly) || matches(p, e.param2, fieldsOnly);
        case 'isa'
            r = ~fieldsOnly && isaDoc(p, char(e.param1));
        case 'depends_on'
            r = ~fieldsOnly && dependsOn(p, char(e.param1), e.param2);
        otherwise
            if fieldsOnly
                % the bare statement block stands at `statement`
                p2 = struct('statement', p);
                r = logical(did.datastructures.fieldsearch(p2, e));
            else
                if strcmp(char(e.field), 'base.id') && ~isfield(p, 'base') && isfield(p, 'id')
                    e.field = 'id';   % a flat document's id, as did2's query layer reads `base.id`
                end
                r = logical(did.datastructures.fieldsearch(p, e));
            end
            neg = false;   % fieldsearch applies '~' itself
    end
    if neg
        r = ~r;
    end
    if ~r
        tf = false;
        return;
    end
end
end

function tf = isaDoc(p, cls)
tf = false;
if ~isfield(p, 'document_class'); return; end
dc = p.document_class;
if strcmp(char(dc.class_name), cls)
    tf = true;
    return;
end
if isfield(dc, 'superclasses')
    for k = 1:numel(dc.superclasses)
        if strcmp(char(dc.superclasses(k).class_name), cls)
            tf = true;
            return;
        end
    end
end
end

function tf = dependsOn(p, name, value)
tf = false;
if ~isfield(p, 'depends_on'); return; end
want = cellstr(value);
for k = 1:numel(p.depends_on)
    dep = p.depends_on(k);
    if ~isempty(name) && ~strcmp(name, '*') && ~strcmp(char(dep.name), name)
        continue;
    end
    v = '';
    if isfield(dep, 'value'); v = char(dep.value); end
    if isfield(dep, 'document_id'); v = char(dep.document_id); end
    if any(strcmp(v, want))
        tf = true;
        return;
    end
end
end

% ===================== the documents =======================================

function p = base(id, className, superNames, deps)
p = struct();
sup = struct('class_name', [{'base'}, superNames], 'class_version', '1.0.0');
p.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', sup, 'schema_version', 'did_v2');
p.depends_on = [struct('name', 'session_id', 'value', 'sess_1'), deps];
p.base = struct('id', id, 'creation_timestamp', '2026-01-01T00:00:00.000Z');
end

function p = device(id)
p = base(id, 'entity', {}, struct('name', {}, 'value', {}));
p.entity = struct('type', struct('node', 'COB:0001300', 'name', 'device'), ...
    'local_identifier', [id ' | 1'], 'name', id);
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = group(id)
p = base(id, 'entity', {}, struct('name', {}, 'value', {}));
p.entity = struct('type', struct('node', 'NCIT:C43359', 'name', 'Group'), ...
    'local_identifier', [id ' | 1'], 'name', id);
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = cellEntity(id)
p = base(id, 'entity', {}, struct('name', {}, 'value', {}));
p.entity = struct('type', struct('node', 'CL:0000000', 'name', 'cell'), ...
    'local_identifier', [id ' | 1'], 'name', id);
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function v = classVariable()
% what DID-matlab writes: the node and the registry's label
v = struct('node', 'EMPTY:0000401', 'name', 'software class');
end

function p = textAssertion(id, entityId, cls)
% the class as TEXT ([fixture terms F17-F20] F19; DID-matlab#568)
p = base(id, 'assertion', {'statement', 'text'}, ...
    struct('name', 'entity_id', 'value', entityId));
p.statement = struct('variable', classVariable());
p.text = struct('value', struct('text', cls, 'language', ''));
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = termAssertion(id, entityId, cls)
% the class as a term (every element migrated before #568)
p = base(id, 'assertion', {'statement', 'term'}, ...
    struct('name', 'entity_id', 'value', entityId));
p.statement = struct('variable', classVariable());
p.term = struct('value', struct('node', '', 'name', cls));
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end

function p = otherTextAssertion(id, entityId, txt)
p = textAssertion(id, entityId, txt);
p = ndi.v2.setBlockField(p, 'statement', 'variable', ...
    struct('node', 'NCIT:C25393', 'name', 'Description'));   % either layout
end

function p = memberOf(id, childId, parentId)
p = base(id, 'directed_relation', {'relation'}, ...
    [struct('name', 'child_id', 'value', childId), struct('name', 'parent_id', 'value', parentId)]);
p.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member of'));
p = ndi.unittest.fixtures.flatBody(p);   % the loaded schema's layout (did-schema #414)
end
