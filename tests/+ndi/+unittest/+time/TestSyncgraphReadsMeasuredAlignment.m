classdef TestSyncgraphReadsMeasuredAlignment < matlab.unittest.TestCase
    %TESTSYNCGRAPHREADSMEASUREDALIGNMENT The syncgraph reads a measured clock alignment.
    %
    %   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-19
    %   [a clock fact has one home] (VH-Lab/DID-matlab#707): "A
    %   synchronization-file alignment keeps its measured shift and scale in
    %   one `clock_alignment` document ..., and NDI reads that document rather
    %   than rebuilding it, rebuilding only when there is none."
    %
    %   THE FIXTURE: two DAQ systems (ndi.unittest.time.MockNodeDAQ), each
    %   with one epoch 'e1' on dev_local_time, whose navigators name their rig
    %   devices dev_A and dev_B, and which share one file, so a filematch
    %   rule needing one common file maps them by the identity. The measured
    %   alignment is DID-matlab's shape, built with DID-matlab's builders: a
    %   `clock_alignment` whose input and output are the two devices' epoch
    %   times (did2.convert.epochTime: frame the epoch entity, clock owner the
    %   device) and whose polynomial is slope 2, intercept 5 (not the
    %   identity, so the read can be told from the rebuild). The session
    %   answers searches by evaluating them against those documents
    %   (ndi.unittest.vintage.evaluatingSession).
    %
    %   Filtered (never passed) when DID-matlab V2's builders or a v2 schema
    %   are missing.

    methods (TestMethodSetup)
        function needDidMatlab(testCase)
            testCase.assumeTrue(~isempty(which('did2.convert.epochTime')), ...
                'did2.convert.epochTime (DID-matlab V2) is not on the path');
            testCase.assumeTrue(~isempty(getenv('DID_SCHEMA_PATH')), ...
                'DID_SCHEMA_PATH is not set');
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
        end
    end

    methods (Test)
        function testTheReaderReadsTheMigratedShape(testCase)
            docs = alignmentDocs('dev_A', 'dev_B', [2 5]);
            S = ndi.unittest.vintage.evaluatingSession(docs);
            [rows, rep] = ndi.time.clockAlignments(S, {'dev_A', 'dev_B'});
            testCase.verifyEqual(rep.alignments_seen, 1, 'the denominator');
            % each reason an alignment gives no row, so a failure says which
            testCase.verifyEqual(rep.unreadable_time, 0, 'a time was not read');
            testCase.verifyEqual(rep.not_this_sessions_devices, 0, 'the owners were not read as the devices');
            testCase.verifyEqual(rep.not_linear, 0, 'the polynomial was not read');
            testCase.verifyEqual(rep.no_epoch_name, 0, 'the epoch''s local_identifier was not read');
            testCase.assertNumElements(rows, 1);
            testCase.verifyEqual(rows.id, 'ca_1');
            testCase.verifyEqual({rows.owner_a, rows.owner_b}, {'dev_A', 'dev_B'});
            testCase.verifyEqual({rows.epoch_a, rows.epoch_b}, {'e1', 'e1'});
            testCase.verifyEqual({rows.clock_a, rows.clock_b}, {'dev_local_time', 'dev_local_time'});
            testCase.verifyEqual(rows.mapping, [2 5]);
            % another session's devices: not read
            [rows, rep] = ndi.time.clockAlignments(S, {'dev_X', 'dev_Y'});
            testCase.verifyEmpty(rows);
            testCase.verifyEqual(rep.not_this_sessions_devices, 1);
        end

        function testAMeasuredAlignmentIsReadNotRebuilt(testCase)
            G = buildGraph(alignmentDocs('dev_A', 'dev_B', [2 5]));
            testCase.assertTrue(isfinite(G.G(1, 2)), 'the measured alignment made no edge');
            testCase.verifyEqual(G.mapping{1, 2}.mapping, [2 5], 'AbsTol', 1e-12, ...
                'the graph rebuilt the pair instead of reading its measured alignment');
            testCase.verifyEqual(G.mapping{2, 1}.mapping, [1/2 -5/2], 'AbsTol', 1e-12, ...
                'the reverse is the measured alignment''s inverse');
            testCase.verifyEqual(G.syncRuleG(1, 2), 0, 'no rule made the mapping');
            testCase.verifyEqual(G.syncRuleG(2, 1), 0);
        end

        function testOneStoredDirectionGivesBoth(testCase)
            % did-schema did_v2_go_forward_class_audit.md, Jess Haley,
            % 2026-12-19 [a measured alignment is stored in one direction]:
            % "the reverse is not migrated ...; NDI inverts when it needs the
            % other direction". The only stored alignment maps dev_B's time
            % to dev_A's; the graph reads it for B -> A and inverts it for
            % A -> B
            G = buildGraph(alignmentDocs('dev_B', 'dev_A', [4 -8]));
            testCase.assertTrue(isfinite(G.G(1, 2)) && isfinite(G.G(2, 1)), ...
                'one stored direction made no edge');
            testCase.verifyEqual(G.mapping{2, 1}.mapping, [4 -8], 'AbsTol', 1e-12, ...
                'the stored direction (daqB -> daqA)');
            testCase.verifyEqual(G.mapping{1, 2}.mapping, [1/4 2], 'AbsTol', 1e-12, ...
                'the other direction is the stored one inverted');
            testCase.verifyEqual(G.syncRuleG(1, 2), 0, 'no rule made either direction');
            testCase.verifyEqual(G.syncRuleG(2, 1), 0);
            % a time on daqA's epoch converts to daqB's by the inverse
            testCase.verifyEqual(G.mapping{1, 2}.map(10), 4.5, 'AbsTol', 1e-12);
        end

        function testWithoutOneTheRuleRebuildsIt(testCase)
            % CONTROL: no clock_alignment (a shared recording file alignment
            % has none), so the rule maps the pair as before
            G = buildGraph({});
            testCase.assertTrue(isfinite(G.G(1, 2)), 'the shared file made no mapping');
            testCase.verifyEqual(G.mapping{1, 2}.mapping, [1 0]);
            testCase.verifyEqual(G.syncRuleG(1, 2), 1, 'the rule made the mapping');
        end

        function testAnotherSessionsAlignmentIsNotRead(testCase)
            % an alignment between other devices' epochs (another session's
            % rigs, with the same names and epoch ids) is not this pair's
            G = buildGraph(alignmentDocs('dev_X', 'dev_Y', [2 5]));
            testCase.verifyEqual(G.mapping{1, 2}.mapping, [1 0]);
            testCase.verifyEqual(G.syncRuleG(1, 2), 1);
        end
    end
