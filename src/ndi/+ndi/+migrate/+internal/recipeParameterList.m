function params = recipeParameterList(entries)
%RECIPEPARAMETERLIST Recipe parameter entries as a did2.build parameter list.
%
%   PARAMS = ndi.migrate.internal.recipeParameterList(ENTRIES) turns the
%   struct array ENTRIES ({variable, unit, form, value[, source_value,
%   source_unit]}, from ndi.migrate.internal.stimulusRecipe / gratingRecipe)
%   into the `parameters` of a did-schema #88 method block, each entry made
%   with did2.build.parameter. [] when ENTRIES is empty.
%
%   Used for a standalone method document (ndi.migrate.internal.stimulusMethod)
%   and for a manipulation's own inline method parameters
%   (ndi.migrate.internal.stimulusPresentationToItem, [Hartley settings on
%   the inline method]). The caller turns the term registry off while it
%   builds (some variables are still labels).
%
%   ONE BUILD PER DISTINCT LIST. B's 1,242 presentations make 53,144 method
%   documents (about 830,000 parameter entries), most of them repeats of the
%   same few lists; building each entry through did2.build.parameter was
%   the larger part of ndi.migrate.local's stimulus pass (profiled on two
%   sessions of B: did2.build.parameter 115 s of the pass's 293 s, the list
%   14 s). A list is built once and reused for every equal ENTRIES. Equal
%   is byte-for-byte (getByteStreamFromArray: classes, sizes and values),
%   and the key holds the term registry's strict mode, so a reused list is
%   exactly what the build would return. Nothing is memoized while
%   did2.build.unregisteredTerms is collecting (each build adds to its
%   counts), and a build that errors is not memoized (it errors again).
%   ndi.migrate.internal.recipeParameterList('-clear') empties the memo;
%   ndi.migrate.local clears it when it begins and when it returns, so one
%   run never reuses another's (schema) builds. N =
%   ndi.migrate.internal.recipeParameterList('-count') is its size.

persistent memo
if isempty(memo) || ~isa(memo, 'containers.Map')
    memo = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if ischar(entries) || (isstring(entries) && isscalar(entries))
    switch char(entries)
        case '-clear'
            memo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            params = [];
        case '-count'
            params = double(memo.Count);
        otherwise
            error('NDI:migrate:recipeParameterList:badCommand', ...
                'recipeParameterList: unknown command "%s".', char(entries));
    end
    return;
end
key = '';
try
    if ~did2.build.unregisteredTerms('-collecting')
        armed = did2.schema.cache.strictMode('TermRegistry');
        key = [char('0' + logical(armed)), ...
            char(getByteStreamFromArray(entries))];
    end
catch
    key = '';   % no key: build as before
end
if ~isempty(key) && isKey(memo, key)
    params = memo(key);
    return;
end
mode = '';
if ~isempty(key); mode = key(1); end
params = buildList(entries, mode, memo);
if ~isempty(key) && memo.Count < 200000
    memo(key) = params;
end
end

function params = buildList(entries, mode, memo)
% MODE ('' for no reuse): one entry equal to an earlier one (its variable and arguments, byte
% for byte, under the same strict mode, the list key's first character) is
% not rebuilt either; the entries are kept in MEMO under 'p' and the mode,
% the lists under the mode character alone.
out = {};
for k = 1:numel(entries)
    p = entries(k);
    switch p.form
        case 'term'
            args = {'Term', p.value};
        case 'count'
            args = {'Count', p.value};
        case 'text'
            args = {'Text', p.value};
        case 'logical'
            % a yes/no setting ([a yes/no setting is logical, a version is a
            % term], did-schema #89)
            args = {'Logical', p.value};
        case 'matrix'
            % data_body AMENDMENT 4 (did-schema #88): one numeric array is ONE value
            args = {'Matrix', p.value};
        otherwise
            args = {'Value', p.value};
    end
    if any(strcmp(p.form, {'quantity', 'matrix'})) && ~isempty(p.unit)
        args = [args, {'Unit', p.unit}]; %#ok<AGROW>
    end
    % a converted quantity keeps what the source wrote (did2.build.parameter
    % 'SourceValue' as text, 'SourceUnit' the source's unit term)
    if isfield(p, 'source_value') && ~isempty(p.source_value)
        args = [args, {'SourceValue', p.source_value}]; %#ok<AGROW>
    end
    if isfield(p, 'source_unit') && ~isempty(p.source_unit)
        args = [args, {'SourceUnit', p.source_unit}]; %#ok<AGROW>
    end
    pkey = '';
    if ~isempty(mode)
        try
            pkey = ['p' mode char(getByteStreamFromArray({p.variable, args}))];
        catch
            pkey = '';
        end
    end
    if ~isempty(pkey) && isKey(memo, pkey)
        out{end+1} = memo(pkey); %#ok<AGROW>
        continue;
    end
    built = did2.build.parameter(p.variable, args{:});
    if ~isempty(pkey) && memo.Count < 200000
        memo(pkey) = built;
    end
    out{end+1} = built; %#ok<AGROW>
end
params = [];
if ~isempty(out)
    params = did2.build.list(out{:});
end
end
