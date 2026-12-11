classdef uploadOptionsDialog_test < matlab.unittest.TestCase
    % UPLOADOPTIONSDIALOG_TEST - Tests for ndi.gui.nav.uploadOptionsDialog.
    %
    % The static helpers run headless; the window tests build it with
    % 'Visible','off' and never wait for a user.

    methods (TestMethodTeardown)
        function closeStrays(~)
            delete(findall(groot, 'Type', 'figure', 'Tag', 'ndiNavigatorUploadOptions'));
        end
    end

    methods (Static)
        function orgs = organizations()
            orgs = struct('id', {'org1', 'org2'}, 'name', {'Lab One', 'Lab Two'}, ...
                'canUploadDataset', {true, false});
        end

        function s = state()
            s = struct('organizationID', 'org1', 'organizationCanUpload', true, ...
                'remoteDatasetName', 'myds', ...
                'skipMetadataEditorMetadata', true, 'uploadAsNew', false, ...
                'FileUploadStrategy', 'batch', 'Verbose', false);
        end
    end

    methods (Test)
        function testNote(testCase)
            s = testCase.state();
            testCase.verifyEmpty(ndi.gui.nav.uploadOptionsDialog.note(s, false));
            s.organizationCanUpload = false;
            testCase.verifySubstring(ndi.gui.nav.uploadOptionsDialog.note(s, false), 'will be refused');
            testCase.verifySubstring(ndi.gui.nav.uploadOptionsDialog.note(s, true), 'administrator');
        end

        function testWindowForAdministratorKeepsTheMark(testCase)
            orgs = testCase.organizations();
            d = ndi.gui.nav.uploadOptionsDialog('myds', orgs, 'IsAdministrator', true, 'Visible', 'off');
            testCase.addTeardown(@() delete(d.Figure));
            testCase.verifySubstring(d.OrganizationDropDown.Items{2}, 'upload may not be allowed');
            d.OrganizationDropDown.Value = 'org2';
            d.refresh();
            testCase.verifyEqual(char(d.UploadButton.Enable), 'on');
            testCase.verifySubstring(d.MessageLabel.Text, 'administrator');
        end

        function testOrganizationItems(testCase)
            labels = ndi.gui.nav.uploadOptionsDialog.organizationItems(testCase.organizations());
            testCase.verifyEqual(labels{1}, 'Lab One');
            testCase.verifyEqual(labels{2}, 'Lab Two (upload may not be allowed)');
        end

        function testWindowListsEveryOrganization(testCase)
            orgs = testCase.organizations();
            d = ndi.gui.nav.uploadOptionsDialog('myds', orgs, 'Visible', 'off');
            testCase.addTeardown(@() delete(d.Figure));
            testCase.verifyNumElements(d.OrganizationDropDown.Items, 2);
            d.OrganizationDropDown.Value = 'org2';
            d.refresh();
            % it can be chosen; the window only cautions
            testCase.verifyEqual(char(d.UploadButton.Enable), 'on');
            testCase.verifySubstring(d.MessageLabel.Text, 'not allowing dataset upload');
            s = d.state();
            testCase.verifyEqual(s.organizationID, 'org2');
            testCase.verifyFalse(s.organizationCanUpload);
        end

        function testWindowStartsOnAnOrganizationThatAllowsUpload(testCase)
            orgs = testCase.organizations();
            d = ndi.gui.nav.uploadOptionsDialog('myds', orgs([2 1]), 'Visible', 'off');
            testCase.addTeardown(@() delete(d.Figure));
            testCase.verifyEqual(char(d.OrganizationDropDown.Value), 'org1');
        end

        function testProblem(testCase)
            s = testCase.state();
            testCase.verifyEmpty(ndi.gui.nav.uploadOptionsDialog.problem(s));
            s.remoteDatasetName = '  ';
            testCase.verifySubstring(ndi.gui.nav.uploadOptionsDialog.problem(s), 'dataset name');
            s.skipMetadataEditorMetadata = false;
            testCase.verifyEmpty(ndi.gui.nav.uploadOptionsDialog.problem(s));
            s.organizationCanUpload = false;
            testCase.verifyEmpty(ndi.gui.nav.uploadOptionsDialog.problem(s));
            testCase.verifySubstring(ndi.gui.nav.uploadOptionsDialog.note(s), 'not allowing dataset upload');
            s.organizationID = '';
            testCase.verifySubstring(ndi.gui.nav.uploadOptionsDialog.problem(s), 'Choose an organization');
        end

        function testUploadArgumentsSkippingMetadata(testCase)
            args = ndi.gui.nav.uploadOptionsDialog.uploadArguments(testCase.state());
            a = struct(args{:});
            testCase.verifyEqual(a.organizationID, 'org1');
            testCase.verifyTrue(a.skipMetadataEditorMetadata);
            testCase.verifyEqual(a.remoteDatasetName, 'myds');
            testCase.verifyFalse(a.uploadAsNew);
            testCase.verifyEqual(a.FileUploadStrategy, 'batch');
            testCase.verifyFalse(a.Verbose);
        end

        function testUploadArgumentsWithMetadata(testCase)
            s = testCase.state();
            s.skipMetadataEditorMetadata = false;
            args = ndi.gui.nav.uploadOptionsDialog.uploadArguments(s);
            a = struct(args{:});
            testCase.verifyFalse(a.skipMetadataEditorMetadata);
            testCase.verifyFalse(isfield(a, 'remoteDatasetName'));
        end

        function testWindowDefaults(testCase)
            orgs = testCase.organizations();
            d = ndi.gui.nav.uploadOptionsDialog('myds', orgs, 'Visible', 'off');
            testCase.addTeardown(@() delete(d.Figure));
            s = d.state();
            testCase.verifyEqual(s.organizationID, 'org1');
            testCase.verifyEqual(s.remoteDatasetName, 'myds');
            testCase.verifyTrue(s.skipMetadataEditorMetadata);
            testCase.verifyFalse(s.uploadAsNew);
            testCase.verifyEqual(s.FileUploadStrategy, 'batch');
            testCase.verifyFalse(s.Verbose);
            testCase.verifyEqual(char(d.UploadButton.Enable), 'on');
            testCase.verifyEqual(char(d.NameField.Enable), 'on');
        end

        function testWindowNeedsNameWhenSkippingMetadata(testCase)
            d = ndi.gui.nav.uploadOptionsDialog('', testCase.organizations(), 'Visible', 'off');
            testCase.addTeardown(@() delete(d.Figure));
            testCase.verifyEqual(char(d.UploadButton.Enable), 'off');
            d.SkipMetadataCheckBox.Value = false;
            d.refresh();
            testCase.verifyEqual(char(d.UploadButton.Enable), 'on');
            testCase.verifyEqual(char(d.NameField.Enable), 'off');
        end

        function testAcceptAndCancel(testCase)
            d = ndi.gui.nav.uploadOptionsDialog('myds', testCase.organizations(), 'Visible', 'off');
            testCase.addTeardown(@() delete(d.Figure));
            testCase.verifyFalse(d.Accepted);
            d.accept();
            testCase.verifyTrue(d.Accepted);
            d.cancel();
            testCase.verifyFalse(d.Accepted);
        end

        function testNoOrganizationsIsAnError(testCase)
            none = testCase.organizations();
            none = none([]);
            testCase.verifyError(@() ndi.gui.nav.uploadOptionsDialog('myds', none, 'Visible', 'off'), ...
                'NDI:Navigator:NoUploadOrganization');
        end
    end
end
