function r = timeClock(p, handles)
%TIMECLOCK A time reference's v1 clock and [t0 t1], from either time shape.
%
%   R = ndi.v2.timeClock(P) reads P, a time document's properties (struct,
%   ndi.document or did2 document), and returns a struct:
%     ok        true when a clock, t0 and t1 were read
%     shape     'old' (relative_time_reference), 'new' (time_reference, the
%               time model of did-schema #306) or '' (neither)
%     clock     the ndi.time.clocktype string ('dev_local_time')
%     t0, t1    the start and end on that clock, in v1's unit: seconds, or
%               for a date clock the MATLAB datenum v1's epoch table holds
%     onto      the ids the time is onto: today's `referent_id`, the time
%               model's `frame_id`
%     owner     the time model's `clock_owner_id` ('' when none, and for
%               today's shape)
%     reading   true when the time holds a reading (false: a "during" time)
%
%   TODAY'S SHAPE (did-schema main): relative_time_reference.value.clock, by
%   node then name (ndi.v2.vocabHandle 'clock'), start.seconds and end, or
%   start plus duration; a date clock's seconds field already holds v1's
%   datenum (VH-Lab/DID-matlab#567).
%
%   THE TIME MODEL (did-schema #449; Jess Haley, 2026-11-30 [time readings
%   have no clock term]: "The four clock terms stay registered for reading
%   and rebuilding v1 clock types, which readers derive from origin and
%   owner"). The clock is derived as DID-matlab derives it
%   (did2.convert.roundtrip.timeReferenceView; did2.convert.epochTime):
%     seconds, origin the frame (or no origin)   dev_local_time
%                                                ([epoch device-clock reading])
%     seconds, origin the clock's owner          dev_global_time ([what a
%                                                time is measured from])
%     datetime with no zone                      exp_global_time
%     datetime with Z or a named zone            utc
%   A date clock's t0 and t1 are the datenums of the ISO readings
%   (did2.build.datetimeReading), which are exact for a datenum written to
%   microseconds ([a datenum is written to microseconds]: the write is
%   accepted only when it reads back as the same double), so v1's epoch
%   table comes back unchanged ([epoch date clocks fixed in the time-model
%   pass], VH-Lab/DID-matlab#567). An `origin_relation` other than
%   RO:0002092 "happens during" (counting from an origin's end, or back from
%   its start) has no v1 clock and is not read ([origin relations are RO and
%   BFO terms]); a seconds reading from anything else (a session, an
%   interaction) is not read either ([session- and interaction-relative
%   times have no v1 clock]). Neither shape's clock_tolerance changes the
%   clock read, as today.
%
%   AN INTERACTION'S INLINE TIME ([an interaction's time is shared or
%   inline, and names its frame], Jess Haley, 2026-12-10): P may also be an
%   interaction whose time is inline, its own `time_reference` block, the
%   frame, origin and clock owner being the interaction's own edges. It is
%   read as a time_reference document would be (shape 'new', ONTO its
%   `frame_id`), so a reader that finds a document's frame (an epoch's
%   statements, a series' epoch) reads an inline frame as it reads a shared
%   time's. An interaction with a shared time (`time_reference_id`) is not
%   a time: read the time document it names.
%
%   R = ndi.v2.timeClock(P, HANDLES), HANDLES a containers.Map, keeps each
%   stored clock term's handle (today's shape), so many references on few
%   clocks look each up once.
%
%   See also ndi.v2.epochClockOrder, ndi.v2.timeOf.

if nargin < 2
    handles = [];
end
r = struct('ok', false, 'shape', '', 'clock', '', 't0', [], 't1', [], ...
    'onto', {{}}, 'owner', '', 'reading', false);
if isempty(p)
    return;
end
p = ndi.v2.props(p);
if ~isstruct(p) || ~isscalar(p)
    return;
end
old = ndi.v2.blockStruct(p, 'relative_time_reference');   % either layout
if isstruct(old) && ~isempty(old)
    r.shape = 'old';
    r.onto = ndi.v2.edgeIds(p, 'referent_id');
    r = readOld(r, old, handles);
    return;
end
if isNewTime(p)
    blk = ndi.v2.blockStruct(p, 'time_reference');
else
    blk = inlineTime(p);
    if isempty(blk)
        return;
    end
end
r.shape = 'new';
r.onto = ndi.v2.edgeIds(p, 'frame_id');
owner = ndi.v2.edgeIds(p, 'clock_owner_id');
if ~isempty(owner), r.owner = owner{1}; end
r = readNew(r, blk, ndi.v2.edgeIds(p, 'origin_id'));
end

% =====================================================================

function tf = isNewTime(p)
tf = false;
if isfield(p, 'document_class') && isstruct(p.document_class) ...
        && isfield(p.document_class, 'class_name')
    tf = strcmp(char(p.document_class.class_name), 'time_reference');
end
end

