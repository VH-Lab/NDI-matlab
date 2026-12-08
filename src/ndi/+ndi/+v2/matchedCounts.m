function line = matchedCounts(matched, census)
%MATCHEDCOUNTS The per-search count line: "N v2 matched, M carried v1 not searched".
%
%   LINE = ndi.v2.matchedCounts(MATCHED, CENSUS) is the count a v2 search
%   (ndi.entity.search, ndi.statement.search) reports with its result:
%   MATCHED, the number of v2 results it returned, and CENSUS.not_searched_total,
%   the documents carried whole as v1 it did not read (CENSUS is
%   ndi.v2.carriedV1Census of the same container). For example
%     '3 v2 matched, 1,605 carried v1 not searched'
%     '0 v2 matched, 0 carried v1 not searched'
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-02 [search counts by layout built in NDI search]: "the
%   per-search count of [search reports the carried v1 it did not search]
%   ("N v2 matched, M carried v1 not searched") is built in NDI's search".
%   Waltham-Data-Science/did-schema#414. The by-class breakdown of what was
%   not searched stays in CENSUS.report (INFO.coverage).
%
%   See also ndi.v2.carriedV1Census, ndi.v2.layoutCounts.

arguments
    matched (1,1) double
    census (1,1) struct
end

line = sprintf('%s v2 matched, %s carried v1 not searched', ...
    withCommas(matched), withCommas(census.not_searched_total));
end

function s = withCommas(n)
% N with thousands separators: 2172 -> '2,172'
arguments
    n (1,1) double
end
s = sprintf('%d', round(n));
k = numel(s) - 3;
while k > 0 && ~(k == 1 && s(1) == '-')
    s = [s(1:k) ',' s(k+1:end)];
    k = k - 3;
end
end
