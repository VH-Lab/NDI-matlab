function g = fitGoodness(rSquared, sumSquaredError, n)
%FITGOODNESS A border amplitude fit's `goodness`, under the names the loaded schema declares.
%
%   G = ndi.setup.conv.haley.fitGoodness(RSQUARED, SSE, N) is the `goodness`
%   block of one of densityDocuments' linear fits (decision #65): the
%   coefficient of determination RSQUARED, the sum of squared errors SSE
%   and SSE / N (`sse_per_point`).
%
%   The first two are written under the names model_fit's `goodness`
%   declares in the loaded schema ([abbreviations spelled out], Decided by
%   Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md: r2 -> r_squared, sse ->
%   sum_squared_error), read with did2.build.declaredField and
%   did2.schema.slotName (VH-Lab/DID-matlab): `r2` / `sse` until did-schema
%   renames, `r_squared` / `sum_squared_error` after, with no switch. A DID
%   without did2.build.declaredField writes the old names, as before.
%
%   See also ndi.setup.conv.haley.densityDocuments, did2.schema.slotName.
arguments
    rSquared (1,1) double
    sumSquaredError (1,1) double
    n (1,1) double
end
declared = {};
if ~isempty(which('did2.build.declaredField'))
    declared = did2.build.declaredField('model_fit', 'value.goodness').names;
end
g = struct();
g.(did2.schema.slotName('goodness', 'r2', declared)) = rSquared;
g.(did2.schema.slotName('goodness', 'sse', declared)) = sumSquaredError;
g.sse_per_point = sumSquaredError / n;
end
