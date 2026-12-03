function [clocks, t0t1] = epochClockList(ids, info, used, devices)
%EPOCHCLOCKLIST An epoch's v1 clock list and t0_t1, from its time references.
%
%   [CLOCKS, T0T1] = epochClockList(IDS, INFO, USED, DEVICES). IDS (cellstr)
%   are the time references onto the epoch, in database order; INFO a struct
%   array, one per id, with fields ok, clock, t0, t1, owner and isnew (as
%   ndi.v2.timeClock reads them); USED the `time_reference_id` targets of the
%   reader's recordings of the epoch, in the order they name them; DEVICES
%   the device entity ids of the reader's acquisition systems (their
%   `device_id`). CLOCKS is a cellstr of clock handles and T0T1 a cell of
%   [t0 t1], each clock once.
%
%   TODAY'S SHAPE (relative_time_reference): the recordings' references in
%   the order they name them (v1's clock order), then the rest, in database
%   order (private/anchorOrder).
%
%   THE TIME MODEL (time_reference; did-schema #449). The recordings name
%   one time, the epoch's "during" time ([an interaction has one time]), and
%   the epoch names none ([times are linked from the time, not the epoch]),
%   so neither the order nor the system is read from edges:
%     WHOSE: Decided by Jess Haley, 2026-12-03 (T7, [every epoch clock time
%       names its system's device]): every epoch clock time names its
%       acquisition system's device as clock_owner_id; an untied epoch,
%       with no system, has no owner. The epoch's clocks for this reader are
%       its times whose owner is one of DEVICES; when there are none, its
%       times with no owner (an untied epoch, or data migrated before the
%       owners were written).
%     ORDER: Decided by Jess Haley, 2026-12-03 (T6, [an epoch's main clock
%       is its seconds clock]): no position is written; v1's epoch_clock is
%       rebuilt with dev_local_time first and the others in a fixed order
%       (ndi.v2.epochClockOrder, DID-matlab's order).
%   An epoch whose references are of both shapes reads each as above, today's
%   first.

clocks = {};
t0t1 = {};
if isempty(ids)
    return;
end
ids = reshape(cellstr(ids), 1, []);
isNew = [info.isnew];
% today's shape
oldAt = find(~isNew);
for k = oldAt(anchorOrder(ids(oldAt), used))
    if info(k).ok && ~any(strcmp(clocks, info(k).clock))
        clocks{end+1} = info(k).clock; %#ok<AGROW>
        t0t1{end+1} = [info(k).t0 info(k).t1]; %#ok<AGROW>
    end
end
% the time model
newAt = find(isNew & [info.ok]);
if isempty(newAt)
    return;
end
owners = {info(newAt).owner};
mine = newAt(ismember(owners, cellstr(devices)) & ~cellfun(@isempty, owners));
if isempty(mine)
    mine = newAt(cellfun(@isempty, owners));
end
names = {info(mine).clock};
mine = mine(ndi.v2.epochClockOrder(names));
for k = mine
    if ~any(strcmp(clocks, info(k).clock))
        clocks{end+1} = info(k).clock; %#ok<AGROW>
        t0t1{end+1} = [info(k).t0 info(k).t1]; %#ok<AGROW>
    end
end
end
