classdef TestElementNamedOutsideAnEpoch < matlab.unittest.TestCase
%TESTELEMENTNAMEDOUTSIDEANEPOCH A device named only by a statement on no epoch reads back as an element.
%
%   Decided by Jess Haley, 2026-11-30 [any instrument is a link] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1314): a
%   device entity is read as an element (getelements, [element recognised
%   by its links]) when ANY statement names it as `instrument_id` -- a
%   recording observation, any other observation, a manipulation or a
%   calculation -- whether or not the statement's time is on an epoch, or
%   when a wiring relation names it. There is no epoch condition. A device
%   named by no statement and no wiring is still a device, not an element
%   ([unlinked device is not an element], 2026-11-11).
%
%   THE SYRINGE CASE, ON A REAL SESSION. A v1 session is built from code
%   (the Intan file NDI ships, as ndi.unittest.migrate.TestReadTimeseriesEquivalence
%   builds it: the n-trode probe `ctx` with one epoch), with two more v1
%   probes that have NO epochs: `syringe_1` (type intraoral-cannula, a
%   stimulator class) and `idle_1` (type stimulator). It is migrated with
%   ndi.migrate.local and reopened. Named by no interaction, both are
%   carried whole as v1 under carry-206 and read back as in v1, getelements
%   listing all three ([unnamed devices carry as v1], did-schema
%   did_v2_go_forward_class_audit.md, which replaces the "keeps its v2
%   device entity" clause of [unlinked device is not an element]; the
%   control). Then the test writes syringe_1's v2 device entity itself (the
%   documents DID-matlab's migration makes of its v1 element, replacing the
%   carried v1 document, as a dataset's own import would map it) and adds
%   ONE session-level manipulation, timed "during the session" (the
%   session's one shared time, did2.convert.sessionTime: on no epoch; the
%   schema requires a manipulation to have a time reference), whose instrument is `syringe_1` and whose entity is
%   the animal (a bath manipulation's shape, value kind `formulation`, as
%   ndi.migrate.internal.stimulusBathToBath writes it; added unvalidated,
%   as ndi.unittest.vintage.TestStimulatorRowFromWiring adds its
%   manipulations). After that, `syringe_1` must read back from
%   getelements and getprobes, and the v1 object code must handle its EMPTY
%   epoch table cleanly (epochtable, numepochs, the probe's epochtable).
%   `idle_1`, named by nothing, must still not be an element.
%
%   No epoch condition is added back if this breaks: a failure here is
%   reported as what breaks.
%
%   Filtered (never passed) when mksqlite, DID-matlab's did2 converter or a
%   v2 schema set with `entity` is missing. test-eta-migrate-e2e.yml runs it.

    properties
        Root = ''
        SetupError = ''
        V1Names = {}      % getelements on the v1 session, by name
        V1ProbeNames = {} % getprobes on the v1 session, by name
        CarriedIds = struct('syringe_1', '', 'idle_1', '')   % the carried v1 element ids
        Before = struct() % the migrated session, nothing added
        After = struct()  % the migrated session with the manipulation
        ManipulationId = ''
        SyringeId = ''
        SyringeIdBefore = ''   % syringe_1's v2 device entity as migrated (none: carried)
        IdleId = ''
        Stated = false   % membership stated: the carry of [unnamed devices carry as v1] runs
    end

    properties (Constant)
        SubjectString = 'anteater27@nosuchlab.org'
    end

    methods (TestClassSetup)
        function buildMigrateAdd(testCase)
            testCase.assumeFalse(isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeFalse(isempty(which('did2.convert.v1_to_v2')), ...
                'did2.convert.v1_to_v2 (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(which('did2.schema.cache')) && ...
                did2.schema.cache.shared().hasClass('entity'), ...
                'no v2 schema set (`entity`) where did2.schema.cache looks');
            P = ndi.unittest.vintage.TestElementNamedOutsideAnEpoch;
            testCase.Root = tempname;
            mkdir(testCase.Root);
            root = testCase.Root;
            testCase.addTeardown(@() P.removeDir(root));
            try
                % ---- the v1 session: ctx (one epoch), syringe_1 and idle_1 (none)
                ndi.unittest.migrate.TestReadTimeseriesEquivalence.buildIntanSession(root);
                S = ndi.session.dir(root);
                % the probes' element documents: v1 writes ctx's when
                % getprobes builds it from the probe map (without it the
                % migration has no ctx element and no wiring at all)
                assert(numel(S.getprobes()) == 1, 'expected the one probe ctx');
                ndi.probe.timeseries.stimulator(S, 'syringe_1', 1, 'intraoral-cannula', P.SubjectString);
                ndi.probe.timeseries.stimulator(S, 'idle_1', 1, 'stimulator', P.SubjectString);
                S.cache.clear();
                testCase.V1Names = P.namesOf(S.getelements());
                testCase.V1ProbeNames = P.namesOf(S.getprobes());
                clear S
                % ---- migrated, nothing added: the control
                result = ndi.migrate.local(root, 'Validate', true, 'Backup', false);
                assert(isempty(result.quarantine), '%d document(s) quarantined', ...
                    numel(result.quarantine));
                S = ndi.session.dir(root);
                % the carry of an entity no interaction names runs where
                % membership is stated ([an entity no interaction names is
                % carried for mapping], under [session membership is stated,
                % not stored]); on a schema that stores the session the
                % devices keep their v2 entities, as before
                testCase.Stated = ndi.v2.sessionIsStated();
                testCase.SyringeIdBefore = P.deviceId(S, 'syringe_1');
                testCase.IdleId = P.deviceId(S, 'idle_1');
                testCase.CarriedIds.syringe_1 = P.v1ElementId(S, 'syringe_1');
                testCase.CarriedIds.idle_1 = P.v1ElementId(S, 'idle_1');
                testCase.Before = P.read(S);
                subjects = S.database_search(ndi.query('', 'isa', 'subject', ''));
                assert(isscalar(subjects), 'expected one animal, found %d', numel(subjects));
                subjectId = char(subjects{1}.id());
                sid = char(S.id());
                % ---- syringe_1's v2 device entity, written by the test
                % ([unnamed devices carry as v1]): the documents DID-matlab's
                % migration makes of the carried v1 element, in place of it
                restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
                written = {};
                if testCase.Stated
                    v1Doc = S.database_search(ndi.query('base.id', 'exact_string', ...
                        testCase.CarriedIds.syringe_1, ''));
                    assert(isscalar(v1Doc), 'syringe_1''s carried v1 element was not found');
                    converted = did2.convert.v1_to_v2({v1Doc{1}.document_properties}, ...
                        'Validate', false, 'TargetVersion', 'did_v2');
                    assert(isempty(converted.quarantine) && ~isempty(converted.migrated), ...
                        'DID-matlab did not convert syringe_1''s v1 element');
                    written = reshape(converted.migrated, 1, []);
                    % its id is read from the documents written: where
                    % membership is stated, nothing places the new entity in
                    % the session until the manipulation below names it, so a
                    % session search would not find it yet
                    testCase.SyringeId = P.deviceIdIn(converted.migrated, 'syringe_1');
                    assert(~isempty(testCase.SyringeId), ...
                        'DID-matlab''s conversion of syringe_1''s v1 element made no device entity');
                else
                    testCase.SyringeId = testCase.SyringeIdBefore;   % kept by the migration
                end
                clear S subjects
                % ---- one session-level manipulation made with the syringe
                % "during the session", not an epoch: the time model's
                % (did-schema #449) session's one shared time,
                % did2.convert.sessionTime
                during = did2.convert.sessionTime(sid);
                m = did2.build.statement('manipulation', subjectId, 'bath solution', [], ...
                    'ValueKind', 'formulation', 'ValueId', char(ndi.ido.unique_id()), ...
                    'TimeReferenceIds', {ndi.document.idOf(during)}, ...
                    'InstrumentId', testCase.SyringeId, 'SessionId', sid, 'Validate', false);
                doc = did2.document(m);
                testCase.ManipulationId = char(doc.get('base.id'));
                raw = did2.database.sqlitedb(ndi.unittest.vintage.TestStimulatorRowFromWiring.v2File(root));
                if testCase.Stated
                    raw.remove(testCase.CarriedIds.syringe_1);
                end
                raw.add([written, {did2.document(during), doc}], 'Validate', false);
                raw.close();
                clear restore raw
                S = ndi.session.dir(root);
                S.cache.clear();
                testCase.After = P.read(S);
            catch ME
                testCase.SetupError = P.errorText(ME);
            end
        end
    end

    methods (Test)

        function testTheV1SessionListsAllThreeProbes(testCase)
            % the baseline: v1 lists every element document, epochs or not
            testCase.ready();
            fprintf('  v1 getelements: %s\n', strjoin(sort(testCase.V1Names), ', '));
            testCase.verifyEqual(sort(testCase.V1Names), {'ctx', 'idle_1', 'syringe_1'});
        end

        function testNoStatementNoElementBeforeTheManipulation(testCase)
            % CONTROL: migrated, with no interaction naming syringe_1 or
            % idle_1, both are carried whole as v1 under carry-206, have no
            % v2 device entity, and read back as in v1 ([unnamed devices
            % carry as v1], replacing the "keeps its v2 device entity"
            % clause of [unlinked device is not an element])
            testCase.ready();
            B = testCase.Before;
            if ~testCase.Stated
                % a schema that stores the session: nothing is carried, both
                % keep their device entity and neither is an element
                % ([unlinked device is not an element])
                testCase.verifyNotEmpty(testCase.SyringeIdBefore, 'syringe_1 has no device entity');
                testCase.verifyNotEmpty(testCase.IdleId, 'idle_1 has no device entity');
                testCase.verifyEmpty(B.elementsErr, ['getelements raised: ' B.elementsErr]);
                testCase.verifyEqual(B.elementNames, {'ctx'}, ...
                    'a device no statement and no wiring names was listed as an element');
                testCase.verifyFalse(any(strcmp(B.probeNames, 'syringe_1')) || ...
                    any(strcmp(B.probeNames, 'idle_1')), ...
                    'getprobes listed a device no statement and no wiring names');
                return;
            end
            testCase.verifyEmpty(testCase.SyringeIdBefore, 'syringe_1 has a v2 device entity although it is carried');
            testCase.verifyEmpty(testCase.IdleId, 'idle_1 has a v2 device entity although it is carried');
            testCase.verifyNotEmpty(testCase.CarriedIds.syringe_1, 'syringe_1 is not carried as its v1 element');
            testCase.verifyNotEmpty(testCase.CarriedIds.idle_1, 'idle_1 is not carried as its v1 element');
            testCase.verifyEmpty(B.elementsErr, ['getelements raised: ' B.elementsErr]);
            fprintf('  migrated, nothing added, getelements: %s\n', strjoin(sort(B.elementNames), ', '));
            testCase.verifyEqual(sort(B.elementNames), {'ctx', 'idle_1', 'syringe_1'}, ...
                'the carried v1 elements do not read back as in v1');
            testCase.verifyEqual(sort(B.elementNames), sort(testCase.V1Names), 'getelements differs from v1');
            testCase.verifyEqual(sort(B.probeNames), sort(testCase.V1ProbeNames), 'getprobes differs from v1');
        end

        function testASessionLevelManipulationMakesItsInstrumentAnElement(testCase)
            % [any instrument is a link]: the manipulation is on no epoch
            testCase.ready();
            A = testCase.After;
            testCase.verifyEmpty(A.elementsErr, ['getelements raised: ' A.elementsErr]);
            fprintf('  with the manipulation, getelements: %s\n', strjoin(sort(A.elementNames), ', '));
            % idle_1 is still its carried v1 element ([unnamed devices carry
            % as v1]) where membership is stated; elsewhere it is no element
            if testCase.Stated
                testCase.verifyEqual(sort(A.elementNames), {'ctx', 'idle_1', 'syringe_1'});
            else
                testCase.verifyEqual(sort(A.elementNames), {'ctx', 'syringe_1'});
            end
            testCase.verifyEqual(A.syringe.class, 'ndi.probe.timeseries.stimulator', ...
                'syringe_1 did not rebuild as its v1 probe class (intraoral-cannula)');
            testCase.verifyEqual(A.syringe.type, 'intraoral-cannula');
            testCase.verifyTrue(any(strcmp(A.linkEvidence, testCase.ManipulationId)), ...
                'the manipulation is not the evidence that makes syringe_1 an element');
        end

        function testTheDeviceNamedByNothingReadsBackAsInV1(testCase)
            % CONTROL for the test above, in the same session, inverted by
            % [unnamed devices carry as v1]: idle_1, named by nothing, is
            % its carried v1 element, which getelements lists as v1 does;
            % it has no v2 device entity, so no link kind
            testCase.ready();
            A = testCase.After;
            if ~testCase.Stated
                % a schema that stores the session: idle_1 keeps its device
                % entity and is no element ([unlinked device is not an element])
                testCase.verifyFalse(any(strcmp(A.elementNames, 'idle_1')), ...
                    'idle_1, named by no statement and no wiring, was listed by getelements');
                testCase.verifyFalse(any(strcmp(A.probeNames, 'idle_1')), ...
                    'idle_1, named by no statement and no wiring, was listed by getprobes');
                testCase.verifyEqual(A.idleLinkKind, '', ...
                    'idle_1 has a link kind although nothing names it');
                return;
            end
            testCase.verifyTrue(any(strcmp(A.elementNames, 'idle_1')), ...
                'idle_1, carried as v1, is not listed by getelements as in v1');
            testCase.verifyEqual(any(strcmp(A.probeNames, 'idle_1')), ...
                any(strcmp(testCase.V1ProbeNames, 'idle_1')), ...
                'getprobes lists idle_1 differently from v1');
            testCase.verifyEqual(A.idleLinkKind, '', ...
                'idle_1 has a link kind although nothing names it');
        end

        function testItsEmptyEpochTableIsHandledByTheV1Code(testCase)
            % The element has no epoch: its epoch table is empty, and the v1
            % object code reads that without an error
            testCase.ready();
            y = testCase.After.syringe;
            fprintf(['  syringe_1: epochtable %s (%d), numepochs %s (%s), ' ...
                'getprobes %s (%d), probe epochtable %s (%d), subject "%s"\n'], ...
                okText(y.epochtableErr), y.epochCount, okText(y.numepochsErr), ...
                num2str(y.numepochs), okText(y.probeErr), y.probeCount, ...
                okText(y.probeEpochtableErr), y.probeEpochCount, y.subject_id);
            testCase.verifyEmpty(y.epochtableErr, ['epochtable raised: ' y.epochtableErr]);
            testCase.verifyEqual(y.epochCount, 0, 'the element has no epoch, yet its table has rows');
            testCase.verifyEmpty(y.numepochsErr, ['numepochs raised: ' y.numepochsErr]);
            testCase.verifyEqual(y.numepochs, 0);
            testCase.verifyEmpty(y.probeErr, ['getprobes(''name'', ''syringe_1'') raised: ' y.probeErr]);
            testCase.verifyEqual(y.probeCount, 1, 'getprobes did not list syringe_1 once');
            testCase.verifyEmpty(y.probeEpochtableErr, ['the probe''s epochtable raised: ' y.probeEpochtableErr]);
            testCase.verifyEqual(y.probeEpochCount, 0);
            testCase.verifyEmpty(testCase.After.probesErr, ['getprobes raised: ' testCase.After.probesErr]);
        end

        function testTheWiringReadAsValuesIsTheWiringSearched(testCase)
            % ndi.vintage.linkedElements reads a relation's term as values
            % of the relations its ends find, not by a term search (which a
            % flat schema rechecks by decoding: NDI Dab run 48980032429).
            % On this real session it must give what the term search gives:
            % ctx's evidence holds every `connected to` relation the search
            % finds with ctx as its child, and no other relation naming ctx
            testCase.ready();
            P = ndi.unittest.vintage.TestElementNamedOutsideAnEpoch;
            S = ndi.session.dir(testCase.Root);
            ctx = P.deviceId(S, 'ctx');
            testCase.assertNotEmpty(ctx, 'ctx has no device entity');
            ends = ndi.vintage.edgeIn('child_id', {ctx}) | ndi.vintage.edgeIn('child', {ctx});
            searched = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ...
                ndi.v2.vocabQuery({'directed_relation', 'relation'}, 'relation', 'connected_to') & ends);
            searchedIds = cellfun(@(d) char(d.id()), searched, 'UniformOutput', false);
            anyRel = S.database_search(ndi.query('', 'isa', 'directed_relation', '') & ends);
            otherIds = setdiff(cellfun(@(d) char(d.id()), anyRel, 'UniformOutput', false), searchedIds);
            scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
            L = ndi.vintage.linkedElements(S);
            clear scope
            testCase.assertTrue(isKey(L.evidence, ctx), 'ctx is not a linked element');
            ev = L.evidence(ctx);
            fprintf('  ctx: %d wiring relation(s) by the term search, %d other relation(s) naming it; evidence %d document(s)\n', ...
                numel(searchedIds), numel(otherIds), numel(ev));
            testCase.verifyNotEmpty(searchedIds, 'ctx has no wiring relation (nothing measured)');
            testCase.verifyTrue(all(ismember(searchedIds, ev)), ...
                'a wiring relation the term search finds is not in ctx''s evidence');
            testCase.verifyFalse(any(ismember(otherIds, ev)), ...
                'a relation that is not `connected to` is in ctx''s evidence');
        end

        function testTheRecordedProbeStillReads(testCase)
            % the session's recorded probe is unaffected
            testCase.ready();
            A = testCase.After;
            testCase.verifyTrue(any(strcmp(A.probeNames, 'ctx')), 'getprobes lost ctx');
            testCase.verifyEmpty(A.ctxEpochtableErr, ['ctx epochtable raised: ' A.ctxEpochtableErr]);
            testCase.verifyEqual(A.ctxEpochCount, testCase.Before.ctxEpochCount, ...
                'ctx''s epoch count changed when the manipulation was added');
            testCase.verifyGreaterThan(A.ctxEpochCount, 0, 'ctx has no epoch (nothing measured)');
        end
    end

    methods (Access = private)
        function ready(testCase)
            testCase.assertEmpty(testCase.SetupError, ...
                ['building, migrating or editing the fixture raised: ' testCase.SetupError]);
        end
    end

    methods (Static)
        function R = read(S)
            % what getelements and getprobes give, and the syringe's and
            % ctx's epoch tables, each kept with its error
            P = ndi.unittest.vintage.TestElementNamedOutsideAnEpoch;
            R = struct('elementNames', {{}}, 'elementsErr', '', 'probeNames', {{}}, ...
                'probesErr', '', 'linkEvidence', {{}}, 'idleLinkKind', '', ...
                'ctxEpochtableErr', 'ctx not found', 'ctxEpochCount', 0);
            R.syringe = struct('class', '', 'type', '', 'subject_id', '', ...
                'epochtableErr', 'syringe_1 not listed by getelements', 'epochCount', NaN, ...
                'numepochsErr', 'syringe_1 not listed by getelements', 'numepochs', NaN, ...
                'probeErr', '', 'probeCount', 0, ...
                'probeEpochtableErr', 'syringe_1 not listed by getprobes', 'probeEpochCount', NaN);
            els = {};
            try
                els = P.asCell(S.getelements());
                R.elementNames = P.namesOf(els);
            catch ME
                R.elementsErr = P.errorText(ME);
            end
            probes = {};
            try
                probes = P.asCell(S.getprobes());
                R.probeNames = P.namesOf(probes);
            catch ME
                R.probesErr = P.errorText(ME);
            end
            try
                scope = ndi.vintage.elementFieldsScope('open'); %#ok<NASGU>
                L = ndi.vintage.linkedElements(S);
                syr = P.deviceId(S, 'syringe_1');
                if isKey(L.evidence, syr)
                    R.linkEvidence = L.evidence(syr);
                end
                idle = P.deviceId(S, 'idle_1');
                if isKey(L.kind, idle)
                    R.idleLinkKind = L.kind(idle);
                end
                clear scope
            catch ME
                R.linkEvidence = {['linkedElements raised: ' P.errorText(ME)]};
            end
            for k = 1:numel(probes)
                if strcmp(char(probes{k}.name), 'ctx')
                    try
                        R.ctxEpochCount = numel(probes{k}.epochtable());
                        R.ctxEpochtableErr = '';
                    catch ME
                        R.ctxEpochtableErr = P.errorText(ME);
                    end
                    break;
                end
            end
            hit = els(cellfun(@(o) strcmp(char(o.name), 'syringe_1'), els));
            if isscalar(hit)
                e = hit{1};
                R.syringe.class = class(e);
                R.syringe.type = char(e.type);
                R.syringe.subject_id = char(e.subject_id);
                try
                    R.syringe.epochCount = numel(e.epochtable());
                    R.syringe.epochtableErr = '';
                catch ME
                    R.syringe.epochtableErr = P.errorText(ME);
                end
                try
                    R.syringe.numepochs = e.numepochs();
                    R.syringe.numepochsErr = '';
                catch ME
                    R.syringe.numepochsErr = P.errorText(ME);
                end
                try
                    p = P.asCell(S.getprobes('name', 'syringe_1'));
                    R.syringe.probeCount = numel(p);
                    if isscalar(p)
                        try
                            R.syringe.probeEpochCount = numel(p{1}.epochtable());
                            R.syringe.probeEpochtableErr = '';
                        catch ME
                            R.syringe.probeEpochtableErr = P.errorText(ME);
                        end
                    end
                catch ME
                    R.syringe.probeErr = P.errorText(ME);
                end
            end
        end

        function id = deviceId(S, name)
            % the device entity whose entity.name is NAME ('' if none)
            id = '';
            docs = S.database_search(ndi.query('', 'isa', 'entity', ''));
            for k = 1:numel(docs)
                p = ndi.v2.props(docs{k});
                if ndi.v2.hasBlock(p, 'entity') && isfield(ndi.v2.blockStruct(p, 'entity'), 'name') && ...
                        strcmp(char(ndi.v2.blockOf(p, 'entity', 'name')), name) && ...
                        strcmp(ndi.vintage.elementEntityType(p), 'device')
                    id = char(ndi.document.idOf(p));
                    return;
                end
            end
        end

        function id = deviceIdIn(docs, name)
            % the device entity among the did2 documents DOCS whose
            % entity.name is NAME ('' if none)
            id = '';
            for k = 1:numel(docs)
                p = docs{k}.toStruct();
                if ndi.v2.hasBlock(p, 'entity') && isfield(ndi.v2.blockStruct(p, 'entity'), 'name') && ...
                        strcmp(char(ndi.v2.blockOf(p, 'entity', 'name')), name) && ...
                        strcmp(ndi.vintage.elementEntityType(p), 'device')
                    id = char(ndi.document.idOf(p));
                    return;
                end
            end
        end

        function id = v1ElementId(S, name)
            % the v1 `element` document whose element.name is NAME, carried
            % whole as v1 ('' if none)
            id = '';
            docs = S.database_search(ndi.query('element.name', 'exact_string', name, ''));
            for k = 1:numel(docs)
                p = docs{k}.document_properties;
                if isfield(p, 'element') && ~ndi.v2.isFlatDocument(p)
                    id = char(docs{k}.id());
                    return;
                end
            end
        end

        function c = asCell(x)
            if isempty(x)
                c = {};
            elseif iscell(x)
                c = reshape(x, 1, []);
            else
                c = {x};
            end
        end

        function n = namesOf(objs)
            objs = ndi.unittest.vintage.TestElementNamedOutsideAnEpoch.asCell(objs);
            n = cellfun(@(o) char(o.name), objs, 'UniformOutput', false);
            n = unique(n);   % a probe map's duplicates of one probe count once
        end

        function s = errorText(ME)
            s = sprintf('%s (%s)', ME.message, ME.identifier);
            if ~isempty(ME.stack)
                s = sprintf('%s at %s line %d', s, ME.stack(1).name, ME.stack(1).line);
            end
        end

        function removeDir(d)
            try
                if isfolder(d); rmdir(d, 's'); end
            catch
            end
        end
    end
end

function s = okText(err)
if isempty(err)
    s = 'ok';
else
    s = ['ERROR ' err];
end
end
