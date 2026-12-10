function closeProgressBars()
% CLOSEPROGRESSBARS - Close the progress bars that import steps leave open
%
% ndi.setup.conv.vhlab.closeProgressBars()
%
% Several steps of an import (making stimulus documents, ingesting a session)
% show their progress with ndi.gui.component.ProgressBarWindow and leave the
% finished bars on screen. This closes them, wherever they are shown:
%
%   - in their own window (a figure with the tag 'progressbar'), which is
%     deleted;
%   - in the progress pane of an open NDI navigator, which is emptied. The
%     navigator itself is left open.
%
% It does nothing if there are no bars, and never gives an error.

    try
        delete(findall(0, 'Type', 'figure', 'Tag', 'progressbar'));
    catch
    end

    try
        nav = ndi.gui.navigator.findOpen();
        for i = 1:numel(nav)
            pane = nav(i).progressPaneHandle();
            if isempty(pane) || ~isvalid(pane)
                continue;
            end
            app = pane.ActiveApp;
            pane.releaseBars();
            if ~isempty(app) && isvalid(app)
                delete(app);
            end
        end
    catch
    end
end
