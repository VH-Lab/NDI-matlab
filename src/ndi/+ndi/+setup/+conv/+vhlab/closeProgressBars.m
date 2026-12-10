function numClosed = closeProgressBars(before)
% CLOSEPROGRESSBARS - Close the progress bars that a job made, leaving all others
%
% NUMCLOSED = ndi.setup.conv.vhlab.closeProgressBars(BEFORE)
%
% Several steps of an import (making stimulus documents, ingesting a session)
% show their progress with ndi.gui.component.ProgressBarWindow and leave the
% finished bars on screen, in their own window or in the progress pane of an
% open NDI navigator.
%
% BEFORE is the list of bars that were open before the job started, from
% ndi.setup.conv.vhlab.openProgressBars. This function removes every bar that
% is open now and is not in BEFORE, so the bars of other programs stay. A
% window, or the navigator's pane, closes by itself when its last bar goes.
% The navigator is never closed.
%
% If BEFORE is not given, no bar counts as someone else's and all are closed.
%
% NUMCLOSED is the number of bars that were removed. This function never
% gives an error.
%
% Example:
%   before = ndi.setup.conv.vhlab.openProgressBars();
%   S.ingest();
%   ndi.setup.conv.vhlab.closeProgressBars(before);
%
% See also: ndi.setup.conv.vhlab.openProgressBars

    arguments
        before struct = struct('app', {}, 'tag', {})
    end

    numClosed = 0;
    current = ndi.setup.conv.vhlab.openProgressBars();
    % a bar that is removed before it is complete gives this warning
    oldState = warning('off', 'ProgressBarWindow:BarRemoved');
    restore = onCleanup(@() warning(oldState));
    for i = 1:numel(current)
        app = current(i).app;
        wasThere = false;
        for j = 1:numel(before)
            if isvalid(before(j).app) && before(j).app == app && strcmp(before(j).tag, current(i).tag)
                wasThere = true;
                break;
            end
        end
        if wasThere
            continue;
        end
        try
            if ~isvalid(app) % its last bar went and it closed itself
                continue;
            end
            b = app.ProgressBars;
            index = find(strcmp({b.Tag}, current(i).tag) & ~strcmpi({b.State}, 'Closed'), 1);
            if ~isempty(index)
                app.removeBar(index);
                numClosed = numClosed + 1;
            end
        catch
        end
    end
end
