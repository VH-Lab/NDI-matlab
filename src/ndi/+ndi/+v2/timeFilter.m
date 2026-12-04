function [keep, info] = timeFilter(container, docs, filt, tolerant, cache)
%TIMEFILTER Which documents' times meet the time filters in FILT.
%
%   [KEEP, INFO] = ndi.v2.timeFilter(CONTAINER, DOCS, FILT, TOLERANT, CACHE)
%   reads the time references (time_reference_id) of the statement or
%   relation documents DOCS, in batches (ndi.v2.timesOf, CACHE shared), and
%   keeps a document when any of its references meets every time filter in
%   FILT -- a struct with any of:
%
%     at        t           the time covers instant t
%     during    [t1 t2]     the time overlaps the window; a date ('2023-11-16')
%                           or a month ('2023-11') is the whole of it
%     before    t           it ends before t
%     after     t           it starts after t
%     duration  '>=3h'      how long it lasted: > >= < <= and a number with
%                           s, min, h or d (seconds when no unit)
%
%   A time t is a datetime (with a zone, used as is; without one, read in
%   the reference's own zone) or text: '2023-11-16T14:00', '2023-11-16
%   14:00', '2023-11-16' (MATLAB's 'now', 'today', 'yesterday' and
%   'tomorrow' work too); text ending in Z or an offset (+08:00) is that
%   zone, other text is read in the zone the lab wrote the reference in
%   (its source_timezone). A reference whose zone is not recorded cannot be
%   compared with such text, and is counted, not matched.
%
%   TOLERANT (default false): a time also matches when its tolerance makes
%   a match possible (a transfer stated at 14:03 that may have been up to 5
%   min earlier is 'at' 14:00).
%
%   A reference that only orders the time against its anchor ("before the
%   seeding", no offset) is a bound: 'before' and 'after' use it when it
%   decides them; 'at', 'during' and 'duration' cannot, and do not match.
%   In the time model that is a time with an origin and an origin_relation
%   and no reading: BFO:0000063 "precedes" (it ends at or before the
%   origin starts) and BFO:0000062 "preceded by" are bounds, RO:0002092
%   "happens during" is a bound inside its frame.
%
%   SPANS (the time model only; [time filters compare spans], Jess Haley,
%   2026-12-04). A time written at a precision is the span it covers (a
%   minute-precise 14:05 is 14:05:00-14:05:59), widened by its stated
%   tolerance, whether or not TOLERANT is set. A filter holds only when the
%   data support it at that precision:
%     duration  '=3h' when 3 h is inside the possible length; '>3h' / '<3h'
%               only when every possible length is beyond it; '>=3h' when
%               it holds as '=' or '>' (the longest possible length reaches
%               3 h), '<=3h' likewise
%     before    every possible end is before t;  after: every possible
%               start is after t
%     at, during  the possible span covers t / overlaps the window
%   TOLERANT then asks what is possible instead: '>3h' holds when some
%   possible length is over 3 h, 'before' when some possible end is.
%   On today's shape (relative_time_reference / absolute_time_reference) the
%   filters read the stored instants and duration exactly, as before.
%   A reference that cannot be resolved (its anchor not reachable, or with
%   no time of its own) does not match.
%
%   INFO counts what could not be compared: unresolved (references with no
%   time), nozone (text with no zone to read it in), bound (bounds that
%   could not decide), and, for messages, docs (DOCS with no time at all).

arguments
    container
    docs
    filt
    tolerant = false
    cache = []
end

if isempty(tolerant), tolerant = false; end
if ~isa(cache, 'containers.Map'), cache = containers.Map('KeyType', 'char', 'ValueType', 'any'); end
names = intersect({'at', 'during', 'before', 'after', 'duration'}, fieldnames(filt), 'stable');
names = names(cellfun(@(n) ~isempty(filt.(n)), names));
keep = true(1, numel(docs));
info = struct('unresolved', 0, 'nozone', 0, 'bound', 0, 'docs', 0);
if isempty(names), return; end
refs = cell(1, numel(docs));
for i = 1:numel(docs)
    refs{i} = ndi.v2.edgeIds(ndi.v2.props(docs{i}), 'time_reference_id');
end
all_ = unique([refs{:}]);
times = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isempty(all_), times = ndi.v2.timesOf(container, all_, cache); end
for i = 1:numel(docs)
    if isempty(refs{i})
        info.docs = info.docs + 1;
        keep(i) = false;
        continue;
    end
    ok = false;
    for r = 1:numel(refs{i})
        if ~isKey(times, refs{i}{r})
            info.unresolved = info.unresolved + 1;
            continue;
        end
        [m, why] = meets(times(refs{i}{r}), filt, names, tolerant);
        if ~isempty(why), info.(why) = info.(why) + 1; end
        if m, ok = true; break; end
    end
    keep(i) = ok;
end
end

% -------------------------------------------------------------------------

function [m, why] = meets(t, filt, names, tolerant)
% does the one time T meet every filter
arguments
    t
    filt
    names cell
    tolerant
end
m = false; why = '';
if isnat(t.start)
    why = 'unresolved';
    return;
end
if isfield(t, 'spans') && t.spans
    [m, why] = meetsSpans(t, filt, names, tolerant);
    return;
end
isBound = strcmp(t.resolved_by, 'relation');
s = t.start; e = t.end;
if isnat(e), e = s; end
tolS = zeroNaN(t.tolerance); tolE = zeroNaN(t.end_tolerance);
if all(tolE == 0), tolE = tolS; end
if ~tolerant, tolS = [0 0]; tolE = [0 0]; end
for k = 1:numel(names)
    n = names{k};
    switch n
        case 'duration'
            if isBound, why = 'bound'; return; end
            [op, secs] = parseDuration(filt.duration);
            lo = seconds((e - tolE(1)) - (s + tolS(2)));
            hi = seconds((e + tolE(2)) - (s - tolS(1)));
            if ~tolerant, lo = seconds(e - s); hi = lo; end
            if ~any(applyOp([lo hi], secs, op)), return; end
        otherwise
            [q, ok] = queryTime(filt.(n), n, t.timezone);
            if ~ok, why = 'nozone'; return; end
            if isBound
                [decided, yes] = boundDecides(t, n, q);
                if ~decided, why = 'bound'; return; end
                if ~yes, return; end
                continue;
            end
            sLo = s - seconds(tolS(1)); eHi = e + seconds(tolE(2));
            sHi = s + seconds(tolS(2)); eLo = e - seconds(tolE(1));
            switch n
                case 'at',     hit = sLo <= q(1) && q(1) <= eHi;
                case 'during', hit = sLo <= q(2) && eHi >= q(1);
                case 'before', hit = eLo < q(1);
                case 'after',  hit = sHi > q(1);
            end
            if ~hit, return; end
    end
end
m = true;
end

function [m, why] = meetsSpans(t, filt, names, tolerant)
% the time model: each end is the span its precision covers, widened by its
% tolerance ([time filters compare spans], Jess Haley, 2026-12-04)
arguments
    t
    filt
    names cell
    tolerant
end
m = false; why = '';
isBound = strcmp(t.resolved_by, 'relation');
[sMin, sMax, eMin, eMax] = spanOf(t);
for k = 1:numel(names)
    n = names{k};
    switch n
        case 'duration'
            if isBound, why = 'bound'; return; end
            [op, secs] = parseDuration(filt.duration);
            lo = max(0, seconds(eMin - sMax));
            hi = seconds(eMax - sMin);
            if ~spanOp(lo, hi, secs, op, tolerant), return; end
        otherwise
            [q, ok] = queryTime(filt.(n), n, t.timezone);
            if ~ok, why = 'nozone'; return; end
            if isBound
                [decided, yes] = boundDecides(t, n, q);
                if ~decided, why = 'bound'; return; end
                if ~yes, return; end
                continue;
            end
            switch n
                case 'at',     hit = sMin <= q(1) && q(1) <= eMax;
                case 'during', hit = sMin <= q(2) && eMax >= q(1);
                case 'before'
                    if tolerant, hit = eMin < q(1); else, hit = eMax <= q(1); end
                case 'after'
                    if tolerant, hit = sMax > q(1); else, hit = sMin > q(1); end
            end
            if ~hit, return; end
    end
end
m = true;
end

function [sMin, sMax, eMin, eMax] = spanOf(t)
% the earliest and latest possible start and end of the time model's time T:
% each end's unit (start .. start_after), widened by its tolerance. An
% instant (no end) is its start's span; an end with no tolerance of its own
% is exact to its unit.
arguments
    t
end
s = t.start;
sAft = t.start_after;
if isnat(sAft), sAft = s; end
tolS = zeroNaN(t.tolerance);
if isnat(t.end)
    e = s; eAft = sAft; tolE = tolS;
else
    e = t.end;
    eAft = t.end_after;
    if isnat(eAft), eAft = e; end
    tolE = zeroNaN(t.end_tolerance);
end
sMin = s - seconds(tolS(1)); sMax = sAft + seconds(tolS(2));
eMin = e - seconds(tolE(1)); eMax = eAft + seconds(tolE(2));
end

function tf = spanOp(lo, hi, ref, op, tolerant)
% a duration filter on the possible lengths [LO HI]: what the data support
% (every possible length for > and <), or, TOLERANT, what is possible
arguments
    lo
    hi
    ref
    op {mustBeText}
    tolerant
end
if tolerant
    tf = applyOp([lo hi], ref, op);
    return;
end
switch op
    case '>',  tf = lo > ref;
    case '<',  tf = hi < ref;
    case '>=', tf = hi >= ref;        % '=' or '>'
    case '<=', tf = lo <= ref;        % '=' or '<'
    case '=',  tf = lo <= ref && ref <= hi;
end
end

function [decided, yes] = boundDecides(t, n, q)
% a time known only as before / after / within its anchor (t.start, t.end
% are the anchor's): decide 'before' and 'after' when the bound does
arguments
    t
    n {mustBeText}
    q
end
decided = false; yes = false;
rel = lower(t.relation);
aS = t.start; aE = t.end;
if isnat(aE), aE = aS; end
% the time model: the anchor's start covers its unit ([time filters compare
% spans]), so "ended before the anchor began" is decided by its latest start
aSmax = aS;
if isfield(t, 'start_after') && ~isnat(t.start_after), aSmax = t.start_after; end
duringNames = {'during', 'intervalduring', 'intervalin', 'inside', 'intervalstarts', ...
    'intervalfinishes', 'happens during'};
