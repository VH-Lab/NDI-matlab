function [term, found] = readerFormatTerm(readerString, options)
%READERFORMATTERM The file-format term of an NDR reader string.
%
%   [TERM, FOUND] = ndi.daq.readerFormatTerm(READERSTRING) is the {node,
%   name} file-format term `acquisition_reader.format` holds on a flat
%   schema for the NDR reader string READERSTRING (compared ignoring case),
%   and FOUND true. With no term for it, TERM is [] and FOUND false.
%
%   ndi.daq.readerFormatTerm(..., 'FileExtension', EXT) names the files'
%   extension ('.mp4'), for a reader that reads several formats (`video`):
%   the format is then the extension's.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-01 [field renames for consistency]:
%   acquisition_reader.reader_string -> format, a file-format term. The
%   table, and the readers with no term yet, are in private/readerFormats.m.
%
%   See also ndi.daq.readerStringOf, ndi.daq.reader/newdocumentV2.

arguments
    readerString {mustBeTextScalar}
    options.FileExtension {mustBeTextScalar} = ''
end

term = [];
found = false;
T = readerFormats();
keys = {lower(char(readerString))};
ext = lower(char(options.FileExtension));
if ~isempty(ext)
    keys{end+1} = regexprep(ext, '^\.', '');
end
for k = 1:numel(keys)
    for t = 1:numel(T)
        if any(strcmp(keys{k}, T(t).readers))
            term = struct('node', T(t).node, 'name', T(t).name);
            found = true;
            return;
        end
    end
end
end
