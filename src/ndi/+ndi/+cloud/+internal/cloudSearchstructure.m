function terms = cloudSearchstructure(searchstructure)
% CLOUDSEARCHSTRUCTURE - a searchstructure in the shape NDI Cloud's /ndiquery reads
%
%   TERMS = ndi.cloud.internal.cloudSearchstructure(SEARCHSTRUCTURE)
%
%   Returns SEARCHSTRUCTURE (the searchstructure of a did.query or
%   ndi.query) as a 1xN cell array of scalar structs, so that jsonencode
%   writes it as a JSON array of terms. Every 'or' (and '~or') term, at
%   every depth, has its PARAM1 and PARAM2 sides converted the same way, so
%   each side is a JSON array even when it holds a single term.
%
%   Why: NDI Cloud's ndiquery requires each side of an 'or' to be an array
%   (ndi-cloud-node api/src/dal/ndi_query_translator.ts, case 'or':
%   assertArray(param1, 'or', 'param1')). did.query/or stores a side as a
%   struct array, and a single-term side is a 1x1 struct, which jsonencode
%   writes as an object; the server then answers HTTP 400 "or requires
%   param1 to be an array" (VH-Lab/NDI-matlab#1346).
%
%   The meaning of the query is unchanged: a list of terms is still the AND
%   of its terms. A side that is a struct array becomes a cell of its
%   elements; a side that is already a cell has any struct arrays in it
%   flattened into their elements, in order. The parameters of every other
%   operation are left exactly as they are, and a side that is not a struct
%   or a cell is left as it is (the server reports it).
%
%   This shapes the request body only; local database searches never call it.
%
%   See also: ndi.cloud.api.implementation.documents.NdiQuery

    terms = iTermList(searchstructure);
end

function terms = iTermList(x)
    % A list of terms as a 1xN cell of scalar structs.
    if isstruct(x)
        terms = cell(1, numel(x));
        for i = 1:numel(x)
            terms{i} = iTerm(x(i));
        end
    elseif iscell(x)
        terms = {};
        for i = 1:numel(x)
            if isstruct(x{i})
                inner = iTermList(x{i});
                terms = [terms, inner]; %#ok<AGROW>
            else
                terms{end+1} = x{i}; %#ok<AGROW>
            end
        end
        terms = reshape(terms, 1, []);
    else
        terms = x;
    end
end

function t = iTerm(t)
    % One term; an 'or' term gets array sides, recursively.
    if ~isfield(t, 'operation') || ~(ischar(t.operation) || isstring(t.operation))
        return;
    end
    op = char(t.operation);
    if strcmp(op, 'or') || strcmp(op, '~or')
        if isfield(t, 'param1')
            t.param1 = iTermList(t.param1);
        end
        if isfield(t, 'param2')
            t.param2 = iTermList(t.param2);
        end
    end
end
