classdef TestVintageMap < matlab.unittest.TestCase
%TESTVINTAGEMAP The vintage-aware read layer, without a database.
%
%   `ndi.vintage` is what lets NDI's object layer find and construct its
%   documents after V_eta renamed their classes, edges and fields. These
%   tests build documents by hand -- no session, no sqlite, no corpus -- so
%   they run everywhere and fail for one reason at a time.
%
%   WHAT THEY ARE GUARDING AGAINST, stated once. Every failure this layer
%   exists to fix was SILENT: `ndi.query('','isa','daqsystem')` against a
%   migrated session matched nothing, the loop over the results ran zero
%   times, and `daqsystem_load` returned {} exactly as it would for a
%   session with no daq systems. So the assertions below are mostly about
%   NOT-EMPTY and about the v1 path being untouched -- a regression here
%   reads as an empty session, not as an error.
%
%   See also: ndi.vintage.map, ndi.vintage.isaQuery,
%             ndi.vintage.objectClass, ndi.vintage.edge, ndi.vintage.field.

    methods (Test)

        function testTheMapDeclaresItsSizeAndIsWellFormed(testCase)
            % DENOMINATOR FIRST. A map that silently lost a row produces
            % exactly the empty-session symptom this package exists to fix,
            % so the count is asserted rather than assumed -- and it is the
            % count MATLAB's own `struct()` trap would have destroyed
            % (struct('fields',{cell(0,2)}) yields a 0x2 EMPTY struct array,
            % which is why map.m assigns field by field).
            m = ndi.vintage.map();
            % (9 until the six rig and clock configuration rows went with
            % their classes, [configuration shape removed], 2026-12-15)
            testCase.verifyEqual(numel(m), 3, sprintf( ...
                ['ndi.vintage.map declares %d concept(s); this test was ' ...
                 'written against 3 (element, element_epoch, ' ...
                 'epochfiles_ingested)'], numel(m)));
            for i = 1:numel(m)
                testCase.verifyNotEmpty(m(i).concept);
                testCase.verifyNotEmpty(m(i).eta_class);
                testCase.verifyEqual(size(m(i).edges, 2), 2, ...
                    sprintf('%s: edges must be N-by-2', m(i).concept));
                testCase.verifyEqual(size(m(i).fields, 2), 2, ...
                    sprintf('%s: fields must be N-by-2', m(i).concept));
                % A renamed class whose object key has no home in V_eta
                % would be unconstructable, which is the whole point.
                % Every concept must say WHERE its object class lives --
                % an edge to a software entity, or an inbound assertion.
                %
                % NARROWED, NOT WEAKENED, when element_epoch joined the map
                % (2026-08-17). This used to demand a locator from EVERY
                % row, which held only while every row was an NDI OBJECT
                % type. `element_epoch` is not one: it is data reached
                % through an element, so v1 encodes no `ndi_*_class` on it
                % and there is nothing for V_eta to have moved. The
                % v1 side now selects -- a row that names an
                % `object_field` is claiming v1 stored a MATLAB class on
                % that document, and THAT is the claim which obliges a
                % V_eta home. A row with no object_field is exempt, and a
                % row with one and no home still fails.
                if isempty(m(i).object_field)
                    testCase.verifyEmpty(m(i).object_edge, sprintf( ...
                        ['%s: declares a V_eta object edge but no v1 ' ...
                         'object_field -- one side of the pair is missing'], ...
                        m(i).concept));
                    testCase.verifyEmpty(m(i).object_assertion, sprintf( ...
                        ['%s: declares a V_eta object assertion but no v1 ' ...
                         'object_field -- one side of the pair is missing'], ...
                        m(i).concept));
                    continue;
                end
                testCase.verifyTrue( ...
                    ~isempty(m(i).object_edge) || ~isempty(m(i).object_assertion), ...
                    sprintf('%s: no V_eta object-class locator', m(i).concept));
            end
        end

        function testOnlyElementDeclinesToBridgeIsa(testCase)
            % THIS ASSERTION WAS INVERTED, and the reason it changed is
            % worth more than the assertion. It used to say `element` had
            % no map row at all, on the reasoning that a decomposed class
            % cannot be mapped. That was the wrong axis: `element` -> 5
            % documents and `daqsystem` -> 2 documents are the same shape,
            % a ROOT carrying the preserved v1 base.id plus satellites, and
            % the element migrator preserves the id exactly as the others
            % do ("becomes a `subject` with its id PRESERVED").
            %
            % What actually distinguishes element is that its root class is
            % SHARED. `acquisition_system` is a class NDI uses for nothing
            % else, so `isa` bridges cleanly; `subject` is not, so bridging
            % would return every animal as an element. That is the property
            % this test pins.
            m = ndi.vintage.map();
            nonBridging = {m(~[m.isa_bridges]).concept};
            testCase.verifyEqual(nonBridging, {'element'}, ...
                ['exactly one concept should decline to bridge `isa`, and ' ...
                 'it is `element` -- its V_eta class `subject` is shared ' ...
                 'with real specimens']);

            entry = ndi.vintage.entryFor('element');
            testCase.verifyNotEmpty(entry, 'element must have a map row');
            testCase.verifyEqual(entry.eta_class, 'subject');
            testCase.verifyNotEmpty(entry.object_assertion, ...
                'element''s object class comes from an inbound assertion');

            % pyraview stays out, and for a reason that is NOT cardinality:
            % it is not an NDI object type at all. Of the 91 NDI templates
            % only 8 declare an `ndi_*_class` field and pyraview is not
            % among them -- its documents are data, reached through an
            % element, so there is no object to reconstruct.
            testCase.verifyEmpty(ndi.vintage.entryFor('pyraview'), ...
                'pyraview is not an NDI object type');
            testCase.verifyEmpty(ndi.vintage.entryFor('session'), ...
                'V_eta renames neither session nor its class');

            % `subject` IS NOW A MAPPED NAME, and this assertion says so
            % rather than being deleted. It used to assert the opposite,
            % which was true until `element` gained a row whose eta_class
            % is `subject` -- so asking the map about `subject` now returns
            % the element row.
            %
            % That is safe ONLY because of `isa_bridges`. Every other
            % consumer does the right thing with it by construction: field
            % reads resolve to the `subject` block either way, the row
            % declares no edges, and objectClass on a real specimen fails
            % with "this subject was never an element" -- which is correct,
            % an animal is not an object NDI can rebuild. The one place it
            % WOULD matter is isaQuery, and the flag stops it there.
            [subjEntry, subjVintage] = ndi.vintage.entryFor('subject');
            testCase.verifyNotEmpty(subjEntry, ...
                'subject resolves to the element row via its eta_class');
            testCase.verifyEqual(subjEntry.concept, 'element');
            testCase.verifyEqual(subjVintage, 'V_eta');
            testCase.verifyFalse(subjEntry.isa_bridges, ...
                ['the element row must not bridge -- it is the only thing ' ...
                 'keeping `subject` being a mapped name harmless']);
        end

        function testTheRetiredConfigurationClassesHaveNoRow(testCase)
            % did-schema did_v2_go_forward_class_audit.md, Jess Haley,
            % 2026-12-15 [configuration shape removed]: the six rig and clock
            % configuration classes are gone, so neither their v1 concepts
            % nor their V_eta names have a row, and a v1 document of the six
            % reads through the v1 path.
            for c = {'daqsystem', 'filenavigator', 'daqmetadatareader', 'daqreader', ...
                    'syncgraph', 'syncrule', 'acquisition_configuration', ...
                    'acquisition_system', 'epoch_file_pattern', 'epoch_parameter_reader', ...
                    'acquisition_metadata_reader', 'acquisition_reader', ...
                    'clock_alignment_policy', 'clock_alignment_configuration'}
                testCase.verifyEmpty(ndi.vintage.entryFor(c{1}), ...
                    sprintf('%s still has a map row', c{1}));
            end
            % the daq system's isa query is the v1 class alone
            q = ndi.vintage.isaQuery('daqsystem');
            plain = ndi.query('', 'isa', 'daqsystem', '');
            testCase.verifyEqual(numel(q.searchstructure), 1);
            testCase.verifyEqual(q.searchstructure(1).param1, plain.searchstructure(1).param1);
        end

        function testIsaQueryRefusesToBridgeElement(testCase)
            % The consequence of the flag, asserted where a caller would
            % feel it. If this ever OR-s `subject` in, `getelements` starts
            % returning every animal in the session -- and because that
            % WIDENS the result nothing errors, so this is the only place
            % it would be caught.
            q = ndi.vintage.isaQuery('element');
            txt = jsonencode(q.searchstructure);
            testCase.verifySubstring(txt, 'element');
            testCase.verifyEmpty(strfind(txt, 'subject'), ...
                ['isaQuery(''element'') reaches `subject`; every specimen ' ...
                 'in the session would come back as an element']);
        end

        function testIsaQueryAsksForBothVintages(testCase)
            q = ndi.vintage.isaQuery('epochfiles_ingested');
            % `did.query` IS the right expectation and `ndi.query` is not,
            % because of an asymmetry inside did.query that this test found
            % by asserting the wrong one first:
            %
            %     and(A,B)   C = A;              <- keeps A's subclass
            %     or(A,B)    C = did.query('');  <- builds a BASE object
            %
            % So OR-ing two ndi.query objects yields a did.query. That is
            % harmless everywhere it lands -- ndi.session/database_search
            % takes {'ndi.query','did.query'}, and so do both database
            % backends' do_search -- so the requirement is did.query, and
            % demanding ndi.query would be this test inventing a constraint
            % the system does not have.
            testCase.verifyTrue(isa(q, 'did.query'));
            ss = q.searchstructure;
            % One `or` term whose halves are the two class names. Asserting
            % the NAMES rather than the structure shape keeps this readable
            % if did.query ever flattens differently.
            txt = jsonencode(ss);
            testCase.verifySubstring(txt, 'epochfiles_ingested');
            testCase.verifySubstring(txt, 'ingestion_manifest');
        end

        function testIsaQueryOnAnUnrenamedConceptIsUnchanged(testCase)
            % The safety property that lets every call site switch over
            % without auditing: a concept with no map row must produce
            % exactly the query the caller would have written.
            q = ndi.vintage.isaQuery('subject');
            plain = ndi.query('', 'isa', 'subject', '');
            testCase.verifyEqual(numel(q.searchstructure), 1);
            testCase.verifyEqual(q.searchstructure(1).operation, ...
                plain.searchstructure(1).operation);
            testCase.verifyEqual(q.searchstructure(1).param1, ...
                plain.searchstructure(1).param1);
        end

        function testEdgeNamesPassThroughWithNoRenamedEdge(testCase)
            % No row renames an edge since [configuration shape removed]
            % (2026-12-15): a v1 document, and a V_eta document of a mapped
            % class, are both read by the name asked for.
            v1  = ndi.unittest.vintage.TestVintageMap.doc('daqsystem');
            testCase.verifyEqual( ...
                ndi.vintage.edgeName(v1, 'daqreader_id'), 'daqreader_id', ...
                'a v1 document must be read exactly as before');
            man = ndi.unittest.vintage.TestVintageMap.doc('ingestion_manifest');
            testCase.verifyEqual( ...
                ndi.vintage.edgeName(man, 'filenavigator_id'), 'filenavigator_id');
            testCase.verifyEqual( ...
                ndi.vintage.edgeName(man, 'something_else_id'), 'something_else_id');
        end

        function testFieldReadsAV1Block(testCase)
            v1blk = struct();
            v1blk.fileparameters = '{''a.rhd''}';
            v1blk.epochprobemap_class = 'ndi.epoch.epochprobemap_daqsystem';
            v1 = ndi.unittest.vintage.TestVintageMap.doc( ...
                'filenavigator', 'filenavigator', v1blk);
            [val, found] = ndi.vintage.field(v1, 'epochprobemap_class');
            testCase.verifyTrue(found);
            testCase.verifyEqual(val, 'ndi.epoch.epochprobemap_daqsystem');
        end

        function testObjectNameReadsEitherHome(testCase)
            % #73 item 54 moved a name from base.name to the class's own
            % name field (the fixture class is `entity`: the
            % acquisition_system it once was is gone, [configuration shape
            % removed], 2026-12-15).
            cur = ndi.unittest.vintage.TestVintageMap.doc( ...
                'entity', 'entity', struct('name', 'camera1'));
            testCase.verifyEqual(ndi.vintage.objectName(cur), 'camera1');
            old = ndi.unittest.vintage.TestVintageMap.doc('entity', ...
                '', [], [], 'intan1');
            testCase.verifyEqual(ndi.vintage.objectName(old), 'intan1');
        end

        function testObjectNamePrefersTheOwnNameOverBaseName(testCase)
            % [carried v1 validates against NDI templates] (Jess Haley,
            % 2026-10-27): a v2 document's name is read from the class's own
            % name field; base.name is the fallback for documents migrated
            % before. A document carrying both reads the own field.
            both = ndi.unittest.vintage.TestVintageMap.doc('entity', ...
                'entity', struct('name', 'camera1'), [], 'stale_base_name');
            testCase.verifyEqual(ndi.vintage.objectName(both), 'camera1');
            % an empty own name falls back to base.name
            emptyOwn = ndi.unittest.vintage.TestVintageMap.doc('entity', ...
                'entity', struct('name', ''), [], 'intan1');
            testCase.verifyEqual(ndi.vintage.objectName(emptyOwn), 'intan1');
            % v1 `daqsystem` has no own name field: base.name
            v1 = ndi.unittest.vintage.TestVintageMap.doc('daqsystem', ...
                'daqsystem', struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq'), [], 'intan1');
            testCase.verifyEqual(ndi.vintage.objectName(v1), 'intan1');
            % an entity reads entity.name
            ent = ndi.unittest.vintage.TestVintageMap.doc('entity', ...
                'entity', struct('name', 'mouse 1'), [], '');
            testCase.verifyEqual(ndi.vintage.objectName(ent), 'mouse 1');
        end

        function testTheV1ObjectClassPathIsByteForByteTheOldOne(testCase)
            % ndi_document2ndi_object's inline read moved into
            % ndi.vintage.objectClass. If the v1 branch changed at all,
            % every unmigrated session in existence changes with it.
            v1 = ndi.unittest.vintage.TestVintageMap.doc('daqsystem', ...
                'daqsystem', struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq'));
            % No session is needed on the v1 path, and passing [] proves it:
            % a v1 document must not require a database round trip.
            testCase.verifyEqual( ...
                ndi.vintage.objectClass(v1, []), 'ndi.daq.system.mfdaq');
        end

        function testAMissingObjectClassIsNamedRatherThanEmpty(testCase)
            v1 = ndi.unittest.vintage.TestVintageMap.doc('daqsystem', ...
                'daqsystem', struct('something', 'else'));
            testCase.verifyError(@() ndi.vintage.objectClass(v1, []), ...
                'NDI:vintage:noObjectClassField');
        end

    end

    methods (Static, Access = private)

        function d = doc(className, blockName, blockStruct, deps, baseName)
            % A minimal ndi.document of a named class, optionally carrying
            % one property block. Built from a struct so these tests need no
            % schema on the path.
            %
            % THE BLOCK IS PASSED IN RATHER THAN ASSIGNED AFTERWARDS because
            % `document_properties` is SetAccess=protected on both
            % ndi.document and did.document -- a test cannot reach into a
            % constructed document to add a block.
            % Built by field assignment, not by struct() with cell/struct
            % values -- struct() unwraps a cell argument into a struct
            % ARRAY, and an empty one silently yields an empty document.

            arguments
                className {mustBeText}
                blockName = ''
                blockStruct = []
                deps = []
                baseName = ''
            end
            dc = struct();
            dc.class_name = className;
            dc.class_version = '1.0.0';
            dc.superclasses = struct('class_name', {}, 'class_version', {});
            dc.schema_version = '';

            s = struct();
            s.document_class = dc;
            s.base = struct('id', 'test_id_0001', 'session_id', 'test_sess', ...
                'name', '', 'datestamp', '2024-01-01T00:00:00.000Z');
            s.depends_on = struct('name', {}, 'value', {});
            if nargin >= 3 && ~isempty(blockName)
                s.(blockName) = blockStruct;
            end
            if nargin >= 4 && ~isempty(deps)
                s.depends_on = deps;
            end
            if nargin >= 5
                s.base.name = baseName;
            end
            d = ndi.document(s);
        end

    end

end