switch n
    case 'before'
        if any(strcmp(rel, {'before', 'intervalbefore', 'intervalmeets', 'meets', 'precedes'}))
            if aSmax <= q(1), decided = true; yes = true; end   % it ended before the anchor began
        elseif any(strcmp(rel, duringNames))
            if aE < q(1), decided = true; yes = true; elseif aS >= q(1), decided = true; end
        elseif any(strcmp(rel, {'after', 'intervalafter', 'intervalmetby', 'metby', 'preceded by'}))
            if aE >= q(1), decided = true; end                  % it began after the anchor ended
        end
    case 'after'
        if any(strcmp(rel, {'after', 'intervalafter', 'intervalmetby', 'metby', 'preceded by'}))
            if aE >= q(1), decided = true; yes = true; end
        elseif any(strcmp(rel, duringNames))
            if aS > q(1), decided = true; yes = true; elseif aE <= q(1), decided = true; end
        elseif any(strcmp(rel, {'before', 'intervalbefore', 'intervalmeets', 'meets', 'precedes'}))
            if aSmax <= q(1), decided = true; end
        end
end
end

function [q, ok] = queryTime(v, n, tz)
% a filter's time(s) as UTC datetimes: q(1) (and q(2) for 'during')
arguments
    v
    n {mustBeText}
    tz
