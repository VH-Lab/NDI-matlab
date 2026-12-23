function [allowed, denominators] = unitMemberIds(stores, unitIds)
%UNITMEMBERIDS The ids each database of a dataset holds in some study, session or epoch.
%
%   [ALLOWED, DENOMINATORS] = ndi.v2.unitMemberIds(STORES, UNITIDS) is the
%   filter a dataset-wide read applies for the experimental units UNITIDS (a
%   cellstr of study, session or epoch ids; a document passes when it is in
%   ANY of them), over every database the dataset reads.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-22: [NDI reads by dataset, with units as filters] ("NDI
%   searches the dataset, with study, session and epoch as filters served by
%   a membership cache"); [time places statements, participation places
%   entities] ("membership passes upward only (epoch to session to study to
%   dataset) ... the upward closure is computed, not stored"). The cache is
%   DID-matlab's (VH-Lab/DID-matlab#727, #731): did2.database.sqlitedb
%   unitMembers(U) gives the documents of ONE database in U, its own
%   upward closure included (a session or an epoch that `isPartOf` a study
%   brings its documents into the study).
%
%   A dataset reads more than one database when a session is LINKED: the
%   linked session's documents are in its own folder's database, and the
%   relation that puts the session in a study may be in the dataset's. This
%   function computes the closure across them: a linked database whose
%   session is in U (in any of the databases) brings every member of that
%   session from its own database. Nothing moves down: being in a session
%   puts no document in an epoch of it.
%
%   STORES is a struct array, one element per database:
%     sessionId       '' for the dataset's own database; the linked
%                     session's id for a linked session's database
%     unitMembers     function handle: unitMembers(U) -> cellstr, the ids
%                     of the documents of this database in unit U
%     sessionMembers  function handle: sessionMembers(S) -> cellstr, the
%                     ids of the documents of this database in session S
%
%   ALLOWED is a 1xN cell (N = numel(STORES)), each a sorted 1xM cellstr:
%   the ids of that database's documents that pass. DENOMINATORS is a struct
%   (units, stores, linked_in_units: how many units were asked, how many
%   databases were read, how many linked sessions the closure brought in).
%
%   It is plain code (no database, no MATLAB object), so the rule is tested
%   on fake stores and ports to NDI-python as it is.
%
%   See also ndi.dataset/database_search, did2.database.sqlitedb.

if ischar(unitIds) || isstring(unitIds)
    unitIds = cellstr(unitIds);
end
unitIds = reshape(unitIds, 1, []);
n = numel(stores);
allowed = repmat({cell(1, 0)}, 1, n);
linkedIn = {};
for u = 1:numel(unitIds)
    unit = char(unitIds{u});
    direct = cell(1, n);
    for k = 1:n
        direct{k} = row(stores(k).unitMembers(unit));
    end
    everyone = unique([direct{:}]);
    for k = 1:n
        sid = char(stores(k).sessionId);
        if ~isempty(sid) && (any(strcmp(everyone, sid)) || strcmp(sid, unit))
            % a linked session in the unit: all of it, from its own database
            direct{k} = [direct{k}, row(stores(k).sessionMembers(sid))];
            linkedIn{end+1} = sid; %#ok<AGROW>
        end
    end
    for k = 1:n
        allowed{k} = [allowed{k}, direct{k}];
    end
end
for k = 1:n
    allowed{k} = row(unique(allowed{k}));
end
denominators = struct('units', numel(unitIds), 'stores', n, ...
    'linked_in_units', numel(unique(linkedIn)));
end

function c = row(c)
if isempty(c)
    c = cell(1, 0);
    return;
end
if ischar(c) || isstring(c)
    c = cellstr(c);
end
c = reshape(c, 1, []);
end
