function r = timeOf(container, refDoc, depth, cache)
%TIMEOF A time reference, read and resolved to wall-clock time where it can be.
%
%   R = ndi.v2.timeOf(CONTAINER, REFDOC) returns a struct:
%     kind          'absolute' or 'relative'
%     start, end    datetime (UTC): the instant or interval, resolved through
%                   the referent chain when the reference is relative (NaT
%                   when it cannot be)
%     start_offset, end_offset  seconds from the referent (relative only)
%     relation      the OWL-Time relation to the referent, when given
%     clock         the clock the offsets are on, as its ndi.time.clocktype
%                   string ('dev_local_time'), read by node first, then by
%                   name (ndi.v2.vocabHandle 'clock'; Jess Haley 2026-10-26
%                   [clock terms get nodes]), so it is the same whether the
%                   document stores the node, the label, or the old name
%     referent_id   the document the reference is relative to
%     approximate   true when the start or end is marked approximate
%     tolerance     [minus plus] seconds of the start (NaN when none)
%     end_tolerance [minus plus] seconds of the end (NaN when none)
%     timezone      the zone the source wrote the time in (source_timezone:
%                   an absolute reference's own, a relative one's anchor's)
%     resolved_by   'value', 'offset', 'relation' (the referent's own extent)
%                   or '' (not resolved)
%
%   A relative reference resolves through its referent's own time
%   references (a session's, an epoch's, a statement's), up to 8 levels.
%
%   THE TIME MODEL (did-schema #449, #306; one class, `time_reference`,
%   Jess Haley 2026-11-30 [one time reference class]) is read too:
%     a date-time reading   kind 'absolute'. With `Z` or a named zone it is
%                           an instant: start/end in UTC. Without one it is
%                           local wall-clock time on its frame's clock and is
%                           never converted to UTC on a guess ([a date reading
%                           is an ISO date-time, zone only when known]):
%                           start/end are NaT and local_start/local_end hold
%                           it, unzoned. timezone is the named zone.
%     a seconds reading     kind 'relative', counted from its origin_id, else
%                           its frame ([what a time is measured from]):
%                           referent_id is that document and the offsets are
%                           resolved through its own time; clock is the v1
%                           clock derived from origin and owner
%                           (ndi.v2.timeClock), '' when none applies
%     no reading            kind 'relative', relation the origin_relation's
%                           name ('happens during'), referent_id the frame,
%                           resolved by 'relation' to the frame's extent
%   An entity names no time in the time model ([times are linked from the
%   time, not the epoch]): its own time is the first time framed by it that
%   resolves (one search).
%   Each end is a `time` or `datetime` value cell ([a time's start and end
%   are time or datetime cells], Jess Haley, 2026-12-03): its approximate
%   and tolerance are read as an absolute reference's are.
%   R also has local_start and local_end (unzoned datetime, NaT unless set
%   as above) and clock_owner_id (the time model's, '' otherwise).
%   SPANS ([time filters compare spans], Jess Haley, 2026-12-04): in the time
%   model a reading covers the whole unit it is written to (a minute-precise
%   14:05 is 14:05:00 up to 14:06:00). R.spans is true there, and
%   start_after / end_after (UTC) are the first instant after the start's and
%   the end's unit (did2.build.datetimeReading's `after`); NaT for a seconds
%   reading, which is exact. A time with no reading takes its anchor's.
%   On today's shape spans is false and start_after / end_after are NaT.
%
%   R = ndi.v2.timeOf(CONTAINER, REFDOC, DEPTH, CACHE): CACHE, a
%   containers.Map, holds documents under 'doc:<id>' (ndi.v2.getDocuments
%   fills it) and each referent's resolved anchor under 'anchor:<id>', so a
%   referent shared by many references is read and resolved once
%   (ndi.v2.timesOf).

arguments
    container
    refDoc
    depth = 0
    cache = []
end

p = ndi.v2.props(refDoc);
k = char(p.document_class.class_name);
r = struct('kind', '', 'start', NaT('TimeZone', 'UTC'), 'end', NaT('TimeZone', 'UTC'), ...
    'start_offset', NaN, 'end_offset', NaN, 'relation', '', 'clock', '', 'referent_id', '', ...
    'approximate', false, 'tolerance', [NaN NaN], 'end_tolerance', [NaN NaN], ...
    'timezone', '', 'resolved_by', '', 'local_start', NaT, 'local_end', NaT, ...
    'clock_owner_id', '', 'spans', false, 'start_after', NaT('TimeZone', 'UTC'), ...
    'end_after', NaT('TimeZone', 'UTC'));
if strcmp(k, 'time_reference')
    r = timeModel(container, p, r, depth, cache);
    return;
end
v = ndi.v2.blockOf(p, k, 'value', struct());
if strcmp(k, 'absolute_time_reference')
    r.kind = 'absolute';
    st = getOr(v, 'start', struct());
    r.start = ndi.v2.parseUtc(getOr(st, 'utc', ''));
    r.approximate = logical(getOr(st, 'approximate', false));
    r.tolerance = tol(getOr(st, 'tolerance', []));
    r.timezone = char(getOr(st, 'source_timezone', ''));
    en = endOf(v);
    r.end = ndi.v2.parseUtc(getOr(en, 'utc', ''));
    r.end_tolerance = tol(getOr(en, 'tolerance', []));
    if isempty(r.timezone), r.timezone = char(getOr(en, 'source_timezone', '')); end
    du = getOr(v, 'duration', struct());
    if isnat(r.end) && ~isempty(getOr(du, 'seconds', []))
        r.end = r.start + seconds(double(du.seconds));
    end
    r.approximate = r.approximate || logical(getOr(en, 'approximate', false));
    if ~isnat(r.start), r.resolved_by = 'value'; end
    return;
end
r.kind = 'relative';
r.relation = ndi.v2.termName(getOr(v, 'relation', ''));
r.clock = ndi.v2.vocabHandle('clock', getOr(v, 'clock', ''));   % by node first
ids = ndi.v2.edgeIds(p, 'referent_id');
if ~isempty(ids), r.referent_id = ids{1}; end
st = getOr(v, 'start', struct());
r.start_offset = double(getOr(st, 'seconds', NaN));
r.tolerance = tol(getOr(st, 'tolerance', []));
r.approximate = logical(getOr(st, 'approximate', false));
en = endOf(v);
r.end_offset = double(getOr(en, 'seconds', NaN));
r.end_tolerance = tol(getOr(en, 'tolerance', []));
du = getOr(v, 'duration', struct());
if isnan(r.end_offset) && ~isnan(r.start_offset) && ~isempty(getOr(du, 'seconds', []))
    r.end_offset = r.start_offset + double(du.seconds);
end
if isempty(r.referent_id) || depth >= 8
    return;
end
if isa(cache, 'containers.Map') && isKey(cache, ['anchor:' r.referent_id])
    anchor = cache(['anchor:' r.referent_id]);
else
    ref = docOf(container, r.referent_id, cache);
    if isempty(ref), return; end
    anchor = anchorOf(container, ref, depth, cache);
    if isa(cache, 'containers.Map'), cache(['anchor:' r.referent_id]) = anchor; end
end
if isempty(anchor) || isnat(anchor.start)
    return;
end
r.timezone = anchor.timezone;
if ~isnan(r.start_offset)
    r.start = anchor.start + seconds(r.start_offset);
    if ~isnan(r.end_offset), r.end = anchor.start + seconds(r.end_offset); end
    r.resolved_by = 'offset';
else
    r.start = anchor.start;          % a relation alone: the referent's own extent
    r.end = anchor.end;
    r.resolved_by = 'relation';
    r.approximate = true;
end
end

function r = timeModel(container, p, r, depth, cache)
% the time model's time_reference (see the header)
blk = ndi.v2.blockStruct(p, 'time_reference');
if ~isstruct(blk) || isempty(blk), blk = struct(); end
blk = blk(1);
r.spans = true;
v = getOr(blk, 'value', struct());
st = getOr(v, 'start', struct());
en = endOf(v);
tc = ndi.v2.timeClock(p);
r.clock = tc.clock;
r.clock_owner_id = tc.owner;
r.relation = ndi.v2.termName(getOr(blk, 'origin_relation', ''));
ct = getOr(blk, 'clock_tolerance', struct());
if ~isempty(getOr(ct, 'seconds', [])) && double(ct.seconds) > 0
    r.approximate = true;
    r.tolerance = double(ct.seconds) * [1 1];
    r.end_tolerance = r.tolerance;
end
% [a time's start and end are time or datetime cells] (Jess Haley,
% 2026-12-03): each end is a `time` cell (seconds, ...) or a `datetime` cell
% (datetime, zone, source_value, ...), both with `approximate` and
% `tolerance` {minus, plus}; a cell's own tolerance is read where stated
if ~isempty(getOr(st, 'tolerance', [])), r.tolerance = tol(st.tolerance); end
if ~isempty(getOr(en, 'tolerance', [])), r.end_tolerance = tol(en.tolerance); end
r.approximate = r.approximate || logical(getOr(st, 'approximate', false)) ...
    || logical(getOr(en, 'approximate', false));
if ~isempty(getOr(st, 'datetime', ''))
    r.kind = 'absolute';
    a = did2.build.datetimeReading(st);
    if ~a.ok, return; end
    b = [];
    if ~isempty(getOr(en, 'datetime', '')), b = did2.build.datetimeReading(en); end
    r.timezone = char(getOr(st, 'zone', ''));
    if a.instant
        r.start = datetime(a.first, 'ConvertFrom', 'posixtime', 'TimeZone', 'UTC');
        r.start_after = afterOf(a);
        if ~isempty(b) && b.ok && b.instant
            r.end = datetime(b.first, 'ConvertFrom', 'posixtime', 'TimeZone', 'UTC');
            r.end_after = afterOf(b);
        end
        r.resolved_by = 'value';
    else
        r.local_start = datetime(a.first, 'ConvertFrom', 'posixtime');
        if ~isempty(b) && b.ok && ~b.instant
            r.local_end = datetime(b.first, 'ConvertFrom', 'posixtime');
        end
    end
    return;
end
r.kind = 'relative';
ids = ndi.v2.edgeIds(p, 'origin_id');
if isempty(ids), ids = ndi.v2.edgeIds(p, 'frame_id'); end
if ~isempty(ids), r.referent_id = ids{1}; end
r.start_offset = double(getOr(st, 'seconds', NaN));
r.end_offset = double(getOr(en, 'seconds', NaN));
if ~isempty(r.relation) && ~strcmp(r.relation, 'happens during') && ~isnan(r.start_offset)
    return;   % counted from an origin's end, or back from its start: not resolved here
end
if isempty(r.referent_id) || depth >= 8
    return;
end
if isa(cache, 'containers.Map') && isKey(cache, ['anchor:' r.referent_id])
    anchor = cache(['anchor:' r.referent_id]);
else
    ref = docOf(container, r.referent_id, cache);
    if isempty(ref), return; end
    anchor = anchorOf(container, ref, depth, cache);
    if isa(cache, 'containers.Map'), cache(['anchor:' r.referent_id]) = anchor; end
end
if isempty(anchor) || isnat(anchor.start)
    return;
end
r.timezone = anchor.timezone;
if ~isnan(r.start_offset)
    r.start = anchor.start + seconds(r.start_offset);
    if ~isnan(r.end_offset), r.end = anchor.start + seconds(r.end_offset); end
    r.resolved_by = 'offset';
else
    r.start = anchor.start;
    r.end = anchor.end;
    if isfield(anchor, 'start_after')        % the anchor's spans, when it has them
        r.start_after = anchor.start_after;
        r.end_after = anchor.end_after;
    end
    r.resolved_by = 'relation';
    r.approximate = true;
end
end

function t = afterOf(a)
% the first instant after the unit a datetime reading is written to (UTC)
arguments
    a (1,1) struct
end
t = NaT('TimeZone', 'UTC');
if isfield(a, 'after') && ~isnan(a.after)
    t = datetime(a.after, 'ConvertFrom', 'posixtime', 'TimeZone', 'UTC');
end
end

function a = anchorOf(container, refDoc, depth, cache)
% the referent's own time: its first time reference that resolves
arguments
    container
    refDoc
    depth
    cache
end
a = [];
p = ndi.v2.props(refDoc);
if any(strcmp(ndi.v2.classChain(p), 'time_reference'))
    a = ndi.v2.timeOf(container, refDoc, depth + 1, cache);
    return;
end
ids = ndi.v2.edgeIds(p, 'time_reference_id');
for i = 1:numel(ids)
    d = docOf(container, ids{i}, cache);
    if isempty(d), continue; end
    t = ndi.v2.timeOf(container, d, depth + 1, cache);
    if ~isnat(t.start)
        a = t;
        return;
    end
end
if isempty(ids) && isfield(p, 'depends_on') && isV2Document(p) ...
        && ~any(strcmp(ndi.v2.classChain(p), 'statement'))
    % the time model: an entity names no time; its times are framed by it
    framed = framedTimes(container, did2.document.idOf(p));
    for i = 1:numel(framed)
        t = ndi.v2.timeOf(container, framed{i}, depth + 1, cache);
        if ~isnat(t.start)
            a = t;
            return;
        end
    end
end
end

function tf = isV2Document(p)
% a v2 document (props P): one with a `session_id` edge where the schema
% stores the session; where membership is stated (ndi.v2.sessionIsStated)
% a flat v2 document stores none ([session membership is stated, not
% stored], Jess Haley, 2026-11-30, did-schema did_v2_go_forward_class_audit.md),
% and is told by its flat shape (ndi.v2.isFlatDocument). Asking for the edge
% alone left every flat epoch and session unanchored, so a time counted
% from an epoch never resolved (NDI-matlab No Cloud run 48839080358,
% TestObjectLayer/testDuringAnotherStatement).
tf = ~isempty(ndi.v2.edgeIds(p, 'session_id')) ...
    || (ndi.v2.sessionIsStated() && ndi.v2.isFlatDocument(p));
end

function d = framedTimes(container, id)
% the time model's time_references framed by the document ID
d = {};
try
    if isa(container, 'ndi.session') || isa(container, 'ndi.dataset') || ismethod(container, 'database_search')
        d = container.database_search(ndi.query('', 'isa', 'time_reference', '') & ...
            ndi.query('', 'depends_on', 'frame_id', id));
    end
catch
    d = {};
end
end

function d = docOf(container, id, cache)
% a document by id: from CACHE when it holds it (or held its absence)
arguments
    container
    id {mustBeText}
    cache
end
if isa(cache, 'containers.Map') && isKey(cache, ['doc:' id])
    d = cache(['doc:' id]);
    return;
end
d = ndi.v2.getDocument(container, id);
if isa(cache, 'containers.Map'), cache(['doc:' id]) = d; end
end

function v = getOr(s, name, default)
arguments
    s
    name {mustBeText}
    default
end
v = default;
if isstruct(s) && isfield(s, name) && ~isempty(s(1).(name))
    v = s(1).(name);
end
end

function t = tol(x)
arguments
    x
end
t = [NaN NaN];
if isstruct(x) && ~isempty(x)
    if isfield(x, 'minus') && ~isempty(x.minus), t(1) = double(x.minus); end
    if isfield(x, 'plus') && ~isempty(x.plus), t(2) = double(x.plus); end
end
end

function e = endOf(v)
% the value's `end` cell (a reserved word: a JSON reader may rename it)
arguments
    v
end
e = struct();
for n = {'end', 'xEnd', 'x_end', 'end_'}
    if isstruct(v) && isfield(v, n{1}) && ~isempty(v(1).(n{1}))
        e = v(1).(n{1});
        return;
    end
end
end