end
ok = true;
if strcmp(n, 'during')
    if iscell(v) && numel(v) == 2
        [a, ok1] = oneTime(v{1}, tz, 'start'); [b, ok2] = oneTime(v{2}, tz, 'end');
    elseif isa(v, 'datetime') && numel(v) == 2
        [a, ok1] = oneTime(v(1), tz, 'start'); [b, ok2] = oneTime(v(2), tz, 'end');
    else
        [a, ok1] = oneTime(v, tz, 'start'); [b, ok2] = oneTime(v, tz, 'end');
    end
    q = [a b]; ok = ok1 && ok2;
else
    [q, ok] = oneTime(v, tz, 'start');
end
end

function [d, ok] = oneTime(v, tz, edge)
% one time as UTC. A date or a month of text is its first (EDGE 'start')
% or last (EDGE 'end') instant.
arguments
    v
    tz
    edge {mustBeText}
end
ok = true;
if isa(v, 'datetime')
    d = v;
    if isempty(d.TimeZone)
        if isempty(tz), ok = false; d = NaT('TimeZone', 'UTC'); return; end
        d.TimeZone = tz;
    end
    d.TimeZone = 'UTC';
    return;
end
v = strtrim(char(v));
zoned = ~isempty(regexp(v, '(Z|[+-]\d\d:?\d\d)$', 'once'));
if ~zoned && isempty(tz)
    ok = false; d = NaT('TimeZone', 'UTC'); return;
