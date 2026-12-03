function tbl = uncitedCarriesByClass(report)
%UNCITEDCARRIESBYCLASS The carries of a migration report that cite no carry
%   register row, counted by class.
%
%   TBL = ndi.migrate.internal.uncitedCarriesByClass(REPORT)
%
%   REPORT is one migration report (did2.convert.migrationReport 'collect').
%   TBL is a struct array {class, count}, sorted by class, of every class
%   with a carried_as_v1 entry whose `carry` names no `carry-NNN` row; its
%   counts sum to REPORT.counts.carried_citing_no_row. It is the report's own
%   REPORT.counts.carried_citing_no_row_by_class when the report holds it,
%   else it is counted here from REPORT.carried_as_v1 (a DID-matlab from
%   before that count). ([kept epoch-file documents cite carry rows], Jess
%   Haley, 2026-12-02, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/NDI-matlab#1352: the migration report lists uncited carries by
%   class.)

    tbl = struct('class', {}, 'count', {});
    if isfield(report, 'counts') && isstruct(report.counts) ...
            && isfield(report.counts, 'carried_citing_no_row_by_class')
        tbl = report.counts.carried_citing_no_row_by_class;
        return;
    end
    if ~isfield(report, 'carried_as_v1') || isempty(report.carried_as_v1)
        return;
    end
    carried = report.carried_as_v1;
    names = {};
    for k = 1:numel(carried)
        if isempty(regexp(char(carried(k).carry), 'carry-\d{3}', 'once'))
            names{end+1} = char(carried(k).class); %#ok<AGROW>
        end
    end
    if isempty(names)
        return;
    end
    [u, ~, j] = unique(names);
    n = accumarray(j(:), 1);
    for k = 1:numel(u)
        tbl(end+1) = struct('class', u{k}, 'count', n(k)); %#ok<AGROW>
    end
end
