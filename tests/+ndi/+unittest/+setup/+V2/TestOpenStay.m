classdef TestOpenStay < matlab.unittest.TestCase
%TESTOPENSTAY A stay with a start and no end passes context up to the read time, flagged open.
%
%   Jess Haley, 2026-12-27, [an open stay passes context] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1504): a
%   stay with a start and no end yet passes context up to the time it is
%   read, flagged open; recording its end makes it an ordinary closed stay.
%   A stay with no time at all, or known only as a bound, stays undecided.
%
%   One worm, one plate. The worm is contained_in the plate from 09:30 UTC
%   on 2026-12-01; the plate is held at 20 C at 10:00. The terms are the
%   ones TestGenericDatasetEndToEnd writes (each one the term registry
%   holds). Needs did2.build (DID-matlab V2) and a v2 schema on
%   DID_SCHEMA_PATH; filtered without them.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
            testCase.assumeTrue(~isempty(which('did2.schema.termIndex')) && ...
                did2.schema.termIndex().present, ...
                'no term registry: needs did-schema #88 and DID-matlab #218');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testAnOpenStayPassesTheContainersContextFlaggedOpen(testCase)
            % in the plate since 09:30, no end: the plate's 10:00
            % manipulation reaches the worm, flagged open
            [S, id] = testCase.session('open', NaT);
            w = ndi.entity.fromDocument(S, id.worm);
            testCase.verifyEmpty(w.manipulations(), 'nothing is stated about the worm itself');
            m = w.manipulations('context', true);
            testCase.verifyNumElements(m, 1, 'the plate''s manipulation, while the worm is in it');
            testCase.verifyEqual(m{1}.document_id, id.manipulation);
            testCase.verifyEqual(m{1}.via(), 'contained_in');
            testCase.verifyTrue(m{1}.isOpen(), 'passed through a stay with no end yet');
            own = ndi.entity.fromDocument(S, id.plate).manipulations();
            testCase.verifyNumElements(own, 1);
            testCase.verifyFalse(own{1}.isOpen(), 'the plate''s own statement is not context');
        end

        function testRecordingTheEndMakesItAClosedStay(testCase)
            % the same stay with its end written (10:30): it passes as closed
            [S, id] = testCase.session('closed', at(10, 30));
            w = ndi.entity.fromDocument(S, id.worm);
            m = w.manipulations('context', true);
            testCase.verifyNumElements(m, 1);
            testCase.verifyEqual(m{1}.document_id, id.manipulation);
            testCase.verifyFalse(m{1}.isOpen(), 'a stay with its end is closed');
        end

        function testAStayThatEndedBeforeTheManipulationPassesNothing(testCase)
            % the control: out of the plate at 09:50, before the 10:00 manipulation
            [S, id] = testCase.session('ended', at(9, 50));
            w = ndi.entity.fromDocument(S, id.worm);
            testCase.verifyEmpty(w.manipulations('context', true));
        end

        function testStaysReadsAnOpenStayUpToTheReadTime(testCase)
            [S, id] = testCase.session('read time', NaT);
            readAt = at(9, 45);
            T = ndi.v2.stays(S, {id.worm}, 'child', [], readAt);
            testCase.verifyNumElements(T, 1);
            testCase.verifyTrue(T.decided, 'an open stay can be compared');
            testCase.verifyTrue(T.open);
            testCase.verifyEqual(T.start, at(9, 30));
            testCase.verifyEqual(T.end, readAt, 'it holds up to the read time');
            now_ = ndi.v2.stays(S, {id.worm}, 'child');
            testCase.verifyTrue(now_.end > at(10, 0), 'read now, by default');
            [Sc, closed] = testCase.session('read time closed', at(10, 30));
            Tc = ndi.v2.stays(Sc, {closed.worm}, 'child', [], readAt);
            testCase.verifyTrue(Tc.decided);
            testCase.verifyFalse(Tc.open, 'a stay with its end is not open');
            testCase.verifyEqual(Tc.end, at(10, 30), 'its own end, not the read time');
        end

        function testContainersDuringReportsAnOpenStay(testCase)
            % a statement about the worm at 10:00 (not written: containersDuring
            % reads the statement given, and the stays and times stored)
            [S, id, worm10] = testCase.session('containers', NaT);
            [held, undecided, open] = ndi.v2.containersDuring(S, {worm10});
            testCase.verifyEqual(held, {{id.plate}}, 'the worm is in the plate at 10:00');
            testCase.verifyEqual(undecided, false);
            testCase.verifyEqual(open, true, 'through an open stay');
            [Sc, idc, worm10c] = testCase.session('containers closed', at(10, 30));
            [heldc, ~, openc] = ndi.v2.containersDuring(Sc, {worm10c});
            testCase.verifyEqual(heldc, {{idc.plate}});
            testCase.verifyEqual(openc, false);
        end

        function testAnUntimedStayStaysUndecided(testCase)
            % no time at all: undecided, as before, and never open
            [S, id] = testCase.session('untimed', NaT, false);
            T = ndi.v2.stays(S, {id.worm}, 'child');
            testCase.verifyNumElements(T, 1);
            testCase.verifyFalse(T.decided);
            testCase.verifyFalse(T.open);
            w = ndi.entity.fromDocument(S, id.worm);
            m = testCase.verifyWarning(@() w.manipulations('context', true), ...
                'ndi:entity:context:undecided');
            testCase.verifyEmpty(m, 'an untimed stay passes nothing');
        end

        function testAStayKnownOnlyAsABoundStaysUndecided(testCase)
            % known only as "before the 10:00 time" (no number): undecided,
            % as before, and never open; it passes nothing
            [S, id] = testCase.session('bound', NaT, true, true);
            T = ndi.v2.stays(S, {id.worm}, 'child');
            testCase.verifyNumElements(T, 1, 'the denominator: one stay read');
            testCase.verifyFalse(T.decided, 'a bound cannot be compared');
            testCase.verifyFalse(T.open, 'a bound is not an open stay');
            w = ndi.entity.fromDocument(S, id.worm);
            m = testCase.verifyWarning(@() w.manipulations('context', true), ...
                'ndi:entity:context:undecided');
            testCase.verifyEmpty(m, 'a stay known only as a bound passes nothing');
        end
    end

    methods
        function [S, id, worm10] = session(testCase, name, stayEnd, timed, bound)
            % a session: worm contained_in plate from 09:30 (to STAYEND, or
            % open when NaT; no time at all when TIMED is false; known only
            % as before the 10:00 time, with no number, when BOUND is true)
            % and the plate held at 20 C at 10:00. WORM10 is a statement
            % about the worm at 10:00, built and not written
            arguments
                testCase
                name {mustBeText}
                stayEnd (1,1) datetime
                timed (1,1) logical = true
                bound (1,1) logical = false
            end
            T = @(node) ndi.setup.V2.registeredTerm(node);
            sid = ndi.ido.unique_id();
            c = {'SessionId', sid};
            id = struct();
            worm = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', 'worm1', ...
                'type', did2.build.term('', 'organism')), struct(), c{:});
            id.worm = ndi.document.idOf(worm{1});
            plate = ndi.setup.V2.entityDocuments('subject', struct('local_identifier', 'plate1', ...
                'type', did2.build.term('', 'device')), struct(), c{:});
            id.plate = ndi.document.idOf(plate{1});
            docs = [worm, plate];
            when = ndi.setup.V2.utcReference(wall(at(10, 0)), 'UTC', sid);
            stayArgs = {};
            if timed && bound
                % before the 10:00 time, framed by the plate (an origin is
                % not a frame), with no number
                stayRef = did2.build.timeReference('Frame', {id.plate}, ...
                    'Origin', ndi.document.idOf(when), ...
                    'OriginRelation', did2.convert.originRelation('before'), 'SessionId', sid);
                docs{end+1} = stayRef;
                stayArgs = {'TimeReferenceIds', {ndi.document.idOf(stayRef)}};
            elseif timed
                if isnat(stayEnd)
                    stayRef = ndi.setup.V2.utcReference(wall(at(9, 30)), 'UTC', sid);
                else
                    stayRef = ndi.setup.V2.utcReference(wall(at(9, 30)), 'UTC', sid, 'End', wall(stayEnd));
                end
                docs{end+1} = stayRef;
                stayArgs = {'TimeReferenceIds', {ndi.document.idOf(stayRef)}};
            end
            docs{end+1} = did2.build.directedRelation(id.worm, id.plate, ...
                ndi.v2.vocabTerm('relation', 'contained_in'), stayArgs{:}, c{:});
            docs{end+1} = when;
            whenArgs = {'TimeReferenceIds', {ndi.document.idOf(when)}};
            second = T('om:second-Time');
            manip = did2.build.statement('manipulation', id.plate, T('NCIT:C90380'), ...
                did2.build.valueCell('temperature', 20, 'SourceValue', 20, ...
                    'SourceUnit', T('om:degreeCelsius')), ...
                'Method', T('EMPTY:0000333'), ...
                'MethodParameters', did2.build.parameter(T('om:Time'), 'Value', 3600, 'Unit', second, ...
                    'SourceValue', '1', 'SourceUnit', T('om:hour')), ...
                whenArgs{:}, c{:}, 'ValueKind', 'temperature');
            id.manipulation = ndi.document.idOf(manip);
            worm10 = did2.build.statement('manipulation', id.worm, T('NCIT:C90380'), ...
                did2.build.valueCell('temperature', 20, 'SourceValue', 20, ...
                    'SourceUnit', T('om:degreeCelsius')), ...
                'Method', T('EMPTY:0000333'), ...
                'MethodParameters', did2.build.parameter(T('om:Time'), 'Value', 3600, 'Unit', second, ...
                    'SourceValue', '1', 'SourceUnit', T('om:hour')), ...
                whenArgs{:}, c{:}, 'ValueKind', 'temperature');
            docs = [docs, {manip}];
            folder = fullfile(testCase.Dir, matlab.lang.makeValidName(name));
            mkdir(folder);
            S = ndi.setup.V2.createSession(folder, char(name), 'SessionId', sid, 'Documents', docs);
        end
    end
end

function t = at(h, m)
% 2026-12-01 H:M, UTC
arguments
    h (1,1) double
    m (1,1) double
end
t = datetime(2026, 12, 1, h, m, 0, 'TimeZone', 'UTC');
end

function t = wall(t)
% the wall-clock time in UTC, with no zone attached (utcReference reads it in 'UTC')
arguments
    t (1,1) datetime
end
t.TimeZone = 'UTC';
t.TimeZone = '';
end