end
whole = '';
if ~isempty(regexp(v, '^\d{4}-\d{2}$', 'once')), whole = 'month'; v = [v '-01']; end
if ~isempty(regexp(v, '^\d{4}-\d{2}-\d{2}$', 'once')) && isempty(whole), whole = 'day'; end
if zoned
    z = regexp(v, '(Z|[+-]\d\d:?\d\d)$', 'match', 'once');
    v = strtrim(v(1:end - numel(z)));
    if strcmp(z, 'Z'), zone = 'UTC'; else, zone = z; end
else
    zone = tz;
end
fmts = {'yyyy-MM-dd''T''HH:mm:ss.SSS', 'yyyy-MM-dd''T''HH:mm:ss', 'yyyy-MM-dd''T''HH:mm', ...
    'yyyy-MM-dd HH:mm:ss.SSS', 'yyyy-MM-dd HH:mm:ss', 'yyyy-MM-dd HH:mm', 'yyyy-MM-dd'};
d = NaT;
for k = 1:numel(fmts)
    try
        d = datetime(v, 'InputFormat', fmts{k}, 'TimeZone', zone);
        break;
    catch
    end
end
if isnat(d)
    error('ndi:v2:timeFilter:badTime', ...
        'Cannot read the time ''%s'': use e.g. ''2023-11-16T14:00'', ''2023-11-16'' or a datetime.', v);
end
if strcmp(edge, 'end')
    if strcmp(whole, 'day'), d = d + days(1) - seconds(1e-3); end
    if strcmp(whole, 'month'), d = d + calmonths(1) - seconds(1e-3); end
end
d.TimeZone = 'UTC';
end

function [op, secs] = parseDuration(v)
% '>=3h' -> '>=', 10800
arguments
    v
end
t = regexp(strtrim(char(v)), '^(>=|<=|>|<|=)?\s*([0-9.eE+-]+)\s*([a-zA-Z]*)$', 'tokens', 'once');
if isempty(t) || isnan(str2double(t{2}))
    error('ndi:v2:timeFilter:badDuration', ...
        'Cannot read the duration ''%s'': use e.g. ''>=3h'', ''<30min'', ''>10s''.', char(v));
end
op = t{1};
if isempty(op), op = '='; end
x = str2double(t{2});
switch lower(t{3})
    case {'', 's', 'sec', 'secs', 'second', 'seconds'}, secs = x;
    case {'m', 'min', 'mins', 'minute', 'minutes'}, secs = 60 * x;
    case {'h', 'hr', 'hrs', 'hour', 'hours'}, secs = 3600 * x;
    case {'d', 'day', 'days'}, secs = 86400 * x;
    otherwise
        error('ndi:v2:timeFilter:badDuration', 'Unknown unit ''%s'' in ''%s'': s, min, h or d.', t{3}, char(v));
end
end

function tf = applyOp(vals, ref, op)
% is any of VALS (the possible range, ends inclusive) OP REF
arguments
    vals
    ref
    op {mustBeText}
end
lo = min(vals); hi = max(vals);
switch op
    case '>',  tf = hi > ref;
    case '>=', tf = hi >= ref;
    case '<',  tf = lo < ref;
    case '<=', tf = lo <= ref;
    case '=',  tf = lo <= ref && ref <= hi;
end
end

function t = zeroNaN(t)
arguments
    t
end
t(isnan(t)) = 0;
end