end

% =====================================================================

function G = buildGraph(docs)
% the graph of daqA (dev_A) and daqB (dev_B), sharing one file, under one
% filematch rule needing one common file, in a session holding DOCS
S = ndi.unittest.time.MockRuleGraphSession();
if ~isempty(docs)
    E = ndi.unittest.vintage.evaluatingSession(docs);
    S.Search = @(q) E.database_search(q);
end
S.DAQs = {ndi.unittest.time.MockNodeDAQ('daqA', {'/data/shared.smr', '/data/a.txt'}, 'dev_A'), ...
    ndi.unittest.time.MockNodeDAQ('daqB', {'/data/shared.smr', '/data/b.txt'}, 'dev_B')};
sg = ndi.time.syncgraph(S);
sg = sg.addrule(ndi.time.syncrule.filematch(struct('number_fullpath_matches', 1)));
G = sg.buildgraphinfo();
end

function docs = alignmentDocs(devA, devB, coeffs)
% the epoch entity 'e1', DEVA's and DEVB's dev_local_time times on it
% ([0 100], MockNodeDAQ's t0_t1) and the clock_alignment from DEVA's to
% DEVB's with COEFFS ([slope intercept]), as DID-matlab writes them
sid = 'sess1';
epochType = did2.convert.registeredTerm(did2.build.vocabulary('entity_type', 'epoch'), ...
    'recording epoch');
epoch = asStruct(did2.build.document('entity', ...
    struct('type', epochType, 'local_identifier', 'e1'), ...
    'Id', 'epoch_e1', 'SessionId', sid, 'Validate', false));
tA = asStruct(did2.convert.epochTime('epoch_e1', 'dev_local_time', 0, 100, ...
    'Owner', devA, 'SessionId', sid));
tB = asStruct(did2.convert.epochTime('epoch_e1', 'dev_local_time', 0, 100, ...
    'Owner', devB, 'SessionId', sid));
noUnit = [];
entries = struct( ...
    'variable', {struct('node', 'STATO:0000656', 'name', 'slope'), ...
                 struct('node', 'STATO:0000657', 'name', 'intercept')}, ...
    'symbol', {'', ''}, ...
    'numeric', {coeffs(1), coeffs(2)}, ...
    'unit', {noUnit, struct('node', 'om:second-Time', 'name', 'second')}, ...
    'power', {1, 0});
f = struct('value', struct('coefficients', entries, 'degree', 1), ...
    'relation', did2.convert.registeredTerm('EMPTY:0000440', 'temporally aligned with'));
edges = struct('input_id', did2.document.idOf(tA), 'output_id', did2.document.idOf(tB), ...
    'device_alignment_id', 'rel_1');
ca = asStruct(did2.build.document('clock_alignment', f, 'SessionId', sid, ...
    'Validate', false, 'Edges', edges, 'Id', 'ca_1'));
docs = {epoch, tA, tB, ca};
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.toStruct();
else
    s = d;
end
end
