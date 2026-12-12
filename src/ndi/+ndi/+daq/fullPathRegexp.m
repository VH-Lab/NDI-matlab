function rx = fullPathRegexp(pattern)
%FULLPATHREGEXP A rig file pattern as a regular expression on a file's full path.
%
%   RX = ndi.daq.fullPathRegexp(PATTERN) turns the I-Regexp PATTERN, which
%   matches a file's whole path relative to the session folder with '/'
%   separators, into a MATLAB regular expression that matches the end of
%   the file's full path, with '/' or '\' as separator: '(^|[\\/])(?:' P ')$'
%   where each '/' of PATTERN outside a bracket expression is '[\\/]' and a
%   '/' inside one also admits '\'.
%
%   ndi.daq.metadatareader selects its file with `regexpi` on the epoch's
%   full paths (its tab_separated_file_parameter); this is the expression
%   ndi.daq.rigFromFormats gives it, so that it selects the file kind whose
%   format names the metadata reader. regexpi ignores case where the pattern
%   does not (Proposed, not decided: the metadata reader keeps v1's matcher).
%
%   See also ndi.daq.rigFromFormats.

arguments
    pattern {mustBeTextScalar}
end

p = char(pattern);
out = '';
inClass = false;
i = 1;
while i <= numel(p)
    c = p(i);
    if c == '\' && i < numel(p)
        out = [out p(i:i+1)]; %#ok<AGROW>
        i = i + 2;
        continue;
    end
    if inClass
        if c == ']'
            inClass = false;
            out = [out c]; %#ok<AGROW>
        elseif c == '/'
            out = [out '/\\']; %#ok<AGROW>
        else
            out = [out c]; %#ok<AGROW>
        end
    elseif c == '['
        inClass = true;
        out = [out c]; %#ok<AGROW>
        if i < numel(p) && p(i+1) == '^'
            out = [out '^']; %#ok<AGROW>
            i = i + 1;
        end
    elseif c == '/'
        out = [out '[\\/]']; %#ok<AGROW>
    else
        out = [out c]; %#ok<AGROW>
    end
    i = i + 1;
end
rx = ['(^|[\\/])(?:' out ')$'];
end
