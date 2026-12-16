classdef TestOneClassQueryNamesItsClass < matlab.unittest.TestCase
%TESTONECLASSQUERYNAMESITSCLASS A query in NDI's code that means one class names its class with `isa`.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-02 [a one-class query names its class]: "a query that means one
%   class keeps its `isa <class>` filter (it states intent, stays correct if
%   another class later gains the field name, and uses the class index); a
%   query leaves `isa` out only when it is meant to span classes
%   ([shared-name query allowed])". Tracked in
%   Waltham-Data-Science/did-schema#414.
%
%   A lint over src/ (nothing is searched), by DID-matlab's
%   did2.lint.oneClassQueries, whose help states the heuristic: every
%   ndi.query / did.query / did2.query call in code whose field is not ''
%   (document-level), not a did_v1 class block (a `property_list_name` of a
%   template under ndi_common/database_documents: `element.name`,
%   `base.session_id`; the block names the class) and not `id` must hold an
%   `isa` term (an 'isa' operation or an isaQuery( call) in its own
%   statement, or be listed in EXEMPTIONS below with the reason it spans
%   classes or is not a search. ndi.v2.classFieldQuery, termQuery,
%   vocabQuery, blockQuery and fieldQuery({CLASS, PATH}) add the `isa` for
%   their callers. tests/ is not read: the tests exercise the query engine
%   and the layouts on purpose (TestFlatLayoutReadBoth asserts that a
%   nested string no longer reads a flat entity).
%
%   The lint's own behaviour is tested in DID-matlab
%   (did2.unittest.testOneClassQueryNamesItsClass).

    methods (Test)
        function testNdiQueriesNameTheirClass(testCase)
            testCase.fatalAssertNotEmpty(which('did2.lint.oneClassQueries'), ...
                'did2.lint.oneClassQueries (DID-matlab V2) is not on the path');
            here = fileparts(mfilename('fullpath'));   % <root>/tests/+ndi/+unittest/+v2
            root = fileparts(fileparts(fileparts(fileparts(here))));
            r = did2.lint.oneClassQueries(root, 'Folders', {'src'}, ...
                'V1Templates', {fullfile('src', 'ndi', 'ndi_common', 'database_documents')}, ...
                'Allow', exemptions());
            fprintf('%s', r.Summary);   % the denominator first
            testCase.verifyGreaterThan(r.Files, 0, sprintf('no .m files under %s', root));
            testCase.verifyGreaterThan(numel(r.Calls), 0, 'no query constructor call found');
            testCase.verifyGreaterThan(r.Templates, 0, 'no did_v1 template read');
            testCase.verifyTrue(all(ismember({'base', 'element', 'subject'}, r.V1Blocks)), ...
                'the did_v1 base, element and subject blocks were not read');
            testCase.verifyEmpty(r.Violations, ['A query that means one class names its ' ...
                'class with `isa` in the same statement ([a one-class query names its ' ...
                'class], Jess Haley, 2026-12-02); a query meant to span classes, or one ' ...
                'whose `isa` is in another statement, is listed in exemptions() with ' ...
                'its reason.' newline r.Summary]);
        end
    end
end

function x = exemptions()
% {file, first argument, why it spans classes, is not a search, or names its class elsewhere}
scope = ['the object''s own search query (base.session_id and v1 class-block ' ...
    'paths such as app.name); the class is named by the isa it is anded with ' ...
    'in the following statements'];
backend = 'the database backend rebuilding a query it was given (no new term)';
helper = ['a helper that takes the class from its caller: a V_eta class goes ' ...
    'through ndi.v2.classFieldQuery (isa plus the flat path); a did_v1 class ' ...
    'is its nested block path, which names it'];
retired = ['the nested block path of acquisition_system (renamed ' ...
    'acquisition_configuration, retired by [configuration shape removed], ' ...
    'did-schema#565): the block names the class, as a v1 block does; it reads ' ...
    'only documents written before the flat layout'];
x = {
    'src/ndi/+ndi/+app/+stimulus/decoder.m', 'E.searchquery()', scope
    'src/ndi/+ndi/+app/+stimulus/tuning_response.m', 'E.searchquery()', scope
    'src/ndi/+ndi/+app/spikeextractor.m', 'ndi_app_spikeextractor_obj.searchquery()', scope
    'src/ndi/+ndi/+app/spikesorter.m', 'ndi_app_spikesorter_obj.session.searchquery()', scope
    'src/ndi/+ndi/element.m', 'ndi_element_obj.session.searchquery()', ...
        'the session scope (base.session_id); the following statements add the element''s v1 element.* block paths'
    'src/ndi/+ndi/session.m', 'ndi_session_obj.searchquery()', ...
        'the session scope (base.session_id); getelements ands it with q_t, which starts as isa element'
    'src/ndi/+ndi/session.m', 'varargin{i}', ...
        'getelements: the caller''s property (element.name, probe.type, ...) anded into q_t, which starts as isa element'
    'src/ndi/+ndi/session.m', 'rest', ...
        'daqsystem_load: the caller''s name/value pairs anded into q, which starts as ndi.vintage.isaQuery(''daqsystem'')'
    'src/ndi/+ndi/session.m', 'acquisition_system.name', retired
    'src/ndi/+ndi/+daq/system.m', 'acquisition_system.name', retired
    'src/ndi/+ndi/+database/+implementations/+database/did2sqlite.m', 'p1', backend
    'src/ndi/+ndi/+database/+implementations/+database/did2sqlite.m', 'p2', backend
    'src/ndi/+ndi/+database/+implementations/+database/did2sqlite.m', 'sHere(j).field', backend
    'src/ndi/+ndi/+database/+implementations/+database/did2sqlite.m', 'ss', backend
    'src/ndi/+ndi/+database/+implementations/+database/didsqlite.m', 'ss', backend
    'src/ndi/+ndi/+v2/blockQuery.m', 'strjoin([names(k), restParts], ''.'')', helper
    'src/ndi/+ndi/+v2/classFieldQuery.m', '[className ''.'' fieldPath]', helper
    'src/ndi/+ndi/+v2/fieldQuery.m', 'p', helper
    'src/ndi/+ndi/+v2/termQuery.m', '[pp sub]', helper
    'src/ndi/+ndi/+v2/vocabQuery.m', '[field sub]', helper
    'src/ndi/+ndi/+vintage/edgeIn.m', 'ss', ...
        'a depends_on term (document-level) set on the search structure, a list of ids'
    'src/ndi/+ndi/query.m', 'inputs{:}', 'ndi.query''s own constructor'
    'src/ndi/+ndi/+v2/hasWildcardOperator.m', 'a', ...
        'probes whether the wildcard operator exists: the query is built and dropped, never searched'
    'src/ndi/docs/developer_notes/demo/sessions/ndi_getdaqsfromprobe.m', 'ndi.document.id', ...
        'a developer-notes demo script (no NDI code calls it): an id lookup, in the pre-2020 ndi.document block'
    'src/ndi/docs/developer_notes/demo/sessions/ndi_getsessioninfo.m', 'ndi.document.id', ...
        'a developer-notes demo script (no NDI code calls it): an id lookup, in the pre-2020 ndi.document block'
    };
end
