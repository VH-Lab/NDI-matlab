function missing = variableCensusLinesMissing(out, corpusName)
%VARIABLECENSUSLINESMISSING The lines of the per-slot variable-term census that OUT does not hold.
%
%   MISSING = ndi.unittest.migrate.variableCensusLinesMissing(OUT, CORPUSNAME)
%   reads OUT, the text ndi.unittest.migrate.printVariableCensus printed for
%   CORPUSNAME, and returns a cell array naming each census line that is not
%   there ({} when every line is). It checks that the lines are PRINTED, never
%   what they say: any count, including 0 or a NOT MEASURED cell, passes.
%
%   The lines (DID-matlab tests/+did2/+unittest/+helpers/printVariableTerms.m,
%   DID-matlab #548):
%     - the totals line with its denominator, either
%         --- VARIABLE TERMS IN FINAL DOCUMENTS (<corpus>): <n> document(s), <v> variable(s); ...
%       or, when no variable was read,
%         --- VARIABLE TERMS IN FINAL DOCUMENTS (<corpus>): NOT MEASURED (<n> document(s) walked, 0 variables read) ---
%     - the `per slot: <s> slot(s); denominators first ...` line;
%     - one row per bound `variable` slot, its three denominators (block docs,
%       docs, entries) printed as numbers, for each of the ten slots of
%       [every variable slot measured before required] (Jess Haley,
%       2026-11-30, did-schema did_v2_go_forward_class_audit.md).
%
%   A census that measured nothing (helper not found, destination not read,
%   0 documents walked) prints none of these, so it is reported missing:
%   those runs are not a census ([unmeasured variable slots measured in NDI's
%   runs], did-schema #89).

arguments
    out
    corpusName (1,:) char
end
out = char(out);
missing = {};
c = regexptranslate('escape', corpusName);
totals = ['--- VARIABLE TERMS IN FINAL DOCUMENTS \(' c '\): (\d+ document\(s\), \d+ variable\(s\);' ...
    '|NOT MEASURED \(\d+ document\(s\) walked, 0 variables read\) ---)'];
if isempty(regexp(out, totals, 'once'))
    missing{end+1} = sprintf('the totals line with its denominator for "%s"', corpusName);
end
if isempty(regexp(out, '(^|\n)\s*per slot: \d+ slot\(s\); denominators first', 'once'))
    missing{end+1} = 'the "per slot: <n> slot(s); denominators first" line';
end
slots = slotNames();
for k = 1:numel(slots)
    s = slots{k};
    row = ['(^|\n)\s*' regexptranslate('escape', s) '\s+\d+\s+\d+\s+\d+\s'];
    if isempty(regexp(out, row, 'once'))
        missing{end+1} = sprintf('the row for slot %s with its denominators', s); %#ok<AGROW>
    end
end
end

function s = slotNames()
% The ten bound `variable` slots, as printVariableTerms labels them (the
% eleventh, on `clock_alignment_configuration`, went with that class:
% did-schema [configuration shape removed], Jess Haley, 2026-12-15).
s = { ...
    'statement.variable', ...
    'statement.conditions[].variable', ...
    'directed_relation.conditions[].variable', ...
    'data_body.conditions[].variable', ...
    'data_body.compression.parameters[].variable', ...
    'data.covariates[].variable', ...
    'method.parameters[].variable', ...
    'interaction.method.parameters[].variable', ...
    'migration.method.parameters[].variable', ...
    'relation.method.parameters[].variable'};
end
