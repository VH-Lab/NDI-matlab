classdef TestEpochSearchesReadSharedTimes < matlab.unittest.TestCase
%TESTEPOCHSEARCHESREADSHAREDTIMES An interaction's inline time is not an epoch clock.
%
%   Decided by Jess Haley, 2026-12-11 [epoch searches read shared times]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, item 26;
%   tracked in did-schema #535): "NDI's epoch-extent searches read shared
%   times only; an interaction's inline time is not an epoch clock. Build
%   pending: NDI-matlab (a test)." This is that test.
%
%   Since [an interaction's time is shared or inline, and names its frame]
%   (Jess Haley, 2026-12-10) an interaction may hold its time inline and name
%   its frame by its own `frame_id`, so an observation framed by an epoch
%   carries the same edge a shared time onto that epoch does. The searches
%   that find an EPOCH'S EXTENT (its times, its clocks, the anchors of its
%   wirings) must return the shared `time_reference` documents only, never
%   such an interaction. Each test below holds, side by side, a shared time
%   and an inline-timed observation framed by the same epoch (or the same
%   standing group of epochs), checks the observation is framed there (so a
%   search on the edge alone would find it), and asserts the search returns
%   the shared time and not the observation:
%
%     ndi.vintage.anchorQuery           (ingestedEpochs, ingestedArchives,
%                                        epochReads 'anchors')
%     ndi.vintage.epochGroupTimes       (the wiring readers' group times)
%     ndi.vintage.sessionEpochGroupTimes (the same, searched; time model only)
%     ndi.v2.timeOf                     (an entity's extent: the times it frames)
%
%   ndi.vintage.epochSeriesOf's framedTimes and the anchors half of
%   ndi.vintage.epochReads search with the same `isa time_reference` and
%   `frame_id` terms anchorQuery and timeOf use; they are file-local and are
%   not called here.
%
%   The documents are hand-written structs in the nested layout (as
%   TestTimeModelRead and TestEpochGroupTimes write them), searched in
%   memory through the did2 backend's own query translation
%   (ndi.unittest.vintage.SearchOnlySession).
%
%   UNVERIFIED when written: no MATLAB where it was written; CI is the
%   first run.

    methods (Test)

        function testTheInlineObservationIsFramedByTheEpoch(testCase)
            % the premise every test below rests on: the observation names
            % the epoch (and the group) by the same frame_id edge
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            testCase.verifyEqual(ndi.vintage.edgeTargets(T.inlineObs('obs_ep', 'ep'), 'frame_id'), {'ep'});
            testCase.verifyEqual(ndi.vintage.edgeTargets(T.inlineObs('obs_g', 'g12'), 'frame_id'), {'g12'});
            testCase.verifyEqual(ndi.vintage.edgeTargets(T.sharedTime('t_ep', 'ep'), 'frame_id'), {'ep'});
        end

        function testAnchorQueryFindsSharedTimesOnly(testCase)
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            S = ndi.unittest.vintage.SearchOnlySession(T.batch());
            got = idsOf(S.database_search(ndi.vintage.anchorQuery('ep')));
            testCase.verifyEqual(got, {'t_ep'}, ...
                'an epoch''s anchors are its shared times, not an inline-timed observation');
            got = idsOf(S.database_search(ndi.vintage.anchorQuery({'ep', 'g12'})));
            testCase.verifyEqual(sort(got), {'t_ep', 't_g12'}, 'the list form too');
            % CONTROL: a search on the frame edge alone finds the observations,
            % so the anchors' class term is what keeps them out
            got = idsOf(S.database_search(ndi.query('', 'depends_on', 'frame_id', 'ep')));
            testCase.verifyEqual(sort(got), {'obs_ep', 't_ep'});
        end

        function testGroupTimesAreSharedTimesOnly(testCase)
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            m = ndi.vintage.epochGroupTimes(T.batch(), {'ep'});
            testCase.verifyEqual(sort(m.keys), {'t_g12'}, ...
                'a group of epochs frames the shared time, not the inline-timed observation');
            testCase.verifyEqual(m('t_g12'), {'ep'});
        end

        function testSessionGroupTimesAreSharedTimesOnly(testCase)
            testCase.assumeTrue(did2.schema.cache.shared().hasTimeModel(), ...
                'ndi.vintage.sessionEpochGroupTimes searches only on a schema with the time model');
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            S = ndi.unittest.vintage.SearchOnlySession(T.batch());
            m = ndi.vintage.sessionEpochGroupTimes(S, {'ep'});
            testCase.verifyEqual(sort(m.keys), {'t_g12'});
        end

        function testAnEpochsExtentIsNotAnInlineTime(testCase)
            % ndi.v2.timeOf reads an entity's extent from the times it frames.
            % With only an inline-timed observation framed by the epoch, the
            % epoch has no extent; with a shared time beside it, the shared
            % time is the extent (which also shows the search ran).
            testCase.assumeTrue(~isempty(which('did2.build.datetimeReading')), ...
                'did2.build.datetimeReading (DID-matlab V2) is not on the path');
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            ep = T.epoch('ep');
            during = T.time('td', 'ep', {});   % "during the epoch", no reading
            S = ndi.unittest.vintage.SearchOnlySession({ep, ...
                T.inlineObs('obs_ep', 'ep', {'2021-07-23T10:00:00Z', '2021-07-23T11:00:00Z'})});
            r = ndi.v2.timeOf(S, during, 0, T.cacheWith(ep));
            testCase.verifyTrue(isnat(r.start), ...
                'the epoch took its extent from an interaction''s inline time');
            S = ndi.unittest.vintage.SearchOnlySession({ep, ...
                T.inlineObs('obs_ep', 'ep', {'2021-07-23T10:00:00Z', '2021-07-23T11:00:00Z'}), ...
                T.sharedTime('t_ep', 'ep')});
            r = ndi.v2.timeOf(S, during, 0, T.cacheWith(ep));
            testCase.verifyEqual(r.start, datetime(2021, 7, 23, 16, 0, 0, 'TimeZone', 'UTC'), ...
                'the epoch''s extent is its shared time');
        end
    end

    methods (Static)
        function docs = batch()
            % epoch ep with a shared time t_ep and an inline-timed observation
            % obs_ep, both framed by it; ep member_of group g12, which frames
            % the shared time t_g12 and the inline-timed observation obs_g
            T = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes;
            docs = {T.epoch('ep'), T.sharedTime('t_ep', 'ep'), T.inlineObs('obs_ep', 'ep'), ...
                T.memberOf('m1', 'ep', 'g12'), T.sharedTime('t_g12', 'g12'), ...
                T.inlineObs('obs_g', 'g12')};
        end

        function p = sharedTime(id, frame)
            % a shared time with a date reading, framed by FRAME
            p = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes.time(id, frame, ...
                {'2021-07-23T16:00:00Z', '2021-07-23T17:00:00Z'});
        end

        function p = time(id, frame, dt)
            % a time_reference as did2.build.timeReference writes it (nested);
            % DT {start, end} ISO datetimes, {} for no reading
            p = struct();
            p.document_class = struct('class_name', 'time_reference');
            p.base = struct('id', id, 'session_id', 'sess');
            p.depends_on = struct('name', 'frame_id', 'value', frame);
            tr = struct('origin_relation', struct('node', 'RO:0002092', 'name', 'happens during'));
            if ~isempty(dt)
                tr.value = struct('start', struct('datetime', dt{1}), 'end', struct('datetime', dt{2}));
            end
            p.time_reference = tr;
        end

        function obs = inlineObs(id, frame, dt)
            % an observation whose time is INLINE, framed by FRAME through
            % its own frame_id, with no time_reference_id (as
            % TestTimeModelRead's inlineObservation writes it)
            if nargin < 3
                dt = {'2021-07-23T10:00:00Z', '2021-07-23T11:00:00Z'};
            end
            t = ndi.unittest.vintage.TestEpochSearchesReadSharedTimes.time('', frame, dt);
            obs = struct();
            obs.document_class = struct('class_name', 'observation', 'superclasses', ...
                struct('class_name', {'interaction', 'statement'}));
            obs.base = struct('id', id, 'session_id', 'sess');
            obs.depends_on = [struct('name', 'entity_id', 'value', 'el_neuron'), t.depends_on];
            obs.interaction = struct('time_reference', t.time_reference);
        end

        function p = epoch(id)
            p = struct();
            p.document_class = struct('class_name', 'entity');
            p.base = struct('id', id, 'session_id', 'sess');
            p.entity = struct('type', struct('node', 'EMPTY:0000383', 'name', 'recording epoch'), ...
                'local_identifier', 't00001');
            p.depends_on = struct('name', 'session_id', 'value', 'sess');
        end

        function d = memberOf(id, child, parent)
            d = struct();
            d.document_class = struct('class_name', 'directed_relation');
            d.base = struct('id', id, 'session_id', 'sess');
            d.depends_on = struct('name', {'child_id', 'parent_id'}, 'value', {child, parent});
            d.directed_relation = struct('relation', struct('node', 'RO:0002350', 'name', 'member of'));
        end

        function cache = cacheWith(p)
            cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            cache(['doc:' p.base.id]) = p;
        end
    end
end

function ids = idsOf(docs)
ids = cellfun(@(d) char(ndi.document.idOf(d.document_properties)), docs, ...
    'UniformOutput', false);
ids = reshape(ids, 1, []);
end
