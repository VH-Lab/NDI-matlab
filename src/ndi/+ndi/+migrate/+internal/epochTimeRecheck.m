function r = epochTimeRecheck(structs, lookupRows)
%EPOCHTIMERECHECK The epoch anchor fold's epoch-time lookups, done again now.
%
%   R = ndi.migrate.internal.epochTimeRecheck(STRUCTS, LOOKUPROWS) repeats,
%   on the batch STRUCTS as it is now, each lookup
%   ndi.migrate.internal.epochAnchorFold made (its
%   REPORT.epoch_time_lookup_rows: anchor_id, epoch_document_id, clock,
%   clock_tolerance_seconds, found_id, hits), with the same reading of the
%   batch (ndi.migrate.internal.epochTimesByEpoch) and the same selection
%   (ndi.migrate.internal.epochTimeHits).
%
%   WHY (VH-Lab/NDI-matlab#1446): the fold runs before
%   did2.convert.resolveEpochProbemap, which also writes epoch times
%   (did2.convert.epochTime). A lookup the fold missed that finds exactly
%   one time now, or a lookup the fold found that finds none, several or
%   another time now, is a time written (or removed) after the fold that
%   would have changed what the fold did. ndi.migrate.local runs this just
%   before and just after resolveEpochProbemap and prints both.
%
%   R, every counter defined first (denominator: R.lookups):
%     lookups                      rows re-checked
%     missed                       rows the fold did not find (none or many)
%     missed_now_found             ... that find exactly one time now
%     missed_still_missed          ... that still find none or many
%     found                        rows the fold found
%     found_same                   ... that find the same one time now
%     found_now_other              ... that find one, different, time now
%     found_now_none               ... that find none now
%     found_now_many               ... that find more than one now
%     changed_rows                 the rows whose outcome changed, each
%                                  with `now_id` and `now_hits`
%   lookups = missed + found; missed = missed_now_found +
%   missed_still_missed; found = found_same + found_now_other +
%   found_now_none + found_now_many. Changes nothing.
r = struct('lookups', numel(lookupRows), 'missed', 0, 'missed_now_found', 0, ...
    'missed_still_missed', 0, 'found', 0, 'found_same', 0, ...
    'found_now_other', 0, 'found_now_none', 0, 'found_now_many', 0, ...
    'changed_rows', struct('anchor_id', {}, 'epoch_document_id', {}, ...
        'clock', {}, 'clock_tolerance_seconds', {}, 'found_id', {}, ...
        'hits', {}, 'now_id', {}, 'now_hits', {}));
if isempty(lookupRows)
    return;
end
timesOf = ndi.migrate.internal.epochTimesByEpoch(structs);
for k = 1:numel(lookupRows)
    row = lookupRows(k);
    hit = ndi.migrate.internal.epochTimeHits(timesOf, char(row.epoch_document_id), ...
        char(row.clock), double(row.clock_tolerance_seconds));
    nowId = '';
    if isscalar(hit); nowId = hit{1}; end
    changed = false;
    if isempty(row.found_id)
        r.missed = r.missed + 1;
        if isscalar(hit)
            r.missed_now_found = r.missed_now_found + 1;
            changed = true;
        else
            r.missed_still_missed = r.missed_still_missed + 1;
            changed = numel(hit) ~= row.hits;
        end
    else
        r.found = r.found + 1;
        if isscalar(hit) && strcmp(nowId, row.found_id)
            r.found_same = r.found_same + 1;
        elseif isscalar(hit)
            r.found_now_other = r.found_now_other + 1;
            changed = true;
        elseif isempty(hit)
            r.found_now_none = r.found_now_none + 1;
            changed = true;
        else
            r.found_now_many = r.found_now_many + 1;
            changed = true;
        end
    end
    if changed
        c = row;
        c.now_id = nowId;
        c.now_hits = numel(hit);
        r.changed_rows(end+1) = c;
    end
end
end
