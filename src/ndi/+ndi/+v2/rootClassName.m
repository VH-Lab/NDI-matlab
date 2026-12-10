function name = rootClassName()
%ROOTCLASSNAME The loaded v2 schema's root class: `document`, or `base` before the switch.
%
%   NAME = ndi.v2.rootClassName() is DID-matlab's did2.schema.cache/rootClassName
%   on the shared schema cache: `document` where the loaded schema holds the
%   root under its new name (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-11-30 [flat document layout is the target]:
%   "the root class is `document`, declaring `id` and `creation_timestamp`
%   as top-level fields"; Waltham-Data-Science/did-schema#414), else `base`
%   (did-schema `main` today, and every schema before the switch).
%
%   ASKED OF THE SCHEMA, never of a document: a did_v1 document keeps its
%   `base` block on either schema. `base` when no schema cache is loaded or
%   it can name neither, so the old layout reads exactly as before. A
%   DID-matlab without rootClassName is asked the same question here
%   (`document`, then `base`, whichever the cache holds with no superclass).
%
%   The answer is memoised per loaded schema, as ndi.v2.sessionIsStated's
%   is: computed once for each did2.schema.cache.shared() instance.
%
%   See also ndi.v2.isFlat, ndi.v2.sessionIsStated, ndi.v2.rootField.

persistent memoOwner memoValue
c = [];
try
    c = did2.schema.cache.shared();
catch
end
if ~isempty(c) && ~isempty(memoOwner) && isvalid(memoOwner) && memoOwner == c
    name = memoValue;
    return;
end
name = compute(c);
if ~isempty(c)
    memoOwner = c;
    memoValue = name;
end
end

function name = compute(c)
name = 'base';
if isempty(c)
    return;
end
try
    if ismethod(c, 'rootClassName')
        n = char(c.rootClassName());
        if ~isempty(n)
            name = n;
        end
        return;
    end
    for r = {'document', 'base'}
        if c.hasClass(r{1}) && isempty(c.superclasses(r{1}))
            name = r{1};
            return;
        end
    end
catch
    % a cache that cannot answer: the name before the switch
end
end
