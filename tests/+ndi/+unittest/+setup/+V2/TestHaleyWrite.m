classdef TestHaleyWrite < matlab.unittest.TestCase
%TESTHALEYWRITE The Haley v2 import, written: one C. elegans session and one
%E. coli session, over TestHaleyRecordings' synthetic fixture.
%
%   Runs import_V2 with 'Write', true and 'Sessions' set, then reads the
%   session back: the documents in its v2 database (each recording's file
%   recorded by location, not held), an otherwise empty session folder, and
%   the acquisition systems as NDI rebuilds them (daqsystem_load), whose
%   navigator (ndi.file.navigator.bodies) finds the epochs, raw files and
%   probe maps through the documents. The placeholder videos are not real
%   videos, so nothing reads frames.

    properties
        Root
        Out
    end

    methods (TestClassSetup)
        function fixture(testCase)
            % the Haley import's rigs are stated ([DAQ setup is statements
            % about the rig], [clock alignment setup is statements about the
            % rigs], Jess Haley, 2026-12-10): each rig's device and its one
            % "epoch file format" assertion, MPEG-4 or TIFF, which are in the
            % closed value list of "epoch file format" ([MPEG-4 and TIFF are
            % epoch file formats], did_v2_go_forward_class_audit.md). The
            % configuration shape, and its counts here, are gone (2026-12-15
            % [configuration shape removed]).
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            testCase.Root = tempname;
            testCase.addTeardown(@() rmdir(testCase.Root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(testCase.Root);
            % the output beside the raw data (nothing is written there)
            testCase.Out = fullfile(testCase.Root, 'haley_V2');
        end
    end

    methods (Test)
        function testExclusionReasonAndAPlateNotFilmed(testCase)
            % decision #73: an excluded plate carries its day's note when the
            % day is marked `include = no`; a plate never filmed gets
            % video recording (NCIT:C91063) = false and is not excluded. Both
            % are logical assertions, false, made only where they hold.
            session = table({ndi.ido.unique_id()}, {'concentration_0001'}, false, ...
                {'no contrast video, so patches are poorly aligned'}, ...
                'VariableNames', {'session_id', 'local_identifier', 'include', 'notes'});
            S = table({'concentration_0001'; 'concentration_0001'}, {'assay_plate'; 'assay_plate'}, ...
                {'p1'; 'p2'}, [true; false], [true; false], ...
                'VariableNames', {'session', 'kind', 'local_identifier', 'exclude', 'filmed'});
            ids = containers.Map({'p1', 'p2'}, {ndi.ido.unique_id(), ndi.ido.unique_id()});
            out = ndi.setup.conv.haley.assertionDocuments(session, S, ids);
            testCase.verifyEqual(out.counts.plate_excluded, 1);
            testCase.verifyEqual(out.counts.plate_not_filmed, 1);
            docs = cellfun(@newNames, out.documents, 'UniformOutput', false);
            pick = @(var) docs(cellfun(@(d) strcmpi(ndi.v2.blockOf(d, 'statement', 'variable').name, var), docs));
            % the reason is the tag's notes; with a schema whose statements
            % have no notes, a text statement beside it
            ex = pick('inclusion in analysis');
            testCase.verifyNumElements(ex, 1);
            testCase.verifyEqual(ndi.v2.blockOf(ex{1}, 'statement', 'variable').node, 'EMPTY:0000314');
            testCase.verifyFalse(logical(ndi.v2.valueCell(ex{1}, 'logical').logical));
            nf = pick('video recording');
            testCase.verifyNumElements(nf, 1);
            testCase.verifyEqual(ndi.v2.blockOf(nf{1}, 'statement', 'variable').node, 'NCIT:C91063');
            testCase.verifyFalse(logical(ndi.v2.valueCell(nf{1}, 'logical').logical));
            testCase.verifyEqual(ndi.v2.blockOf(ex{1}, 'statement', 'notes'), 'no contrast video, so patches are poorly aligned');
            testCase.verifyEqual(ndi.v2.blockOf(nf{1}, 'statement', 'notes'), 'Prepared but not filmed: no video.');
            testCase.verifyEmpty(pick('reason for inclusion in analysis'));

            % a day marked `include = yes` gives an exclusion no reason
            session.include = true;
            out = ndi.setup.conv.haley.assertionDocuments(session, S, ids);
            docs = cellfun(@newNames, out.documents, 'UniformOutput', false);
            pick = @(var) docs(cellfun(@(d) strcmpi(ndi.v2.blockOf(d, 'statement', 'variable').name, var), docs));
            ex = pick('inclusion in analysis');
            testCase.verifyNumElements(ex, 1);
            testCase.verifyEmpty(pick('reason for inclusion in analysis'));
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(ex{1}, 'statement'), 'notes') && ~isempty(ndi.v2.blockOf(ex{1}, 'statement', 'notes')));
        end

        function testABacterialPatchHasItsCultureType(testCase)
            % decisions #104, #139: a patch with bacteria carries culture type
            % (EMPTY:0000357) = bacterial patch (EMPTY:0000325); a patch of LB
            % alone is not a bacterial patch and gets none. NCIT Sample Type
            % is not written.
            session = table({ndi.ido.unique_id()}, {'concentration_0001'}, ...
                'VariableNames', {'session_id', 'local_identifier'});
            S = table({'concentration_0001'; 'concentration_0001'}, {'patch'; 'patch'}, ...
                {'p1_patch0001'; 'p1_patch0002'}, {'OP50'; ''}, ...
                'VariableNames', {'session', 'kind', 'local_identifier', 'bacteria'});
            ids = containers.Map({'p1_patch0001', 'p1_patch0002'}, ...
                {ndi.ido.unique_id(), ndi.ido.unique_id()});
            out = ndi.setup.conv.haley.assertionDocuments(session, S, ids);
            testCase.verifyEqual(out.counts.patch_culture_type, 1);
            docs = cellfun(@newNames, out.documents, 'UniformOutput', false);
            testCase.verifyEmpty(docs(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, ...
                'NCIT:C210102'), docs)), 'NCIT Sample Type is not written (#139)');
            st = docs(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, 'culture type'), docs));
            testCase.verifyNumElements(st, 1);
            testCase.verifyEqual(ndi.v2.blockOf(st{1}, 'statement', 'variable').node, 'EMPTY:0000357');
            testCase.verifyEqual(ndi.v2.valueCell(st{1}, 'term').node, 'EMPTY:0000325');
            testCase.verifyEqual(ndi.v2.valueCell(st{1}, 'term').name, 'bacterial patch');
            on = ndi.v2.edgeIds(st{1}, 'entity_id');
            testCase.verifyEqual(on, {ids('p1_patch0001')}, 'on the patch with bacteria');
        end

        function testConcentrationSession(testCase)
            result = testCase.write("concentration_0001");
            testCase.verifyEqual(height(result.sessions), 1);
            sessionPath = result.sessions.path{1};

            docs = testCase.documents(sessionPath);
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            count = @(c) sum(strcmp(classes, c));
            % plates 11-14, one patch each, two worms each, one cohort each
            % (decision #55); three acclimation plates (the fixture's plates
            % were picked at three times), each with its one patch; one food
            % deprivation plate (plate 14's worms)
            % ... and the two cameras' rig devices (no instrument stage here:
            % did-schema [device id required and named by the rig])
            testCase.verifyEqual(count('subject'), 4 + 4 + 8 + 4 + 3 + 3 + 1 + 2);
            testCase.verifyEqual(sum(rigDevices(docs, classes)), 2, 'a rig device per camera');
            % plate 11 twice + 12 + 14 (behaviour) + 2 lawn clips
            testCase.verifyEqual(count('epoch'), 6);
            testCase.verifyEqual(count('intensity_observation'), 6);
            % the behaviour videos are brightfield imaging; the 2 lawn clips,
            % filmed with a card between the light and the plate, oblique
            % illumination imaging (decision #108)
            io = docs(strcmp(classes, 'intensity_observation'));
            how = cellfun(@(d) ndi.v2.blockOf(d, 'interaction', 'method').term.node, io, 'UniformOutput', false);
            testCase.verifyEqual(sum(strcmp(how, 'EMPTY:0000300')), 4);
            testCase.verifyEqual(sum(strcmp(how, 'EMPTY:0000348')), 2);
            testCase.verifyEqual(count('opaque_body'), 6);
            testCase.verifyEqual(count('session'), 1);
            testCase.verifyStatedCameras(docs, classes, io);

            s = docs{strcmp(classes, 'session')};
            if ndi.v2.sessionIsStated()
                % the session names no time (its UTC extent is framed by the
                % session) and, with no session_id edge, has no edge at all
                testCase.verifyEmpty(edgeAll(s, 'time_reference_id'), 'the session names no time');
            else
                testCase.verifyNotEmpty(s.depends_on, 'the session names its UTC extent');
            end

            b = docs(strcmp(classes, 'opaque_body'));
            b = b{cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'data_body', 'filename'), '2022-02-04_12-10-51_2.mp4'), b)};
            % an EDAM format term (did-schema 877bbde); the media type on an
            % older schema copy
            testCase.verifyEqual(ndi.v2.blockOf(b, 'data_body', 'format').node, 'EDAM:format_3997');
            testCase.verifyEqual(ndi.v2.blockOf(b, 'data_body', 'format').name, 'MPEG-4');
            testCase.verifyEqual(ndi.v2.blockOf(b, 'data_body', 'size_bytes'), 100);
            testCase.verifyEqual(ndi.v2.blockOf(b, 'data_body', 'hash_algorithm'), 'MD5');
            testCase.verifyEqual(numel(ndi.v2.blockOf(b, 'data_body', 'content_hash')), 32);
            % the file is recorded BY LOCATION, not held: the raw file, in place
            raw = fullfile(testCase.Root, 'haley', 'celegans', 'foragingConcentration', ...
                'videos', '22-02-04', '2022-02-04_12-10-51_2.mp4');
            [tf, where] = ndi.database.fun.externalFileLocation(b, 'body_data_0');
            testCase.verifyTrue(tf);
            testCase.verifyEqual(where, raw);
            testCase.verifyEqual(b.files.file_info.locations.ingest, 0);

            % nothing is written into the session folder but its database,
            % and nothing next to the raw data
            listing = dir(sessionPath);
            testCase.verifyEqual(sort(setdiff({listing.name}, {'.', '..'})), {'.ndi'});
            testCase.verifyEmpty(dir(fullfile(fileparts(raw), '.*.epochid.ndi')));

            % NDI rebuilds both cameras from the session's own database, and
            % each finds its epochs, files and probe maps through the documents
            session = ndi.session.dir(sessionPath);
            sys = session.daqsystem_load();
            if ~iscell(sys), sys = {sys}; end
            names = cellfun(@(x) x.name, sys, 'UniformOutput', false);
            testCase.verifyEqual(sort(names), {'camera1', 'camera2'});
            cam2 = sys{strcmp(names, 'camera2')};
            testCase.verifyClass(cam2, 'ndi.daq.system.image');
            testCase.verifyClass(cam2.filenavigator, 'ndi.file.navigator.bodies');
            et = cam2.filenavigator.epochtable();
            testCase.verifyEqual(sort({et.epoch_id}), ...
                {'concentration_2022-02-04_11-49-08_2', 'concentration_2022-02-04_12-10-51_2', ...
                 'concentration_2022-02-04_15-17-10_2'}, ...
                'camera 2: plate 12 and its lawn clip, and plate 14 (camera 2 by its file name)');
            e = et(strcmp({et.epoch_id}, 'concentration_2022-02-04_12-10-51_2'));
            testCase.verifyEqual(e.underlying_epochs.underlying, {raw});
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            plate = subj{cellfun(@(d) strcmp(d.subject.local_identifier, ...
                'concentration_assayPlate0012'), subj)};
            testCase.verifyEqual(e.epochprobemap.name, 'camera2');
            testCase.verifyEqual(e.epochprobemap.type, 'brightfield-imaging');
            testCase.verifyEqual(e.epochprobemap.subjectstring, ndi.document.idOf(plate));
        end

        function testRelations(testCase)
            % stage 6 (decision #52), over the fixture's concentration_0001:
            % plates 11-14 (one patch each, two worms each, worms N = plate*10
            % + 1, 2), three acclimation plates; plate 13 has no video.
            result = testCase.write("concentration_0001");
            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            byId = containers.Map(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), docs);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            rel = docs(strcmp(classes, 'directed_relation'));
            % only relations between subjects (the session is also part_of
            % its study, minted in stage 3 since decision #50)
            subjectIdSet = values(idOf);
            rel = rel(cellfun(@(r) any(strcmp(edge(r, 'child_id'), subjectIdSet)), rel));
            % a subject's "participates in" relation to its session ([every
            % subject states its session], Jess Haley, 2026-12-11) is between
            % a subject and the session, not two subjects: written only
            % where the migration writes it (did2.convert.writesParticipation),
            % and always to a session
            isPin = cellfun(@(r) ndi.v2.vocabIs('relation', ndi.v2.blockOf(r, 'directed_relation', 'relation'), ...
                'participates_in'), rel);
            pins = rel(isPin);
            rel = rel(~isPin);
            if did2.convert.writesParticipation()
                testCase.verifyNotEmpty(pins, 'the subjects state their session');
            else
                testCase.verifyEmpty(pins, 'no participates_in where the migration writes none');
            end
            for k = 1:numel(pins)
                testCase.verifyFalse(any(strcmp(edge(pins{k}, 'parent_id'), subjectIdSet)), ...
                    'a participates_in relation names the session, not a subject');
            end
            testCase.verifyEqual(numel(rel), 4 + 3 + 8 + 4 + 4 + 1, ['4 assay-plate patches and ' ...
                '3 acclimation-plate patches contained_in their plate (#107), 8 worms ' ...
                'member_of their cohort, 4 cohorts in their assay plate, 4 in their acclimation ' ...
                'plate, 1 (plate 14) in a food deprivation plate (decision #55)']);
            find1 = @(child, parent, name) rel(cellfun(@(r) ...
                strcmp(edge(r, 'child_id'), idOf(child)) && strcmp(edge(r, 'parent_id'), idOf(parent)) ...
                && ndi.v2.vocabIs('relation', ndi.v2.blockOf(r, 'directed_relation', 'relation'), name), rel));

            % a patch is contained_in its plate (decision #107), from the
            % plate's seeding to its last recording
            r = find1('concentration_assayPlate0012_patch0001', 'concentration_assayPlate0012', 'contained_in');
            testCase.verifyNumElements(r, 1);
            tr = edgeAll(r{1}, 'time_reference_id');
            testCase.verifyNumElements(tr, 1, 'a stay with a time');
            t = docs(cellfun(@(d) strcmp(ndi.document.idOf(d), tr{1}), docs));
            testCase.verifyNumElements(t, 1, 'the stay''s time reference is written');
            testCase.verifyEmpty(find1('concentration_assayPlate0012_patch0001', ...
                'concentration_assayPlate0012', 'part_of'), 'no longer part_of');
            r = find1('concentration_0001_acclimationPlate0001_patch0001', ...
                'concentration_0001_acclimationPlate0001', 'contained_in');
            testCase.verifyNumElements(r, 1, 'an acclimation plate''s one patch is in it');
            % ... from its seeding until the last move of worms off the plate,
            % the transfer T, early only (decision #130): the source shows the
            % patch there at least that long
            tr = edgeAll(r{1}, 'time_reference_id');
            testCase.verifyNumElements(tr, 1);
            if did2.convert.timeModel()
                % the time model: the end is a datetime cell with its own
                % approximate and tolerance
                stay = ndi.v2.blockOf(byId(tr{1}), 'time_reference', 'value');
                testCase.verifyNotEmpty(stay.('end').datetime, 'the stay ends');
            else
                stay = byId(tr{1}).absolute_time_reference.value;
                testCase.verifyNotEmpty(stay.end.utc, 'the stay ends');
            end
            testCase.verifyTrue(logical(stay.('end').approximate), 'at T, which is approximate');
            testCase.verifyEqual(stay.('end').tolerance.plus, 0, 'T is early only');

            % each worm is a member of its plate's cohort, timelessly; the
            % plates and moves are stated once, on the cohort (decision #55)
            r = find1('concentration_worm0121', 'concentration_assayPlate0012_worms', 'member_of');
            testCase.verifyNumElements(r, 1);
            testCase.verifyEmpty(edgeAll(r{1}, 'time_reference_id'));
            testCase.verifyEmpty(find1('concentration_worm0121', 'concentration_assayPlate0012', ...
                'contained_in'), 'no per-worm plate relation: the cohort carries it');

            % worm 121's cohort was on assay plate 12 while it was filmed: from
            % its first behaviour video, 2022-02-04 12:10:51 Los Angeles = 20:10:51 UTC
            r = find1('concentration_assayPlate0012_worms', 'concentration_assayPlate0012', 'contained_in');
            testCase.verifyNumElements(r, 1);
            % it holds of each worm: `distributive`, once the schema has it (#84)
            testCase.verifyTrue(logical(ndi.v2.blockOf(r{1}, 'directed_relation', 'distributive')));
            if did2.convert.timeModel()
                % the time model: each end a datetime cell (wall clock and its zone,
                % approximate and tolerance); no duration is stored, it is end - start
                t = edgeAll(r{1}, 'time_reference_id');
                testCase.verifyNumElements(t, 1);
                v = ndi.v2.blockOf(byId(t{1}), 'time_reference', 'value');
                testCase.verifyEqual(seconds(cellTime(v.start) - utc('2022-02-04T20:10:51')), 0, ...
                    'AbsTol', 60, 'from the first behaviour video, at the precision written');
                testCase.verifyTrue(logical(v.start.approximate), ...
                    'the transfer was a few minutes before filming: the start is approximate');
                testCase.verifyNotEmpty(v.('end').datetime, 'the window records its end: the end of filming');
                testCase.verifyFalse(isfield(v.('end'), 'approximate') && logical(v.('end').approximate), ...
                    'the end of filming is a video time: exact (CHANGE 6)');
                testCase.verifyEqual(v.start.tolerance.plus, 0, 'never later than the video');
                testCase.verifyGreaterThan(v.start.tolerance.minus, 0);
                testCase.verifyLessThanOrEqual(v.start.tolerance.minus, 300);
                testCase.verifyFalse(isfield(v.('end'), 'tolerance'), 'the end of filming is exact');

                r = find1('concentration_assayPlate0012_worms', 'concentration_0001_acclimationPlate0001', 'contained_in');
                testCase.verifyNumElements(r, 1);
                t = edgeAll(r{1}, 'time_reference_id');
                v = ndi.v2.blockOf(byId(t{1}), 'time_reference', 'value');
                testCase.verifyEqual(cellUtc(v.start), '2022-02-03T20:10:00.000Z', ...
                    'written to the minute: no invented seconds');
                testCase.verifyEqual(v.start.datetime, '2022-02-03T12:10', ...
                    'at the resolution it was written');
                testCase.verifyEqual(seconds(cellTime(v.('end')) - utc('2022-02-04T20:10:51')), 0, ...
                    'AbsTol', 60, 'until filming');
                testCase.verifyTrue(logical(v.('end').approximate), 'it ends at the transfer T, which is approximate');
                testCase.verifyTrue(logical(v.start.approximate), 'the pick time was written by hand: approximate');
                testCase.verifyEqual(v.start.tolerance, struct('minus', 60, 'plus', 60), ...
                    'read off a clock (perhaps analog) and written to the minute');
                testCase.verifyEqual(v.('end').tolerance.plus, 0, 'it ends at T: early only');

                r = find1('concentration_assayPlate0014_worms', 'concentration_0001_foodDeprivationPlate0001', 'contained_in');
                testCase.verifyNumElements(r, 1);
                t = edgeAll(r{1}, 'time_reference_id');
                v = ndi.v2.blockOf(byId(t{1}), 'time_reference', 'value');
                testCase.verifyEqual(seconds(cellTime(v.start) - utc('2022-02-04T20:17:10')), 0, ...
                    'AbsTol', 60, 'starvedTime, at the precision written');
                testCase.verifyEqual(seconds(cellTime(v.('end')) - utc('2022-02-04T23:17:10')), 0, ...
                    'AbsTol', 60);
                testCase.verifyTrue(logical(v.('end').approximate), 'it ends at the transfer T, which is approximate');
                testCase.verifyTrue(logical(v.start.approximate), 'starvedTime was read off a clock too: approximate');
                testCase.verifyEqual(v.start.tolerance, struct('minus', 60, 'plus', 60));
                r = find1('concentration_assayPlate0014_worms', 'concentration_0001_acclimationPlate0003', 'contained_in');
                testCase.verifyNumElements(r, 1);
                t = edgeAll(r{1}, 'time_reference_id');
                v = ndi.v2.blockOf(byId(t{1}), 'time_reference', 'value');
                testCase.verifyEqual(seconds(cellTime(v.('end')) - cellTime(v.start)), 21 * 3600, 'AbsTol', 60, ...
                    'the acclimation window ends when the worms move to the food deprivation plate');
                testCase.verifyTrue(logical(v.start.approximate), 'the pick (its start) is approximate');
            else
                t = edgeAll(r{1}, 'time_reference_id');
                testCase.verifyNumElements(t, 1);
                ref = byId(t{1});
                testCase.verifyEqual(ref.absolute_time_reference.value.start.utc, '2022-02-04T20:10:51.000Z');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.start.approximate), ...
                    'the transfer was a few minutes before filming: the start is approximate');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.duration.approximate), ...
                    'an approximate start makes the extent approximate');
                testCase.verifyNotEmpty(ref.absolute_time_reference.value.end.utc, ...
                    'the window records its end: the end of filming');
                testCase.verifyFalse(logical(ref.absolute_time_reference.value.end.approximate), ...
                    'the end of filming is a video time: exact (CHANGE 6)');
                % CHANGE 7: T is only ever EARLY of the video it is read off --
                % [minus 0], minus at most the protocol's 5 min (lawn first: or
                % less, to the lawn clip); the end of filming states no bound
                v = ref.absolute_time_reference.value;
                testCase.verifyEqual(v.start.tolerance.plus, 0, 'never later than the video');
                testCase.verifyGreaterThan(v.start.tolerance.minus, 0);
                testCase.verifyLessThanOrEqual(v.start.tolerance.minus, 300);
                testCase.verifyFalse(isfield(v.end, 'tolerance'), 'the end of filming is exact');
                testCase.verifyEqual(v.duration.tolerance.minus, 0, ...
                    'the start can only be earlier, so the window only longer');
                testCase.verifyEqual(v.duration.tolerance.plus, v.start.tolerance.minus, 'AbsTol', 1e-9);

                % ... and on its acclimation plate from the pick time (the day
                % before, 12:10:51) until filming, that end approximate
                r = find1('concentration_assayPlate0012_worms', 'concentration_0001_acclimationPlate0001', 'contained_in');
                testCase.verifyNumElements(r, 1);
                t = edgeAll(r{1}, 'time_reference_id');
                ref = byId(t{1});
                testCase.verifyEqual(ref.absolute_time_reference.value.start.utc, '2022-02-03T20:10:51.000Z');
                testCase.verifyEqual(ref.absolute_time_reference.value.duration.seconds, 86400, 'AbsTol', 1e-6);
                testCase.verifyEqual(ref.absolute_time_reference.value.end.utc, '2022-02-04T20:10:51.000Z');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.end.approximate), ...
                    'it ends at the transfer T, which is approximate');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.duration.approximate));
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.start.approximate), ...
                    'the pick time was written by hand: approximate');
                v = ref.absolute_time_reference.value;
                testCase.verifyEqual(v.start.tolerance, struct('minus', 60, 'plus', 60), ...
                    'read off a clock (perhaps analog) and written to the minute');
                testCase.verifyEqual(v.start.source_value, '2022-02-03T12:10', ...
                    'source_value at the resolution it was written: no invented seconds');
                testCase.verifyEqual(v.end.tolerance.plus, 0, 'it ends at T: early only');
                testCase.verifyEqual(v.duration.tolerance.minus, 60 + v.end.tolerance.minus, 'AbsTol', 1e-9, ...
                    'shortest: picked a minute late and moved T-minus early');
                testCase.verifyEqual(v.duration.tolerance.plus, 60, 'AbsTol', 1e-9, ...
                    'longest: picked a minute early, moved at T');

                % plate 14 was food-deprived: acclimation plate (picked the day
                % before, 15:17:10) -> food deprivation plate (12:17:10, 3 h before
                % filming) -> assay plate (filmed from 15:17:10)
                r = find1('concentration_assayPlate0014_worms', 'concentration_0001_foodDeprivationPlate0001', 'contained_in');
                testCase.verifyNumElements(r, 1);
                t = edgeAll(r{1}, 'time_reference_id');
                ref = byId(t{1});
                testCase.verifyEqual(ref.absolute_time_reference.value.start.utc, '2022-02-04T20:17:10.000Z');
                testCase.verifyEqual(ref.absolute_time_reference.value.duration.seconds, 3 * 3600, 'AbsTol', 1e-6);
                testCase.verifyEqual(ref.absolute_time_reference.value.end.utc, '2022-02-04T23:17:10.000Z');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.end.approximate), ...
                    'it ends at the transfer T, which is approximate');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.start.approximate), ...
                    'starvedTime was read off a clock too: approximate');
                testCase.verifyEqual(ref.absolute_time_reference.value.start.tolerance, ...
                    struct('minus', 60, 'plus', 60));
                r = find1('concentration_assayPlate0014_worms', 'concentration_0001_acclimationPlate0003', 'contained_in');
                testCase.verifyNumElements(r, 1);
                t = edgeAll(r{1}, 'time_reference_id');
                ref = byId(t{1});
                testCase.verifyEqual(ref.absolute_time_reference.value.duration.seconds, 21 * 3600, 'AbsTol', 1e-6, ...
                    'the acclimation window ends when the worms move to the food deprivation plate');
                testCase.verifyTrue(logical(ref.absolute_time_reference.value.duration.approximate), ...
                    'the pick (its start) is approximate, so the extent is');
            end

            % plate 13 was never filmed: its cohort is in it, with no time
            r = find1('concentration_assayPlate0013_worms', 'concentration_assayPlate0013', 'contained_in');
            testCase.verifyNumElements(r, 1);
            testCase.verifyEmpty(edgeAll(r{1}, 'time_reference_id'));
        end

        function testAssertionsAndTypes(testCase)
            % stage 7 (decision #55), over the fixture's concentration_0001,
            % with stage 2 run so the strains have documents
            result = testCase.write("concentration_0001", ["metadata", "assertions"]);
            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            byLocal = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), subj);
            ta = docs(strcmp(classes, 'term_assertion'));
            % each camera states its epoch file format,
            % a term assertion about its rig device ([rig output file format
            % assertions], [MPEG-4 and TIFF are epoch file formats]); the
            % counts below are the subjects'
            isFormat = cellfun(@isRigFormat, ta);
            testCase.verifyEqual(sum(isFormat), 2, 'one epoch file format per camera');
            ta = ta(~isFormat);
            about = @(local, variable) ta(cellfun(@(a) strcmp(edge(a, 'entity_id'), idOf(local)) ...
                && strcmpi(ndi.v2.blockOf(a, 'statement', 'variable').name, variable), ta));

            % 4 cohorts, each with a species, a strain and a sex; 7 seeded
            % patches (one per assay plate, one per acclimation plate), each
            % with a species, a strain and a culture type (#104, #139); 8
            % plates (4 assay, 3 acclimation, 1 food deprivation), each with
            % its material type (#107, #139). The strain is an `instance_of` relation to the
            % strain entity instead of an assertion, and the species is stated once, on
            % the strain entity, not on each cohort and patch (decision
            % #112). Plate 13's exclusion is a logical assertion, not a term.
            testCase.verifyNumElements(ta, 4 + 7 + 8);
            testCase.verifyEmpty(ta(cellfun(@(a) strcmp(ndi.v2.blockOf(a, 'statement', 'variable').node, ...
                'NCIT:C210102'), ta)), 'NCIT Sample Type is not written (#139)');
            kind = ta(cellfun(@(a) strcmp(ndi.v2.blockOf(a, 'statement', 'variable').node, 'EMPTY:0000357'), ta));
            kinds = cellfun(@(a) ndi.v2.valueCell(a, 'term').name, kind, 'UniformOutput', false);
            testCase.verifyEqual(sum(strcmp(kinds, 'bacterial patch')), 7, 'one culture type per seeded patch');
            testCase.verifyNumElements(kind, 7);
            kind = ta(cellfun(@(a) strcmp(ndi.v2.blockOf(a, 'statement', 'variable').node, 'EMPTY:0000354'), ta));
            kinds = cellfun(@(a) ndi.v2.valueCell(a, 'term').name, kind, 'UniformOutput', false);
            testCase.verifyNumElements(kind, 8, 'one material type per plate');
            testCase.verifyEqual(sum(strcmp(kinds, 'assay plate')), 4);
            testCase.verifyEqual(sum(strcmp(kinds, 'acclimation plate')), 3);
            testCase.verifyEqual(sum(strcmp(kinds, 'food deprivation plate')), 1);
            rel = docs(strcmp(classes, 'directed_relation'));
            instanceOf = @(local) rel(cellfun(@(r) ndi.v2.vocabIs('relation', ndi.v2.blockOf(r, 'directed_relation', 'relation'), ...
                'instance_of') && strcmp(edge(r, 'child_id'), idOf(local)), rel));
            % the species: once, on the strain entity the cohort is an
            % instance_of (decision #112)
            md = cellfun(@newNames, result.metadata.documents, 'UniformOutput', false);
            speciesOf = @(id) md(cellfun(@(d) ndi.v2.hasBlock(d, 'statement') && ...
                strcmp(edge(d, 'entity_id'), id) && strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, 'NCIT:C45293'), md));
            a = about('concentration_assayPlate0012_worms', 'species');
            testCase.verifyEmpty(a, 'not repeated on the cohort: its strain states it');
            a = speciesOf(result.metadata.ids('N2'));
            testCase.verifyNumElements(a, 1);
            testCase.verifyEqual(ndi.v2.blockOf(a{1}, 'statement', 'variable').node, 'NCIT:C45293');
            testCase.verifyEqual(ndi.v2.valueCell(a{1}, 'term').node, 'NCBITaxon:6239');
            r = instanceOf('concentration_assayPlate0012_worms');
            testCase.verifyNumElements(r, 1);
            testCase.verifyEqual(edge(r{1}, 'parent_id'), result.metadata.ids('N2'), ...
                'the cohort is an instance of the dataset-level N2 strain entity');
            testCase.verifyTrue(logical(ndi.v2.blockOf(r{1}, 'directed_relation', 'distributive')), ...
                'stated of the cohort, it holds of each worm');
            testCase.verifyEmpty(about('concentration_assayPlate0012_worms', 'organism strain'));
            a = about('concentration_assayPlate0012_worms', 'biological sex');
            testCase.verifyNumElements(a, 1);
            testCase.verifyEqual(ndi.v2.blockOf(a{1}, 'statement', 'variable').node, 'PATO:0000047');
            testCase.verifyEqual(ndi.v2.valueCell(a{1}, 'term').node, 'PATO:0001340');
            testCase.verifyEqual(ndi.v2.valueCell(a{1}, 'term').name, 'hermaphrodite');
            testCase.verifyEmpty(about('concentration_assayPlate0012_patch0001', 'biological sex'), ...
                'bacteria have no sex');
            testCase.verifyEmpty(about('concentration_worm0121', 'species'), ...
                'a worm inherits its cohort''s species; it is not repeated');
            r = instanceOf('concentration_assayPlate0012_patch0001');
            testCase.verifyNumElements(r, 1);
            testCase.verifyEqual(edge(r{1}, 'parent_id'), result.metadata.ids('OP50'));
            a = about('concentration_assayPlate0012_patch0001', 'species');
            testCase.verifyEmpty(a, 'not repeated on the patch: OP50 states it');
            a = speciesOf(result.metadata.ids('OP50'));
            testCase.verifyNumElements(a, 1);
            testCase.verifyEmpty(about('concentration_0001_acclimationPlate0001_patch0001', 'species'));
            testCase.verifyNumElements(instanceOf('concentration_0001_acclimationPlate0001_patch0001'), 1, ...
                'an acclimation plate''s patch is OP50 too');
            testCase.verifyEqual(ndi.v2.valueCell(a{1}, 'term').node, 'NCBITaxon:562');

            % excluded, and never filmed: logical assertions, false, only where
            % they hold
            la = docs(strcmp(classes, 'logical_assertion'));
            aboutL = @(local, variable) la(cellfun(@(a) strcmp(edge(a, 'entity_id'), idOf(local)) ...
                && strcmpi(ndi.v2.blockOf(a, 'statement', 'variable').name, variable), la));
            a = aboutL('concentration_assayPlate0013', 'inclusion in analysis');
            testCase.verifyNumElements(a, 1);
            testCase.verifyFalse(logical(ndi.v2.valueCell(a{1}, 'logical').logical));
            testCase.verifyEmpty(aboutL('concentration_assayPlate0012', 'inclusion in analysis'));
            testCase.verifyEmpty(aboutL('concentration_assayPlate0012', 'video recording'), ...
                'plate 12 was filmed');

            % the target design as statements (fixture: 1.5 mm patches 5 mm
            % apart): each assay-plate patch's diameter, each plate's spacing,
            % value basis = target
            lens = docs(strcmp(classes, 'length_assertion'));
            testCase.verifyNumElements(lens, 4 + 4, ...
                '4 assay-plate patches'' diameters, 4 assay plates'' spacings');
            d = lens(cellfun(@(a) strcmp(edge(a, 'entity_id'), ...
                idOf('concentration_assayPlate0012_patch0001')), lens));
            testCase.verifyNumElements(d, 1);
            testCase.verifyEqual(ndi.v2.blockOf(d{1}, 'statement', 'variable').node, 'PATO:0001334');
            testCase.verifyEqual(kindCell1(d{1}, 'length').meters, 1.5e-3, 'AbsTol', 1e-12);
            testCase.verifyEqual(kindCell1(d{1}, 'length').source_numeric, 1.5, 'AbsTol', 1e-12);
            testCase.verifyEqual(kindCell1(d{1}, 'length').source_unit, ndi.setup.V2.sourceUnit('mm'));
            c = entries(ndi.v2.blockOf(d{1}, 'statement', 'conditions'));
            c = [c{:}];
            testCase.verifyNumElements(c, 1);
            testCase.verifyEqual(c(1).variable.node, 'EMPTY:0000298');
            testCase.verifyEqual(ndi.v2.blockOf(c(1), 'term', 'node'), 'EMPTY:0000299');
            sp = lens(cellfun(@(a) strcmp(edge(a, 'entity_id'), idOf('concentration_assayPlate0012')), lens));
            testCase.verifyNumElements(sp, 1);
            testCase.verifyEqual(ndi.v2.blockOf(sp{1}, 'statement', 'variable').node, 'NCIT:C45786');
            testCase.verifyEqual(kindCell1(sp{1}, 'length').meters, 5e-3, 'AbsTol', 1e-12);
            testCase.verifyEmpty(lens(cellfun(@(a) strcmp(edge(a, 'entity_id'), ...
                idOf('concentration_0001_acclimationPlate0001_patch0001')), lens)), ...
                'an acclimation plate has no target design');
            % the stage returns them per plate, for the calculation that used them
            t = result.written{1}.assertions.targetIds;
            testCase.verifyEqual(sort(t('concentration_assayPlate0012')), ...
                sort({ndi.document.idOf(d{1}), ndi.document.idOf(sp{1})}));

            % subject.type, once the schema has it (#84)
            type = @(local) subjectType(byLocal, local);
            testCase.verifyEqual(type('concentration_worm0121'), 'organism');
            testCase.verifyEqual(type('concentration_assayPlate0012_worms'), 'group');
            testCase.verifyEqual(type('concentration_assayPlate0012_patch0001'), 'culture');
            testCase.verifyEqual(type('concentration_assayPlate0012'), 'material');
            testCase.verifyEqual(type('concentration_0001_acclimationPlate0001'), 'material');
            testCase.verifyEqual(type('concentration_0001_acclimationPlate0001_patch0001'), 'culture');
        end

        function testManipulations(testCase)
            % stage 8 (decisions #54, #56, #57) over the fixture's
            % concentration_0001, with stage 2 run so the recipes and the
            % seeding suspensions have documents
            result = testCase.write("concentration_0001", ["metadata", "assertions", "manipulations"]);
            c = result.written{1}.manipulations.counts;
            testCase.verifyEqual(c.pour, 4 + 3 + 1, '4 assay, 3 acclimation, 1 food deprivation plate');
            testCase.verifyEqual(c.seed_patch, 4, 'one patch per assay plate');
            testCase.verifyEqual(c.seed_acclimation_patch, 3, 'one per acclimation plate''s patch');
            testCase.verifyEqual(c.temperature, 4 * 2 + 3 * 3 + 1, ['assay: cold room, room ' ...
                'temperature; acclimation: cold room, room temperature, incubator; food ' ...
                'deprivation: incubator']);
            testCase.verifyEqual(c.transfer, 4 + 1 + 3, ['each cohort onto its acclimation ' ...
                'plate, plate 14''s onto its food deprivation plate, the 3 filmed plates'' assay transfers']);
            testCase.verifyEqual(c.food_deprivation, 1);
            testCase.verifyEqual(c.droplet, 0, ...
                'concentration''s assay transfers are agar plugs: no droplet (decision #132)');
            testCase.verifyTrue(any(contains(result.subjectChecks.roomTempLooksEstimated, ...
                'concentration_assayPlate0012')), 'plate 12''s timeRoomTemp is recording - 1 h');

            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            byId = containers.Map(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), docs);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            on = @(set, local) set(cellfun(@(a) strcmp(edge(a, 'entity_id'), idOf(local)), set));
            liters = @(d) ndi.v2.valueCell(d, 'dose').volume.liters;
            dm = docs(strcmp(classes, 'dose_manipulation'));

            % the patch: 0.5 uL of that day's OD600 1 dilution, at the seeding
            seed = on(dm, 'concentration_assayPlate0012_patch0001');
            testCase.verifyNumElements(seed, 1);
            testCase.verifyEqual(liters(seed{1}), 0.5e-6, 'AbsTol', 1e-15);
            testCase.verifyEqual(edge(seed{1}, 'formulation_id'), ...
                result.metadata.ids('suspension_op50_20220202_od1'));
            testCase.verifyEqual(ndi.v2.blockOf(seed{1}, 'statement', 'variable').node, 'WormBase:WBStrain00041969', ...
                'the variable is the strain''s term');
            testCase.verifyEqual(ndi.v2.blockOf(seed{1}, 'statement', 'variable').name, 'OP50');
            % the plate: 25 mL of NGM, poured before that seeding
            pour = on(dm, 'concentration_assayPlate0012');
            testCase.verifyNumElements(pour, 1);
            testCase.verifyEqual(liters(pour{1}), 0.025, 'AbsTol', 1e-12);
            testCase.verifyEqual(edge(pour{1}, 'formulation_id'), result.metadata.ids('ngm'));
            testCase.verifyEqual(ndi.v2.blockOf(pour{1}, 'statement', 'variable').node, 'EMPTY:0000262', ...
                'the variable is the recipe''s formulation type');
            testCase.verifyEqual(ndi.v2.blockOf(pour{1}, 'statement', 'variable').name, 'nematode growth medium');
            when = byId(edge(pour{1}, 'time_reference_id'));
            if did2.convert.timeModel()
                % the time model: a time whose origin is the seeding's time,
                % which it precedes (BFO:0000063)
                testCase.verifyEqual(when.document_class.class_name, 'time_reference');
                testCase.verifyEqual(edge(when, 'origin_id'), edge(seed{1}, 'time_reference_id'));
                testCase.verifyEqual(ndi.v2.blockOf(when, 'time_reference', 'origin_relation').node, 'BFO:0000063');
                % and its frame is the seeding time's, or the session when
                % that time names none (a date reading): an origin is not a
                % frame ([an origin is not a frame], Jess Haley, 2026-12-29;
                % VH-Lab/NDI-matlab#1527)
                testCase.verifyEqual(edgeAll(when, 'frame_id'), ...
                    expectedBeforeFrame(byId(edge(seed{1}, 'time_reference_id')), result));
            else
                testCase.verifyEqual(when.document_class.class_name, 'relative_time_reference');
                testCase.verifyEqual(edge(when, 'referent_id'), edge(seed{1}, 'time_reference_id'));
            end
            % the acclimation plate's one patch: 200 uL of the same dilution;
            % the plate itself has only its pour
            acc = on(dm, 'concentration_0001_acclimationPlate0001_patch0001');
            testCase.verifyNumElements(acc, 1);
            testCase.verifyEqual(liters(acc{1}), 200e-6, 'AbsTol', 1e-12);
            plateDoses = on(dm, 'concentration_0001_acclimationPlate0001');
            testCase.verifyNumElements(plateDoses, 1);
            testCase.verifyEqual(liters(plateDoses{1}), 0.025, 'AbsTol', 1e-12, 'its pour');
            testCase.verifyEqual(edge(acc{1}, 'formulation_id'), ...
                result.metadata.ids('suspension_op50_20220202_od1'));

            % the seeding solutions (decision #114): each one pipetted is an
            % entity of type material, asserted to have its formulation -- its
            % plan -- as its composition (decision #146: an assertion valued
            % through value_id, not a dose), and only the stock's OD600 was
            % measured, an observation of it
            md = cellfun(@newNames, result.metadata.documents, 'UniformOutput', false);
            mk = cellfun(@ndi.v2.leafName, md, 'UniformOutput', false);
            ids = result.metadata.ids;
            stockId = ids('suspension_op50_20220202#solution');
            dilId = ids('suspension_op50_20220202_od1#solution');
            aboutMd = @(id, leaf) md(strcmp(mk, leaf) & cellfun(@(d) strcmp(edge(d, 'entity_id'), id), md));
            obAll = aboutMd(ids('suspension_op50_20220202#solution'), 'concentration_observation');
            testCase.verifyEmpty(aboutMd(stockId, 'dose_manipulation'), ...
                'a solution is not dosed (decision #146)');
            prep = aboutMd(stockId, 'formulation_assertion');
            testCase.verifyNumElements(prep, 1, 'the stock was made to its plan');
            testCase.verifyEqual(edge(prep{1}, 'value_id'), ids('suspension_op50_20220202'));
            testCase.verifyEmpty(edge(prep{1}, 'formulation_id'));
            testCase.verifyEqual(ndi.v2.blockOf(prep{1}, 'statement', 'variable').node, 'PATO:0000025');
            testCase.verifyEqual(ndi.v2.blockOf(prep{1}, 'statement', 'variable').name, 'composition');
            testCase.verifyEmpty(edge(prep{1}, 'time_reference_id'), ...
                'the assertion is timeless (decision #147)');
            stockDoc = md{cellfun(@(d) strcmp(did2.document.idOf(d), stockId), md)};
            if did2.convert.timeModel()
                % the time model (decision #159): the solution carries no time;
                % its preparation is a formulation manipulation of it, valued by
                % its recipe, by material combination, timed by the seeding day
                testCase.verifyEmpty(edge(stockDoc, 'time_reference_id'), ...
                    'the entity carries no time (decision #159)');
                recipes = {ids('suspension_op50_20220202'), ids('suspension_op50_20220202_od1')};
                sols = {stockId, dilId};
                for k = 1:2
                    pm = aboutMd(sols{k}, 'formulation_manipulation');
                    testCase.verifyNumElements(pm, 1, 'one preparation per solution (decision #159)');
                    testCase.verifyEqual(edge(pm{1}, 'value_id'), recipes{k}, ...
                        'valued by its recipe formulation');
                    testCase.verifyEqual(ndi.v2.blockOf(pm{1}, 'statement', 'variable').node, 'PATO:0000025');
                    testCase.verifyEqual(ndi.v2.blockOf(pm{1}, 'interaction', 'method').term.node, 'OBI:0000652', ...
                        'material combination');
                    testCase.verifyEqual(edge(pm{1}, 'time_reference_id'), ...
                        edge(obAll{1}, 'time_reference_id'), 'timed by the seeding day');
                end
                day = byIdMd(md, edge(obAll{1}, 'time_reference_id'));
                v = ndi.v2.blockOf(day, 'time_reference', 'value');
                testCase.verifyEqual(v.start.datetime, '2022-02-02', 'written to the day');
                testCase.verifyEqual([v.start.tolerance.minus v.start.tolerance.plus], [0 86399], ...
                    'the day''s tolerance');
            else
                testCase.verifyEqual(edge(stockDoc, 'time_reference_id'), edge(obAll{1}, 'time_reference_id'), ...
                    'the solution existed from the seeding day, timed like the OD600 (decision #147)');
            end
            der = md(strcmp(mk, 'directed_relation') & cellfun(@(d) strcmp(edge(d, 'child_id'), dilId), md));
            testCase.verifyNumElements(der, 1, 'the dilution derived_from its stock (decision #147)');
            testCase.verifyEqual(edge(der{1}, 'parent_id'), stockId);
            testCase.verifyEqual(ndi.v2.blockOf(der{1}, 'directed_relation', 'relation').node, ndi.v2.vocabTerm('relation', 'derived_from').node);   % [derived from general]
            prep = aboutMd(dilId, 'formulation_assertion');
            testCase.verifyNumElements(prep, 1);
            testCase.verifyEqual(edge(prep{1}, 'value_id'), edge(seed{1}, 'formulation_id'), ...
                'the dilution is made to the formulation the patch''s seeding dose names');
            plan = md{cellfun(@(d) strcmp(ndi.document.idOf(d), ids('suspension_op50_20220202')), md)};
            g = entries(ndi.v2.valueCell(plan, 'formulation').ingredients);
            testCase.verifyEqual(ndi.v2.blockOf(g{1}, 'concentration', 'source_numeric'), 10, 'the plan: target OD600 10');
            testCase.verifyEqual(ndi.v2.blockOf(g{1}, 'concentration', 'optical_density'), 10);
            ob = aboutMd(stockId, 'concentration_observation');
            ob = ob(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, 'MCO:0000059'), ob));
            testCase.verifyNumElements(ob, 1, 'the stock''s OD600Real');
            testCase.verifyEqual(ndi.v2.blockOf(ob{1}, 'statement', 'variable').node, 'MCO:0000059');
            testCase.verifyEqual(numbers(ndi.v2.valueCell(ob{1}, 'concentration'), ...
                'source_numeric'), 10.2, 'AbsTol', 1e-12, 'measured, not the plan');
            testCase.verifyEqual(edge(ob{1}, 'instrument_id'), ids('spectrophotometer_1'));
            testCase.verifyEqual(ndi.v2.blockOf(ob{1}, 'interaction', 'method').term.node, 'NCIT:C85776', ...
                'Optical Density Measurement (decision #129)');
            testCase.verifyEmpty(aboutMd(dilId, 'concentration_observation'), ...
                'a dilution was not measured: no observation (T14)');
            testCase.verifyFalse(isfield(g{1}.concentration, 'particles_per_liter'), ...
                'the plan holds no measured CFU (decision #129)');
            % the stock's CFU (the fixture's 500): Cell Density by viable
            % cell count, CFU x 2e7 per mL, no instrument (decision #129)
            cfu = obAll(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, 'NCIT:C120538'), obAll));
            testCase.verifyNumElements(cfu, 1);
            testCase.verifyEqual(ndi.v2.blockOf(cfu{1}, 'statement', 'variable').name, 'Cell Density');
            testCase.verifyEqual(ndi.v2.blockOf(cfu{1}, 'interaction', 'method').term.node, 'NCIT:C130166');
            cv = entries(ndi.v2.valueCell(cfu{1}, 'concentration'));
            testCase.verifyEqual(cv{1}.particles_per_liter, 500 * 2e10, 'RelTol', 1e-12);
            testCase.verifyEqual(cv{1}.source_numeric, 500 * 2e7, 'RelTol', 1e-12);
            testCase.verifyEqual(cv{1}.source_unit, ndi.setup.V2.sourceUnit('CFU/mL'));
            testCase.verifyEmpty(edge(cfu{1}, 'instrument_id'), 'counted on a plate');
            testCase.verifyEqual(edge(cfu{1}, 'time_reference_id'), edge(ob{1}, 'time_reference_id'), ...
                'timed like the OD600: the seeding day');
            % each patch's seeding dose is exported for its stage-12 estimates (#122)
            sIds = result.written{1}.manipulations.seedIds;
            testCase.verifyEqual(sIds(idOf('concentration_assayPlate0012_patch0001')), ndi.document.idOf(seed{1}));
            testCase.verifyEqual(sIds(idOf('concentration_0001_acclimationPlate0001_patch0001')), ndi.document.idOf(acc{1}));

            % plate 12: into the cold room (4 C), then room temperature (20 C)
            tm = on(docs(strcmp(classes, 'temperature_manipulation')), 'concentration_assayPlate0012');
            testCase.verifyEqual(reshape(sort(cellfun(@(d) ndi.v2.valueCell(d, 'temperature').celsius, tm)), 1, []), [4 20]);
            testCase.verifyEqual(ndi.v2.blockOf(tm{1}, 'statement', 'variable').node, 'NCIT:C90380');
            methods = sort(cellfun(@(d) ndi.v2.blockOf(d, 'interaction', 'method').term.name, tm, 'UniformOutput', false));
            testCase.verifyEqual(reshape(methods, 1, []), {'ambient exposure', 'refrigeration'});

            % the cohort's moves, at its contained_in times
            tmn = docs(strcmp(classes, 'term_manipulation'));
            mine = on(tmn, 'concentration_assayPlate0012_worms');
            toAssay = mine(cellfun(@(d) strcmp(ndi.v2.valueCell(d, 'term').name, 'assay plate'), mine));
            testCase.verifyNumElements(toAssay, 1);
            testCase.verifyEqual(ndi.v2.blockOf(toAssay{1}, 'statement', 'variable').name, 'Location');
            testCase.verifyEqual(ndi.v2.valueCell(toAssay{1}, 'term').node, 'EMPTY:0000321', 'assay plate');
            testCase.verifyEqual(ndi.v2.blockOf(toAssay{1}, 'statement', 'variable').node, 'NCIT:C25341');
            testCase.verifyEqual(ndi.v2.blockOf(toAssay{1}, 'interaction', 'method').term.name, 'agar plug transfer');
            mp = ndi.v2.blockOf(toAssay{1}, 'interaction', 'method').parameters;
            if iscell(mp), mp = [mp{:}]; end
            testCase.verifyTrue(any(arrayfun(@(q) strcmp(q.variable.name, 'cleaning step'), mp)));
            testCase.verifyFalse(any(arrayfun(@(q) strcmp(q.variable.name, 'droplet'), mp)), ...
                'a droplet is a manipulation of the cohort, not a method parameter (decisions #132, #145)');
            dr = docs(strcmp(classes, 'directed_relation'));
            rel = dr(cellfun(@(r) strcmp(edge(r, 'child_id'), idOf('concentration_assayPlate0012_worms')) ...
                && strcmp(edge(r, 'parent_id'), idOf('concentration_assayPlate0012')), dr));
            testCase.verifyNumElements(rel, 1);
            testCase.verifyEqual(edge(toAssay{1}, 'time_reference_id'), edge(rel{1}, 'time_reference_id'), ...
                'the move is stated at the time of the relation it makes');
            fd = on(tmn, 'concentration_assayPlate0014_worms');
            fd = fd(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, 'food availability'), fd));
            testCase.verifyNumElements(fd, 1);
            testCase.verifyEqual(ndi.v2.blockOf(fd{1}, 'statement', 'variable').node, 'ZECO:0000113');
            testCase.verifyEqual(ndi.v2.valueCell(fd{1}, 'term').node, 'ZECO:0000114');
            testCase.verifyEqual(ndi.v2.valueCell(fd{1}, 'term').name, 'fasting');
            toDep = on(tmn, 'concentration_assayPlate0014_worms');
            toDep = toDep(cellfun(@(d) strcmp(ndi.v2.valueCell(d, 'term').name, 'food deprivation plate'), toDep));
            testCase.verifyNumElements(toDep, 1);
            testCase.verifyEqual(ndi.v2.blockOf(toDep{1}, 'interaction', 'method').term.name, 'agar plug transfer');
        end

        function testATimeBeforeItsAnchorNamesAFrameUnderTheRule(testCase)
            % [every time names its frame] (Jess Haley, 2026-12-27) and [an
            % origin is not a frame] (2026-12-29): on a schema copy that
            % declares DID-matlab's time_names_frame_unless_date on
            % time_reference, stage 8 builds its "before" times (the rule is
            % checked as each is built), and a time with the origin alone is
            % refused (the premise). The import resets the schema cache to
            % DID_SCHEMA_PATH (ndi.setup.V2.preflight), so that names the copy
            % while this runs.
            testCase.assumeTrue(did2.convert.timeModel(), ...
                'the loaded schema does not declare the time model');
            tmp = ndi.unittest.v2.timeFrameRuleSchema(testCase);
            prev = getenv('DID_SCHEMA_PATH');
            setenv('DID_SCHEMA_PATH', tmp);
            testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prev));
            sid = did.ido.unique_id();
            testCase.verifyError(@() did2.build.timeReference('Origin', did.ido.unique_id(), ...
                'OriginRelation', did2.convert.originRelation('before'), 'SessionId', sid, ...
                'Validate', false), 'did2:build:ruleViolated', 'the copy does not check the rule');
            result = testCase.write("concentration_0001", ["metadata", "assertions", "manipulations"]);
            testCase.verifyEqual(result.written{1}.manipulations.counts.pour, 4 + 3 + 1);
            docs = testCase.documents(result.sessions.path{1});
            byId = containers.Map(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), docs);
            before = docs(cellfun(@(d) strcmp(d.document_class.class_name, 'time_reference') ...
                && isstruct(ndi.v2.blockOf(d, 'time_reference', 'origin_relation')) ...
                && strcmp(ndi.v2.blockOf(d, 'time_reference', 'origin_relation').node, 'BFO:0000063'), docs));
            testCase.verifyNotEmpty(before, 'no time "precedes" its anchor (beforeTime)');
            for k = 1:numel(before)
                testCase.verifyEqual(edgeAll(before{k}, 'frame_id'), ...
                    expectedBeforeFrame(byId(edge(before{k}, 'origin_id')), result));
            end
        end

        function testTheDropletIsAManipulationValuedByItsFormulation(testCase)
            % decision #145 (Jess Haley, 2026-10-21; supersedes #132's dose):
            % worms eyelash-picked into an S-Complete droplet are immersed in
            % it, not given an amount of it, so the droplet is a
            % formulation_manipulation of the cohort, at the transfer's time,
            % its own value empty and a `value_id` edge to the s_complete
            % formulation; no dose is written, and the transfer carries no
            % `droplet` method parameter. The fixture's
            % concentration plates are agar plugs, so a spec copy gives
            % foragingConcentration the eyelash rule.
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
            raw = fileread(specFile);
            raw2 = regexprep(raw, ...
                '("source_folder":\s*"foragingConcentration",\s*"method":\s*)"[^"]*"', ...
                '$1"eyelash pick into an S-Complete droplet"', 'once');
            testCase.assertNotEqual(raw2, raw, 'the spec copy names the eyelash rule');
            out = tempname;
            mkdir(out);
            testCase.addTeardown(@() rmdir(out, 's'));
            spec = fullfile(out, 'spec.json');
            fid = fopen(spec, 'w', 'n', 'UTF-8');
            fwrite(fid, raw2, 'char');
            fclose(fid);
            result = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "assertions", "manipulations"], 'Sessions', "concentration_0001", 'Spec', spec, ...
                'OutputRoot', fullfile(out, 'haley_V2'), 'Write', true, 'Overwrite', true, ...
                'ReadVideos', false);
            c = result.written{1}.manipulations.counts;
            testCase.verifyEqual(c.droplet, c.transfer - 4 - 1, ...
                'one droplet per assay transfer (not the acclimation or food deprivation moves)');
            testCase.verifyEqual(c.droplet, 3, 'the 3 filmed plates'' assay transfers');

            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            on = @(set, local) set(cellfun(@(a) strcmp(edge(a, 'entity_id'), idOf(local)), set));
            testCase.verifyEmpty(on(docs(strcmp(classes, 'dose_manipulation')), ...
                'concentration_assayPlate0012_worms'), 'the droplet is not a dose (decision #145)');
            dm = on(docs(strcmp(classes, 'formulation_manipulation')), 'concentration_assayPlate0012_worms');
            testCase.verifyNumElements(dm, 1, 'one droplet manipulation of plate 12''s cohort');
            testCase.verifyEqual(edge(dm{1}, 'value_id'), result.metadata.ids('s_complete'), ...
                'the droplet is valued by the s_complete formulation');
            testCase.verifyEqual(edge(dm{1}, 'formulation_id'), '', 'no formulation_id: not a dose');
            testCase.verifyEqual(ndi.v2.blockOf(dm{1}, 'statement', 'variable').node, 'EMPTY:0000266', ...
                'the variable is what was given: the formulation''s type (S medium)');
            testCase.verifyEqual(methodOf(dm{1}), '', 'no method');
            tmn = on(docs(strcmp(classes, 'term_manipulation')), 'concentration_assayPlate0012_worms');
            toAssay = tmn(cellfun(@(d) strcmp(ndi.v2.valueCell(d, 'term').name, 'assay plate'), tmn));
            testCase.verifyNumElements(toAssay, 1);
            testCase.verifyEqual(ndi.v2.blockOf(toAssay{1}, 'interaction', 'method').term.name, 'eyelash picking');
            testCase.verifyEqual(edge(dm{1}, 'time_reference_id'), edge(toAssay{1}, 'time_reference_id'), ...
                'the droplet is at the transfer''s time');
            mp = ndi.v2.blockOf(toAssay{1}, 'interaction', 'method').parameters;
            if iscell(mp), mp = [mp{:}]; end
            testCase.verifyFalse(any(arrayfun(@(q) strcmp(q.variable.name, 'droplet'), mp)), ...
                'the transfer carries no droplet parameter');
            testCase.verifyTrue(any(arrayfun(@(q) strcmp(q.variable.name, 'cleaning step'), mp)));
        end

        function testSourceUnitsAreRegisteredTerms(testCase)
            % did-schema V_eta_source_unit_plan.md (signed 2026-10-21): a
            % value's source_unit is a term, the unit's registered term
            u = ndi.setup.V2.sourceUnit({'mm', 'pixel', 'frame', 'h', 'uL', 'um/s', 'um/s^2', ...
                'CFU/mL', 'OD600'});
            nodes = cellfun(@(t) t.node, u, 'UniformOutput', false);
            names = cellfun(@(t) t.name, u, 'UniformOutput', false);
            testCase.verifyEqual(nodes, {'om:millimetre', 'om:pixel', 'EMPTY:0000260', 'om:hour', ...
                'om:microlitre', 'om:micrometrePerSecond-Time', 'om:micrometrePerSecond-TimeSquared', ...
                'NCIT:C68902', 'NCIT:C73686'});
            testCase.verifyEqual(names, {'millimetre', 'pixel', 'frame', 'hour', 'microlitre', ...
                'micrometre per second', 'micrometre per second squared', ...
                'Colony Forming Unit per Milliliter', 'Absorbance Unit'});
            if ~isempty(which('did2.schema.termIndex')) && did2.schema.termIndex().present
                for k = 1:numel(u)
                    [tf, why] = did2.schema.termRegistered(u{k}, did2.schema.termIndex());
                    testCase.verifyTrue(tf, sprintf('%s: %s', names{k}, why));
                end
            end
            x = ndi.setup.V2.sourceUnit('furlongs');
            testCase.verifyEqual(x, did2.build.term('', 'furlongs'), ...
                'a spelling with no decided term keeps its spelling as the name (plan item 4)');
        end

        % ---- no unregistered label by fallback (decision #136) ----------------
        % Each source value with no registered term is an error that names it,
        % not a label with no node. Each test edits a FRESH fixture (the class
        % fixture is shared) and writes it with 'RunFolder' 'none', so the error
        % reaches the caller (a recorded run catches it and reports a failure
        % instead; and the session stages run only when writing).

        function testAnUnknownEncounterLabelIsAnError(testCase)
            root = testCase.freshFixture();
            files = dir(fullfile(root, '**', 'encounter.mat'));
            testCase.assertNotEmpty(files, 'the fixture has an encounter table');
            for k = 1:numel(files)
                f = fullfile(files(k).folder, files(k).name);
                x = load(f, 'encounter');
                encounter = x.encounter;
                has = ~cellfun(@isempty, encounter.label);
                encounter.label(has) = {'wander'}; %#ok<NASGU> (saved)
                save(f, 'encounter');
            end
            testCase.verifyError(@() testCase.dryRun(root, ...
                ["metadata", "observations", "calculations", "encounters"]), ...
                'ndi:setup:conv:haley:unregisteredLabel');
        end

        function testAnUnknownDetectionMethodIsAnError(testCase)
            root = testCase.freshFixture();
            files = dir(fullfile(root, '**', 'experimentInfo.mat'));
            testCase.assertNotEmpty(files, 'the fixture has an experiment table');
            for k = 1:numel(files)
                f = fullfile(files(k).folder, files(k).name);
                x = load(f, 'info');
                info = x.info;
                info.lawnMethod = repmat({{'byHand'}}, height(info), 1); %#ok<NASGU> (saved)
                save(f, 'info');
            end
            testCase.verifyError(@() testCase.dryRun(root, ["metadata", "calculations"]), ...
                'ndi:setup:conv:haley:unregisteredLabel');
        end

        function testDetectionMethodFamiliesShareATerm(testCase)
            % decision #154: the source's detection-method names map by family;
            % patches whose names differ but map to one term give the lawn mask
            % that term. Each name is one `method` document (decision #160,
            % did-schema [Haley lawn methods are method documents], Jess
            % Haley, 2026-12-15), not a list in the mask's notes
            names = {'thresholdBAdjusted', 'manual', 'circleB', 'filter'};
            [lawn, docs, result] = testCase.lawnMasksWith(names);
            testCase.assertNotEmpty(lawn);
            testCase.verifyTrue(all(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'interaction', 'method').term.node, 'OBI:0003918'), lawn)), ...
                'image segmentation');
            testCase.verifyFalse(any(cellfun(@(d) contains(char(ndi.v2.blockOf(d, 'statement', 'notes', '')), ...
                'detection method'), lawn)), 'no list in the notes ([notes are not storage])');
            md = result.lawnMethods.documents;
            testCase.assertNumElements(md, 4, 'one document per name, across the 4 videos');
            for k = 1:numel(md)
                verifyLawnMethod(testCase, md{k}, names{k});
            end
            % the fixture's plates have one patch each, so 4 names are not one
            % per patch: no patch calculation names a method, and the run
            % says so
            pc = patchCalculations(docs);
            testCase.assertNotEmpty(pc);
            named = cellfun(@(d) edgeAll(d, 'method_id'), pc, 'UniformOutput', false);
            testCase.verifyEmpty([named{:}], 'no patch calculation names a method');
            testCase.verifyTrue(any(contains(result.written{1}.geometry.skipped, ...
                '4 lawnMethod name(s) but 1 patch(es)')));
        end

        function testTemplateAndThresholdAreBothSegmentation(testCase)
            % decision #154: a template-registered patch is a segmentation of
            % the frame too, so one plate with both still gets a method
            [lawn, ~, result] = testCase.lawnMasksWith({'templateAdjusted', 'threshold'});
            testCase.assertNotEmpty(lawn);
            testCase.verifyTrue(all(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'interaction', 'method').term.node, 'OBI:0003918'), lawn)), ...
                'image segmentation');
            md = result.lawnMethods.documents;
            testCase.assertNumElements(md, 2);
            verifyLawnMethod(testCase, md{1}, 'templateAdjusted');
            verifyLawnMethod(testCase, md{2}, 'threshold');
        end

        function testEachPatchPointsAtItsMethodDocument(testCase)
            % decision #160 (did-schema [Haley lawn methods are method
            % documents], Jess Haley, 2026-12-15): with one name per patch,
            % each patch's center, radius and circularity name its method
            % document by `method_id`, the one document for that name
            [lawn, docs, result] = testCase.lawnMasksWith({'manual'});
            testCase.assertNotEmpty(lawn);
            md = result.lawnMethods.documents;
            testCase.assertNumElements(md, 1, 'one name, one document, whatever the number of videos');
            verifyLawnMethod(testCase, md{1}, 'manual');
            pc = patchCalculations(docs);
            testCase.verifyNumElements(pc, 12, '4 videos x center, radius, circularity');
            testCase.verifyEqual(cellfun(@(d) edge(d, 'method_id'), pc, 'UniformOutput', false), ...
                repmat({ndi.document.idOf(md{1})}, size(pc)));
            testCase.verifyEmpty(result.written{1}.geometry.skipped(contains( ...
                result.written{1}.geometry.skipped, 'lawnMethod')));
        end

        function testADoseKeyWithNoTermIsAnError(testCase)
            % the pour's agar names a key that is no formulation, so the dose
            % has no term (manipulationDocuments nameOf)
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
            raw = fileread(specFile);
            raw2 = regexprep(raw, '"with":\s*"ngm"', '"with": "ngm_with_no_term"', 'once');
            testCase.assertNotEqual(raw2, raw, 'the spec copy renames the pour''s agar');
            spec = fullfile(testCase.scratchDir(), 'spec.json');
            fid = fopen(spec, 'w', 'n', 'UTF-8');
            fwrite(fid, raw2, 'char');
            fclose(fid);
            testCase.verifyError(@() ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "assertions", "manipulations"], 'Sessions', "concentration_0001", 'Spec', spec, ...
                'OutputRoot', fullfile(fileparts(spec), 'haley_V2'), 'Write', true, ...
                'Overwrite', true, 'RunFolder', 'none', 'ReadVideos', false), ...
                'ndi:setup:conv:haley:unregisteredLabel');
        end

        function testObservations(testCase)
            % stage 9 (decision #59): one ambient temperature and one relative
            % humidity reading per filmed assay plate, by the probe, over the
            % plate's recordings. Filmed: 11 (twice), 12, 14 (13's video is not
            % on disk).
            result = testCase.write("concentration_0001", ["metadata", "observations"]);
            c = result.written{1}.observations.counts;
            testCase.verifyEqual([c.temperature, c.humidity], [3 3]);
            testCase.verifyEmpty(result.written{1}.observations.skipped);

            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            byId = containers.Map(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), docs);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            on = @(set, local) set(cellfun(@(a) strcmp(edge(a, 'entity_id'), idOf(local)), set));
            tobs = docs(strcmp(classes, 'temperature_observation'));
            hobs = docs(strcmp(classes, 'humidity_observation'));
            probe = result.metadata.ids('temperature_probe_1');

            % plate 12, filmed once: its video's own UTC reference
            t12 = on(tobs, 'concentration_assayPlate0012');
            h12 = on(hobs, 'concentration_assayPlate0012');
            testCase.verifyNumElements(t12, 1);
            testCase.verifyNumElements(h12, 1);
            testCase.verifyEqual(ndi.v2.valueCell(t12{1}, 'temperature').celsius, 21.62, 'AbsTol', 1e-9);
            testCase.verifyEqual(ndi.v2.valueCell(h12{1}, 'humidity').percent_relative_humidity, 52, 'AbsTol', 1e-9);
            testCase.verifyEqual(ndi.v2.blockOf(t12{1}, 'statement', 'variable').name, 'Environmental Temperature');
            testCase.verifyEqual(ndi.v2.blockOf(t12{1}, 'statement', 'variable').node, 'NCIT:C90380');
            testCase.verifyEqual(ndi.v2.blockOf(h12{1}, 'statement', 'variable').name, 'relative humidity');
            testCase.verifyEqual(ndi.v2.blockOf(h12{1}, 'statement', 'variable').node, 'om:RelativeHumidity');
            testCase.verifyEqual(edge(t12{1}, 'instrument_id'), probe);
            % the probe's mean over the hour: the value's aggregate, and no
            % method (did-schema [Haley's means are aggregates], Jess Haley,
            % 2026-12-27; Q2 of VH-Lab/NDI-matlab#1532)
            testCase.verifyEqual(ndi.v2.valueCell(t12{1}, 'temperature').aggregate.node, 'NCIT:C53319');
            testCase.verifyEqual(ndi.v2.valueCell(h12{1}, 'humidity').aggregate.name, 'Arithmetic Mean');
            testCase.verifyEmpty(methodOf(t12{1}), 'the mean is the aggregate, not a method');
            testCase.verifyEmpty(methodOf(h12{1}), 'the mean is the aggregate, not a method');
            testCase.verifyEqual(edge(t12{1}, 'time_reference_id'), edge(h12{1}, 'time_reference_id'));
            recs = on(docs(strcmp(classes, 'intensity_observation')), 'concentration_assayPlate0012');
            if did2.convert.timeModel()
                % the time model: the reading's time (the video's UTC time) and
                % the video's own time are framed by the same epoch
                recRefs = cellfun(@(d) edgeAll(d, 'time_reference_id'), recs, 'UniformOutput', false);
                f12 = framesOf(docs, {edge(t12{1}, 'time_reference_id')});
                testCase.verifyNotEmpty(f12, 'the reading''s time is framed by an epoch');
                testCase.verifyTrue(any(ismember(f12, framesOf(docs, [recRefs{:}]))), ...
                    'the reading is timed by its video: the same epoch');
            else
                testCase.verifyTrue(any(cellfun(@(d) ismember(edge(t12{1}, 'time_reference_id'), ...
                    edgeAll(d, 'time_reference_id')), recs)), 'the reading is timed by its video');
            end
            % and its recordings name their camera (stage 5; decision #59's fix)
            cams = unique(cellfun(@(d) edge(d, 'instrument_id'), recs, 'UniformOutput', false));
            testCase.verifyEqual(reshape(cams, 1, []), {result.metadata.ids('camera_2')});

            % plate 11, filmed twice: one reading, over both videos
            t11 = on(tobs, 'concentration_assayPlate0011');
            testCase.verifyNumElements(t11, 1);
            w = byId(edge(t11{1}, 'time_reference_id'));
            if did2.convert.timeModel()
                testCase.verifyEqual(w.document_class.class_name, 'time_reference');
            else
                testCase.verifyEqual(w.document_class.class_name, 'absolute_time_reference');
            end
            vids = on(docs(strcmp(classes, 'intensity_observation')), 'concentration_assayPlate0011');
            testCase.verifyFalse(any(cellfun(@(d) ismember(ndi.document.idOf(w), edgeAll(d, 'time_reference_id')), vids)), ...
                'a window of its own, not either video''s');

            testCase.verifyEmpty(on(tobs, 'concentration_assayPlate0013'), 'its video is not on disk');
        end

        function testGeometry(testCase)
            % stage 10 part A (decision #60): per behaviour video on disk (plate
            % 11 twice, 12, 14), the lab's coordinate system, masks, nearest
            % patch and lawn clip registration, each a calculation of the
            % plate from its video, the masks and maps INGESTED into the session
            result = testCase.write("concentration_0001", ["metadata", "calculations"]);
            ge = result.written{1}.geometry;
            c = ge.counts;
            testCase.verifyEqual([ndi.v2.blockStruct(c, 'coordinate_system'), c.arena, c.reference_mark, c.lawn], [4 4 3 4], ...
                'plate 14''s reference mark mask is empty, so none');
            testCase.verifyEqual(c.registration, 3, 'the three videos of plates with a lawn clip');
            testCase.verifyEqual(c.nearest_patch, 4);

            sessionPath = result.sessions.path{1};
            docs = testCase.documents(sessionPath);
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            byId = containers.Map(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), docs);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            ids = result.metadata.ids;

            % plate 12's video: its coordinate system is on the recording
            rec = docs(strcmp(classes, 'intensity_observation'));
            rec = rec(cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), rec));
            cs = docs(strcmp(classes, 'coordinate_system'));
            cs = cs(cellfun(@(d) any(strcmp(edge(d, 'referent_id'), cellfun(@(r) ndi.document.idOf(r), rec, ...
                'UniformOutput', false))), cs));
            testCase.verifyNumElements(cs, 1);
            dims = ndi.v2.blockOf(cs{1}, 'coordinate_system', 'axes');   % [coordinate system names]
            testCase.verifyEqual(dims(1).axis.node, 'STATO:0000006', 'x-axis');
            testCase.verifyEqual(dims(2).axis.node, 'STATO:0000008', 'y-axis');
            testCase.verifyEqual(dims(1).positive_direction.name, 'image right');
            testCase.verifyEqual(dims(1).positive_direction.node, 'EMPTY:0000311');
            testCase.verifyEqual(dims(2).positive_direction.name, 'image down');
            testCase.verifyEqual(dims(2).positive_direction.node, 'EMPTY:0000312');
            testCase.verifyEqual(ndi.v2.blockOf(cs{1}, 'coordinate_system', 'reference_point').node, 'EMPTY:0000310', ...
                'image upper-left corner');
            testCase.verifyEqual(dims(1).spacing.meters, 1e-3 / 33, 'AbsTol', 1e-15);
            video = byId(edge(cs{1}, 'referent_id'));

            % each patch's center, radius and circularity, per video (decision
            % #70): one patch per plate, at lawnCenters [0 0] (pixel centers are
            % 1-based, the system's origin the corner: -0.5), radius 0 px, 0.9
            testCase.verifyEqual([c.patch_center, c.patch_radius, c.patch_circularity], [4 4 4]);
            patch = idOf('concentration_assayPlate0012_patch0001');
            about = @(cls, var) docs(cellfun(@(d) strcmp(d.document_class.class_name, cls) ...
                && strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, var) && strcmp(edge(d, 'entity_id'), patch), docs));
            center = about('position_calculation', 'position');
            testCase.verifyNumElements(center, 1);
            testCase.verifyEqual(ndi.v2.blockOf(center{1}, 'statement', 'variable').node, 'PATO:0000140');
            testCase.verifyEqual(kindCell1(center{1}, 'position').coordinates(:)', [-0.5 -0.5]);
            testCase.verifyEqual(edge(center{1}, 'coordinate_system_id'), ndi.document.idOf(cs{1}), ...
                'in the video''s own coordinate system');
            testCase.verifyEqual(edgeAll(center{1}, 'input_id'), {ndi.document.idOf(video)});
            radius = about('length_calculation', 'radius');
            testCase.verifyNumElements(radius, 1);
            testCase.verifyEqual(ndi.v2.blockOf(radius{1}, 'statement', 'variable').node, 'PATO:0002390');
            testCase.verifyEqual(kindCell1(radius{1}, 'length').source_unit, ndi.setup.V2.sourceUnit('pixel'));
            % a length from pixels is approximate and names the scale it used
            % (Jess Haley, 2026-12-31): the video's coordinate system
            testCase.verifyTrue(logical(kindCell1(radius{1}, 'length').approximate));
            testCase.verifyEqual(edge(radius{1}, 'coordinate_system_id'), ndi.document.idOf(cs{1}), ...
                'the radius names the scale it used: the video''s coordinate system');
            circ = about('score_calculation', 'circularity');
            testCase.verifyEqual(ndi.v2.blockOf(circ{1}, 'statement', 'variable').node, 'EMPTY:0000288');
            testCase.verifyEqual(kindCell1(circ{1}, 'score').score, 0.9, 'AbsTol', 1e-12);
            % no scale, 0-1 ([four term fields bound], Jess Haley 2026-11-10)
            testCase.verifyTrue(noScale(kindCell1(circ{1}, 'score')), 'circularity has no scale');
            testCase.verifyEqual([kindCell1(circ{1}, 'score').scale_min, kindCell1(circ{1}, 'score').scale_max], [0 1]);

            % the patch's detection method is a standalone `method` document,
            % named by the source's name, its term image segmentation, no
            % parameters; the patch's center, radius and circularity point at
            % it by `method_id` (decision #160; did-schema [Haley lawn methods
            % are method documents], Jess Haley, 2026-12-15). One document per
            % name, shared by every video's patches, and dataset-level, so it
            % is not among the session's own documents
            md = result.lawnMethods.documents;
            testCase.assertNumElements(md, 1, 'every patch was found by template: one name, one document');
            verifyLawnMethod(testCase, md{1}, 'template');
            if ~ndi.v2.sessionIsStated()
                testCase.verifyEqual(ndi.v2.sessionIdOf(md{1}), result.datasetSessionId, ...
                    'stored with the dataset');
            end
            mid = ndi.document.idOf(md{1});
            for x = [center, radius, circ]
                testCase.verifyEqual(edgeAll(x{1}, 'method_id'), {mid}, ...
                    [x{1}.document_class.class_name ' names its patch''s method']);
                testCase.verifyEqual(methodOf(x{1}), '', 'no inline method beside it');
            end
            testCase.verifyEmpty(docs(strcmp(classes, 'method')), ...
                'the method documents are the dataset''s, not the session folder''s');
            pc = patchCalculations(docs);
            testCase.verifyNumElements(pc, 12, '4 videos x center, radius, circularity');
            testCase.verifyEqual(cellfun(@(d) edge(d, 'method_id'), pc, 'UniformOutput', false), ...
                repmat({mid}, size(pc)), 'every patch calculation names it');

            % its arena mask: a label calculation of the plate from the video,
            % run by the analysis package in MATLAB on macOS
            masks = docs(strcmp(classes, 'label_calculation'));
            % a mask's variable is the region, Imaging Region of Interest, not
            % how it is stored (decision #113, tenet T16); which region is the
            % condition Location, which does not repeat the variable (T19)
            arena = masks(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, 'Imaging Region of Interest') ...
                && strcmp(conditionTerm(d, 'Location'), 'arena') ...
                && strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), masks));
            testCase.verifyNumElements(arena, 1);
            a = arena{1};
            testCase.verifyEqual(ndi.v2.blockOf(a, 'statement', 'variable').node, 'NCIT:C85402');
            cv = cellfun(@(e) e.variable.node, conditionsOf(a), 'UniformOutput', false);
            testCase.verifyEqual(cv, {'NCIT:C25341'}, 'one condition, not the variable again');
            testCase.verifyFalse(any(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, 'NCIT:C201530'), masks)), ...
                'no mask names its encoding as its variable');
            testCase.verifyEqual(edgeAll(a, 'input_id'), {ndi.document.idOf(video)});
            testCase.verifyEqual(edge(a, 'software_id'), ids('haley_analysis'));
            testCase.verifyEqual(edge(a, 'interpreter_id'), ids('matlab'));
            testCase.verifyEqual(edge(a, 'operating_system_id'), ids('macos'));
            % `datum_type` was renamed `data_type` on 2026-10-08
            testCase.verifyEqual(ndi.v2.blockOf(a, 'value', 'data_type', ndi.v2.blockOf(a, 'value', 'datum_type')), 'bool');
            mp = entries(ndi.v2.blockOf(a, 'interaction', 'method').parameters);
            % [Haley terms general]: PATO:0001334 diameter (EMPTY:0000122 obsolete)
            testCase.verifyEqual(mp{1}.variable.name, 'diameter');
            testCase.verifyEqual(mp{1}.variable.node, 'PATO:0001334');
            % source_numeric in the source's own type ([numeric shape details]
            % (1)): the arena diameter column is a number
            testCase.verifyTrue(isnumeric(mp{1}.source_numeric), 'the source''s number, not text');
            k = axisEntries(a);
            testCase.verifyEqual(cellfun(@(x) x.variable.node, k, 'UniformOutput', false), ...
                {'NCIT:C44478', 'NCIT:C44477'}, '[Y-coordinate, X-coordinate]: [row, column]');

            % its body is held by the session's database, not left in a temp file
            b = docs(strcmp(classes, 'sampled_body'));
            b = b{cellfun(@(d) strcmp(edge(d, 'owner_id'), ndi.document.idOf(a)), b)};
            % either shape ([compression block and empty levels])
            testCase.verifyEqual(ndi.v2.compressionOf(ndi.v2.blockOf(b, 'data_body', 'compression')), 'gzip');
            testCase.verifyEqual(b.files.file_info.locations.ingest, 1);
            testCase.verifyFalse(isfile(b.files.file_info.locations.location), 'the original is deleted');
            db = did2.database.sqlitedb(fullfile(sessionPath, '.ndi', ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()));
            held = db.filePath(ndi.document.idOf(b), 'body_data_0');
            db.close();
            testCase.verifyTrue(startsWith(held, fullfile(sessionPath, '.ndi')));
            tmp = [tempname '.bin.gz'];
            copyfile(held, tmp);
            raw = gunzip(tmp);
            fid = fopen(raw{1}, 'r');
            bytes = fread(fid, Inf, 'uint8=>uint8');
            fclose(fid);
            delete(tmp); delete(raw{1});
            expected = false(8); expected(2:7, 2:7) = true;
            testCase.verifyEqual(reshape(bytes, 8, 8), uint8(expected), 'column-major, as written');

            % the lawn mask: every patch was found by template, a segmentation
            % of the frame (decision #154); no target statements were given, so
            % its one input is the video
            lawn = masks(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, 'Imaging Region of Interest') ...
                && strcmp(conditionTerm(d, 'Location'), 'bacterial patch') ...
                && strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), masks));
            testCase.verifyNumElements(lawn, 1);
            testCase.verifyEqual(ndi.v2.blockOf(lawn{1}, 'statement', 'variable').node, 'NCIT:C85402');
            testCase.verifyEqual(ndi.v2.blockOf(lawn{1}, 'interaction', 'method').term.node, 'OBI:0003918');
            testCase.verifyFalse(isfield(ndi.v2.blockOf(lawn{1}, 'interaction', 'method'), 'parameters') ...
                && ~isempty(ndi.v2.blockOf(lawn{1}, 'interaction', 'method').parameters), ...
                'the patches'' target diameter and spacing are statements, not parameters');
            testCase.verifyEqual(edgeAll(lawn{1}, 'input_id'), {ndi.document.idOf(video)});
            testCase.verifyFalse(contains(char(ndi.v2.blockOf(lawn{1}, 'statement', 'notes', '')), ...
                'detection method'), 'no list of detection methods in its notes ([notes are not storage])');

            % the registration fit: the overlap, from both the video and the lawn clip
            % a fraction ([four term fields bound], Jess Haley 2026-11-10)
            sc = docs(strcmp(classes, 'fraction_calculation'));
            sc = sc(cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), sc));
            testCase.verifyNumElements(sc, 1);
            testCase.verifyEqual(ndi.v2.blockOf(sc{1}, 'statement', 'variable').node, 'NCIT:C54669', 'overlap');
            testCase.verifyEqual(ndi.v2.blockOf(sc{1}, 'interaction', 'method').term.node, 'NCIT:C80145', 'image registration');
            testCase.verifyFalse(isfield(ndi.v2.valueCell(sc{1}, 'fraction'), 'scale'), 'a fraction has no scale');
            testCase.verifyEqual(ndi.v2.valueCell(sc{1}, 'fraction').fraction, 0.98, 'AbsTol', 1e-12);
            testCase.verifyEmpty(docs(strcmp(classes, 'score_calculation') & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), docs)), ...
                'the overlap is no longer a score');
            testCase.verifyNumElements(edgeAll(sc{1}, 'input_id'), 2);

            near = docs(strcmp(classes, 'item_calculation'));
            near = near(cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), near));
            testCase.verifyNumElements(near, 1);
            testCase.verifyEqual(edgeAll(near{1}, 'item_id'), {idOf('concentration_assayPlate0012_patch0001')});
        end

        function testTracks(testCase)
            % stage 10 part B (decision #61): per worm and video, one track,
            % speed, distance to the patch edge and nearest patch, keyed by the
            % 0-based video frame and the body part (the fixture tracks only
            % the midpoint, so n = 1). Videos on disk: plate 11 twice, 12, 14,
            % two worms each -> 8 of each.
            result = testCase.write("concentration_0001", ["metadata", "calculations"]);
            c = result.written{1}.tracks.counts;
            testCase.verifyEqual([c.position, c.speed, c.patch_edge_distance], [8 8 8]);
            testCase.verifyEqual(c.nearest_patch, 8);

            sessionPath = result.sessions.path{1};
            docs = testCase.documents(sessionPath);
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            of = @(cls, local) docs(strcmp(classes, cls) & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), idOf(local)), docs));

            % worm 121, filmed once (plate 12)
            pos = of('position_calculation', 'concentration_worm0121');
            testCase.verifyNumElements(pos, 1);
            p = pos{1};
            testCase.verifyEqual(ndi.v2.blockOf(p, 'statement', 'variable').name, 'position');
            testCase.verifyEqual(ndi.v2.blockOf(p, 'statement', 'variable').node, 'PATO:0000140');
            testCase.verifyEqual(ndi.v2.blockOf(p, 'interaction', 'method').term.node, 'EMPTY:0000301', 'video tracking');
            cs = docs(strcmp(classes, 'coordinate_system'));
            testCase.verifyTrue(any(cellfun(@(d) strcmp(ndi.document.idOf(d), edge(p, 'coordinate_system_id')), cs)), ...
                'the positions are in their video''s coordinate system');
            k1 = axisEntries(p);
            testCase.verifyNumElements(k1, 3, '[video frame x body part x coordinate]');
            testCase.verifyEqual(k1{1}.variable.name, 'video frame');
            testCase.verifyEqual(k1{1}.variable.node, 'EMPTY:0000309');
            testCase.verifyEqual(k1{1}.n, 5);
            testCase.verifyEqual(k1{2}.variable.node, 'NCIT:C32221', 'Body Part');
            testCase.verifyEqual(k1{2}.n, 1, 'only the midpoint was tracked');
            testCase.verifyEqual(k1{2}.term(1).node, 'EMPTY:0000137', 'body midpoint');
            testCase.verifyEqual(k1{3}.variable.node, 'NCIT:C44465', 'coordinate');
            testCase.verifyEqual({k1{3}.term.node}, {'NCIT:C44477', 'NCIT:C44478'});
            mp = entries(ndi.v2.blockOf(p, 'interaction', 'method').parameters);
            names = cellfun(@(m) m.variable.name, mp, 'UniformOutput', false);
            testCase.verifyEqual(sort(names(:)'), {'interpolation method', 'maximum gap filled'});
            gap = mp{strcmp(names, 'interpolation method')};
            testCase.verifyEqual(ndi.v2.blockOf(gap, 'term', 'node'), 'EMPTY:0000306', 'linear interpolation');

            % its bytes: x = frame + 12.1 - 0.5, y = 3.5 (pixels from the corner)
            xy = testCase.bodyValues(sessionPath, docs, classes, ndi.document.idOf(p), 'double');
            testCase.verifyEqual(reshape(xy, 5, 2), [(1:5)' + 12.1 - 0.5, 3.5 * ones(5, 1)], 'AbsTol', 1e-12);

            sp = of('velocity_calculation', 'concentration_worm0121');
            testCase.verifyNumElements(sp, 1);
            testCase.verifyEqual(ndi.v2.blockOf(sp{1}, 'statement', 'variable').node, 'PATO:0000008', 'speed');
            testCase.verifyEqual(ndi.v2.blockOf(sp{1}, 'interaction', 'method').term.node, 'OBI:0200056', 'moving average');
            testCase.verifyNumElements(axisEntries(sp{1}), 2, '[video frame x body part]');
            testCase.verifyEqual(edgeAll(sp{1}, 'input_id'), {ndi.document.idOf(p)});
            v = testCase.bodyValues(sessionPath, docs, classes, ndi.document.idOf(sp{1}), 'double');
            testCase.verifyEqual(v(:)', 121e-6 * ones(1, 5), 'AbsTol', 1e-15, 'm/s');

            de = of('length_calculation', 'concentration_worm0121');
            testCase.verifyNumElements(de, 1);
            testCase.verifyNumElements(edgeAll(de{1}, 'input_id'), 2, 'the positions and the lawn mask');
            testCase.verifyEqual(ndi.v2.blockOf(de{1}, 'statement', 'variable').node, 'EMPTY:0000384', ...
                'signed distance to region boundary: the sign is the variable''s ([Haley terms general])');
            testCase.verifyEqual(conditionTerms(de{1}), {'bacterial patch'}, ...
                'the region it is measured to: Location = bacterial patch');
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(de{1}, 'statement'), 'notes') && ~isempty(ndi.v2.blockOf(de{1}, 'statement', 'notes')), ...
                'no sign convention in notes');
            v = testCase.bodyValues(sessionPath, docs, classes, ndi.document.idOf(de{1}), 'double');
            testCase.verifyEqual(v(:)', 2 * 1e-3 / 33 * ones(1, 5), 'AbsTol', 1e-15);

            np = of('item_calculation', 'concentration_worm0121');
            testCase.verifyNumElements(np, 1);
            testCase.verifyEqual(ndi.v2.blockOf(np{1}, 'statement', 'variable').node, 'EMPTY:0000297');
            v = testCase.bodyValues(sessionPath, docs, classes, ndi.document.idOf(np{1}), 'uint8');
            testCase.verifyEqual(v(:)', uint8([0 0 255 0 0]), 'frame 3 is noTrack: the fill value');
        end

        function testEcoliRoomTemperatureEndsAtTheLastImage(testCase)
            % decision #130: the E. coli plate's room-temperature window ends
            % where its patches' stay ends, at the plate's last image, so the
            % window reaches the patches (tenet T17: a stay with no end does
            % not pass)
            result = testCase.write("ecoli_0001", ["metadata", "manipulations"]);
            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            byId = containers.Map(cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false), docs);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            tm = docs(strcmp(classes, 'temperature_manipulation') & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), idOf('ecoli_plate0001')), docs));
            room = tm(cellfun(@(d) strcmp(methodOf(d), 'ambient exposure'), tm));
            testCase.verifyNumElements(room, 1);
            w = endText(byId(edge(room{1}, 'time_reference_id')));
            testCase.verifyNotEmpty(w, 'the window ends');
            rel = docs(strcmp(classes, 'directed_relation') & cellfun(@(d) ...
                strcmp(edge(d, 'child_id'), idOf('ecoli_plate0001_patch0001')) && ...
                strcmp(edge(d, 'parent_id'), idOf('ecoli_plate0001')), docs));
            testCase.verifyNumElements(rel, 1);
            stay = endText(byId(edge(rel{1}, 'time_reference_id')));
            testCase.verifyEqual(w, stay, 'at the last image, where the stay ends');
        end

        function testTrackBodyPartsArePoints(testCase)
            % decision #128: the tracked head and tail are the ends of the body
            % spline -- `anterior end point` and `posterior end point`, points
            % like `body midpoint` -- not UBERON's head and tail regions. The
            % fixture with a head.mat beside midpoint.mat
            root = tempname;
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
            folder = fullfile(root, 'haley', 'celegans', 'foragingConcentration');
            S = load(fullfile(folder, 'midpoint.mat'), 'data');
            data = S.data; %#ok<NASGU>
            save(fullfile(folder, 'head.mat'), 'data');
            result = ndi.setup.conv.haley.import_V2(root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", "calculations"], ...
                'Sessions', "concentration_0001", 'OutputRoot', fullfile(root, 'haley_V2'), ...
                'Write', true, 'Overwrite', true, 'ReadVideos', false);
            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            % the worms' tracks (the patch centres are position calculations too)
            pos = docs(strcmp(classes, 'position_calculation') & cellfun(@(d) ndi.v2.hasBlock(d, 'data') ...
                && isfield(ndi.v2.blockStruct(d, 'data'), 'dimensions') && ~isempty(ndi.v2.blockOf(d, 'data', 'dimensions')), docs));
            testCase.verifyNotEmpty(pos);
            k = axisEntries(pos{1});
            testCase.verifyEqual(k{2}.n, 2, 'midpoint and head');
            testCase.verifyEqual({k{2}.term.node}, {'EMPTY:0000137', 'EMPTY:0000352'});
            testCase.verifyEqual({k{2}.term.name}, {'body midpoint', 'anterior end point'});
        end

        function testDensityAppliesThePlatePeptoneCorrection(testCase)
            % decision #131: stage 12 applies the spec's peptone correction to a
            % plate's lawnAnalysis rows (applyCorrection, decision #111) BEFORE
            % grouping, as plate 90 needs. Here a test correction marks the
            % fixture's plate 1 (with peptone) as without: its 12 patches leave
            % the with-peptone fits, so no fit has an included image
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), 'import_V2_spec.json');
            raw = fileread(specFile);
            entry = ['{"key": "peptone_ecoli_plate_1_test", "folder": "ecoli", "plate": 1, ' ...
                '"column": "peptone", "value": "without", "was": "with", ' ...
                '"reason": "A test of decision #131."}, '];
            raw = regexprep(raw, '"corrections":\s*\[', ['"corrections": [' entry], 'once');
            out = tempname;
            mkdir(out);
            testCase.addTeardown(@() rmdir(out, 's'));
            spec = fullfile(out, 'spec.json');
            fid = fopen(spec, 'w', 'n', 'UTF-8');
            fwrite(fid, raw, 'char');
            fclose(fid);
            result = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "calculations", "density"], 'Sessions', "ecoli_0001", 'Spec', spec, ...
                'OutputRoot', fullfile(out, 'haley_V2'), 'Write', true, 'Overwrite', true, ...
                'ReadVideos', false);
            de = result.density;
            testCase.verifyTrue(any(contains(de.checks.corrected, 'peptone_ecoli_plate_1_test')), ...
                'the correction is applied and reported');
            testCase.verifyTrue(any(contains(de.checks.corrected, '12 lawnAnalysis row(s)')));
            testCase.verifyEqual(de.counts.fits, 0, ...
                'plate 1''s patches are without peptone now: no with-peptone fit has an image');
        end

        function testEcoliSession(testCase)
            result = testCase.write("ecoli_0001");
            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            testCase.verifyEqual(sum(strcmp(classes, 'epoch')), 4, ...
                'raw images 2, 3, background 9 and brightfield image 1 (decision #97)');
            session = ndi.session.dir(result.sessions.path{1});
            % the microscope is its device and one "epoch file format"
            % assertion, TIFF ([image formats are the EDAM rows; Dab MAT
            % layout] (1)); NDI chooses the NDR reader from the format in
            % code ([reader lookup in NDI code]; ndi.daq.rigFormats)
            fa = docs(cellfun(@isRigFormat, docs));
            testCase.verifyNumElements(fa, 1, 'the microscope');
            testCase.verifyEqual(ndi.v2.valueCell(fa{1}, 'term').node, 'EDAM:format_3591');
            testCase.verifyEqual(sum(strcmp(classes, 'acquisition_reader')), 0, ...
                'no reader document: the reader is chosen in code');
            sys = session.daqsystem_load();
            testCase.verifyEqual(sys.daqreader.ndr_reader_string, 'tiffstack');
            et = sys.filenavigator.epochtable();
            testCase.verifyEqual(sort({et.epoch_id}), ...
                {'ecoli_image0001', 'ecoli_image0002', 'ecoli_image0003', 'ecoli_image0009'});
            e2 = et(strcmp({et.epoch_id}, 'ecoli_image0002'));
            % fluorescence microscopy (NCIT:C16856) is one-photon-imaging
            % (decision #161, Jess Haley, 2026-12-28, "yes to both"; it was
            % wide-field-imaging, #49)
            testCase.verifyEqual(e2.epochprobemap.type, 'one-photon-imaging');
            % the brightfield image: the same microscope, its method brightfield
            % microscopy (decisions #97, #103), so NDI rebuilds it as a
            % brightfield probe
            e1 = et(strcmp({et.epoch_id}, 'ecoli_image0001'));
            testCase.verifyEqual(e1.epochprobemap.name, 'microscope');
            testCase.verifyEqual(e1.epochprobemap.type, 'brightfield-imaging');
            testCase.verifyEqual(e1.underlying_epochs.underlying, ...
                {fullfile(testCase.Root, 'haley', 'ecoli', 'raw', '0001.tiff')});
            st = docs(strcmp(classes, 'intensity_observation'));
            how = cellfun(@(d) ndi.v2.blockOf(d, 'interaction', 'method').term.node, st, 'UniformOutput', false);
            testCase.verifyEqual(sum(strcmp(how, 'NCIT:C19827')), 1, ...
                'one brightfield microscopy recording');
            testCase.verifyEqual(sum(strcmp(how, 'EMPTY:0000300')), 0, ...
                'brightfield imaging is the cameras'' method, not the microscope''s');
            testCase.verifyEqual(sum(strcmp(how, 'NCIT:C16856')), 3, ...
                'three fluorescence microscopy recordings');
            testCase.verifyEqual(e2.underlying_epochs.underlying, ...
                {fullfile(testCase.Root, 'haley', 'ecoli', 'raw', '0002.tiff')}, ...
                'the epoch is the raw image (decision #64)');
            % the recording's size, read back through the object layer
            % (decision #70): rows and columns in pixels, centres at 0.5, 1.5, ...
            obs = session.database_search(ndi.v2.isaQuery('observation'));
            sizes = {};
            for i = 1:numel(obs)
                A = ndi.statement.fromDocument(session, obs{i}).axes();
                if height(A) ~= 2 || ~all(A.unit == "pixel"), continue; end
                testCase.verifyEqual(A.term, ["Y-Coordinate"; "X-Coordinate"]);
                testCase.verifyEqual(A.coordinates{1}, (0.5:1:A.n(1) - 0.5)');
                testCase.verifyEqual(A.n(1), A.n(2), 'the fixture''s images are square');
                sizes{end+1} = A.n(1); %#ok<AGROW>
            end
            testCase.verifyEqual(unique([sizes{:}]), [4 5], ...
                'the raw images 0001, 0002 and 0009 (4 x 4) and 0003 (5 x 5)');
        end

        function testEncounters(testCase)
            % stage 11 (decision #63): per worm, an encounter-onset list and the
            % per-encounter values keyed by it. Worm 121 (plate 12): two
            % encounters and the gap before them; worm 111 (plate 11, filmed
            % twice): one encounter in the second video.
            result = testCase.write("concentration_0001", ...
                ["metadata", "observations", "calculations", "encounters"]);
            c = result.written{1}.encounters.counts;
            testCase.verifyEqual([c.worms, c.encounters], [2 3]);
            testCase.verifyEmpty(result.written{1}.encounters.skipped);

            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            named = @(cls, local, var) docs(strcmp(classes, cls) & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), idOf(local)) && ndi.v2.hasBlock(d, 'statement') ...
                && strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, var), docs));

            fr = 2.9991;
            list = named('time_calculation', 'concentration_worm0121', 'onset time');
            testCase.verifyNumElements(list, 1);
            % EMPTY:0000368 replaced EMPTY:0000140 "encounter onset time"
            % (Decided by Jess Haley, 2026-10-22 [onset and offset terms])
            testCase.verifyEqual(ndi.v2.blockOf(list{1}, 'statement', 'variable').node, 'EMPTY:0000368');
            % a series is one value cell whose canonical field is an array
            % ([one shape for measured numbers], plan section 8, answer 4)
            testCase.verifyNumElements(ndi.v2.valueCell(list{1}, 'time'), 1, 'one value cell for the series');
            testCase.verifyEqual(ndi.v2.valueCell(list{1}, 'time').seconds(:)', [1 3] / fr, 'AbsTol', 1e-9, ...
                'rows 2 and 4 of a one-video track: frames 2 and 4');
            testCase.verifyEqual(methodOf(list{1}), 'encounter detection');
            % the onsets count from the START of the list's time reference,
            % which is the plate's first recording's start (tenet T14, decision
            % #118): no "seconds from" note
            testCase.verifyFalse(isfield(ndi.v2.blockStruct(list{1}, 'statement'), 'notes') && ~isempty(ndi.v2.blockOf(list{1}, 'statement', 'notes')));
            tref = docs(cellfun(@(d) any(strcmp(ndi.document.idOf(d), edgeAll(list{1}, 'time_reference_id'))), docs));
            testCase.verifyNumElements(tref, 1);
            % plate 12 was filmed once, from 2022-02-04 12:10:51 Los Angeles (its
            % lawn clip, earlier, is not a behaviour recording): the list is
            % timed by that video's own reference
            recs = docs(strcmp(classes, 'intensity_observation') & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), idOf('concentration_assayPlate0012')), docs));
            recRefs = cellfun(@(d) edgeAll(d, 'time_reference_id'), recs, 'UniformOutput', false);
            if did2.convert.timeModel()
                % the time model: the video's UTC time is framed by its epoch,
                % and the recording names the epoch's own time; both are
                % framed by the same epoch
                v = ndi.v2.blockOf(tref{1}, 'time_reference', 'value');
                testCase.verifyEqual(seconds(cellTime(v.start) - utc('2022-02-04T20:10:51')), 0, ...
                    'AbsTol', 1, 'the list''s time starts at the plate''s first behaviour recording');
                testCase.verifyTrue(ismember(edge(tref{1}, 'frame_id'), ...
                    framesOf(docs, [recRefs{:}])), 'the video''s own time: framed by its epoch');
            else
                testCase.verifyEqual(tref{1}.absolute_time_reference.value.start.utc, '2022-02-04T20:10:51.000Z', ...
                    'the list''s time reference starts at the plate''s first behaviour recording');
                testCase.verifyTrue(ismember(ndi.document.idOf(tref{1}), [recRefs{:}]), 'the video''s own reference');
            end
            lk = axisEntries(list{1});
            testCase.verifyEqual(lk{1}.variable.node, 'NCIT:C62143', 'keyed `encounter`');
            l111 = named('time_calculation', 'concentration_worm0111', 'onset time');
            testCase.verifyEqual(ndi.v2.valueCell(l111{1}, 'time').seconds, 3671 + 1 / fr, 'AbsTol', 1e-6, ...
                'row 7 = frame 2 of the second video, which started 3671 s after the first');

            % velocityOn + velocityOff: one median speed, keyed [encounter x period]
            speeds = named('velocity_calculation', 'concentration_worm0121', 'speed');
            % a median, minimum or maximum is the value's aggregate, not its
            % method ([Haley's summaries are aggregates], Jess Haley, 2026-12-29)
            sp = speeds(cellfun(@(d) strcmp(aggregateOf(d, 'velocity'), 'Median') && ...
                isempty(conditionTerms(d)), speeds));
            testCase.verifyEqual(methodOf(sp{1}), '', 'a median has no method');
            testCase.verifyNumElements(sp, 1);
            v = numbers(ndi.v2.valueCell(sp{1}, 'velocity'), 'meters_per_second');
            testCase.verifyEqual(v(1:3), [10 20 60] * 1e-6, 'AbsTol', 1e-15, ...
                'column-major: during each encounter, then after');
            testCase.verifyTrue(isnan(v(4)), 'nothing after the last encounter');
            keys = axisEntries(sp{1});
            testCase.verifyNumElements(keys, 2);
            testCase.verifyEqual(keys{2}.variable.name, 'encounter period');
            testCase.verifyEqual({keys{2}.term.name}, {'during the encounter', 'after the encounter'});
            % the layout is declared, not noted (did-schema 59cd34b, decision #120)
            testCase.verifyEqual(ndi.v2.blockOf(sp{1}, 'data', 'datum_order'), 'F', 'the encounter fastest');
            testCase.verifyFalse(contains(ndi.v2.blockOf(sp{1}, 'statement', 'notes'), 'column-major'));
            testCase.verifyTrue(ismember(ndi.document.idOf(list{1}), edgeAll(sp{1}, 'input_id')), ...
                'a per-encounter value is computed over the encounter list');
            mn = speeds(cellfun(@(d) strcmp(aggregateOf(d, 'velocity'), 'minimum observed value'), speeds));
            testCase.verifyEqual(methodOf(mn{1}), '', 'a minimum has no method');
            testCase.verifyEqual(numbers(ndi.v2.valueCell(mn{1}, 'velocity'), 'meters_per_second'), [5 6] * 1e-6, 'AbsTol', 1e-15);
            testCase.verifyEqual(conditionTerms(mn{1}), {'during the encounter'});
            pk = speeds(cellfun(@(d) strcmp(methodOf(d), 'peak speed before an event'), speeds));
            testCase.verifyEqual(numbers(ndi.v2.valueCell(pk{1}, 'velocity'), 'meters_per_second'), [100 110] * 1e-6, 'AbsTol', 1e-15);
            testCase.verifyEqual(conditionValues(pk{1}), [-10 0], ...
                'the window from 10 s before the onset to the onset');

            de = named('acceleration_calculation', 'concentration_worm0121', 'acceleration');
            testCase.verifyEqual(numbers(ndi.v2.valueCell(de{1}, 'acceleration'), 'meters_per_second_squared'), ...
                [-40 -50] * 1e-6, 'AbsTol', 1e-15);
            testCase.verifyEqual(methodOf(de{1}), 'ordinary least squares estimation');
            testCase.verifyEqual(conditionValues(de{1}), [-1.5 6.5]);
            % the signed distance from the patch edge (decision #119): the
            % largest during each encounter, the smallest (signed) after it
            dist = named('length_calculation', 'concentration_worm0121', ...
                'signed distance to region boundary');
            testCase.verifyTrue(all(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, 'EMPTY:0000384'), dist)));
            testCase.verifyTrue(all(cellfun(@(d) any(strcmp(conditionTerms(d), 'bacterial patch')), dist)), ...
                'each names its region: Location = bacterial patch');
            on = dist(cellfun(@(d) isequal(conditionTerms(d), {'during the encounter', 'bacterial patch'}), dist));
            testCase.verifyNumElements(on, 1);
            testCase.verifyEqual(numbers(ndi.v2.valueCell(on{1}, 'length'), 'meters'), [0.1 0.2] * 1e-3, 'AbsTol', 1e-15);
            testCase.verifyEqual(aggregateOf(on{1}, 'length'), 'maximum observed value');
            testCase.verifyEqual(methodOf(on{1}), '');
            off = dist(cellfun(@(d) isequal(conditionTerms(d), {'after the encounter', 'bacterial patch'}), dist));
            testCase.verifyNumElements(off, 1);
            offV = numbers(ndi.v2.valueCell(off{1}, 'length'), 'meters');
            testCase.verifyEqual(offV(1), -1.1e-3, 'AbsTol', 1e-15, '-distanceOffMax: outside the patch');
            testCase.verifyTrue(isnan(offV(2)), 'nothing after the last encounter');
            testCase.verifyEqual(aggregateOf(off{1}, 'length'), 'minimum observed value');
            testCase.verifyEqual(methodOf(off{1}), '');
            gd = dist(cellfun(@(d) isequal(conditionTerms(d), {'before the first encounter', 'bacterial patch'}), dist));
            testCase.verifyNumElements(gd, 1);
            testCase.verifyEqual(ndi.v2.valueCell(gd{1}, 'length').meters, -1.0e-3, 'AbsTol', 1e-15);
            testCase.verifyEqual(aggregateOf(gd{1}, 'length'), 'minimum observed value');
            testCase.verifyEqual(methodOf(gd{1}), '');
            testCase.verifyFalse(any(cellfun(@(d) isfield(ndi.v2.blockStruct(d, 'statement'), 'notes') && ...
                ~isempty(ndi.v2.blockOf(d, 'statement', 'notes')), dist)), 'no sign convention in notes');

            % the patch in contact is read off the nearest-patch tracks (#122)
            ec = named('item_calculation', 'concentration_worm0121', 'entity in contact');
            testCase.verifyNumElements(ec, 1);
            % each encounter's exit: the `offset time` covariate along the
            % encounter dimension (item.value.offset until AMENDMENT 6)
            testCase.verifyFalse(isfield(ndi.v2.valueCell(ec{1}, 'item'), 'offset'));
            cv = entries(ndi.v2.blockOf(ec{1}, 'data', 'covariates'));
            off = cv(cellfun(@(c) strcmp(c.variable.name, 'offset time'), cv));
            testCase.verifyNumElements(off, 1);
            testCase.verifyEqual(double(off{1}.along), 0);
            testCase.verifyNumElements(off{1}.numeric, numel(ndi.v2.valueCell(ec{1}, 'item').item));
            np = named('item_calculation', 'concentration_worm0121', 'nearest bacterial patch');
            testCase.verifyNotEmpty(np);
            testCase.verifyTrue(all(ismember(cellfun(@(d) ndi.document.idOf(d), np, 'UniformOutput', false), ...
                edgeAll(ec{1}, 'input_id'))));

            % the encounter type: the decided terms (a label where the schema has no term_calculation)
            lb = named('term_calculation', 'concentration_worm0121', 'encounter type');
            types = entries(ndi.v2.valueCell(lb{1}, 'term'));
            testCase.verifyEqual(cellfun(@(t) t.node, types, 'UniformOutput', false), ...
                {'EMPTY:0000293', 'EMPTY:0000294'});
            testCase.verifyEqual(cellfun(@(t) t.name, types, 'UniformOutput', false), ...
                {'patch exploitation encounter', 'patch sampling encounter'}, 'decision #127');
            testCase.verifyEqual(methodOf(lb{1}), 'Classification');
            testCase.verifyEqual(ndi.v2.blockOf(lb{1}, 'interaction', 'method').term.node, 'EDAM:operation_2990');
            pn = cellfun(@(e) e.variable.name, entries(ndi.v2.blockOf(lb{1}, 'interaction', 'method').parameters), ...
                'UniformOutput', false);
            testCase.verifyEqual(sort(pn), sort({ ...
                'patch exploitation encounter: minimum probability of exploitation', ...
                'patch sampling encounter: minimum probability of sensing', ...
                'off-patch search encounter: probability of sensing below', ...
                'off-patch search encounter: maximum distance into the patch'}));

            % exploitPosterior and sensePosterior: two statements, one per model
            % (labelEncounters), the state a condition
            % fractions ([four term fields bound], Jess Haley 2026-11-10)
            testCase.verifyEmpty(named('score_calculation', 'concentration_worm0121', 'posterior probability'));
            pr = named('fraction_calculation', 'concentration_worm0121', 'posterior probability');
            testCase.verifyNumElements(pr, 2);
            state = cellfun(@(d) conditionTerm(d, 'behavioral state'), pr, 'UniformOutput', false);
            ex = pr{strcmp(state, 'exploitation')};
            se = pr{strcmp(state, 'sensing')};
            testCase.verifyEqual(numbers(ndi.v2.valueCell(ex, 'fraction'), 'fraction'), [0.9 0.2], 'AbsTol', 1e-12);
            testCase.verifyEqual(numbers(ndi.v2.valueCell(se, 'fraction'), 'fraction'), [0.8 0.6], 'AbsTol', 1e-12);
            testCase.verifyEqual(ndi.v2.blockOf(ex, 'interaction', 'method').term.node, 'EMPTY:0000316', 'Gaussian mixture model clustering');
            testCase.verifyEqual(ndi.v2.blockOf(se, 'interaction', 'method').term.node, 'EMPTY:0000317', 'quadratic discriminant analysis');
            % timeSlowDown is not kept: no figure uses it
            testCase.verifyEmpty(named('time_calculation', 'concentration_worm0121', 'time to slow down'));

            % the gap before the first encounter
            g0 = speeds(cellfun(@(d) isequal(conditionTerms(d), {'before the first encounter'}), speeds));
            testCase.verifyNumElements(g0, 1);
            testCase.verifyEqual(ndi.v2.valueCell(g0{1}, 'velocity').meters_per_second, 50e-6, 'AbsTol', 1e-15);
            testCase.verifyEqual(aggregateOf(g0{1}, 'velocity'), 'Median');
            testCase.verifyEqual(methodOf(g0{1}), '');

            % the encounter covariate takes its positions from the list
            % (`key` 0 into key_id, [covariate key]; data_body plan
            % AMENDMENT 6)
            keys = axisEntries(mn{1});
            testCase.verifyEqual(double(keys{1}.key), 0);
            testCase.verifyFalse(isfield(keys{1}, 'document'));
            testCase.verifyEqual(edgeAll(mn{1}, 'key_id'), {ndi.document.idOf(list{1})});
            testCase.verifyEqual(keys{1}.n, 2);
        end

        function testEcoliProfiles(testCase)
            % stage 10 part C (decision #62): each analysed image's mask, and
            % each detected patch's values on its patch SUBJECT, matched by
            % position. Image 2's bwlabel order puts the bottom-left patch
            % first; the grid makes the top-left patch 1.
            result = testCase.write("ecoli_0001", ["metadata", "calculations"]);
            c = result.written{1}.ecoli.counts;
            testCase.verifyEqual([c.mask, c.matched_images, c.unmatched_images], [2 2 0]);
            testCase.verifyEqual(c.patch_values, 13 * 6, '13 patches x 6 values');
            testCase.verifyEqual(c.nearest_patch, 1, 'only image 2 has a closest map');

            docs = testCase.documents(result.sessions.path{1});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            idOf = containers.Map(cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false), ...
                cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            % every intensity is `fluorescence intensity`; borderAmplitude is
            % the one with method peak amplitude, its reference point the patch
            % edge a method parameter (decision #123), no condition
            ic = docs(strcmp(classes, 'intensity_calculation'));
            testCase.verifyTrue(all(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'statement', 'variable').node, 'NCIT:C184706'), ic)), ...
                'all fluorescence intensity');
            border = ic(cellfun(@(d) strcmp(methodOf(d), 'peak amplitude'), ic));
            testCase.verifyTrue(all(cellfun(@(d) strcmp(ndi.v2.blockOf(d, 'interaction', 'method').term.node, 'EMPTY:0000349'), border)));
            testCase.verifyTrue(all(cellfun(@(d) isempty(conditionsOf(d)), border)), 'no baseline condition');
            bp = entries(ndi.v2.blockOf(border{1}, 'interaction', 'method').parameters);
            testCase.verifyNumElements(bp, 1);
            testCase.verifyEqual(bp{1}.variable.node, 'NCIT:C45793', 'Reference Point');
            testCase.verifyEqual(ndi.v2.blockOf(bp{1}, 'term', 'name'), 'bacterial patch edge');
            % the per-patch values are read off the profile curve: it is an
            % input (decision #122)
            curveIds = cellfun(@(d) ndi.document.idOf(d), ic(cellfun(@(d) strcmp(methodOf(d), 'Arithmetic Mean') ...
                && strcmp(conditionTerm(d, 'Reference Point'), 'bacterial patch edge'), ic)), ...
                'UniformOutput', false);
            testCase.verifyTrue(all(cellfun(@(d) numel(edgeAll(d, 'input_id')) == 3 && ...
                any(ismember(edgeAll(d, 'input_id'), curveIds)), border)), ...
                'image, mask and the patch''s curve');
            testCase.verifyEqual(sort(cellfun(@(d) ndi.document.idOf(d), border, 'UniformOutput', false)), ...
                sort({result.written{1}.ecoli.borderValues.statementId}), ...
                'stage 12 finds the border values by statement id');
            center = ic(cellfun(@(d) strcmp(conditionTerm(d, 'Location'), 'bacterial patch center'), ic));
            % the centre's mean is the value's aggregate, not its method
            % ([Haley's summaries are aggregates], Jess Haley, 2026-12-29)
            testCase.verifyTrue(all(cellfun(@(d) strcmp(aggregateOf(d, 'intensity'), 'Arithmetic Mean') && ...
                isempty(methodOf(d)), center)));
            testCase.verifyNumElements(center, numel(border));
            slot = intensitySlot();
            amp = @(local) cellfun(@(d) ndi.v2.valueCell(d, 'intensity').(slot), border(cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), idOf(local)), border)));
            testCase.verifyEqual(amp('ecoli_plate0001_patch0001'), 102, 'row 2 is the top-left patch');
            testCase.verifyEqual(amp('ecoli_plate0001_patch0002'), 101, 'row 1 is the bottom-left patch');
            testCase.verifyEqual(amp('ecoli_plate0002_patch0001'), 500, 'the one-patch plate');

            len = docs(strcmp(classes, 'length_calculation'));
            l1 = len(cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('ecoli_plate0002_patch0001')), len));
            testCase.verifyEqual(ndi.v2.valueCell(l1{1}, 'length').meters, 0.2e-3, 'AbsTol', 1e-15);
            testCase.verifyEqual(ndi.v2.blockOf(l1{1}, 'statement', 'variable').name, 'distance');
            testCase.verifyEqual(conditionTerm(l1{1}, 'Reference Point'), 'bacterial patch edge');
            testCase.verifyEqual(conditionTerm(l1{1}, 'distance end point'), 'bacterial patch fluorescence peak');

            masks = docs(strcmp(classes, 'label_calculation'));
            testCase.verifyNumElements(masks, 2);
            plates = {idOf('ecoli_plate0001'), idOf('ecoli_plate0002')};
            testCase.verifyTrue(all(cellfun(@(d) ismember(edge(d, 'entity_id'), plates), masks)), ...
                'a mask is a calculation of its plate');
            testCase.verifyEqual(ndi.v2.blockOf(masks{1}, 'statement', 'variable').node, 'NCIT:C85402');
            testCase.verifyEqual(conditionTerm(masks{1}, 'Location'), 'bacterial patch');
            mk = axisEntries(masks{1});
            testCase.verifyEqual(cellfun(@(e) e.variable.node, mk, 'UniformOutput', false), ...
                {'NCIT:C44478', 'NCIT:C44477'}, 'keyed [Y-coordinate, X-coordinate]');

            % decision #64: the TIFFs in images/ are background-normalized
            % images, calculated from the raw image and its background image
            testCase.verifyEqual([c.normalized_image, c.profiles], [2 13]);
            byMethod = @(name) ic(cellfun(@(d) strcmp(methodOf(d), name), ic));
            norm = byMethod('normalization to background illumination');
            testCase.verifyNumElements(norm, 2);
            obs = docs(strcmp(classes, 'intensity_observation'));
            rawOf = @(n) ndi.document.idOf(obs{cellfun(@(d) any(cellfun(@(t) strcmp(t, epochRefOf(docs, classes, n)), ...
                edgeAll(d, 'time_reference_id'))), obs)});
            n2 = norm{cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('ecoli_plate0001')), norm)};
            testCase.verifyEqual(sort(edgeAll(n2, 'input_id')), sort({rawOf(2), rawOf(9)}), ...
                'from the raw image and its background image');
            m2 = masks{cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('ecoli_plate0001')), masks)};
            testCase.verifyEqual(edgeAll(m2, 'input_id'), {ndi.document.idOf(n2)}, ...
                'the mask is from the normalised image');

            % the background fit's quality is not stored; each patch has its
            % circularity
            sc = docs(strcmp(classes, 'score_calculation') | strcmp(classes, 'count_calculation'));
            names = cellfun(@(d) ndi.v2.blockOf(d, 'statement', 'variable').name, sc, 'UniformOutput', false);
            testCase.verifyFalse(any(ismember(names, {'background fit r-squared', 'background outlier pixels'})));
            circ = sc(strcmp(names, 'circularity'));
            testCase.verifyNumElements(circ, 13);
            testCase.verifyEqual(ndi.v2.blockOf(circ{1}, 'statement', 'variable').node, 'EMPTY:0000288');
            testCase.verifyTrue(all(cellfun(@(d) noScale(kindCell1(d, 'score')), circ)), ...
                'circularity has no scale ([four term fields bound])');

            % the profile curves: patch 1 (top-left) is row 2 of image 2
            curves = ic(cellfun(@(d) strcmp(methodOf(d), 'Arithmetic Mean') ...
                && strcmp(conditionTerm(d, 'Reference Point'), 'bacterial patch edge'), ic));
            testCase.verifyNumElements(curves, 13);
            p1 = curves{cellfun(@(d) strcmp(edge(d, 'entity_id'), idOf('ecoli_plate0001_patch0001')), curves)};
            k = axisEntries(p1);
            testCase.verifyEqual(k{1}.variable.name, 'distance');
            testCase.verifyEqual(k{1}.variable.node, 'PATO:0000040');
            testCase.verifyEqual(k{1}.n, 5);
            v = testCase.bodyValues(result.sessions.path{1}, docs, classes, ndi.document.idOf(p1), 'double');
            testCase.verifyEqual(v(:)', [201 202 203 204 NaN]);
            testCase.verifyEqual(edgeAll(p1, 'input_id'), {ndi.document.idOf(n2), ndi.document.idOf(m2)});
        end

        function testDensity(testCase)
            % stage 12 (decision #65): the E. coli border amplitude fits, each
            % about a group of patches, and the estimates from them about the
            % C. elegans patches: each assay-plate patch at its encounters, each
            % acclimation-plate patch at the pick
            result = testCase.write(["ecoli_0001", "concentration_0001"], ...
                ["metadata", "manipulations", "observations", "calculations", "encounters", "density"]);
            de = result.density;
            c = de.counts;
            testCase.verifyEqual([c.fits, c.groups, c.members, c.inputs, c.refit_checked], ...
                [2 2 24 22 2], ['the OD600 1 fit and the joint low-OD fit, each about the 12 ' ...
                'patches of plate 1, from the 11 included values; the 200 uL fit has no image']);
            testCase.verifyTrue(any(contains(de.skipped, '200 uL')));
            testCase.verifyEqual([c.worms, c.patches], [2 2], ...
                'patch 1 of plate 12 (worm 121) and of plate 11 (worm 111)');
            testCase.verifyEqual(c.estimates, c.patches + c.acclimation_patches);
            testCase.verifyEqual(c.encounters_checked, 6);
            testCase.verifyEmpty(de.checks.encounterDisagrees, 'encounter.mat reproduces from the fits');

            dd = de.datasetDocuments;
            dc = cellfun(@ndi.v2.leafName, dd, 'UniformOutput', false);
            fits = dd(strcmp(dc, 'model_fit_calculation'));
            groups = dd(strcmp(dc, 'subject'));
            testCase.verifyNumElements(groups, 2);
            testCase.verifyEqual(sum(strcmp(dc, 'directed_relation')), 24);
            lin = newNames(fits{cellfun(@(d) strcmp(ndi.v2.valueCell(d, 'model_fit').equation, 'f = slope*t + intercept'), fits)});
            testCase.verifyTrue(ismember(edge(lin, 'entity_id'), ...
                cellfun(@(d) ndi.document.idOf(d), groups, 'UniformOutput', false)), 'the fit is about a group');
            testCase.verifyEqual(ndi.v2.blockOf(lin, 'statement', 'variable').node, 'NCIT:C184706');
            testCase.verifyEqual(methodOf(lin), 'ordinary least squares estimation');
            testCase.verifyEqual(ndi.v2.valueCell(lin, 'model_fit').dependent_variable.unit.node, 'EMPTY:0000261');
            % each coefficient's term names its meaning, the writer's letter is
            % its symbol (did-schema [Haley border amplitude fit terms], Jess
            % Haley 2026-12-07): slope is a rate of change, intercept the
            % initial value
            co = entries(ndi.v2.valueCell(lin, 'model_fit').coefficients);
            testCase.verifyEqual(co{1}.variable.node, 'SIO:001365');
            testCase.verifyEqual(co{1}.variable.name, 'rate of change');
            testCase.verifyEqual(co{1}.symbol, 'slope');
            testCase.verifyEqual(co{1}.numeric, 1 / 3000, 'AbsTol', 1e-15);
            testCase.verifyFalse(isfield(co{1}, 'value'), 'a coefficient is written in the new numeric shape');
            testCase.verifyEqual(co{2}.variable.node, 'EMPTY:0000489');
            testCase.verifyEqual(co{2}.variable.name, 'initial value');
            testCase.verifyEqual(co{2}.symbol, 'intercept');
            testCase.verifyEqual(co{2}.numeric, 94 / 300, 'AbsTol', 1e-15);
            % the variables carry the equation's letters too ([a fit with an
            % equation names every symbol] S2)
            testCase.verifyEqual(ndi.v2.valueCell(lin, 'model_fit').dependent_variable.symbol, 'f');
            xl = entries(ndi.v2.valueCell(lin, 'model_fit').independent_variables);
            testCase.verifyEqual(xl{1}.symbol, 't');
            testCase.verifyEqual(conditionTerms(lin), {'nematode growth medium'});
            % the growth group is the PLANNED one, exact, and is not a bin: no
            % bin width (decision #125)
            gc = conditionsOf(lin);
            gc = gc(cellfun(@(e) strcmp(e.variable.node, 'EMPTY:0000351'), gc));
            testCase.verifyNumElements(gc, 1, 'target bacteria growth duration after seeding');
            testCase.verifyEqual(gc{1}.numeric, 0);
            testCase.verifyFalse(isfield(gc{1}, 'approximate') && ~isempty(gc{1}.approximate) ...
                && logical(gc{1}.approximate), 'exact');
            testCase.verifyFalse(isfield(ndi.v2.blockOf(lin, 'interaction', 'method'), 'parameters') ...
                && ~isempty(ndi.v2.blockOf(lin, 'interaction', 'method').parameters), 'no bin width');
            % the OD600 the patches were seeded at is the PLANNED one, said by its
            % term (decision #110, tenet T19): target seeding OD600, not OD600
            cv = cellfun(@(e) e.variable.node, conditionsOf(lin), 'UniformOutput', false);
            testCase.verifyTrue(ismember('EMPTY:0000105', cv), 'the one-OD600 fit''s target OD600');
            testCase.verifyFalse(ismember('MCO:0000059', cv), 'no measured OD600 is claimed');
            jt = fits(cellfun(@(d) strcmp(ndi.v2.valueCell(d, 'model_fit').equation, 'f = a*OD600 + b*t'), fits));
            testCase.verifyNumElements(jt, 1, 'the joint low-OD fit');
            if ~isempty(jt)
                jv = ndi.v2.valueCell(newNames(jt{1}), 'model_fit');
                xv = entries(jv.independent_variables);
                testCase.verifyEqual(xv{1}.variable.node, 'EMPTY:0000105');
                testCase.verifyEqual(xv{1}.variable.name, 'target seeding OD600');
                testCase.verifyEqual(cellfun(@(e) e.symbol, xv, 'UniformOutput', false), {'OD600', 't'});
                testCase.verifyEqual(jv.dependent_variable.symbol, 'f');
                % a is the initial value per unit target seeding OD600; b, like
                % the single fit's slope, a rate of change ([Haley border
                % amplitude fit terms] Q1, Q3)
                jc = entries(jv.coefficients);
                testCase.verifyNumElements(jc, 2);
                testCase.verifyEqual(jc{1}.variable.node, 'EMPTY:0000490');
                testCase.verifyEqual(jc{1}.variable.name, 'initial value per unit target seeding OD600');
                testCase.verifyEqual(jc{1}.symbol, 'a');
                testCase.verifyEqual(jc{2}.variable.node, 'SIO:001365');
                testCase.verifyEqual(jc{2}.variable.name, 'rate of change');
                testCase.verifyEqual(jc{2}.symbol, 'b');
            end
            testCase.verifyNumElements(edgeAll(lin, 'input_id'), 11, 'row 12 is excluded');

            % the estimates, about the patches of the C. elegans session
            k = find(strcmp(result.sessions.local_identifier, 'concentration_0001'));
            docs = testCase.documents(result.sessions.path{k});
            classes = cellfun(@(d) d.document_class.class_name, docs, 'UniformOutput', false);
            subj = docs(strcmp(classes, 'subject') & ~rigDevices(docs, classes));
            locals = cellfun(@(d) d.subject.local_identifier, subj, 'UniformOutput', false);
            idOf = containers.Map(locals, cellfun(@(d) ndi.document.idOf(d), subj, 'UniformOutput', false));
            about = @(id) docs(strcmp(classes, 'intensity_calculation') & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), id) && ndi.v2.hasBlock(d, 'statement') ...
                && strcmp(ndi.v2.blockOf(d, 'statement', 'variable').name, 'Fluorescence Intensity'), docs));
            e12 = about(idOf('concentration_assayPlate0012_patch0001'));
            testCase.verifyNumElements(e12, 1);
            slot = intensitySlot();
            testCase.verifyEqual(numbers(ndi.v2.valueCell(e12{1}, 'intensity'), slot), ...
                94 / 300 + [74 80] / 3000, 'AbsTol', 1e-12);
            testCase.verifyEqual(methodOf(e12{1}), 'prediction from a fitted model');
            % [encounter axis] (Decided by Jess Haley, 2026-10-22): one
            % `encounter` dimension (NCIT:C62143), `onset time` (EMPTY:0000368)
            % a covariate along it
            ek = axisEntries(e12{1});
            testCase.verifyNumElements(ek, 1);
            testCase.verifyEqual(ek{1}.variable.node, 'NCIT:C62143');
            testCase.verifyEqual(double(ek{1}.n), 2);
            on12 = covariateNamed(e12{1}, 'onset time');
            testCase.verifyNumElements(on12, 1);
            testCase.verifyEqual(on12{1}.variable.node, 'EMPTY:0000368');
            testCase.verifyEqual(double(on12{1}.along), 0, 'along the encounter');
            testCase.verifyEqual(on12{1}.numeric(:)', [1 3] / 2.9991, 'AbsTol', 1e-9, ...
                'at worm 121''s two encounter onsets');
            testCase.verifyTrue(ismember(ndi.document.idOf(lin), edgeAll(e12{1}, 'input_id')), ...
                'from the OD600 1 fit');
            testCase.verifyEqual(conditionValues(e12{1}), 0, 'the 0 h growth group');
            testCase.verifyEqual(cellfun(@(e) e.variable.node, conditionsOf(e12{1}), 'UniformOutput', false), ...
                {'EMPTY:0000351'});
            % the patch's seeding is an input of its estimate (#122)
            sIds = result.written{k}.manipulations.seedIds;
            testCase.verifyTrue(ismember(sIds(idOf('concentration_assayPlate0012_patch0001')), ...
                edgeAll(e12{1}, 'input_id')), 'the patch''s seeding dose');
            testCase.verifyNumElements(about(idOf('concentration_assayPlate0011_patch0001')), 1);
            testCase.verifyEmpty(about(idOf('concentration_worm0121')), 'no estimate is about a worm');

            % an acclimation plate's patch, at the pick, when stage 4 made one
            acc = locals(~cellfun(@isempty, regexp(locals, '_acclimationPlate\d{4}_patch0001$', 'once')));
            if isempty(acc)
                testCase.verifyEqual(c.acclimation_patches, 0);
                testCase.verifyTrue(any(contains(de.skipped, 'no estimate at the pick')));
            else
                est = cellfun(@(a) about(idOf(a)), acc, 'UniformOutput', false);
                est = [est{:}];
                testCase.verifyNumElements(est, c.acclimation_patches);
                testCase.verifyGreaterThan(numel(est), 0);
                for j = 1:numel(est)
                    testCase.verifyEqual(ndi.v2.valueCell(est{j}, 'intensity').(slot), ...
                        55.7 - 0.0068 * 3060, 'AbsTol', 1e-9);
                end
            end

            % the relative density beside each estimate (decision #99): 10 x the
            % estimate / the reference, 2.5 (the fixture's one OD600 10 encounter)
            testCase.verifyEqual(c.relative_density, c.estimates, 'one per estimate');
            rdOf = @(id) docs(strcmp(classes, 'concentration_calculation') & cellfun(@(d) ...
                strcmp(edge(d, 'entity_id'), id), docs));
            r12 = rdOf(idOf('concentration_assayPlate0012_patch0001'));
            testCase.verifyNumElements(r12, 1);
            testCase.verifyEqual(ndi.v2.blockOf(r12{1}, 'statement', 'variable').node, 'EMPTY:0000322');
            testCase.verifyEqual(numbers(ndi.v2.valueCell(r12{1}, 'concentration'), 'source_numeric'), ...
                10 * (94 / 300 + [74 80] / 3000) / 2.5, 'AbsTol', 1e-12);
            testCase.verifyEqual(unique(cellfun(@(e) ndi.v2.termName(e.source_unit), ...
                entries(ndi.v2.valueCell(r12{1}, 'concentration')), 'UniformOutput', false)), ...
                {ndi.v2.termName(ndi.setup.V2.sourceUnit('OD600'))});
            testCase.verifyEqual(numbers(ndi.v2.valueCell(r12{1}, 'concentration'), 'optical_density'), ...
                10 * (94 / 300 + [74 80] / 3000) / 2.5, 'AbsTol', 1e-12, 'in the od600 canonical');
            v = ndi.value('concentration', ndi.v2.valueCell(r12{1}, 'concentration'));
            testCase.verifyEqual(v.unit(), 'optical_density', 'ndi.value reads the slot the cells fill');
            testCase.verifyEqual(edgeAll(r12{1}, 'input_id'), {ndi.document.idOf(e12{1})}, 'from its estimate');
            testCase.verifyEqual(ndi.v2.blockOf(r12{1}, 'interaction', 'method').term.node, 'OBI:0200169');
            pm = entries(ndi.v2.blockOf(r12{1}, 'interaction', 'method').parameters);
            pv = cellfun(@(e) e.variable.node, pm, 'UniformOutput', false);
            testCase.verifyEqual(sort(pv), sort({'EMPTY:0000323', 'EMPTY:0000105', 'EMPTY:0000324'}), ...
                'the reference, its target seeding OD600 (#110) and the floor');
            ek12 = axisEntries(r12{1});
            testCase.verifyEqual(ek12{1}.variable.node, 'NCIT:C62143', 'along the encounter, as its estimate');
            testCase.verifyNumElements(covariateNamed(r12{1}, 'onset time'), 1, ...
                'with the onset time covariate, as its estimate');
            if ~isempty(acc)
                ra = rdOf(idOf(acc{1}));
                testCase.verifyNumElements(ra, 1);
                testCase.verifyEqual(numbers(ndi.v2.valueCell(ra{1}, 'concentration'), 'source_numeric'), ...
                    10 * (55.7 - 0.0068 * 3060) / 2.5, 'AbsTol', 1e-9, 'at the pick, not floored');
            end
        end

        function testDataset(testCase)
            % stage 13 (decision #66): one v2 database holding the dataset-level
            % documents and both sessions, ingested; checked, and opened as NDI does
            result = testCase.write(["ecoli_0001", "concentration_0001"], ...
                ["metadata", "observations", "calculations", "encounters", "density", "dataset"]);
            r = result.dataset.report;
            testCase.verifyEqual(r.sessions.found, 2);
            testCase.verifyEmpty(r.sessions.notInDataset, 'each session is part_of a study of the dataset');
            testCase.verifyEmpty(r.duplicateIds);
            testCase.verifyGreaterThan(r.edges.checked, 0);
            testCase.verifyEqual(height(r.edges.dangling), 0, evalc('disp(r.edges.dangling)'));

            ds = ndi.dataset.dir(result.dataset.path);
            testCase.verifyEqual(ds.id(), result.datasetSessionId);
            % the folder's reference is .ndi/reference.txt; where the dataset
            % entity is the folder's record it does not take it as its
            % local_identifier (decision #115), and the folder still opens
            testCase.verifyEqual(ds.reference(), 'haley');
            testCase.verifyEqual(strtrim(fileread(fullfile(result.dataset.path, '.ndi', 'reference.txt'))), 'haley');
            rec = ds.database_search(ndi.v2.idQuery('exact_string', result.datasetSessionId, ''));
            testCase.assertNumElements(rec, 1);
            rp = rec{1}.document_properties;
            testCase.verifyEqual(ndi.v2.kindOf(rp), 'dataset', 'the dataset entity is the record');
            testCase.verifyNotEqual(char(ndi.v2.blockOf(rp, 'dataset', 'local_identifier', '')), 'haley', ...
                'the folder reference is not written into the dataset entity');
            [refs, ids] = ds.session_list();
            testCase.verifyEqual(sort(refs), {'concentration_0001', 'ecoli_0001'});
            s = ds.open_session(ids{strcmp(refs, 'ecoli_0001')});
            testCase.verifyNotEmpty(s.database_search(ndi.v2.isaQuery('subject')), ...
                'an ingested session reads its own documents from the dataset''s database');
            again = ndi.dataset.dir(result.dataset.path);
            testCase.verifyEqual(again.id(), result.datasetSessionId, ...
                'still the dataset after a session was opened in its folder');
            testCase.verifyNumElements(again.database_search(ndi.v2.isaQuery('model_fit_calculation')), 2, ...
                'stage 12''s fits are in the dataset');

            % the run's own record, beside the dataset
            testCase.verifyTrue(isfolder(result.runFolder), 'a run folder is made with ''Write''');
            for f = {'import_log.txt', 'import_report.mat', 'skipped.txt'}
                testCase.verifyTrue(isfile(fullfile(result.runFolder, f{1})), f{1});
            end
            rep = load(fullfile(result.runFolder, 'import_report.mat'));
            testCase.verifyFalse(rep.report.failed);
            testCase.verifyEqual(rep.report.dataset.id, result.dataset.id);
            testCase.verifySubstring(fileread(fullfile(result.runFolder, 'import_log.txt')), ...
                '== stage 13: check & write the dataset ==');

            % the verification the import's user runs afterwards: every check passes,
            % and its census is the import's own count
            v = ndi.setup.conv.haley.verifyDataset(result.dataset.path, 'Expected', result);
            testCase.verifyEmpty(v.failed, evalc('disp(v.census.differences)'));
            testCase.verifyEqual(v.census.total, sum(r.documents.byClass.GroupCount));
            testCase.verifyEqual(v.edges.dangling, 0);
            testCase.verifyGreaterThan(v.files.ingested, 0);
            testCase.verifyGreaterThan(v.hashes.checked, 0, 'ingested bodies record an MD5');

            % the term inventory: plain-text and ontology terms, with where they sit
            csv = [tempname '.csv'];
            T = ndi.setup.conv.haley.termInventory(result.dataset.path, 'OutFile', csv);
            testCase.addTeardown(@() delete(csv));
            fprintf('TERM INVENTORY (test dataset):\n%s\nEND TERM INVENTORY\n', fileread(csv));
            testCase.verifyTrue(isfile(csv));
            testCase.verifyTrue(any(T.kind == "ontology" & T.name == "Imaging Signal Intensity" ...
                & T.node == "NCIT:C221750"), 'the recordings'' variable carries its node');
            testCase.verifyTrue(any(T.kind == "ontology"), 'species carry ontology nodes');
            testCase.verifyEqual(sum(T.kind == "ontology" & T.node == ""), 0);
        end

        function testEveryHeldEpochReadsItsProbeMap(testCase)
            % VH-Lab/NDI-matlab#1521: with the instruments written (stage 2,
            % `metadata`) each recording's instrument and rig device is the
            % dataset-level camera or microscope, an entity of type device
            % that stated no element type and no device kind. The import
            % writes no ingestion manifest, so every epoch is database-held
            % (#1511), and reading its probe map (ndi.vintage.heldEpochs ->
            % ingestedEpochs) built a row with an empty type, which
            % ndi.epoch.epochprobemap_daqsystem rejects ("Error in type
            % field"). Each instrument now states its device kind (decision
            % #161: the cameras digital cameras, the Axio Zoom a microscope),
            % and NDI rebuilds the type from the kind and the recording's
            % method; where the element's recordings leave it ambiguous (the
            % microscope's two methods) the row takes the type its own
            % statement's method names (decision #51). Every held epoch of
            % every rig reads one row, typed, and none is left out.
            out = fullfile(testCase.Root, ['haley_V2_held_' char(ndi.ido.unique_id())]);
            result = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", "metadata", ...
                "assertions", "dataset"], ...
                'Sessions', ["concentration_0001", "ecoli_0001"], ...
                'OutputRoot', out, 'Write', true, 'Overwrite', true, ...
                'ReadVideos', false, 'SessionFolders', false);
            ds = ndi.dataset.dir(result.dataset.path);
            [refs, ids] = ds.session_list();
            testCase.assertEqual(sort(refs), {'concentration_0001', 'ecoli_0001'});
            % each imaging instrument's device kind (decision #161): an
            % "Equipment Type" assertion, two digital cameras and a microscope
            kinds = ds.database_search(ndi.v2.statementQuery('assertion', 'term') & ...
                ndi.v2.fieldQuery({'statement', 'variable.node'}, 'exact_string', 'NCIT:C178920'));
            kindNodes = sort(cellfun(@(d) char(ndi.v2.valueCell(d.document_properties, 'term').node), kinds, ...
                'UniformOutput', false));
            testCase.verifyEqual(reshape(kindNodes, 1, []), {'OBI:0001048', 'OBI:0001048', 'OBI:0400169'});
            % the probe types, written out from the import's decisions: the
            % cameras' videos are brightfield imaging or oblique
            % illumination imaging (#108), both NDI's brightfield-imaging;
            % the microscope's fluorescence images are one-photon-imaging
            % (#161) and its one brightfield microscopy image (#97, #103)
            % brightfield-imaging
            expected = struct( ...
                'concentration_0001', struct('epochs', 6, 'types', {{'brightfield-imaging'}}), ...
                'ecoli_0001', struct('epochs', 4, 'types', {{'brightfield-imaging', 'one-photon-imaging'}}));
            stage = fullfile(testCase.Root, ['held_stage_' char(ndi.ido.unique_id())]);
            for s = 1:numel(refs)
                S = ds.open_session(ids{s});
                % the rig devices, as the recordings name them
                obs = S.database_search(ndi.v2.isaQuery('observation'));
                devices = {};
                for k = 1:numel(obs)
                    devices = [devices, ndi.v2.edgeIds(obs{k}.document_properties, ...
                        'acquisition_system_id')]; %#ok<AGROW>
                end
                devices = unique(devices);
                testCase.assertNotEmpty(devices, [refs{s} ': the recordings name their rig devices']);
                epochIds = {};
                types = {};
                for d = 1:numel(devices)
                    H = ndi.vintage.heldEpochs(S, devices{d}, 'ndi.epoch.epochprobemap_daqsystem', ...
                        'StageRoot', stage);
                    testCase.verifyNotEmpty(H, sprintf('%s: rig %s holds its epochs', refs{s}, devices{d}));
                    for k = 1:numel(H)
                        testCase.verifyNumElements(H(k).probemap, 1, ...
                            sprintf('%s %s: one probe-map row (its recording)', refs{s}, H(k).epoch_id));
                        if ~isempty(H(k).probemap)
                            testCase.verifyNotEmpty(H(k).probemap(1).type, H(k).epoch_id);
                            % the rig is named by its instrument's local
                            % identifier, an NDI name: its `name` ('Camera 1')
                            % has whitespace, which no devicestring may hold
                            % (ndi.vintage.deviceName)
                            testCase.verifyTrue(any(strcmp(H(k).probemap(1).devicestring, ...
                                {'camera1', 'camera2', 'axiozoom1'})), ...
                                sprintf('%s: devicestring %s', H(k).epoch_id, H(k).probemap(1).devicestring));
                            types{end+1} = H(k).probemap(1).type; %#ok<AGROW>
                        end
                    end
                    epochIds = [epochIds, {H.epoch_id}]; %#ok<AGROW>
                    % the denominator and the rows left out, from the same read
                    epochDocs = cellfun(@(x) oneDoc(S, x), {H.epoch_doc_id}, 'UniformOutput', false);
                    [E, rep] = ndi.vintage.ingestedEpochs(S, epochDocs, 'ndi.epoch.epochprobemap_daqsystem', ...
                        'PatternId', devices{d}, 'UseIndex', false);
                    testCase.verifyNumElements(E, numel(H));
                    testCase.verifyEqual(rep.rows_inspected, numel(H), ...
                        sprintf('%s: one row inspected per held epoch of rig %s', refs{s}, devices{d}));
                    testCase.verifyEqual(rep.rows_unplaced, 0, ...
                        sprintf('%s: no row of rig %s left out', refs{s}, devices{d}));
                end
                want = expected.(refs{s});
                testCase.verifyNumElements(unique(epochIds), want.epochs, ...
                    [refs{s} ': every recording''s epoch is held']);
                testCase.verifyEqual(unique(types), want.types, refs{s});
            end
        end

        function testOccupiedFolderStopsTheRunFirst(testCase)
            % a session folder that already holds a database is found
            % before anything is built, not after the dataset is written
            testCase.write("concentration_0001");
            testCase.verifyError(@() ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition"], ...
                'Sessions', "concentration_0001", 'OutputRoot', testCase.Out, ...
                'Write', true, 'ReadVideos', false), 'ndi:setup:conv:haley:foldersTaken');
        end

        function testUnknownSessionIsAnError(testCase)
            testCase.verifyError(@() ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', "sessions", 'Sessions', "concentration_0099", ...
                'OutputRoot', testCase.Out), 'ndi:setup:conv:haley:unknownSession');
        end
    end

    methods
        function result = write(testCase, which, more)
            arguments
                testCase (1,1) ndi.unittest.setup.V2.TestHaleyWrite
                which
                more = string.empty
            end
            result = ndi.setup.conv.haley.import_V2(testCase.Root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", more], 'Sessions', which, ...
                'OutputRoot', testCase.Out, 'Write', true, 'Overwrite', true, ...
                'ReadVideos', false);
        end

        function v = bodyValues(testCase, sessionPath, docs, classes, ownerId, precision)
            % the values of the ingested body owned by OWNERID, read back
            arguments
                testCase (1,1) ndi.unittest.setup.V2.TestHaleyWrite %#ok<INUSA> a method for call syntax; needs no state
                sessionPath {mustBeText}
                docs cell
                classes cell
                ownerId {mustBeText}
                precision {mustBeText}
            end
            b = docs(strcmp(classes, 'sampled_body'));
            b = b{cellfun(@(d) strcmp(edge(d, 'owner_id'), ownerId), b)};
            db = did2.database.sqlitedb(fullfile(sessionPath, '.ndi', ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()));
            held = db.filePath(ndi.document.idOf(b), 'body_data_0');
            db.close();
            tmp = [tempname '.bin.gz'];
            copyfile(held, tmp);
            raw = gunzip(tmp);
            fid = fopen(raw{1}, 'r', 'ieee-le');
            v = fread(fid, Inf, [precision '=>' precision]);
            fclose(fid);
            delete(tmp); delete(raw{1});
        end

        function root = freshFixture(testCase)
            % a fixture of this test's own, removed after it
            root = tempname;
            mkdir(root);
            testCase.addTeardown(@() rmdir(root, 's'));
            ndi.unittest.setup.V2.TestHaleyRecordings.writeFixture(root);
        end

        function [lawn, docs, result] = lawnMasksWith(testCase, methods)
            % the lawn masks written from a fresh fixture whose every video's
            % patches carry METHODS (`lawnMethod`); DOCS the session's
            % documents, RESULT the import's
            root = testCase.freshFixture();
            files = dir(fullfile(root, '**', 'experimentInfo.mat'));
            testCase.assertNotEmpty(files, 'the fixture has an experiment table');
            for k = 1:numel(files)
                f = fullfile(files(k).folder, files(k).name);
                x = load(f, 'info');
                info = x.info;
                info.lawnMethod = repmat({methods}, height(info), 1); %#ok<NASGU> (saved)
                save(f, 'info');
            end
            result = testCase.dryRun(root, ["metadata", "calculations"]);
            docs = testCase.documents(result.sessions.path{1});
            subj = docs(cellfun(@(d) strcmp(d.document_class.class_name, 'subject'), docs));
            plates = cellfun(@(d) ndi.document.idOf(d), subj(cellfun(@(d) contains(d.subject.local_identifier, ...
                'assayPlate') && ~contains(d.subject.local_identifier, 'patch'), subj)), 'UniformOutput', false);
            lawn = docs(cellfun(@(d) strcmp(d.document_class.class_name, 'label_calculation') ...
                && strcmp(conditionTerm(d, 'Location'), 'bacterial patch') ...
                && ismember(edge(d, 'entity_id'), plates), docs));
        end

        function d = scratchDir(testCase)
            % an empty folder of this test's own, removed after it
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
        end

        function result = dryRun(testCase, root, more)
            % the import over ROOT up to MORE, written with no run record, so an
            % error reaches the caller
            arguments
                testCase (1,1) ndi.unittest.setup.V2.TestHaleyWrite
                root {mustBeText}
                more = string.empty
            end
            result = ndi.setup.conv.haley.import_V2(root, ...
                'Stages', ["sessions", "subjects", "acquisition", "relations", more], ...
                'Sessions', "concentration_0001", 'OutputRoot', fullfile(root, 'haley_V2'), ...
                'Write', true, 'Overwrite', true, 'RunFolder', 'none', 'ReadVideos', false);
        end

        function verifyStatedCameras(testCase, docs, classes, io)
            % the concentration session's two cameras once rigs are stated
            % ([DAQ setup is statements about the rig], [rig output file
            % format assertions], [MPEG-4 and TIFF are epoch file formats],
            % Jess Haley, 2026-12-10/11): no acquisition configuration and no
            % reader document; each camera is its rig device (stage 2 made no
            % instrument here: an entity of type device named with the
            % system's name only) and one "epoch file format" assertion about
            % it, MPEG-4 (EDAM:format_3997) with the file pattern as its one
            % condition; the recordings name the device by
            % acquisition_system_id ([clock alignment edge names] (3))
            arguments
                testCase (1,1) ndi.unittest.setup.V2.TestHaleyWrite
                docs cell
                classes cell
                io cell
            end
            testCase.verifyEqual(sum(ismember(classes, ...
                {'acquisition_configuration', 'acquisition_system'})), 0, 'no acquisition configuration');
            testCase.verifyEqual(sum(strcmp(classes, 'acquisition_reader')), 0, 'no reader document');
            fa = docs(cellfun(@isRigFormat, docs));
            testCase.verifyNumElements(fa, 2, 'camera1 and camera2: one epoch file format each');
            rigIds = cellfun(@(d) edge(d, 'entity_id'), fa, 'UniformOutput', false);
            testCase.verifyNumElements(unique(rigIds), 2, 'one device per camera');
            for k = 1:numel(fa)
                testCase.verifyEqual(ndi.v2.valueCell(fa{k}, 'term').node, 'EDAM:format_3997', 'MPEG-4');
                testCase.verifyTrue(contains(jsonencode(fa{k}), 'EDAM:data_1352'), ...
                    'the file pattern is its condition (variable "Regular expression")');
            end
            ids = cellfun(@(d) ndi.document.idOf(d), docs, 'UniformOutput', false);
            names = {};
            for k = 1:numel(rigIds)
                hit = docs(strcmp(ids, rigIds{k}));
                testCase.assertNumElements(hit, 1, 'the assertion names a document of the session');
                rig = hit{1};
                testCase.verifyEqual(rig.document_class.class_name, 'subject', 'a physical entity');
                testCase.verifyEqual(ndi.v2.vocabHandle('entity_type', rig.subject.type), 'device');
                testCase.verifyFalse(isfield(rig.subject, 'local_identifier'), 'the rig device writes name only');
                names{end+1} = char(rig.subject.name); %#ok<AGROW>
                if ndi.v2.sessionIsStated()
                    testCase.verifyEmpty(edge(rig, 'session_id'), 'no v2 document stores its session');
                end
                if did2.convert.writesParticipation()
                    testCase.verifyTrue(participatesIn(docs, rigIds{k}), ...
                        'the rig states its session ([every rig states its session])');
                end
            end
            testCase.verifyEqual(sort(names), {'camera1', 'camera2'});
            systems = unique(cellfun(@(d) edge(d, 'acquisition_system_id'), io, 'UniformOutput', false));
            testCase.verifyEqual(sort(systems), sort(rigIds), ...
                'every recording names its camera''s rig device as its acquisition system');
        end

        function docs = documents(testCase, sessionPath)
            arguments
                testCase (1,1) ndi.unittest.setup.V2.TestHaleyWrite %#ok<INUSA> a method for call syntax; needs no state
                sessionPath {mustBeText}
            end
            db = did2.database.sqlitedb(fullfile(sessionPath, '.ndi', ...
                ndi.database.implementations.database.did2sqlite.DEFAULTFILENAME()));
            ids = db.allIds();
            docs = cellfun(@(i) newNames(db.get(i).documentProperties), ids, 'UniformOutput', false);
            db.close();
        end
    end
end

function d = newNames(d)
% a document as the per-leaf classes name it (did-schema
% V_eta_entity_composition_plan.md, 2026-10-08): an `observation` listing
% `temperature` is a temperature_observation, and an `entity` of type organism a
% `subject` (its fields under `subject`)
arguments
    d (1,1) struct
end
[name, block] = ndi.v2.leafName(d);
if strcmp(block, 'entity') && ~strcmp(name, 'entity')
    if ndi.v2.isFlatDocument(d)
        % a flat document has no entity block (did-schema #414): its entity
        % fields are gathered under the leaf name, as the nested block was
        own = struct();
        % the type under its flat name, `entity_type` ([timestamps,
        % entity_type and text_kind]), read by ndi.v2.blockOf
        t = ndi.v2.blockOf(d, 'entity', 'type', []);
        if ~isempty(t), own.type = t; end
        for f = {'name', 'local_identifier', 'notes', ndi.v2.fieldName('global_identifier')}
            if isfield(d, f{1}), own.(f{1}) = d.(f{1}); end
        end
        d.(name) = own;
    else
        d.(name) = ndi.v2.blockStruct(d, 'entity');
        d = rmfield(d, 'entity');
    end
end
d.document_class.class_name = name;
end

function tf = rigDevices(docs, classes)
% the rig devices among DOCS (CLASSES their newNames class names): the
% entities a rig's "epoch file format" assertions are about that write no
% local_identifier (did-schema [device id required and named by the rig]:
% minted per system when its instrument is not known, `name` only)
arguments
    docs cell
    classes cell
end
% no configuration names the rig device: it is the
% entity its "epoch file format" assertions are about ([DAQ setup is
% statements about the rig], Jess Haley, 2026-12-10)
named = cellfun(@(d) edge(d, 'entity_id'), docs(cellfun(@isRigFormat, docs)), ...
    'UniformOutput', false);
tf = cellfun(@(d, c) strcmp(c, 'subject') && ismember(ndi.document.idOf(d), named) ...
    && ~isfield(d.subject, 'local_identifier'), docs, classes);
end

function tf = isRigFormat(d)
% is D a rig's "epoch file format" (EMPTY:0000548) assertion ([rig output file
% format assertions], [epoch file format variable], Jess Haley, 2026-12-11)?
tf = false;
if ~ndi.v2.hasBlock(d, 'statement')
    return;
end
v = ndi.v2.blockOf(d, 'statement', 'variable');
tf = isstruct(v) && isfield(v, 'node') && strcmp(char(v.node), 'EMPTY:0000548');
end

function tf = participatesIn(docs, entityId)
% does a "participates in" relation among DOCS have ENTITYID as its child?
tf = false;
for k = 1:numel(docs)
    d = docs{k};
    if ~strcmp(d.document_class.class_name, 'directed_relation') || ...
            ~strcmp(edge(d, 'child_id'), entityId)
        continue;
    end
    if ndi.v2.vocabIs('relation', ndi.v2.blockOf(d, 'directed_relation', 'relation'), 'participates_in')
        tf = true;
        return;
    end
end
end

function v = edge(doc, name)
arguments
    doc (1,1) struct
    name {mustBeText}
end
v = edgeAll(doc, name);
if isempty(v)
    v = '';
else
    v = v{1};
end
end

function id = epochRefOf(docs, classes, n)
% the id of the relative time reference onto the epoch of E. coli image N
arguments
    docs cell
    classes cell
    n (1,1) {mustBeNumeric}
end
ep = docs(strcmp(classes, 'epoch'));
e = ep{cellfun(@(d) strcmp(d.epoch.local_identifier, sprintf('ecoli_image%04d', n)), ep)};
if did2.convert.timeModel()
    % the time model: the epoch's own time is framed by it and holds no
    % date-time reading (an image's "during the epoch"); its UTC time, also
    % framed by it, does
    rr = docs(strcmp(classes, 'time_reference'));
    r = rr(cellfun(@(d) strcmp(edge(d, 'frame_id'), ndi.document.idOf(e)) && ...
        ~hasDatetime(d), rr));
else
    rr = docs(strcmp(classes, 'relative_time_reference'));
    r = rr(cellfun(@(d) strcmp(edge(d, 'referent_id'), ndi.document.idOf(e)), rr));
end
id = ndi.document.idOf(r{1});
end

function name = methodOf(doc)
% a statement's method name, '' when it has none
arguments
    doc struct
end
name = '';
if ndi.v2.hasBlock(doc, 'interaction') && isfield(ndi.v2.blockStruct(doc, 'interaction'), 'method') && isstruct(ndi.v2.blockOf(doc, 'interaction', 'method')) ...
        && isfield(ndi.v2.blockOf(doc, 'interaction', 'method'), 'term')   % did-schema #88: method {term, parameters}
    name = ndi.v2.blockOf(doc, 'interaction', 'method').term.name;
end
end

function name = aggregateOf(doc, kind)
% the name of the `aggregate` of a statement's value cell of value kind
% KIND ([a value carries its statistics]), '' when it has none
arguments
    doc struct
    kind {mustBeText}
end
name = '';
v = ndi.v2.valueCell(doc, kind);
if isstruct(v) && isscalar(v) && isfield(v, 'aggregate') && isstruct(v.aggregate) ...
        && isfield(v.aggregate, 'name')
    name = char(v.aggregate.name);
end
end

function name = conditionTerm(doc, variable)
% the term name of a statement's condition VARIABLE, '' when it has none
arguments
    doc struct
    variable (1,:) char
end
name = '';
if ~ndi.v2.hasBlock(doc, 'statement') || ~isfield(ndi.v2.blockStruct(doc, 'statement'), 'conditions'), return; end
c = entries(ndi.v2.blockOf(doc, 'statement', 'conditions'));
for i = 1:numel(c)
    if strcmp(c{i}.variable.name, variable) && isfield(c{i}, 'term')
        name = ndi.v2.blockOf(c{i}, 'term', 'name');
        return;
    end
end
end

function c = covariateNamed(doc, name)
% the value's covariates whose variable is NAME
c = {};
if isfield(ndi.v2.blockStruct(doc, 'data'), 'covariates') && ~isempty(ndi.v2.blockOf(doc, 'data', 'covariates'))
    covs = entries(ndi.v2.blockOf(doc, 'data', 'covariates'));
    c = covs(cellfun(@(x) strcmp(x.variable.name, name), covs));
end
end

function c = axisEntries(doc)
% a value's axes, one entry per dimension in array order (data_body plan
% AMENDMENT 6): the covariate along that dimension alone whose variable is
% the dimension's term (the Haley import's port of a former key), with
% `variable` the dimension's term and `n` its length; a bare dimension gives
% {variable, n}
arguments
    doc
end
dims = entries(ndi.v2.blockOf(doc, 'data', 'dimensions'));
covs = {};
if isfield(ndi.v2.blockStruct(doc, 'data'), 'covariates') && ~isempty(ndi.v2.blockOf(doc, 'data', 'covariates'))
    covs = entries(ndi.v2.blockOf(doc, 'data', 'covariates'));
end
c = cell(1, numel(dims));
for k = 1:numel(dims)
    e = struct();
    for j = 1:numel(covs)
        a = double(covs{j}.along);
        if isscalar(a) && a == k - 1 && strcmp(covs{j}.variable.name, ndi.v2.blockOf(dims{k}, 'term', 'name'))
            e = covs{j};
            break;
        end
    end
    e.variable = dims{k}.term;
    e.n = dims{k}.n;
    c{k} = e;
end
end

function c = entries(x)
% a decoded list as a cell array (jsondecode gives a struct array when its
% entries share fields, a cell array when they do not)
arguments
    x
end
if iscell(x), c = reshape(x, 1, []); else, c = num2cell(reshape(x, 1, [])); end
c = cellfun(@asEntry, c, 'UniformOutput', false);
end

function e = asEntry(e)
% a key, condition or method parameter in the one-entry shape (data_body
% AMENDMENT 3), whichever shape the schema in use stores: before it, a
% condition held term.value / count.value and a key labels / values
arguments
    e
end
if ~isstruct(e) || ~isscalar(e) || ~isfield(e, 'variable'), return; end
if isfield(e, 'term') && isstruct(e.term) && isfield(e.term, 'value') && ~isfield(e.term, 'node')
    e.term = ndi.v2.valueCell(e, 'term');
end
if isfield(e, 'labels') && ~isempty(e.labels) && (~isfield(e, 'term') || isempty(e.term))
    e.term = e.labels;
end
if isfield(e, 'values') && isstruct(e.values) && ~isempty(e.values) ...
        && (~isfield(e, 'quantity') || isempty(e.quantity))
    q = struct('value', e.values.values, 'source_value', []);
    if isfield(e.values, 'source_values'), q.source_value = e.values.source_values; end
    e.quantity = q;
end
if isfield(e, 'quantity') && isstruct(e.quantity) && isscalar(e.quantity) ...
        && isfield(e.quantity, 'value') && isstruct(e.quantity.value) && isfield(e.quantity.value, 'value')
    e.quantity = e.quantity.value;     % a condition's {value: {value, source_value}}
end
if isfield(e, 'count') && isstruct(e.count) && isfield(e.count, 'value')
    e.count = ndi.v2.valueCell(e, 'count');
end
end

function tf = hasDatetime(d)
% a time_reference whose start is a date-time reading
v = ndi.v2.blockOf(d, 'time_reference', 'value', struct());   % either layout
tf = isstruct(v) && isfield(v, 'start') && isfield(v.start, 'datetime') ...
    && ~isempty(v.start.datetime);
end

function f = framesOf(docs, ids)
% the frame_id edges of the time documents IDS
f = {};
for k = 1:numel(docs)
    if ismember(ndi.document.idOf(docs{k}), ids)
        f = [f, edgeAll(docs{k}, 'frame_id')]; %#ok<AGROW>
    end
end
f = unique(f);
end

function txt = endText(d)
% a time's end as comparable text: today's `utc`, or the time model's
% datetime cell read in its zone, in UTC
if strcmp(d.document_class.class_name, 'time_reference')
    txt = cellUtc(ndi.v2.blockOf(d, 'time_reference', 'value').('end'));
else
    txt = d.absolute_time_reference.value.end.utc;
end
end

function t = cellTime(c)
% a datetime cell's instant: its wall clock read in its zone, at the
% precision it was written (yyyy-MM-dd, ...THH:mm or ...THH:mm:ss)
arguments
    c (1,1) struct
end
txt = c.datetime;
switch numel(txt)
    case 10, fmt = 'yyyy-MM-dd';
    case 16, fmt = 'yyyy-MM-dd''T''HH:mm';
    otherwise, fmt = 'yyyy-MM-dd''T''HH:mm:ss';
end
zone = '';
if isfield(c, 'zone'), zone = c.zone; end
t = datetime(txt(1:min(end, 19)), 'InputFormat', fmt, 'TimeZone', zone);
end

function t = utc(txt)
% a UTC instant from 'yyyy-MM-ddTHH:mm:ss'
arguments
    txt (1,:) char
end
t = datetime(txt, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss', 'TimeZone', 'UTC');
end

function s = cellUtc(c)
% a datetime cell's instant in UTC, as today's `utc` field writes it
arguments
    c (1,1) struct
end
t = cellTime(c);
t.TimeZone = 'UTC';
s = char(t, 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''');
end

function d = byIdMd(md, id)
% the document of MD whose id is ID
arguments
    md cell
    id {mustBeText}
end
d = md{cellfun(@(x) strcmp(did2.document.idOf(x), id), md)};
end

function f = expectedBeforeFrame(anchor, result)
% the frame of a time "before" ANCHOR (manipulationDocuments beforeTime):
% ANCHOR's frames, or, when it names none, the session entity's id
f = edgeAll(anchor, 'frame_id');
if isempty(f)
    f = {char(result.sessions.session_doc_id{1})};
end
end

function v = edgeAll(doc, name)
arguments
    doc (1,1) struct
    name {mustBeText}
end
v = {};
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
d = doc.depends_on;
if iscell(d), d = [d{:}]; end
hit = d(strcmp({d.name}, name));
if isempty(hit) && strcmp(name, 'entity_id')
    hit = d(strcmp({d.name}, 'subject_id'));   % the edge's name before 2026-10-08
end
v = {hit.document_id};
v = v(~cellfun(@isempty, v));
end

function t = subjectType(byLocal, local)
arguments
    byLocal
    local {mustBeText}
end
d = byLocal(local);
t = ndi.v2.vocabHandle('entity_type', d.subject.type);   % by node (L2)
end

function c = conditionsOf(doc)
% a statement's conditions, as a cell array of entries
arguments
    doc (1,1) struct
end
c = {};
if ndi.v2.hasBlock(doc, 'statement') && isfield(ndi.v2.blockStruct(doc, 'statement'), 'conditions') && ~isempty(ndi.v2.blockOf(doc, 'statement', 'conditions'))
    c = entries(ndi.v2.blockOf(doc, 'statement', 'conditions'));
end
end

function names = conditionTerms(doc)
% the names of a statement's categorical condition values, in order
arguments
    doc (1,1) struct
end
c = conditionsOf(doc);
c = c(cellfun(@(e) isfield(e, 'term') && ~isempty(e.term), c));
names = cellfun(@(e) ndi.v2.blockOf(e, 'term', 'name'), c, 'UniformOutput', false);
end

function v = conditionValues(doc)
% the numbers of a statement's numeric condition values, in order
arguments
    doc (1,1) struct
end
c = conditionsOf(doc);
c = c(cellfun(@(e) isfield(e, 'numeric') && ~isempty(e.numeric), c));
v = cellfun(@(e) e.numeric, c);
end

function tf = noScale(cell)
% a score cell with no `scale`: absent, or a blank term
tf = ~isfield(cell, 'scale') || isempty(cell.scale) || ...
    (isstruct(cell.scale) && all(cellfun(@(f) isempty(cell.scale.(f)), fieldnames(cell.scale))));
end

function name = intensitySlot()
% the canonical slot of an `intensity` value cell, read from the loaded
% schema: the first field `intensity.value` declares, which is the one
% did2.build.valueCell('intensity', ...) fills when no 'Canonical' is given.
% [intensity slot named for the quantity] (Decided by Jess Haley,
% 2026-11-10, did-schema did_v2_go_forward_class_audit.md) renames it from
% `arbitrary_units` to `intensity`; the writers take the name from the
% schema, so the test does too and holds on either side of that rename.
s = did2.schema.cache.shared().getClass('intensity');
f = s.fields;
if isstruct(f); f = num2cell(f); end
v = f{cellfun(@(d) strcmp(char(d.name), ndi.v2.valueCellName('intensity')), f)};   % `value`, or the cell named for its kind
sub = v.fields;
if isstruct(sub); sub = num2cell(sub); end
name = char(sub{1}.name);
end

function v = numbers(x, field)
% the numbers of a decoded value, in order: a series is one value cell whose
% FIELD is an array ([one shape for measured numbers], plan section 8,
% answer 4); NaN where a reading holds none (a NaN is stored as null)
arguments
    x
    field {mustBeText}
end
c = entries(x);
v = [];
for k = 1:numel(c)
    if ~isfield(c{k}, field) || isempty(c{k}.(field))
        v = [v, NaN]; %#ok<AGROW>
        continue;
    end
    f = c{k}.(field);
    if iscell(f)
        f = cellfun(@(n) nanIfEmpty(n), f);
    end
    v = [v, reshape(double(f), 1, [])]; %#ok<AGROW>
end
end

function n = nanIfEmpty(n)
if isempty(n) || ~isnumeric(n), n = NaN; end
end

function v = kindCell1(doc, kind)
% the first entry of DOC's value cell of KIND, in either layout and under
% either name (ndi.v2.valueCell; did-schema #414)
v = ndi.v2.valueCell(doc, kind);
v = v(1);
end

function verifyLawnMethod(testCase, m, name)
% M is the standalone `method` document of the Haley patch detection method
% NAME: that name, the term image segmentation, no parameters (decision #160;
% did-schema [Haley lawn methods are method documents], Jess Haley, 2026-12-15)
arguments
    testCase
    m (1,1) struct
    name {mustBeText}
end
testCase.verifyEqual(m.document_class.class_name, 'method');
testCase.verifyEqual(char(ndi.v2.blockOf(m, 'method', 'name')), name);
t = ndi.v2.blockOf(m, 'method', 'term');
testCase.verifyEqual(t.node, 'OBI:0003918', 'image segmentation');
testCase.verifyEqual(t.name, 'image segmentation');
testCase.verifyEmpty(ndi.v2.blockOf(m, 'method', 'parameters', []), 'no parameters');
end

function pc = patchCalculations(docs)
% each patch's center, radius and circularity calculations
% (geometryDocuments patchGeometry), from a session's documents
arguments
    docs cell
end
subj = docs(cellfun(@(d) strcmp(d.document_class.class_name, 'subject'), docs));
patches = cellfun(@(d) ndi.document.idOf(d), subj(cellfun(@(d) contains(d.subject.local_identifier, ...
    'assayPlate') && contains(d.subject.local_identifier, 'patch'), subj)), 'UniformOutput', false);
pc = docs(cellfun(@(d) ismember(d.document_class.class_name, ...
    {'position_calculation', 'length_calculation', 'score_calculation'}) ...
    && ismember(edge(d, 'entity_id'), patches) ...
    && ismember(ndi.v2.blockOf(d, 'statement', 'variable').name, {'position', 'radius', 'circularity'}), docs));
end

function d = oneDoc(S, id)
% the one document of SESSION S with the id ID
found = S.database_search(ndi.v2.idQuery('exact_string', id, ''));
assert(isscalar(found), 'expected one document with id %s, found %d', id, numel(found));
d = found{1};
end
