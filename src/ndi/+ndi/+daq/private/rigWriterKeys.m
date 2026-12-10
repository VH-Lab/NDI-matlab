function [key, software, found] = rigWriterKeys(kind, className, args)
%RIGWRITERKEYS The writer's side of readerClassTable: an NDI class -> its table key.
%
%   [FORMATKEY, SOFTWAREKEY, FOUND] = rigWriterKeys('recording', CLASS, ARGS)
%   is the format key (private/rigStatementTerms.m) of the files an NDI
%   reader CLASS built with ARGS (an NDR reader string, compared ignoring
%   case, for the NDR bridges) reads, and the key of the program that reads
%   them ('NDR' or 'NDI'). An NDR reader string the table does not spell is
%   tried through ndi.daq.readerFormatTerm (the EDAM formats).
%   [FORMATKEY, SOFTWAREKEY, FOUND] = rigWriterKeys('stimulus', CLASS) for a
%   metadata reader class.
%   [GROUPINGKEY, ~, FOUND] = rigWriterKeys('grouping', CLASS) for an
%   ndi.file.navigator class.
%   [FORMATKEY, ~, FOUND] = rigWriterKeys('probeMap', CLASS) for an epoch
%   probe map class.
%   FOUND is false (keys '') when the table has no row: the caller refuses,
%   since the class could not be chosen again without it.
%
%   The inverse of ndi.daq.readerClassFor, over the same table
%   (private/readerClassTable.m), so what a writer states is what the read
%   path chooses from. did-schema [DAQ setup is statements about the rig]
%   (Jess Haley, 2026-12-10).

if nargin < 3, args = {}; end
[T, N, P] = readerClassTable();
key = ''; software = ''; found = false;
className = char(className);
switch kind
    case {'recording', 'stimulus'}
        rows = T(strcmp({T.role}, kind) & strcmp({T.class}, className));
        if isempty(rows)
            return;
        end
        if ~isempty(args)
            a = lower(char(string(args{1})));
            hit = arrayfun(@(r) ~isempty(r.args) && strcmpi(r.args{1}, a), rows);
            if ~any(hit)
                % an NDR reader string this table does not spell: its EDAM
                % format, when ndi.daq.readerFormatTerm has one
                [t, ok] = ndi.daq.readerFormatTerm(a);
                if ok
                    k = ndi.daq.rigTerm('formatKeyOf', t);
                    hit = strcmp({rows.format}, k);
                end
            end
            rows = rows(hit);
            if isempty(rows)
                return;
            end
        end
        key = rows(1).format;
        software = rows(1).software;
        found = true;
    case 'grouping'
        k = find(strcmp({N.class}, className), 1);
        if ~isempty(k)
            key = N(k).grouping; found = true;
        end
    case 'probeMap'
        k = find(strcmp({P.class}, className), 1);
        if ~isempty(k)
            key = P(k).format; found = true;
        end
    otherwise
        error('NDI:daq:rigWriterKeys:unknownKind', 'No rig writer key kind "%s".', kind);
end
end
