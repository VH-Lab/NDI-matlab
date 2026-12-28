classdef TestRigFileRoleDerivation < matlab.unittest.TestCase
%TESTRIGFILEROLEDERIVATION The roles NDI writes for a rig whose roles are not known are DID-matlab's.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-27 [rig file kinds state their role]: each epoch file
%   format assertion of a rig states an "epoch file role" (EMPTY:0000600).
%   NDI writes a role for a rig nobody stated roles for
%   (ndi.daq.rigFormatRole, ndi.daq.rigDerivedRoles) the way DID-matlab's
%   migration gives a v1 rig its roles: VH-Lab/DID-matlab PR #757,
%   did2.convert.rigFileFormat (one role per v1 file kind) and
%   did2.convert.rigPlan (a kind a rig part reads takes that part's role).
%   The two tables must stay equal, so DID's rows are WRITTEN OUT HERE, from
%   PR #757's diff of src/did/+did2/+convert/rigFileFormat.m (head
%   395ecbac), not read from DID-matlab: a test that read both from one
%   place could not catch them drifting apart. When DID's table changes,
%   this copy and ndi.daq.rigFormatRole change with it.
%
%   No DID-matlab, schema or database is needed.

    methods (Test)
        function testTheRoleTableMatchesDIDs(testCase)
            D = didRows();
            T = ndiRows();
            fprintf('  DENOMINATOR: %d DID-matlab rows (%d formats); %d NDI rows\n', ...
                size(D, 1), numel(unique(D(:, 3))), numel(T));
            testCase.assertNotEmpty(T, 'ndi.daq.rigFormatRole has no rows');
            % every kind DID knows: NDI gives its format the same role
            for k = 1:size(D, 1)
                got = ndi.daq.rigFormatRole(struct('node', D{k, 3}, 'name', ''));
                testCase.verifyNotEmpty(got, sprintf( ...
                    'DID row %s (%s): NDI has no role for its format', D{k, 1}, D{k, 3}));
                if ~isempty(got)
                    testCase.verifyEqual(got.node, D{k, 4}, sprintf( ...
                        'DID row %s (%s): NDI''s role differs', D{k, 1}, D{k, 3}));
                end
            end
            % every format NDI knows is one DID knows: the tables are equal
            testCase.verifyEqual(sort({T.format_node}), sort(unique(D(:, 3)))', ...
                'NDI and DID-matlab know different formats');
            % and one format has one role in DID's table (NDI keys by format)
            fmts = unique(D(:, 3));
            for k = 1:numel(fmts)
                roles = unique(D(strcmp(D(:, 3), fmts{k}), 4));
                testCase.verifyNumElements(roles, 1, sprintf( ...
                    'DID gives the format %s more than one role: NDI cannot key it by format', fmts{k}));
            end
        end

        function testTheRolesAreTheClosedListsTerms(testCase)
            % each role NDI writes is a row of ndi.daq.rigFileRoles, by node
            % and with its name
            R = ndi.daq.rigFileRoles();
            T = ndiRows();
            for k = 1:numel(T)
                r = find(strcmp({R.node}, T(k).role.node), 1);
                testCase.verifyNotEmpty(r, sprintf('%s: role %s is not an epoch file role', ...
                    T(k).format_name, T(k).role.node));
                if ~isempty(r)
                    testCase.verifyEqual(T(k).role.name, R(r).name);
                end
            end
        end

        function testAKindAPartReadsTakesThatPartsRole(testCase)
            % rigPlan (PR #757): "the reader's kind is recorded signals, the
            % navigator's probe-map kind probe map, a metadata reader's kind
            % stimulus parameters". The VH-Lab visual stimulus rig: its
            % navigator reads stimtimes.txt as the probe map
            f = stimulusRigFormats();
            roles = ndi.daq.rigDerivedRoles(f, {'', 'navigator', '', 'metadata', 'reader'});
            testCase.verifyEqual(nodes(roles), ...
                {'NCIT:C17649', 'EMPTY:0000602', 'EMPTY:0000604', 'EMPTY:0000603', 'EMPTY:0000601'});
            % with no owner, each kind keeps its format's own role
            roles = ndi.daq.rigDerivedRoles(f);
            testCase.verifyEqual(nodes(roles), ...
                {'NCIT:C17649', 'EMPTY:0000604', 'EMPTY:0000604', 'EMPTY:0000603', 'EMPTY:0000601'});
        end

        function testTheDerivedRolesChooseTheClassesV1Used(testCase)
            % the corpus rigs, their roles derived with their parts placed
            % as rigPlan places the v1 ids: read by role, each is read with
            % the classes the format precedence chose before the roles
            cases = { ...
                stimulusRigFormats(), {'', 'navigator', '', 'metadata', 'reader'}; ...
                formats('EMPTY:0000550', 'EMPTY:0000549', 'EMPTY:0000551', 'EMPTY:0000555'), ...
                    {'', 'reader', 'navigator', ''}; ...
                [formats('EMPTY:0000550'), {spike2()}, formats('EMPTY:0000551')], ...
                    {'', 'reader', 'navigator'}; ...
                formats('EMPTY:0000556', 'EMPTY:0000552'), {'reader', 'navigator'}; ...
                formats('EMPTY:0000549', 'EMPTY:0000552'), {'reader', 'navigator'}};
            fprintf('  DENOMINATOR: %d corpus rigs\n', size(cases, 1));
            for c = 1:size(cases, 1)
                f = cases{c, 1};
                roles = ndi.daq.rigDerivedRoles(f, cases{c, 2});
                testCase.verifyFalse(any(cellfun(@isempty, roles)), sprintf('rig %d: a kind has no role', c));
                before = ndi.daq.rigClasses(f);
                after = ndi.daq.rigClasses(f, {}, 'Roles', roles);
                testCase.verifyTrue(after.byRole);
                testCase.verifyEqual(after.reader, before.reader, sprintf('rig %d: reader', c));
                testCase.verifyEqual(after.ndrReader, before.ndrReader, sprintf('rig %d: NDR reader', c));
                testCase.verifyEqual(after.probeMap, before.probeMap, sprintf('rig %d: probe map', c));
                testCase.verifyEqual(after.probeMapFormat, before.probeMapFormat, ...
                    sprintf('rig %d: probe-map kind', c));
                testCase.verifyEqual({after.metadataReaders.class}, {before.metadataReaders.class}, ...
                    sprintf('rig %d: metadata readers', c));
                testCase.verifyEmpty(after.unread, sprintf('rig %d: a role its format cannot fill', c));
            end
        end

        function testARigWithAKindOfNoRoleStatesNone(testCase)
            % all or none: an MPEG-4 kind has no row (DID-matlab has none),
            % so a rig holding one states no role and is read as before
            mp4 = struct('node', 'EDAM:format_3997', 'name', 'MPEG-4');
            testCase.verifyEmpty(ndi.daq.rigFormatRole(mp4));
            roles = ndi.daq.rigDerivedRoles([formats('EMPTY:0000549'), {mp4}]);
            testCase.verifyNumElements(roles, 2);
            testCase.verifyTrue(all(cellfun(@isempty, roles)));
            % a format with no node is matched by nothing ([formats are matched by node])
            testCase.verifyEmpty(ndi.daq.rigFormatRole(struct('node', '', 'name', 'Intan RHD format')));
            testCase.verifyEmpty(ndi.daq.rigFormatRole('Intan RHD format'));
        end

        function testAnOwnerThatIsNoPartIsAnError(testCase)
            testCase.verifyError(@() ndi.daq.rigDerivedRoles(formats('EMPTY:0000549'), {'camera'}), ...
                'ndi:daq:rigDerivedRoles:owner');
            testCase.verifyError(@() ndi.daq.rigDerivedRoles(formats('EMPTY:0000549'), {'', ''}), ...
                'ndi:daq:rigDerivedRoles:sizes');
        end
    end
end

function D = didRows()
% VH-Lab/DID-matlab PR #757, src/did/+did2/+convert/rigFileFormat.m, the
% table T: {v1 pattern, NDR reader, format node, role node}, the role
% written out from did2.convert.rigFileRoles (recorded EMPTY:0000601,
% probeMap EMPTY:0000602, stimulusParameters EMPTY:0000603, stimulusEvents
% EMPTY:0000604, clock EMPTY:0000605, other NCIT:C17649)
spike2 = 'openminds:contentTypes/application_vnd.spike2.sonpy.son';
D = {
    'reference.txt',                        '',          'EMPTY:0000550', 'NCIT:C17649'
    '.*\.rhd\>',                            '',          'EMPTY:0000549', 'EMPTY:0000601'
    'vhintan_channelgrouping.txt',          '',          'EMPTY:0000551', 'EMPTY:0000602'
    'vhspike2_channelgrouping.txt',         '',          'EMPTY:0000551', 'EMPTY:0000602'
    'vhintan_intan2spike2time.txt',         '',          'EMPTY:0000555', 'EMPTY:0000605'
    '.*\.smr\>',                            '',          spike2,          'EMPTY:0000601'
    'spike2data.smr',                       '',          spike2,          'EMPTY:0000601'
    'stimtimes.txt',                        '',          'EMPTY:0000553', 'EMPTY:0000604'
    'verticalblanking.txt',                 '',          'EMPTY:0000554', 'EMPTY:0000604'
    'stims.mat',                            '',          'EMPTY:0000585', 'EMPTY:0000603'
    '#\.epochprobemap.txt\>',               '',          'EMPTY:0000552', 'EMPTY:0000602'
    '#_\d{6}_\d{6}\.rhd\>',                 'intan',     'EMPTY:0000549', 'EMPTY:0000601'
    '#_\d{6}_\d{6}\._epochprobemap\.txt\>', '',          'EMPTY:0000552', 'EMPTY:0000602'
    '#\.mat\>',                             'dabrowska', 'EMPTY:0000556', 'EMPTY:0000601'
    '#.rhd',                                '',          'EMPTY:0000549', 'EMPTY:0000601'
    '#.epochprobemap.ndi',                  '',          'EMPTY:0000552', 'EMPTY:0000602'
    };
end

function T = ndiRows()
[~, T] = ndi.daq.rigFormatRole();
end

function c = formats(varargin)
% format terms by node (the names do not matter: matched by node)
c = cellfun(@(n) struct('node', n, 'name', ''), varargin, 'UniformOutput', false);
end

function t = spike2()
t = struct('node', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', 'name', 'Spike2');
end

function f = stimulusRigFormats()
% reference.txt, stimtimes.txt, verticalblanking.txt, stims.mat, spike2data.smr
f = [formats('EMPTY:0000550', 'EMPTY:0000553', 'EMPTY:0000554', 'EMPTY:0000585'), {spike2()}];
end

function n = nodes(roles)
n = cellfun(@(r) r.node, roles, 'UniformOutput', false);
end
