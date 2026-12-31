function [doc, report] = probeDocument(probe, varargin)
%PROBEDOCUMENT Write a new probe of a v2 session as the v2 writer writes it, and return its entity.
%
%   [DOC, REPORT] = ndi.v2.writer.probeDocument(PROBE) writes the probe
%   PROBE (an ndi.probe of a session whose database is v2,
%   ndi.session/writesV2) into its session in its final v2 shape, with one
%   ndi.v2.batch call: its device entity and "Equipment Type"
%   assertion (ndi.v2.writer.probeParts; [the makers are row builders],
%   Jess Haley, 2026-12-31; [ingest writes v2 directly], Jess Haley,
%   2026-11-17: "in a v2 session, NDI's code that adds a new probe ... writes
%   the final v2 shapes directly ... no v1 document is written into a v2
%   session"; VH-Lab/NDI-matlab#1264, #1270). DOC is the entity, an
%   ndi.document. The writer finds the probe by its key (the session and
%   '<name> | <reference>'): a probe the session already holds is returned
%   as stored and nothing is written; a new one is committed (Mode create).
%   ndi.element/newdocument calls it.
%
%   A probe whose type has no decided device kind (did2.convert.
%   elementDeviceKind) is not a probe device: DOC is [] and nothing is
%   written, and the caller writes it as it does today, a v1 `element`
%   carried in the v2 session, as migration carries such an element whole
%   (DID-matlab +migrators_j/element.m, carry-063). Any other refusal is an
%   error (ndi:v2:writer:probeRefused), with the writer's sentences.
%
%   The probe's subject is not on the probe: it is the subject of the
%   recording observations made with it ([no observes relation in v2],
%   Jess Haley, 2026-11-26), which epoch sync writes
%   (ndi.v2.writer.epochSync).
%
%   Options: 'By' (default the writer's).
%
%   See also ndi.v2.writer.probeParts, ndi.element/newdocument,
%   ndi.v2.writer.epochSync.

p = inputParser;
p.addParameter('By', '');
p.parse(varargin{:});
S = probe.session;
doc = [];
row = struct('session', char(S.reference), 'name', probe.name, 'reference', probe.reference, ...
    'type', probe.type);
[rows, report] = ndi.v2.writer.probeParts(row);
if ~isempty(report.refusals)
    if all(strcmp({report.refusals.code}, 'no device kind'))
        return;
    end
    error('ndi:v2:writer:probeRefused', 'The probe "%s" is not written: %s', probe.name, ...
        strjoin({report.refusals.sentence}, ' '));
end
% planned first: a probe the session already holds (by its key) is
% returned as it is stored, never rewritten; a new one is committed with
% Mode create (Builder's choice)
plan = ndi.v2.batch(S, rows, 'Preview', true);
if ~isempty(plan.refusals)
    error('ndi:v2:writer:probeRefused', 'The probe "%s" is not written: %s', probe.name, ...
        strjoin({plan.refusals.sentence}, ' '));
end
dev = plan.per_row(strcmp({plan.per_row.part}, 'entities'));
if strcmp(dev(1).outcome, 'create')
    args = {'Mode', 'create'};
    if ~isempty(p.Results.By), args = [args, {'By', p.Results.By}]; end
    r = ndi.v2.batch(S, rows, args{:});
    if ~isempty(r.refusals)
        error('ndi:v2:writer:probeRefused', 'The probe "%s" is not written: %s', probe.name, ...
            strjoin({r.refusals.sentence}, ' '));
    end
    dev = r.per_row(strcmp({r.per_row.part}, 'entities'));
end
doc = S.database_read_id(char(dev(1).id));
if iscell(doc)
    doc = doc{1};
end
end
