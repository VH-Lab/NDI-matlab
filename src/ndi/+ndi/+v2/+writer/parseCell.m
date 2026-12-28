function [value, present, code, msg] = parseCell(x, col)
%PARSECELL One template cell, parsed by its column's declared type.
%
%   [VALUE, PRESENT, CODE, MSG] = ndi.v2.writer.parseCell(X, COL) parses the
%   cell X by the column record COL (ndi.v2.writer.columns), as did-schema
%   docs/plans/did_v2_writer_spec.md section 9.2 says. PRESENT is false for
%   an empty cell (an empty char, [], NaN, or text that is only white space):
%   the field is then absent. CODE is '' when the cell parses, else 'wrong
%   type' (or 'below minimum'), with MSG a sentence for the report.
%
%     char, string, ontology_term node/name   the text, trimmed
%     integer        a whole number, at or above a declared minimum
%     double, number a number, at or above a declared minimum
%     number_or_text a number when the whole cell parses as one, else text
%     boolean        true/false, 1/0, yes/no (any case)
%     timestamp      ISO 8601 with a zone ('Z' or +hh:mm)
%     iso8601        a datetime cell's text: ISO 8601 at the precision
%                    written, with no zone (the zone is its own column)
%     matrix         a JSON array of numbers, or a single number
%     integer array, double array, number array
%                    a JSON array of numbers, or a single number, each a
%                    whole number for `integer array`, each at or above a
%                    declared minimum (a statistics entry's `count`, one per
%                    position of a series value: ndi.v2.writer.columns)
%     did_uid        an id in did.ido form (16 hex, '_', 16 hex)
%     any            the cell as given (the @data control column)
%
%   A number given as text is read as a number ('24.1'); a number given
%   where text is declared is written as text with up to 15 significant
%   digits. Plain code, no tables: the same rules port to Python.
%
%   See also ndi.v2.writer.columns, ndi.v2.writer.plan.

value = [];
code = '';
msg = '';
present = ~isBlank(x);
if ~present
    return;
end
if isstring(x)
    x = char(x);
