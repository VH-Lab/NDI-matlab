function report = call(kind, method, where, rows, varargin)
%CALL The create / preview / retract methods of ndi.entity, ndi.statement and ndi.relation.
%
%   REPORT = ndi.v2.writer.call(KIND, METHOD, WHERE, ROWS, ...) is what
%   ndi.entity.create (KIND 'entity', METHOD 'create'), .preview and
%   .retract, and the same methods of ndi.statement and ndi.relation, do
%   ([v2 writer design], Jess Haley, 2026-12-18): one part of KIND
%   (ndi.v2.writer.part), then ndi.v2.writer.run.
%     create   'Mode' update (default; create, or a new version where
%              content changed), or create, or retract
%     preview  the same, with nothing written
%     retract  Mode retract; a reason is required ('Reason', or each row's
%              @reason)
%
%   See also ndi.v2.writer.run, ndi.v2.writer.part.

labels = struct('entity', 'entities', 'statement', 'statements', 'relation', 'relations');
[p, rest] = ndi.v2.writer.part(kind, labels.(kind), rows, varargin{:});
callName = sprintf('ndi.%s.%s', kind, method);
switch method
    case 'create'
        report = ndi.v2.writer.run(where, p, 'Call', callName, rest{:});
    case 'preview'
        report = ndi.v2.writer.run(where, p, 'Call', callName, rest{:}, 'Preview', true);
    case 'retract'
        report = ndi.v2.writer.run(where, p, 'Call', callName, rest{:}, 'Mode', 'retract');
    otherwise
        error('ndi:v2:writer:badMethod', 'No write method "%s".', method);
end
end
