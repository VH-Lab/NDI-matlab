function sub = termSuggestionBody(cloudDatasetId, submission)
%TERMSUGGESTIONBODY The part of a staged-term submission the NDI Cloud relay accepts, checked.
%
%   SUB = ndi.cloud.api.implementation.datasets.termSuggestionBody(CLOUDDATASETID, SUBMISSION)
%   returns the `submission` member of the body of
%   POST /v1/datasets/{datasetId}/term-suggestions: SUBMISSION (the struct
%   ndi.v2.suggestTerms returns) with only the keys the relay reads, every
%   list as a cell array so that it is encoded as a JSON array even when it
%   holds one entry. It raises NDI:cloud:termSuggestion:invalidField,
%   naming the field as the relay names it (terms[0].label, 0-based), for a
%   value the relay would refuse, so the submitter sees it before anything
%   is sent. It sends nothing.
%
%   The keys kept are the ones ndi-cloud-node reads
%   (api/src/services/term.suggestion.validation.ts,
%   parseTermSuggestionRequest; it drops any other key):
%     documents, scanned, retracted, v1_not_scanned, listed, terms, unused,
%     bindings;
%     per term: label, definition, ontology, node, unsupported, staged_by,
%       staged_at, listed, registry, fields, documents, example (id, class,
%       path), similar (node, name, match, via);
%     per binding: variable (node, name), field, kind, value_kind, class,
%       units (node, name), ontologies, values (node, name), staged_by,
%       staged_at, documents.
%   Everything is stored on NDI Cloud only, except what the relay's egress
%   policy lets go to GitHub (ndi-cloud-node
%   api/src/third-party-egress/github/term-suggestion.policy.ts, policy
%   github/term-suggestion@2; did-schema [a public suggestion issue
%   carries ids, not content], Jess Haley, 2026-12-22): the label, the
%   ontology ids and nodes, the dataset id and a link back.
%
%   The checks are the policy's (GitHubTermSuggestionDisclosure.fromRequest,
%   which answers 422 naming the field), in the same order:
%     datasetId          24 hexadecimal characters
%     terms[i].label     at most 64 characters (after trimming); ASCII
%                        letters, digits and single spaces only; no run of
%                        6 or more digits
%     terms[i].ontology  empty, or an ontology prefix: a letter, then up to
%                        49 letters, digits or _
%     terms[i].node      empty, or PREFIX:local id (local id 1-64 letters,
%                        digits, _, ., -)
%     bindings[i].variable.node, .units[k].node, .values[k].node
%                        as terms[i].node
%     bindings[i].ontologies[k]   as terms[i].ontology
%   and five of the request's own checks (validation.ts, 400): a term needs
%   a label, labels are unique ignoring case, a term's `unsupported` (when
%   present) is true or false, a term marked unsupported names its
%   ontology, a binding names a variable or a field; and the
%   submission holds at least one term or binding. The policy's credential
%   check (redactSecrets) is not repeated here: a label that passes the
%   pattern above cannot hold the token forms it looks for, and the relay
%   still runs it.
%
%   See also: ndi.cloud.api.implementation.datasets.SubmitTermSuggestion,
%             ndi.cloud.api.datasets.submitTermSuggestion, ndi.v2.suggestTerms

    datasetId = strtrim(char(cloudDatasetId));
    if isempty(regexp(datasetId, '^[a-fA-F0-9]{24}$', 'once'))
        refuse('datasetId', 'is not an NDI Cloud dataset id (24 hexadecimal characters)');
    end
    if ~isstruct(submission) || ~isscalar(submission)
        refuse('submission', 'must be the scalar struct ndi.v2.suggestTerms returns');
    end

    terms = asList(getf(submission, 'terms', []));
    bindings = asList(getf(submission, 'bindings', []));
    if isempty(terms) && isempty(bindings)
        refuse('submission', 'holds no terms and no bindings');
    end

    sub = struct();
    for key = {'documents', 'scanned', 'retracted', 'v1_not_scanned', 'listed'}
        k = key{1};
        if isfield(submission, k)
            sub.(k) = submission.(k);
        end
    end

    outTerms = cell(1, numel(terms));
    seen = {};
    for i = 1:numel(terms)
        [outTerms{i}, lowerLabel] = termOf(terms{i}, i - 1);
        if any(strcmp(seen, lowerLabel))
            refuse(sprintf('terms[%d].label', i - 1), 'appears more than once (labels are compared ignoring case)');
        end
        seen{end+1} = lowerLabel; %#ok<AGROW>
    end
    sub.terms = outTerms;
    sub.unused = asCellstr(getf(submission, 'unused', {}));
    outBindings = cell(1, numel(bindings));
    for i = 1:numel(bindings)
        outBindings{i} = bindingOf(bindings{i}, i - 1);
    end
    sub.bindings = outBindings;
end

