function [s, n] = restoreCarriedFields(s, fields, prefix)
%RESTORECARRIEDFIELDS Put carried v1 fields back into the v1 struct they came from.
%
%   [S, N] = ndi.migrate.internal.restoreCarriedFields(S, FIELDS, PREFIX)
%   sets, in the v1 struct S being rebuilt, every carried field of FIELDS
%   whose `field` starts with PREFIX, and returns how many it set (N).
%   FIELDS is a migration report's carried fields for one document: a struct
%   array (or cell of structs) with `field` and `value`, as
%   did2.convert.migrationReport('carriedFields', DOCID) returns them, or the
%   `carried_fields` entries of a stored report (did2.convert.migrationRecord)
%   with that document_id, or ndi.migrate.internal.stimulusPresentationToItem's
%   REPORT.carried_fields.
%
%   PREFIX is the path of S in the v1 document:
%     'stimuli.parameters.'   a stimulus's `parameters` (carry-201,
%                             [stimulus parameters by a closed mapping],
%                             Jess Haley, 2026-12-04): the field
%                             'stimuli.parameters.<key>' sets S.<key>; the
%                             field 'stimuli.parameters.dispprefs.<name>'
%                             appends the pair {<name>; value} to the
%                             display preference list S.dispprefs (a
%                             column cell, as jsondecode reads NewStim's
%                             list), after the pairs already rebuilt there
%     'control_stimulus_ids.control_stimulus_id_method.'
%                             a control record's pairing rule (carry-202):
%                             the field '<prefix><key>' sets S.<key>
%   VALUE is set unchanged: the v1 value the migration held, so the v1 key
%   comes back as it was ([one-field carry in the migration report], Jess
%   Haley, 2026-11-19, did-schema did_v2_standing_wiring_plan.md).
%
%   The order of the pairs inside `dispprefs` is not recorded: a carried
%   pair comes after the rebuilt BGpretime / BGposttime pairs. NewStim reads
%   the list by name.
%
%   See also ndi.migrate.internal.stimulusRecipe,
%   ndi.migrate.internal.stimulusPresentationToItem,
%   did2.convert.migrationReport.

arguments
    s (1,1) struct
    fields
    prefix (1,:) char
end

n = 0;
if iscell(fields)
    fields = [fields{:}];
end
if isempty(fields) || ~isstruct(fields)
    return;
end
for k = 1:numel(fields)
    f = char(fields(k).field);
    if ~startsWith(f, prefix)
        continue;
    end
    key = f(numel(prefix) + 1:end);
    value = fields(k).value;
    if startsWith(key, 'dispprefs.')
        name = key(numel('dispprefs.') + 1:end);
        list = {};
        if isfield(s, 'dispprefs') && iscell(s.dispprefs)
            list = s.dispprefs(:);
        end
        s.dispprefs = [list; {name}; {value}];
    else
        s.(key) = value;
    end
    n = n + 1;
end
end
