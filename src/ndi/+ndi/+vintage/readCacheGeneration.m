function g = readCacheGeneration(action)
%READCACHEGENERATION The write generation the v1-read cache is checked against.
%
%   G = ndi.vintage.readCacheGeneration() is the current generation: a
%   1x2 double, [TOKEN COUNT]. TOKEN is drawn once when this function's
%   state is first made (so a `clear functions` that restarts COUNT at 0
%   never makes an old entry look current); COUNT goes up by one on every
%   write.
%
%   ndi.vintage.readCacheGeneration('bump') starts a new generation. It is
%   called by ndi.database/add and ndi.database/remove (and so by
%   ndi.database/clear, ndi.session/database_add, database_rm and the
%   dataset's), before and after the backend writes: ANY document added to
%   or removed from ANY NDI database in this MATLAB makes every cached entry
%   (ndi.vintage.readCache) stale, and the next read rebuilds it.
%
%   Jess Haley, 2026-12-10 [v1 reads cache part_of parents and
%   group members] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   a per-session, in-memory cache, rebuilt when documents are added or
%   removed. One counter for every database is coarser than one per
%   session, and correct for a dataset, whose reads span its linked
%   sessions' databases.
%
%   See also ndi.vintage.readCache.

persistent token count
if isempty(token)
    token = double(tic);   % a clock reading; the global tic/toc and RNG are untouched
    count = 0;
end
if nargin > 0 && strcmp(action, 'bump')
    count = count + 1;
end
g = [token count];
end
