function [className, args, info] = readerClassFor(formatTerm, softwareEntity, options)
%READERCLASSFOR The NDI reader class for a file format, chosen by the program that reads it.
%
%   [CLASSNAME, ARGS, INFO] = ndi.daq.readerClassFor(FORMATTERM, SOFTWAREENTITY)
%   is the NDI class that reads files of the file format FORMATTERM (a
%   {node, name} term; compared by node first, then by name) when the rig
%   says they are read by SOFTWAREENTITY, and the constructor arguments ARGS
%   (a cell: an NDR reader string for the NDR bridges, else {}), so
%   feval(CLASSNAME, ARGS{:}) builds the reader. SOFTWAREENTITY is the
%   software `entity` (an ndi.document, its properties, or its name as text;
%   the version is not read), or '' / [] when the rig names none.
%
%   INFO is a struct: format (the format key), software (the software key,
%   '' when none chose), role, system (the ndi.daq.system subclass a
%   recording reader belongs in), and placeholder (true when the format's
%   term is not approved yet, private/rigStatementTerms.m).
%
%   ndi.daq.readerClassFor(..., 'Role', ROLE): 'recording' (default) asks
%   for an ndi.daq.reader; 'stimulus' for an ndi.daq.metadatareader (a
%   stimulus-parameter file's parser).
%
%   AMBIGUITY. A format more than one program reads (Intan RHD: NDR's
%   ndr.reader.intan_rhd or NDI's ndi.daq.reader.mfdaq.intan) is resolved by
%   the software. With no software, a format with one reader gives it, and a
%   format with several is an error (NDI:daq:readerClassFor:ambiguous).
%   Errors: NDI:daq:readerClassFor:unknownFormat (no row for the format),
%   NDI:daq:readerClassFor:unknownSoftware (the format has rows, none for
%   that program).
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the
%   rig] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414): "NDI chooses the reader class in
%   code from the format and the reading software, and stores no class name
%   as data." The table is private/readerClassTable.m, the terms
%   private/rigStatementTerms.m.
%
%   See also ndi.daq.rigTerm, ndi.daq.rigSetup, ndi.daq.rigSystem.

arguments
    formatTerm
    softwareEntity = ''
    options.Role {mustBeMember(options.Role, {'recording', 'stimulus'})} = 'recording'
end

fmt = ndi.daq.rigTerm('formatKeyOf', formatTerm);
if isempty(fmt)
    error('NDI:daq:readerClassFor:unknownFormat', ...
        'No NDI reader is known for the file format %s.', describe(formatTerm));
end
T = readerClassTable();
rows = T(strcmp({T.format}, fmt) & strcmp({T.role}, options.Role));
if isempty(rows)
    error('NDI:daq:readerClassFor:unknownFormat', ...
        'No NDI %s reader is known for the file format %s.', options.Role, describe(formatTerm));
end
sw = softwareKey(softwareEntity);
if ~isempty(sw)
    pick = rows(strcmp({rows.software}, sw));
    if isempty(pick)
        error('NDI:daq:readerClassFor:unknownSoftware', ...
            'The file format %s has no NDI reader for files read by %s (known: %s).', ...
            describe(formatTerm), softwareName(softwareEntity), strjoin(unique({rows.software}), ', '));
    end
    row = pick(1);
elseif isscalar(rows)
    row = rows;
else
    error('NDI:daq:readerClassFor:ambiguous', ...
        ['The file format %s is read by more than one program (%s); the rig ' ...
         'must name the software that reads its files.'], ...
        describe(formatTerm), strjoin({rows.software}, ', '));
end
className = row.class;
args = row.args;
F = ndi.daq.rigTerm();
k = strcmp({F.formats.key}, fmt);
info = struct('format', fmt, 'software', sw, 'role', row.role, ...
    'system', row.system, 'placeholder', F.formats(k).placeholder);
end

function key = softwareKey(s)
% the software key of the program S names; '' for no program
key = '';
name = softwareName(s);
if isempty(name)
    return;
end
T = ndi.daq.rigTerm();
for k = 1:numel(T.software)
    if any(strcmpi(name, T.software(k).names))
        key = T.software(k).key;
        return;
    end
end
error('NDI:daq:readerClassFor:unknownSoftware', ...
    'No NDI reader is keyed by the software %s.', name);
end

function name = softwareName(s)
name = '';
if isempty(s)
    return;
end
if ischar(s) || (isstring(s) && isscalar(s))
    name = strtrim(char(s));
    return;
end
p = ndi.v2.props(s);
v = ndi.v2.blockOf(p, 'entity', 'name', '');
if isempty(v) && isfield(p, 'base') && isfield(p.base, 'name')
    v = p.base.name;
end
name = strtrim(char(v));
end

function s = describe(t)
if isstruct(t) && ~isempty(t)
    n = ''; m = '';
    if isfield(t, 'node'), n = char(t(1).node); end
    if isfield(t, 'name'), m = char(t(1).name); end
    s = sprintf('%s (%s)', n, m);
else
    s = char(string(t));
end
end
