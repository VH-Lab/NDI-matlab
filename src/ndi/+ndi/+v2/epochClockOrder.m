function idx = epochClockOrder(names)
%EPOCHCLOCKORDER The order a migrated epoch's clocks are rebuilt in.
%
%   IDX = ndi.v2.epochClockOrder(NAMES) is the permutation that puts NAMES
%   (a cellstr of ndi.time.clocktype strings) in the order NDI rebuilds a v1
%   epoch_clock list from the time model's epoch times, which record no
%   position (did-schema #306).
%
%   Decided by Jess Haley, 2026-12-03 (T6, [an epoch's main clock is its
%   seconds clock]): no clock position is written; readers rebuild v1's
%   epoch_clock with dev_local_time first and the others in a fixed order,
%   matching DID-matlab's (did2.convert.epochClockOrder, VH-Lab/DID-matlab
%   #587): the device's own clocks (dev_local_time, then dev_global_time),
%   then the experiment's (exp_global_time), then wall time (utc); an
%   approx_ clock follows its exact clock; any other name comes last,
%   alphabetically. Kept here, the same table, so NDI reads the same order
%   whichever DID-matlab is installed; ndi.unittest.vintage.TestTimeModelRead
%   checks the two agree where DID-matlab has it.

ranks = {'dev_local_time', 'approx_dev_local_time', 'dev_global_time', ...
    'approx_dev_global_time', 'exp_global_time', 'approx_exp_global_time', ...
    'utc', 'approx_utc'};
names = reshape(cellstr(names), 1, []);
key = zeros(1, numel(names));
for k = 1:numel(names)
    r = find(strcmp(ranks, names{k}), 1);
    if isempty(r); r = numel(ranks) + 1; end
    key(k) = r;
end
[~, alpha] = sort(names);
pos = zeros(1, numel(names));
pos(alpha) = 1:numel(names);
[~, idx] = sortrows([key(:), pos(:)]);
idx = reshape(idx, 1, []);
end