end
typ = char(col.type);
switch typ
    case 'any'
        value = x;   % a control column that takes its cell as given (@data)
        return;
    case {'char', 'string', 'ontology_term node', 'ontology_term name'}
        if ischar(x)
            value = strtrim(x);
        elseif isnumeric(x) || islogical(x)
            value = sprintf('%.15g', double(x));
        else
            [code, msg] = wrong(col, x, 'text');
        end
    case 'integer'
        [n, ok] = asNumber(x);
        if ~ok || n ~= round(n)
            [code, msg] = wrong(col, x, 'a whole number');
            return;
        end
        value = n;
        [code, msg] = checkMinimum(col, n);
    case {'double', 'number'}
        [n, ok] = asNumber(x);
        if ~ok
            [code, msg] = wrong(col, x, 'a number');
            return;
        end
        value = n;
        [code, msg] = checkMinimum(col, n);
    case 'number_or_text'
        [n, ok] = asNumber(x);
        if ok
            value = n;
        elseif ischar(x)
            value = strtrim(x);
        else
            [code, msg] = wrong(col, x, 'a number or text');
        end
    case 'boolean'
        if islogical(x) && isscalar(x)
            value = x;
        elseif isnumeric(x) && isscalar(x) && any(x == [0 1])
            value = logical(x);
        elseif ischar(x) && any(strcmpi(strtrim(x), {'true', 'yes', '1'}))
            value = true;
        elseif ischar(x) && any(strcmpi(strtrim(x), {'false', 'no', '0'}))
            value = false;
        else
            [code, msg] = wrong(col, x, 'true/false, 1/0 or yes/no');
        end
    case 'timestamp'
        if ischar(x) && ~isempty(regexp(strtrim(x), ['^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}' ...
                '(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})$'], 'once'))
            value = strtrim(x);
        else
            [code, msg] = wrong(col, x, 'an ISO 8601 timestamp with a zone');
        end
    case 'iso8601'
        if ischar(x) && ~isempty(regexp(strtrim(x), ['^\d{4}(-\d{2}(-\d{2}(T\d{2}(:\d{2}' ...
                '(:\d{2}(\.\d+)?)?)?)?)?)?$'], 'once'))
            value = strtrim(x);
        else
            [code, msg] = wrong(col, x, 'an ISO 8601 date or time with no zone (the zone is its own column)');
        end
    case 'matrix'
        if isnumeric(x) || islogical(x)
            value = double(x);
        elseif ischar(x)
            try
                v = jsondecode(strtrim(x));
            catch
                v = [];
            end
            if isnumeric(v) && ~isempty(v)
                value = double(v);
                if isvector(value)
                    value = reshape(value, 1, []);   % a JSON array is a row
                end
            else
                [code, msg] = wrong(col, x, 'a JSON array of numbers or a single number');
            end
        else
            [code, msg] = wrong(col, x, 'a JSON array of numbers');
        end
    case {'integer array', 'double array', 'number array'}
        whole = strcmp(typ, 'integer array');
        want = 'a JSON array of numbers or a single number';
        if whole
            want = 'a JSON array of whole numbers or a single whole number';
        end
        v = [];
        if (isnumeric(x) || islogical(x)) && ~isempty(x)
            v = double(x);
        elseif ischar(x)
            [n, ok] = asNumber(x);
            if ok
                v = n;
            else
                try
                    v = jsondecode(strtrim(x));
                catch
                    v = [];
                end
                if ~isnumeric(v)
                    v = [];
                end
            end
        end
        if isempty(v) || ~isvector(v) || any(~isfinite(v(:))) || (whole && any(v(:) ~= round(v(:))))
            [code, msg] = wrong(col, x, want);
            return;
        end
        value = reshape(double(v), 1, []);   % a JSON array is a row
        if isfield(col, 'minimum') && ~isempty(col.minimum) && any(value < col.minimum)
            code = 'below minimum';
            msg = sprintf('%s holds %g, below its minimum %g.', col.path, min(value), col.minimum);
        end
    case 'did_uid'
        if ischar(x) && ~isempty(regexp(strtrim(x), '^[0-9a-f]{16}_[0-9a-f]{16}$', 'once'))
            value = strtrim(x);
        else
            [code, msg] = wrong(col, x, 'a document id (16 hex digits, _, 16 hex digits)');
        end
    otherwise
        % a type this writer does not parse is refused, never guessed
        [code, msg] = wrong(col, x, sprintf('a value of the type "%s", which this writer does not parse', typ));
end
end

function tf = isBlank(x)
if isempty(x)
    tf = true;
elseif ischar(x) || (isstring(x) && isscalar(x))
    tf = isempty(strtrim(char(x)));
elseif isnumeric(x) && isscalar(x)
    tf = isnan(x);
elseif iscell(x) && isscalar(x)
    tf = isBlank(x{1});
else
    tf = false;
end
end

function [n, ok] = asNumber(x)
n = NaN;
ok = false;
if (isnumeric(x) || islogical(x)) && isscalar(x)
    n = double(x);
    ok = isfinite(n);
elseif ischar(x)
    t = strtrim(x);
    if ~isempty(regexp(t, '^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$', 'once'))
        n = str2double(t);
        ok = isfinite(n);
    end
end
end

function [code, msg] = checkMinimum(col, n)
code = '';
msg = '';
if isfield(col, 'minimum') && ~isempty(col.minimum) && n < col.minimum
    code = 'below minimum';
    msg = sprintf('%s is %g, below its minimum %g.', col.path, n, col.minimum);
end
end

function [code, msg] = wrong(col, x, want)
code = 'wrong type';
if ischar(x)
    shown = ['"' x '"'];
elseif isnumeric(x) || islogical(x)
    shown = mat2str(double(x));
else
    shown = ['a ' class(x)];
end
msg = sprintf('%s must be %s; it is %s.', col.path, want, shown);
end
