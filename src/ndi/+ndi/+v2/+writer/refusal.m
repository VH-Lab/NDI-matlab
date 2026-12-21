function r = refusal(part, row, sheet, column, value, code, sentence, hint, reason, fixes)
%REFUSAL One entry of a v2 writer report's `refusals`, every field present.
%
%   R = ndi.v2.writer.refusal() is an empty refusal list (0x0).
%   R = ndi.v2.writer.refusal(PART, ROW, SHEET, COLUMN, VALUE, CODE, SENTENCE)
%   is one refusal with no hint.
%   R = ndi.v2.writer.refusal(..., HINT, REASON, FIXES) is a binding
%   refusal with its hint ([a refusal hints at its kind], Jess Haley,
%   2026-12-21: "The person decides whether a refusal is a row to change or
%   a change to stage, and nothing is staged by a refusal. Each binding
%   refusal carries a hint from checks the code can make ... Each refusal
%   still lists both fixes"):
%     hint    'likely error' (the row is probably wrong), 'likely gap' (the
%             registry probably lacks it), 'can''t tell', or 'another
%             variable' (a new value kind: a better-fitting or new variable)
%     reason  the check the hint rests on, in words
%     fixes   struct: `row` (how to change the row) and `stage` (what to
%             stage instead)
%   A refusal that is not about a binding has hint '' and empty fixes.
%
%   Plain data, the same in any language.
%
%   See also ndi.v2.writer.plan, ndi.v2.writer.stagedBindings.

if nargin == 0
    r = struct('part', {}, 'row', {}, 'sheet', {}, 'column', {}, 'value', {}, 'code', {}, ...
        'sentence', {}, 'hint', {}, 'hint_reason', {}, 'fixes', {});
    return;
end
if nargin < 8
    hint = '';
    reason = '';
    fixes = struct('row', '', 'stage', '');
end
r = struct('part', char(part), 'row', double(row), 'sheet', char(sheet), 'column', char(column), ...
    'value', char(value), 'code', char(code), 'sentence', char(sentence), 'hint', char(hint), ...
    'hint_reason', char(reason), 'fixes', fixes);
end
