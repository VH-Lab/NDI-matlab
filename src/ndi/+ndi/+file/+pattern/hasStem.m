function tf = hasStem(pattern)
%HASSTEM Whether a rig file pattern has its one pair of parentheses (a stem).
%
%   TF = ndi.file.pattern.hasStem(PATTERN) is true when the I-Regexp
%   PATTERN holds a '(' that is not escaped and not inside a bracket
%   expression. Under [file patterns are I-Regexp] (did-schema
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-12-11) a
%   pattern has at most one pair of parentheses, and "A pattern with no
%   parentheses has no stem."
%
%   See also ndi.file.pattern.fullMatch.

arguments
    pattern {mustBeTextScalar}
end

p = char(pattern);
tf = false;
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
        % a ']' right after '[' or '[^' is a member, not the end
        if i < numel(p) && p(i+1) == '^'
            i = i + 1;
        end
    elseif c == '('
        tf = true;
        return;
    end
    i = i + 1;
end
end
