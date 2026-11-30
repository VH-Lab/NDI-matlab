function ix = termRegistryIndex(varargin)
%TERMREGISTRYINDEX The term registry a search resolves a term through.
%
%   IX = ndi.v2.termRegistryIndex() is DID-matlab's did2.schema.termIndex()
%   (the registry of the schema in use, read once per schema cache: tenet
%   T19), or the index set with '-use' below. IX has present false when
%   DID-matlab has no did2.schema.termIndex or the schema has no registry;
%   a search then searches each term as given.
%
%   PREV = ndi.v2.termRegistryIndex('-use', IX) makes the searches resolve
%   through IX (a did2.schema.termIndex of another registry, e.g. a test's
%   own) until PREV is put back; '-use', [] goes back to the schema's. It
%   returns the index in use before.
%
%   There is no second parser: the registry is read by did2.schema.termIndex
%   only ([entity search resolves a term through the registry], Jess Haley,
%   2026-11-30; VH-Lab/NDI-matlab#1332).
%
%   See also ndi.v2.resolveTerm, did2.schema.termIndex.

persistent override
if nargin >= 1 && ischar(varargin{1}) && strcmp(varargin{1}, '-use')
    ix = override;
    if nargin >= 2
        override = varargin{2};
    else
        override = [];
    end
    return;
end
if ~isempty(override)
    ix = override;
    return;
end
ix = struct('present', false, 'count', 0);
if isempty(which('did2.schema.termIndex'))
    return;
end
try
    ix = did2.schema.termIndex();
catch
    ix = struct('present', false, 'count', 0);
end
end
