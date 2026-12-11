function bars = openProgressBars()
% OPENPROGRESSBARS - List the progress bars that are open now
%
% BARS = ndi.setup.conv.vhlab.openProgressBars()
%
% Returns a structure array with one entry for each bar of an
% ndi.gui.component.ProgressBarWindow that is open, whether it is shown in its
% own window or in the progress pane of an NDI navigator. The fields are
% 'app' (the ProgressBarWindow) and 'tag' (the tag of the bar).
%
% Call this before a job that makes progress bars and give the result to
% ndi.setup.conv.vhlab.closeProgressBars afterward, to close only the bars
% that the job made. It never gives an error.
%
% See also: ndi.setup.conv.vhlab.closeProgressBars

    bars = struct('app', {}, 'tag', {});
    apps = {};
    try
        figs = findall(0, 'Type', 'figure', 'Tag', 'progressbar');
        for i = 1:numel(figs)
            a = guidata(figs(i));
            if isa(a, 'ndi.gui.component.ProgressBarWindow') && isvalid(a)
                apps{end+1} = a; %#ok<AGROW>
            end
        end
    catch
    end
    try
        nav = ndi.gui.navigator.findOpen();
        for i = 1:numel(nav)
            pane = nav(i).progressPaneHandle();
            if isempty(pane) || ~isvalid(pane)
                continue;
            end
            a = pane.ActiveApp;
            if ~isempty(a) && isvalid(a)
                apps{end+1} = a; %#ok<AGROW>
            end
        end
    catch
    end
    for i = 1:numel(apps)
        if any(cellfun(@(x) x == apps{i}, apps(1:i-1)))
            continue; % already listed
        end
        try
            b = apps{i}.ProgressBars;
            for j = 1:numel(b)
                if ~strcmpi(b(j).State, 'Closed')
                    bars(end+1) = struct('app', apps{i}, 'tag', char(b(j).Tag)); %#ok<AGROW>
                end
            end
        catch
        end
    end
end
