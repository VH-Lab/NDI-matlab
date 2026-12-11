classdef uploadOptionsDialog < handle
%UPLOADOPTIONSDIALOG Ask for the options of an upload to NDI Cloud.
%
%   [ARGS, OK] = ndi.gui.nav.uploadOptionsDialog.ask(DATASETNAME, ORGANIZATIONS, ...)
%   opens a modal window that shows the options of ndi.cloud.uploadDataset
%   and waits for the user. DATASETNAME is the name offered for the dataset
%   on NDI Cloud. ORGANIZATIONS is a struct array with fields 'id', 'name'
%   and 'canUploadDataset' (see ndi.cloud.internal.getOrganizations): all of
%   the user's organizations. Every one is listed. Those that NDI Cloud
%   lists as not allowing upload are marked "(upload may not be allowed)";
%   they can still be chosen. ndi.cloud.uploadDataset refuses them unless
%   the user is an NDI Cloud administrator, and the window says which
%   applies (see 'IsAdministrator').
%
%   If the user presses "Upload", OK is true and ARGS is a cell array of
%   name/value pairs to pass to ndi.cloud.uploadDataset:
%       [success, id, message] = ndi.cloud.uploadDataset(ds, ARGS{:});
%   If the user cancels or closes the window, OK is false and ARGS is {}.
%
%   The window offers:
%       Organization         - which organization a new dataset is made in
%       Dataset name         - the name of the dataset on NDI Cloud
%       Skip the metadata    - on by default; when off, the name and other
%                              metadata are read from the dataset's
%                              metadata editor documents
%       Upload as new        - make a new cloud dataset even if this one was
%                              uploaded before
%       File upload          - in batches (zip files) or one file at a time
%       Print progress       - print progress in the Command Window
%
%   D = ndi.gui.nav.uploadOptionsDialog(DATASETNAME, ORGANIZATIONS, ...)
%   builds the window without waiting, for example for testing.
%
%   Both forms take the name/value pairs:
%       Parent          - a figure to center the window over. Default [].
%       IsAdministrator - true if the user is an NDI Cloud administrator,
%                         who may upload to any organization. Default false.
%       Visible         - 'on' (default) or 'off'.
%
%   See also: ndi.cloud.uploadDataset, ndi.gui.nav.datasetsPane,
%             ndi.cloud.internal.getOrganizations

    properties (SetAccess = private)
        Organizations                   % struct array with fields id, name, canUploadDataset
        IsAdministrator (1,1) logical = false % the user may upload to any organization
        Figure                          % the uifigure
        OrganizationDropDown            % organization to upload to
        NameField                       % dataset name on NDI Cloud
        SkipMetadataCheckBox            % skip the metadata editor metadata
        UploadAsNewCheckBox             % make a new cloud dataset
        StrategyDropDown                % "batch" or "serial"
        VerboseCheckBox                 % print progress in the Command Window
        MessageLabel                    % says why "Upload" is not available
        UploadButton
        CancelButton
        Accepted (1,1) logical = false  % true once "Upload" was pressed
    end

    methods
        function obj = uploadOptionsDialog(datasetName, organizations, options)
            arguments
                datasetName (1,:) char
                organizations (1,:) struct
                options.Parent = []
                options.IsAdministrator (1,1) logical = false
                options.Visible (1,:) char = 'on'
            end
            if isempty(organizations)
                error('NDI:Navigator:NoUploadOrganization', ...
                    'There is no organization to upload to.');
            end
            obj.Organizations = organizations;
            obj.IsAdministrator = options.IsAdministrator;
            obj.build(datasetName, options.Parent, options.Visible);
            obj.refresh();
        end

        function s = state(obj)
            %STATE The choices now shown in the window, as a struct.
            s = struct( ...
                'organizationID', char(obj.OrganizationDropDown.Value), ...
                'organizationCanUpload', obj.canUpload(char(obj.OrganizationDropDown.Value)), ...
                'remoteDatasetName', strtrim(char(obj.NameField.Value)), ...
                'skipMetadataEditorMetadata', logical(obj.SkipMetadataCheckBox.Value), ...
                'uploadAsNew', logical(obj.UploadAsNewCheckBox.Value), ...
                'FileUploadStrategy', char(obj.StrategyDropDown.Value), ...
                'Verbose', logical(obj.VerboseCheckBox.Value));
        end

        function refresh(obj)
            %REFRESH Enable the name field and the Upload button as the choices allow.
            s = obj.state();
            obj.NameField.Enable = ndi.gui.nav.uploadOptionsDialog.onOff(s.skipMetadataEditorMetadata);
            obj.showMessage(s);
        end

        function showMessage(obj, s)
            %SHOWMESSAGE Show the problem with S (and disable Upload), or its note.
            message = ndi.gui.nav.uploadOptionsDialog.problem(s);
            obj.UploadButton.Enable = ndi.gui.nav.uploadOptionsDialog.onOff(isempty(message));
            if isempty(message)
                message = ndi.gui.nav.uploadOptionsDialog.note(s, obj.IsAdministrator);
            end
            obj.MessageLabel.Text = message;
        end

        function tf = canUpload(obj, organizationID)
            %CANUPLOAD Whether the organization with this id allows upload.
            match = strcmp({obj.Organizations.id}, organizationID);
            tf = any(match) && all([obj.Organizations(match).canUploadDataset]);
        end

        function accept(obj)
            %ACCEPT The "Upload" button: keep the choices and stop waiting.
            if ~isempty(ndi.gui.nav.uploadOptionsDialog.problem(obj.state()))
                return;
            end
            obj.Accepted = true;
            uiresume(obj.Figure);
        end

        function cancel(obj)
            %CANCEL The "Cancel" button or the close box: stop waiting.
            obj.Accepted = false;
            uiresume(obj.Figure);
        end
    end

    methods (Access = private)
        function build(obj, datasetName, parent, visible)
            c = ndi.gui.cloudColors();
            w = 560; h = 350;
            pos = [200 200 w h];
            if ~isempty(parent) && isvalid(parent)
                p = parent.Position;
                pos(1:2) = [p(1) + (p(3) - w)/2, p(2) + (p(4) - h)/2];
            end
            obj.Figure = uifigure('Name', 'Upload to Cloud', ...
                'Position', pos, 'Color', c.offWhite, 'Resize', 'off', ...
                'Visible', visible, 'WindowStyle', 'modal', ...
                'Tag', 'ndiNavigatorUploadOptions', ...
                'CloseRequestFcn', @(~,~) obj.cancel());

            g = uigridlayout(obj.Figure, [8 3]);
            g.RowHeight = {'fit', 'fit', 'fit', 'fit', 'fit', 'fit', '1x', 30};
            g.ColumnWidth = {'fit', '1x', '1x'};
            g.RowSpacing = 10;
            g.Padding = [12 12 12 12];
            g.BackgroundColor = c.offWhite;
            changed = @(~,~) obj.refresh();

            obj.label(g, 1, c, 'Organization:');
            labels = ndi.gui.nav.uploadOptionsDialog.organizationItems(obj.Organizations);
            % start on the first organization that allows upload
            first = find([obj.Organizations.canUploadDataset], 1);
            if isempty(first)
                first = 1;
            end
            obj.OrganizationDropDown = uidropdown(g, 'Items', labels, ...
                'ItemsData', {obj.Organizations.id}, 'Value', obj.Organizations(first).id, ...
                'Tag', 'ndiUploadOrganization', 'ValueChangedFcn', changed);
            obj.OrganizationDropDown.Layout.Row = 1;
            obj.OrganizationDropDown.Layout.Column = [2 3];

            obj.label(g, 2, c, 'Dataset name on NDI Cloud:');
            obj.NameField = uieditfield(g, 'text', 'Value', datasetName, ...
                'Tag', 'ndiUploadDatasetName', 'ValueChangedFcn', changed, ...
                'ValueChangingFcn', @(~, evt) obj.typing(evt.Value));
            obj.NameField.Layout.Row = 2;
            obj.NameField.Layout.Column = [2 3];

            obj.SkipMetadataCheckBox = uicheckbox(g, 'Value', true, ...
                'Text', 'Skip the metadata editor metadata (use only the name above)', ...
                'FontColor', c.darkBlue, 'Tag', 'ndiUploadSkipMetadata', ...
                'ValueChangedFcn', changed);
            obj.SkipMetadataCheckBox.Layout.Row = 3;
            obj.SkipMetadataCheckBox.Layout.Column = [1 3];

            obj.UploadAsNewCheckBox = uicheckbox(g, 'Value', false, ...
                'Text', 'Upload as a new cloud dataset, even if this one was uploaded before', ...
                'FontColor', c.darkBlue, 'Tag', 'ndiUploadAsNew', ...
                'ValueChangedFcn', changed);
            obj.UploadAsNewCheckBox.Layout.Row = 4;
            obj.UploadAsNewCheckBox.Layout.Column = [1 3];

            obj.label(g, 5, c, 'File upload:');
            obj.StrategyDropDown = uidropdown(g, ...
                'Items', {'In batches (zip files; recommended)', 'One file at a time'}, ...
                'ItemsData', {'batch', 'serial'}, 'Value', 'batch', ...
                'Tag', 'ndiUploadStrategy', 'ValueChangedFcn', changed);
            obj.StrategyDropDown.Layout.Row = 5;
            obj.StrategyDropDown.Layout.Column = [2 3];

            obj.VerboseCheckBox = uicheckbox(g, 'Value', false, ...
                'Text', 'Print progress in the Command Window', ...
                'FontColor', c.darkBlue, 'Tag', 'ndiUploadVerbose', ...
                'ValueChangedFcn', changed);
            obj.VerboseCheckBox.Layout.Row = 6;
            obj.VerboseCheckBox.Layout.Column = [1 3];

            obj.MessageLabel = uilabel(g, 'Text', '', 'WordWrap', 'on', ...
                'FontColor', [0.75 0.10 0.10], 'VerticalAlignment', 'bottom');
            obj.MessageLabel.Layout.Row = 7;
            obj.MessageLabel.Layout.Column = [1 3];

            obj.CancelButton = uibutton(g, 'Text', 'Cancel', ...
                'BackgroundColor', c.lightBlue, 'FontColor', c.darkBlue, ...
                'Tag', 'ndiUploadCancel', 'ButtonPushedFcn', @(~,~) obj.cancel());
            obj.CancelButton.Layout.Row = 8;
            obj.CancelButton.Layout.Column = 2;
            obj.UploadButton = uibutton(g, 'Text', 'Upload', ...
                'BackgroundColor', c.darkBlue, 'FontColor', c.white, ...
                'Tag', 'ndiUploadAccept', 'ButtonPushedFcn', @(~,~) obj.accept());
            obj.UploadButton.Layout.Row = 8;
            obj.UploadButton.Layout.Column = 3;
        end

        function label(~, g, row, c, text)
            lbl = uilabel(g, 'Text', text, 'FontWeight', 'bold', 'FontColor', c.darkBlue);
            lbl.Layout.Row = row;
            lbl.Layout.Column = 1;
        end

        function typing(obj, value)
            %TYPING Keep the Upload button in step while the name is typed.
            s = obj.state();
            s.remoteDatasetName = strtrim(char(value));
            obj.showMessage(s);
        end
    end

    methods (Static)
        function [args, ok] = ask(datasetName, organizations, options)
            %ASK Show the window, wait for the user, and return the arguments.
            arguments
                datasetName (1,:) char
                organizations (1,:) struct
                options.Parent = []
                options.IsAdministrator (1,1) logical = false
                options.Visible (1,:) char = 'on'
            end
            args = {};
            ok = false;
            d = ndi.gui.nav.uploadOptionsDialog(datasetName, organizations, ...
                'Parent', options.Parent, 'IsAdministrator', options.IsAdministrator, ...
                'Visible', options.Visible);
            uiwait(d.Figure);
            if isvalid(d.Figure)
                if d.Accepted
                    ok = true;
                    args = ndi.gui.nav.uploadOptionsDialog.uploadArguments(d.state());
                end
                delete(d.Figure);
            end
        end

        function args = uploadArguments(s)
            %UPLOADARGUMENTS Name/value pairs for ndi.cloud.uploadDataset from a state struct.
            %   The dataset name is passed only when the metadata is skipped;
            %   otherwise the name comes from the dataset's metadata.
            args = {'organizationID', s.organizationID, ...
                'skipMetadataEditorMetadata', s.skipMetadataEditorMetadata, ...
                'uploadAsNew', s.uploadAsNew, ...
                'FileUploadStrategy', s.FileUploadStrategy, ...
                'Verbose', s.Verbose};
            if s.skipMetadataEditorMetadata
                args = [args, {'remoteDatasetName', s.remoteDatasetName}];
            end
        end

        function message = problem(s)
            %PROBLEM Why the state S cannot be uploaded, or '' if it can.
            message = '';
            if isempty(s.organizationID)
                message = 'Choose an organization.';
            elseif s.skipMetadataEditorMetadata && isempty(strtrim(s.remoteDatasetName))
                message = 'Enter a dataset name, or turn off "Skip the metadata editor metadata".';
            end
        end

        function message = note(s, isAdministrator)
            %NOTE A caution about the state S that does not prevent the upload, or ''.
            %   ISADMINISTRATOR says whether the user is an NDI Cloud
            %   administrator, who may upload to any organization.
            arguments
                s (1,1) struct
                isAdministrator (1,1) logical = false
            end
            message = '';
            if ~isempty(s.organizationID) && ~s.organizationCanUpload
                message = 'NDI Cloud lists this organization as not allowing dataset upload. ';
                if isAdministrator
                    message = [message 'You are an NDI Cloud administrator, so you can upload to it anyway.'];
                else
                    message = [message 'The upload will be refused.'];
                end
            end
        end

        function labels = organizationItems(organizations)
            %ORGANIZATIONITEMS The list entries for the organizations.
            %   The name of each (see ndi.cloud.ui.dialog.organizationLabels),
            %   followed by "(upload may not be allowed)" where NDI Cloud
            %   lists the organization as not allowing upload.
            labels = ndi.cloud.ui.dialog.organizationLabels( ...
                {organizations.name}, {organizations.id});
            for i = 1:numel(organizations)
                if ~organizations(i).canUploadDataset
                    labels{i} = [labels{i} ' (upload may not be allowed)'];
                end
            end
        end

        function v = onOff(tf)
            %ONOFF 'on' when TF is true, else 'off'.
            if tf
                v = 'on';
            else
                v = 'off';
            end
        end
    end
end
