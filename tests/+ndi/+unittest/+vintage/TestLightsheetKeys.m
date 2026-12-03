classdef TestLightsheetKeys < matlab.unittest.TestCase
%TESTLIGHTSHEETKEYS ndi.vintage.lightsheetKeys reads an axis by its term's node first, then its name.
%
%   DID-matlab writes image axes as registered terms: x -> NCIT:C44477
%   "X-Coordinate", y -> NCIT:C44478 "Y-Coordinate", z -> NCIT:C44479
%   "Z-Coordinate", t -> om:Time "time". Documents migrated before carry
%   bare names ('x', 'y', 'z', 'time'). Both spellings must read as the
%   same axes; a name that compares is compared by node first (did-schema
%   CLAUDE.md, "A name that code compares": code compares by node first).
%   Pure: no session, no schema.

    methods (Test)

        function testBareNames(testCase)
            [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                {struct('node', '', 'name', 'time'), struct('node', '', 'name', 'channel'), ...
                 struct('node', '', 'name', 'z'), struct('node', '', 'name', 'y'), ...
                 struct('node', '', 'name', 'x')});
            ndi.unittest.vintage.TestLightsheetKeys.verifyKeys(testCase, ...
                ndi.vintage.lightsheetKeys(d, c));
        end

        function testRegisteredTerms(testCase)
            [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                {struct('node', 'om:Time', 'name', 'time'), struct('node', '', 'name', 'channel'), ...
                 struct('node', 'NCIT:C44479', 'name', 'Z-Coordinate'), ...
                 struct('node', 'NCIT:C44478', 'name', 'Y-Coordinate'), ...
                 struct('node', 'NCIT:C44477', 'name', 'X-Coordinate')});
            ndi.unittest.vintage.TestLightsheetKeys.verifyKeys(testCase, ...
                ndi.vintage.lightsheetKeys(d, c));
        end

        function testTheNodeDecidesOverTheName(testCase)
            % a label that says nothing about the axis: only the node can
            % say which it is (the first-letter fallback would read d, w, h)
            [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                {struct('node', 'om:Time', 'name', 'Time'), struct('node', '', 'name', 'channel'), ...
                 struct('node', 'NCIT:C44479', 'name', 'depth'), ...
                 struct('node', 'NCIT:C44478', 'name', 'height'), ...
                 struct('node', 'NCIT:C44477', 'name', 'width')});
            ndi.unittest.vintage.TestLightsheetKeys.verifyKeys(testCase, ...
                ndi.vintage.lightsheetKeys(d, c));
        end

        function testTheChannelAxisByNode(testCase)
            % [fixture terms F17-F20] F18 (Decided by Jess Haley, 2026-12-01,
            % did-schema did_v2_go_forward_class_audit.md): the channel axis
            % is NCIT:C44170 "Channel" (VH-Lab/DID-matlab#568, axisTerm);
            % the bare name 'channel' (the other tests) is what came before.
            % Under a label that says nothing, only the node says it is `c`.
            for label = {'Channel', 'fluorophore'}
                [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                    {struct('node', 'om:Time', 'name', 'time'), ...
                     struct('node', 'NCIT:C44170', 'name', label{1}), ...
                     struct('node', 'NCIT:C44479', 'name', 'Z-Coordinate'), ...
                     struct('node', 'NCIT:C44478', 'name', 'Y-Coordinate'), ...
                     struct('node', 'NCIT:C44477', 'name', 'X-Coordinate')});
                ndi.unittest.vintage.TestLightsheetKeys.verifyKeys(testCase, ...
                    ndi.vintage.lightsheetKeys(d, c));
            end
        end

        function testTheCovariateIsMatchedByNode(testCase)
            % the dimension and its covariate carry the same node under
            % different labels; a decoy covariate along the same axis comes
            % first, so only a node match picks the right one
            [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                {struct('node', 'om:Time', 'name', 'time'), struct('node', '', 'name', 'channel'), ...
                 struct('node', 'NCIT:C44479', 'name', 'Z-Coordinate'), ...
                 struct('node', 'NCIT:C44478', 'name', 'Y-Coordinate'), ...
                 struct('node', 'NCIT:C44477', 'name', 'X-Coordinate')});
            c{5}.variable = struct('node', 'NCIT:C44477', 'name', 'x');
            decoy = struct('variable', struct('node', 'EMPTY:9999999', 'name', 'X-Coordinate'), ...
                'source_unit', 'micrometer', 'along', 4, ...
                'origin', 0, 'source_origin', 0, ...
                'spacing', 9e-6, 'source_spacing', 9);
            c = [c(1:4), {decoy}, c(5)];
            f = ndi.vintage.lightsheetKeys(d, c);
            testCase.verifyEqual(f.voxel_size(5), 0.5, 'AbsTol', 1e-12, ...
                'the covariate whose variable has the dimension''s node');
        end

        function testChannelNamesAsIdentifierText(testCase)
            % [lightsheet channel names are identifiers] (Jess Haley,
            % 2026-12-03, tracked in VH-Lab/DID-matlab#486): the channel
            % names are a `text` covariate along c, variable NCIT:C25364
            % "Identifier", as DID-matlab jLightsheetAxes writes them since
            % (the other tests hold the name-only `term`s written before);
            % a one-channel list may arrive as a char after a JSON round trip
            [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                {struct('node', 'om:Time', 'name', 'time'), ...
                 struct('node', 'NCIT:C44170', 'name', 'Channel'), ...
                 struct('node', 'NCIT:C44479', 'name', 'Z-Coordinate'), ...
                 struct('node', 'NCIT:C44478', 'name', 'Y-Coordinate'), ...
                 struct('node', 'NCIT:C44477', 'name', 'X-Coordinate')});
            c{2} = struct('variable', struct('node', 'NCIT:C25364', 'name', 'Identifier'), ...
                'along', 1, 'text', {{'GCaMP6s', 'tdTomato'}});
            ndi.unittest.vintage.TestLightsheetKeys.verifyKeys(testCase, ...
                ndi.vintage.lightsheetKeys(d, c));
            d{2}.n = 1;
            c{2}.text = 'GCaMP6s';
            f = ndi.vintage.lightsheetKeys(d, c);
            testCase.verifyEqual(f.channel_names, 'GCaMP6s', 'one channel, its name as a char');
        end

        function testTheOldNumericShapeIsRefused(testCase)
            % did-schema did_v2_numeric_shape_plan.md ([one shape for
            % measured numbers], Jess Haley, 2026-11-17): the writers write
            % origin and spacing as plain numbers beside source_origin and
            % source_spacing (axesWith); data written before holds
            % {value, source_value} blocks, which are refused ([no migrated
            % database is kept], Jess Haley, 2026-11-19)
            [d, c] = ndi.unittest.vintage.TestLightsheetKeys.axesWith( ...
                {struct('node', 'om:Time', 'name', 'time'), struct('node', '', 'name', 'channel'), ...
                 struct('node', 'NCIT:C44479', 'name', 'Z-Coordinate'), ...
                 struct('node', 'NCIT:C44478', 'name', 'Y-Coordinate'), ...
                 struct('node', 'NCIT:C44477', 'name', 'X-Coordinate')});
            testCase.verifyFalse(isstruct(c{3}.spacing), 'the fixture is in the new shape');
            c = cellfun(@blockRegular, c, 'UniformOutput', false);
            testCase.verifyTrue(isstruct(c{3}.spacing), 'the fixture is in the old shape');
            testCase.verifyError(@() ndi.vintage.lightsheetKeys(d, c), ...
                'ndi:v2:oldNumericShapeReMigrate');
        end
    end

    methods (Static)

        function [d, c] = axesWith(terms)
            % t, c, z, y, x of a 1x2x400x2048x2048 volume, voxel 2 x 0.5 x 0.5
            % micrometre, z translated by 10; the dimension terms are TERMS
            % and each covariate's variable is its dimension's term
            n = [1 2 400 2048 2048];
            d = cell(1, 5);
            for a = 1:5
                d{a} = struct('term', terms{a}, 'n', n(a));
            end
            t = struct('variable', terms{1}, ...
                'unit', struct('node', 'UO:0000010', 'name', 'second'), 'along', 0, ...
                'origin', 0, 'spacing', 1);
            ch = struct('variable', terms{2}, 'along', 1, ...
                'term', struct('node', '', 'name', {'GCaMP6s', 'tdTomato'}));
            vox = [2 0.5 0.5];
            origin = [10 0 0];
            space = cell(1, 3);
            for a = 1:3
                space{a} = struct('variable', terms{2 + a}, ...
                    'unit', struct('node', 'UO:0000008', 'name', 'meter'), ...
                    'source_unit', 'micrometer', 'along', 1 + a, ...
                    'origin', origin(a) * 1e-6, 'source_origin', origin(a), ...
                    'spacing', vox(a) * 1e-6, 'source_spacing', vox(a));
            end
            c = [{t, ch}, space];
        end

        function verifyKeys(testCase, f)
            testCase.verifyEqual(f.axes_order, 'tczyx');
            testCase.verifyEqual(f.shape, [1 2 400 2048 2048]);
            testCase.verifyEqual(f.voxel_size, [1 1 2 0.5 0.5], 'AbsTol', 1e-12);
            testCase.verifyEqual(f.translation, [0 0 10 0 0], 'AbsTol', 1e-12);
            testCase.verifyEqual(f.voxel_size_units, 'micrometer');
            testCase.verifyEqual(f.channel_names, 'GCaMP6s,tdTomato');
        end
    end
end

function c = blockRegular(c)
% an axis covariate in the old numeric shape: origin and spacing as
% {value, source_value} blocks
for n = {'origin', 'spacing'}
    name = n{1};
    if isfield(c, name) && ~isstruct(c.(name))
        b = struct('value', c.(name));
        src = ['source_' name];
        if isfield(c, src)
            b.source_value = c.(src);
            c = rmfield(c, src);
        end
        c = rmfield(c, name);
        c.(name) = b;
    end
end
end
