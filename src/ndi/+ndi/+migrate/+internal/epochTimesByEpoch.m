function timesOf = epochTimesByEpoch(structs)
%EPOCHTIMESBYEPOCH The epoch times a batch holds, by the epoch they frame.
%
%   TIMESOF = ndi.migrate.internal.epochTimesByEpoch(STRUCTS) reads every
%   `time_reference` in STRUCTS (a cell of document structs) in the time
%   model's shape (ndi.v2.timeClock shape 'new', one `frame_id` epoch) and
%   returns a containers.Map from that epoch's id to a struct array, one
%   entry per time: {id, clock, reading, tol, t0}. `clock` is '' when the
%   clock cannot be read, `tol` is its clock_tolerance in seconds (0 when it
%   has none).
%
%   ndi.migrate.internal.epochAnchorFold looks an epoch's time up here, and
%   ndi.migrate.internal.epochTimeRecheck repeats the same lookup later in
%   the second pass (VH-Lab/NDI-matlab#1446), so the two read the batch the
%   same way. Changes nothing.
%
%   See also ndi.migrate.internal.epochTimeHits,
%            ndi.migrate.internal.epochTimeRecheck.
timesOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(structs)
    b = structs{k};
    if ~isstruct(b) || ~isscalar(b); continue; end
    if ~isfield(b, 'document_class') || ~isstruct(b.document_class) ...
            || ~isfield(b.document_class, 'class_name') ...
            || ~strcmp(char(b.document_class.class_name), 'time_reference')
        continue;
    end
    x = ndi.v2.rootField(b, 'id', []);
    if ~(ischar(x) || (isstring(x) && isscalar(x))) || isempty(x); continue; end
    id = char(x);
    r = ndi.v2.timeClock(b);
    if ~strcmp(r.shape, 'new') || ~isscalar(r.onto); continue; end
    tol = 0;
    ct = ndi.v2.blockOf(b, 'time_reference', 'clock_tolerance', []);   % either layout
    if isstruct(ct) && isfield(ct, 'seconds') && ~isempty(ct.seconds); tol = double(ct.seconds); end
    clk = '';
    if r.ok; clk = r.clock; end
    t0 = [];
    if r.ok; t0 = r.t0; end
    e = struct('id', id, 'clock', clk, 'reading', r.reading, 'tol', tol, 't0', {t0});
    if isKey(timesOf, r.onto{1}); timesOf(r.onto{1}) = [timesOf(r.onto{1}), e];
    else; timesOf(r.onto{1}) = e; end
end
end
