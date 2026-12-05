function d = utcReference(t0, tz, sid, options)
%UTCREFERENCE An absolute (UTC) time reference from a source's wall-clock time.
%
%   D = ndi.setup.V2.utcReference(T0, TZ, SID) builds a `time_reference`
%   (did2.build.timeReference) for the wall-clock datetime T0, read in the
%   IANA time zone TZ ('America/New_York', 'UTC'), in the session SID. A T0
%   that already carries a time zone is first expressed in TZ. The shape is
%   the time model's (below).
%
%   Options:
%     'Format'       the precision the source wrote T0 at, as a datetime
%                    format: the start is T0 in it, so a hand-written
%                    time to the minute is never given seconds it did not
%                    have (default 'yyyy-MM-dd''T''HH:mm:ss')
%     'SourceText'   the source's own text for T0 ('' = use 'Format'; see
%                    value.start below)
%     'Tolerance'    [minus plus] seconds: the time is approximate within
%                    it; [] = exact (the default). 'estimated' = approximate
%                    with NO known bound (a time the source filled in by rule).
%                    A hand-written time to the minute is [60 60].
%     'End'          the wall-clock end of a WINDOW from T0 (default NaT: an
%                    instant)
%     'EndFormat'    'Format' for the end (default: 'Format')
%     'EndTolerance' 'Tolerance' for the end
%     'Duration'     seconds, for an instant with a known length and no end
%                    time (a recording's start and its length); ignored
%                    with 'End'
%
%     'Frame'        the id of the entity the time belongs to (an epoch, the
%                    session); '' (the default) = none
%
%   This is the Haley import's rule (decisions #54d, #87), made public for
%   every v2 import: ndi.setup.conv.haley and ndi.setup.conv.template both
%   build their absolute times here.
%
%   THE TIME MODEL (did-schema #306), which did-schema main declares ([each
%   time writer writes the new shape], Jess Haley, 2026-12-02). The old
%   absolute_time_reference shape is no longer written (VH-Lab/DID-matlab#608):
%     value.start.datetime  T0 as the source wrote it: 'SourceText' when it is
%                           ISO 8601, else T0 in 'Format', never padded
%                           ([date-time written at source precision])
%     value.start.zone      TZ, the named zone ([a date reading is an ISO
%                           date-time, zone only when known])
%     value.end             'End' in 'EndFormat'; or, with 'Duration', T0 +
%                           the duration at T0's precision, rounded outward
%                           ([a duration becomes an end rounded outward],
%                           Jess Haley, 2026-12-03); no duration is stored
%     frame_id, origin_relation
%                           with 'Frame': that entity, and RO:0002092
%                           "happens during"; without one, neither ([a bare
%                           date-time has no frame and no origin relation])
%     value.start.tolerance, .approximate
%                           'Tolerance' (or 'estimated': approximate with no
%                           bound); value.end the same from 'EndTolerance'
%     value.start.source_value
%                           'SourceText' when it is not ISO 8601; the
%                           datetime is then T0 in 'Format'
%   A reading's tolerance and its source text go in its datetime cell ([a
%   time's start and end are time or datetime cells], Jess Haley,
%   2026-12-03), through did2.build.timeReference's per-end options.
%
%   See also did2.build.timeReference, did2.convert.timeModel.

arguments
    t0 (1,1) datetime
    tz {mustBeTextScalar, mustBeNonzeroLengthText}
    sid {mustBeTextScalar}
    options.Format {mustBeTextScalar} = 'yyyy-MM-dd''T''HH:mm:ss'
    options.SourceText {mustBeTextScalar} = ''
    options.Tolerance = []
    options.End (1,1) datetime = NaT
    options.EndFormat {mustBeTextScalar} = ''
    options.EndTolerance = []
    options.Duration = []
    options.Frame {mustBeTextScalar} = ''
end
d = timeModelReference(t0, char(tz), char(sid), options);
end

function d = timeModelReference(t0, tz, sid, options)
% the time model's shape (see the help)
arguments
    t0 (1,1) datetime
    tz (1,:) char
    sid (1,:) char
    options (1,1) struct
end
t0 = wallClock(t0, tz);
fmt = char(options.Format);
sourceText = char(options.SourceText);
startText = char(t0, fmt);
args = {};
if ~isempty(sourceText)
    if isIso(sourceText)
        startText = sourceText;     % the ISO source text is the reading
    else
        args = {'StartSourceValue', sourceText};   % kept beside the reading
    end