function blk = inlineTime(p)
% an interaction's own `time_reference` block, when its time is inline (no
% shared time named), else []
blk = [];
if ~any(strcmp(ndi.v2.classChain(p), 'interaction')) ...
        || ~isempty(ndi.v2.edgeIds(p, 'time_reference_id'))
    return;
end
b = ndi.v2.blockOf(p, 'interaction', 'time_reference', []);   % either layout
if isstruct(b) && ~isempty(b)
    blk = b(1);
end
end

function r = readOld(r, blk, handles)
if ~isfield(blk, 'value') || ~isstruct(blk.value) || isempty(blk.value)
    return;
end
v = blk.value(1);
r.reading = isfield(v, 'start') && ~isempty(v.start);
if ~isfield(v, 'clock') || isempty(v.clock) || ~isfield(v, 'start')
    return;
end
if isa(handles, 'containers.Map')
    key = jsonencode(v.clock);
    if isKey(handles, key)
        clk = handles(key);
    else
        clk = char(ndi.v2.vocabHandle('clock', v.clock));
        handles(key) = clk;   % a handle object: the caller keeps it
    end
else
    clk = char(ndi.v2.vocabHandle('clock', v.clock));
end
t0 = secondsOf(v.start);
if isempty(clk) || isempty(t0)
    return;
end
t1 = [];
if isfield(v, 'end'); t1 = secondsOf(v.end); end
if isempty(t1) && isfield(v, 'duration')
    d = secondsOf(v.duration);
    if ~isempty(d); t1 = t0 + d; end
end
if isempty(t1)
    return;
end
r.clock = clk; r.t0 = t0; r.t1 = t1; r.ok = true;
end

function r = readNew(r, blk, origins)
if ~isstruct(blk) || isempty(blk) || ~isfield(blk, 'value') || ~isstruct(blk.value) ...
        || isempty(blk.value)
    return;
end
blk = blk(1);
% the relation to the origin: only "happens during" has a v1 clock
if isfield(blk, 'origin_relation') && isstruct(blk.origin_relation) && ~isempty(blk.origin_relation)
    rel = blk.origin_relation(1);
    node = ''; name = '';
    if isfield(rel, 'node'); node = char(rel.node); end
    if isfield(rel, 'name'); name = char(rel.name); end
    if ~isempty(node) && ~strcmp(node, 'RO:0002092'); return; end
    if isempty(node) && ~isempty(name) && ~strcmp(name, 'happens during'); return; end
end
v = blk.value;
s = cellOf(v, 'start');
e = cellOf(endOf(v), '');
if isempty(s)
    return;   % a "during" time: no reading, no clock
end
r.reading = true;
if ~isempty(fieldOf(s, 'seconds'))
    if ~isempty(e) && isempty(fieldOf(e, 'seconds')); return; end
    frame = r.onto;
    if isempty(origins) || (isscalar(frame) && strcmp(origins{1}, frame{1}))
        clk = 'dev_local_time';
    elseif ~isempty(r.owner) && strcmp(origins{1}, r.owner)
        clk = 'dev_global_time';
    else
        return;
    end
    t0 = double(fieldOf(s, 'seconds'));
    t1 = t0;
    if ~isempty(e); t1 = double(fieldOf(e, 'seconds')); end
elseif ~isempty(fieldOf(s, 'datetime'))
    if ~isempty(origins); return; end
    a = did2.build.datetimeReading(s);
    if ~a.ok || isnan(a.datenum); return; end
    t0 = a.datenum;
    t1 = t0;
    if ~isempty(e)
        if isempty(fieldOf(e, 'datetime')); return; end
        b = did2.build.datetimeReading(e);
        if ~b.ok || isnan(b.datenum) || b.instant ~= a.instant; return; end
        t1 = b.datenum;
    end
    clk = 'exp_global_time';
    if a.instant; clk = 'utc'; end
else
    return;
end
r.clock = clk; r.t0 = t0; r.t1 = t1; r.ok = true;
end

function c = cellOf(v, name)
c = [];
if isempty(name)
    if isstruct(v) && ~isempty(v); c = v(1); end
    return;
end
if isstruct(v) && isfield(v, name) && isstruct(v(1).(name)) && ~isempty(v(1).(name))
    c = v(1).(name)(1);
end
end

function e = endOf(v)
% the value's `end` cell (a reserved word: a JSON reader may rename it)
e = [];
for n = {'end', 'xEnd', 'x_end', 'end_'}
    if isstruct(v) && isfield(v, n{1}) && isstruct(v(1).(n{1})) && ~isempty(v(1).(n{1}))
        e = v(1).(n{1});
        return;
    end
end
end

function x = fieldOf(c, name)
x = [];
if isstruct(c) && isfield(c, name) && ~isempty(c(1).(name))
    x = c(1).(name);
end
end

function s = secondsOf(x)
s = [];
if isstruct(x) && ~isempty(x) && isfield(x, 'seconds') && ~isempty(x(1).seconds) ...
        && isnumeric(x(1).seconds)
    s = double(x(1).seconds);
end
end
