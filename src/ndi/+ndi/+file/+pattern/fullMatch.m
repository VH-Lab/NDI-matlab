function [tf, stem] = fullMatch(subject, pattern)
%FULLMATCH Whether a file's relative path matches a rig file pattern, and its stem.
%
%   [TF, STEM] = ndi.file.pattern.fullMatch(SUBJECT, PATTERN) matches the
%   I-Regexp PATTERN against the whole of SUBJECT, a file's path relative to
%   the session folder written with '/' separators. TF is true when the whole
%   path matches. STEM is the text the pattern's one pair of parentheses
%   matched, or '' when the path does not match or the pattern has no
%   parentheses (ndi.file.pattern.hasStem).
%
%   SUBJECT may be a cell array of paths; TF is then a logical array and STEM
%   a cell array of the same size.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [file patterns are I-Regexp]: "a rig's
%   file name pattern is an I-Regexp (RFC 9485) ... A pattern has at most one
%   pair of parentheses; the text they match is the stem ... Readers: Python
%   `re.fullmatch`; MATLAB `regexp` on `['^(?:' p ')$']`."
%   Decided by Jess Haley, 2026-12-11 [epochs are equal stems]: "a pattern is
%   matched against the file's path relative to the session folder, written
%   with `/` separators (not its base name)."
%
%   The stem is taken from the pattern's own group, never from the 'tokens'
%   of a pattern with no group: MATLAB's regexp returns the whole match as
%   the token when an expression has no tokens.
%
%   See also ndi.file.pattern.hasStem, ndi.file.pattern.stemGroups.

arguments
    subject
    pattern {mustBeTextScalar}
end

% The stem is read from a pattern anchored WITHOUT a wrapping group whenever
% the pattern has no top-level '|': MATLAB's regexp returned an empty token
% for the stem group nested in '^(?:' p ')$' (every stem came back '' in
% MATLAB while Octave returned it: DID-matlab run 48875799432,
% testRigFilePatterns). '^' p '$' matches exactly what '^(?:' p ')$' does
% when p has no top-level alternation; a pattern with one keeps the wrapper.
if hasTopLevelBar(char(pattern))
    rx = ['^(?:' char(pattern) ')$'];
else
    rx = ['^' char(pattern) '$'];
end
grouped = ndi.file.pattern.hasStem(pattern);
if iscell(subject)
    tf = false(size(subject));
    stem = repmat({''}, size(subject));
    for i = 1:numel(subject)
        [tf(i), stem{i}] = matchOne(char(subject{i}), rx, grouped);
    end
else
    [tf, stem] = matchOne(char(subject), rx, grouped);
end
end

function [tf, stem] = matchOne(s, rx, grouped)
stem = '';
[first, tok] = regexp(s, rx, 'start', 'tokens', 'once');
tf = ~isempty(first);
if tf && grouped && ~isempty(tok)
    stem = tok{1};
end
end

function tf = hasTopLevelBar(p)
% whether p holds a '|' outside every group and bracket expression (an
% escaped character is skipped, as hasStem skips it)
tf = false;
depth = 0;
inClass = false;
i = 1;
while i <= numel(p)
    c = p(i);
    if c == '\'
        i = i + 2;
        continue;
    end
    if inClass
        if c == ']'
            inClass = false;
        end
    elseif c == '['
        inClass = true;
        if i < numel(p) && p(i+1) == '^'
            i = i + 1;
        end
    elseif c == '('
        depth = depth + 1;
    elseif c == ')'
        depth = depth - 1;
    elseif c == '|' && depth == 0
        tf = true;
        return;
    end
    i = i + 1;
end
end