end
args = [args, readingBound('Start', options.Tolerance)];
args = [{'StartDatetime', startText, 'Zone', tz, 'SessionId', sid}, args];
t1 = options.End;
if ~isnat(t1)
    fmt1 = char(options.EndFormat);
    if isempty(fmt1), fmt1 = fmt; end
    args = [args, {'EndDatetime', char(wallClock(t1, tz), fmt1)}, ...
        readingBound('End', options.EndTolerance)];
elseif ~isempty(options.Duration)
    args = [args, {'EndDatetime', outwardEnd(t0, options.Duration, tz, precisionOf(startText))}];
end
if ~isempty(options.Frame)
    args = [args, {'Frame', char(options.Frame), ...
        'OriginRelation', did2.convert.originRelation('within')}];
end
d = did2.build.timeReference(args{:});
end

function args = readingBound(which, tol)
% a reading's tolerance as did2.build.timeReference's per-end options
% (WHICH = 'Start' or 'End'): [minus plus] seconds, or 'estimated'
% (approximate, bound unknown); [] = exact, nothing written
arguments
    which (1,:) char
    tol
end
[approx, tol] = bound(tol);
args = {};
if ~isempty(tol)
    args = {[which 'Tolerance'], double(tol)};
elseif approx
    args = {[which 'Approximate'], true};
end
end

function tf = isIso(s)
% an ISO 8601 date or local date-time, at any precision
arguments
    s (1,:) char
end
tf = ~isempty(regexp(s, ...
    '^\d{4}-\d{2}-\d{2}(T\d{2}(:\d{2}(:\d{2}(\.\d+)?)?)?)?$', 'once'));
end

function p = precisionOf(s)
% the precision an ISO text is written at: 'day', 'hour', 'minute', 'second',
% or the number of decimal places of its seconds
arguments
    s (1,:) char
end
tok = regexp(s, '\.(\d+)$', 'tokens', 'once');
if ~isempty(tok)
    p = numel(tok{1});
elseif ~isempty(regexp(s, 'T\d{2}:\d{2}:\d{2}$', 'once'))
    p = 'second';
elseif ~isempty(regexp(s, 'T\d{2}:\d{2}$', 'once'))
    p = 'minute';
elseif ~isempty(regexp(s, 'T\d{2}$', 'once'))
    p = 'hour';
else
    p = 'day';
end
end

function txt = outwardEnd(t0, dur, tz, p)
% T0 + DUR seconds (elapsed, read in TZ), written at precision P and rounded
% outward, i.e. up to the next unit unless already on one ([a duration
% becomes an end rounded outward])
arguments
    t0 (1,1) datetime
    dur (1,1) double
    tz (1,:) char
    p
end
a = t0;
a.TimeZone = tz;
e = a + seconds(dur);
if isnumeric(p)
    whole = dateshift(e, 'start', 'second');
    frac = seconds(e - whole);
    q = ceil(round(frac * 10^p, 6)) / 10^p;   % round() absorbs float noise
    e = whole + seconds(q);
    fmt = ['yyyy-MM-dd''T''HH:mm:ss.' repmat('S', 1, p)];
else
    s = dateshift(e, 'start', p);
    if s < e
        s = dateshift(e, 'start', p, 'next');
    end
    e = s;
    switch p
        case 'second', fmt = 'yyyy-MM-dd''T''HH:mm:ss';
        case 'minute', fmt = 'yyyy-MM-dd''T''HH:mm';
        case 'hour',   fmt = 'yyyy-MM-dd''T''HH';
        otherwise,     fmt = 'yyyy-MM-dd';
    end
end
e.TimeZone = tz;          % the wall clock in TZ, as the start is written
txt = char(e, fmt);
end

function t = wallClock(t, tz)
% the wall-clock time with no zone attached; one that carries a zone is
% first expressed in TZ
arguments
    t (1,1) datetime
    tz (1,:) char
end
if ~isempty(t.TimeZone)
    t.TimeZone = tz;
    t.TimeZone = '';
end
end

function [approx, tol] = bound(tol)
arguments
    tol
end
if ischar(tol) || isstring(tol)     % 'estimated': approximate, bound unknown
    approx = true;
    tol = [];
else
    approx = ~isempty(tol);
end
end