function [out, lowerLabel] = termOf(t, i)
    at = sprintf('terms[%d]', i);
    if ~isstruct(t) || ~isscalar(t)
        refuse(at, 'must be a struct');
    end
    lbl = strtrim(textOf(getf(t, 'label', '')));
    if isempty(lbl)
        refuse([at '.label'], 'is required');
    end
    checkLabel(lbl, [at '.label']);
    ont = checkIdent(getf(t, 'ontology', ''), [at '.ontology'], 'ontology');
    checkIdent(getf(t, 'node', ''), [at '.node'], 'node');
    if isfield(t, 'unsupported') && ~(isscalar(t.unsupported) && (islogical(t.unsupported) ...
            || (isnumeric(t.unsupported) && any(t.unsupported == [0 1]))))
        % the relay's bool(): true or false (0 or 1). [] is ndi.v2.writer.suggestTerms's
        % "not measured" (ndi-ontology-matlab's ontology list was not read).
        refuse([at '.unsupported'], ['is not true or false: whether NDI can look up its ' ...
            'ontology was not measured (see the submission''s ontology_lists)']);
    end
    if isfield(t, 'unsupported') && isequal(t.unsupported, true) && isempty(ont)
        refuse([at '.unsupported'], 'is true but the term names no ontology');
    end
    lowerLabel = lower(lbl);
    out = keep(t, {'label', 'definition', 'ontology', 'node', 'unsupported', 'staged_by', ...
        'staged_at', 'listed', 'registry', 'documents'});
    if isfield(t, 'fields')
        out.fields = asCellstr(t.fields);
    end
    if isfield(t, 'example')
        ex = asList(t.example);
        if isempty(ex)
            out.example = [];
        else
            out.example = keep(ex{1}, {'id', 'class', 'path'});
        end
    end
    if isfield(t, 'similar')
        out.similar = cellfun(@(x) keep(x, {'node', 'name', 'match', 'via'}), ...
            asList(t.similar), 'UniformOutput', false);
    end
end

function out = bindingOf(b, i)
    at = sprintf('bindings[%d]', i);
    if ~isstruct(b) || ~isscalar(b)
        refuse(at, 'must be a struct');
    end
    out = keep(b, {'field', 'kind', 'value_kind', 'staged_by', 'staged_at', 'documents'});
    varNode = '';
    varName = '';
    if isfield(b, 'variable') && ~isempty(b.variable)
        if ~isstruct(b.variable) || ~isscalar(b.variable)
            refuse([at '.variable'], 'must be a struct with node and name');
        end
        varNode = checkIdent(getf(b.variable, 'node', ''), [at '.variable.node'], 'node');
        varName = strtrim(textOf(getf(b.variable, 'name', '')));
        out.variable = keep(b.variable, {'node', 'name'});
    end
    if isempty(varNode) && isempty(varName) && isempty(strtrim(textOf(getf(b, 'field', ''))))
        refuse(at, 'names neither a variable nor a field');
    end
    if isfield(b, 'class')
        out.class = asCellstr(b.class);
    end
    for key = {'units', 'values'}
        k = key{1};
        if isfield(b, k)
            list = asList(b.(k));
            for j = 1:numel(list)
                checkIdent(getf(list{j}, 'node', ''), sprintf('%s.%s[%d].node', at, k, j - 1), 'node');
                list{j} = keep(list{j}, {'node', 'name'});
            end
            out.(k) = list;
        end
    end
    if isfield(b, 'ontologies')
        onts = asCellstr(b.ontologies);
        for j = 1:numel(onts)
            checkIdent(onts{j}, sprintf('%s.ontologies[%d]', at, j - 1), 'ontology');
        end
        out.ontologies = onts;
    end
end

function checkLabel(v, field)
    % term-suggestion.policy.ts, label()
    if numel(v) > 64
        refuse(field, 'is longer than 64 characters, the most that may be sent to GitHub');
    end
    if isempty(regexp(v, '^[A-Za-z0-9]+( [A-Za-z0-9]+)*$', 'once'))
        refuse(field, 'may only use letters (A-Z, a-z), digits and single spaces to be sent to GitHub');
    end
    if ~isempty(regexp(v, '[0-9]{6,}', 'once'))
        refuse(field, 'holds a number of 6 or more digits (possibly an identifier), which may not be sent to GitHub');
    end
end

function v = checkIdent(value, field, what)
    % term-suggestion.policy.ts, ident(): empty passes
    v = strtrim(textOf(value));
    if isempty(v)
        v = '';
        return;
    end
    switch what
        case 'ontology'
            re = '^[A-Za-z][A-Za-z0-9_]{0,49}$';
            msg = 'is not an ontology prefix (letters, digits and _)';
        otherwise
            re = '^[A-Za-z][A-Za-z0-9_]{0,49}:[A-Za-z0-9_.-]{1,64}$';
            msg = 'is not an ontology node id (PREFIX:id)';
    end
    if isempty(regexp(v, re, 'once'))
        refuse(field, msg);
    end
end

function refuse(field, reason)
    error('NDI:cloud:termSuggestion:invalidField', '%s %s. Nothing was sent.', field, reason);
end

function v = getf(s, name, default)
    if isstruct(s) && isfield(s, name)
        v = s.(name);
    else
        v = default;
    end
end

function out = keep(s, names)
    % the fields of the scalar struct S named in NAMES, in that order
    out = struct();
    if ~isstruct(s)
        return;
    end
    for k = 1:numel(names)
        if isfield(s, names{k})
            out.(names{k}) = s.(names{k});
        end
    end
end

function list = asList(x)
    % a struct array or a cell array as a 1xN cell array; empty as {}
    if isempty(x)
        list = {};
    elseif iscell(x)
        list = reshape(x, 1, []);
    elseif isstruct(x)
        list = reshape(num2cell(x), 1, []);
    else
        list = {x};
    end
end

function c = asCellstr(x)
    % a char, a string array or a cell of either as a 1xN cell of char
    if isempty(x)
        c = {};
    elseif ischar(x)
        c = {x};
    elseif iscell(x)
        c = cellfun(@textOf, reshape(x, 1, []), 'UniformOutput', false);
    else
        c = reshape(cellstr(x), 1, []);
    end
end

function t = textOf(x)
    if isempty(x)
        t = '';
    elseif ischar(x)
        t = x;
    elseif isa(x, 'string') && isscalar(x)
        t = char(x);
    else
        t = '';
    end
end
