function [literal, why] = fillLiteral(given, dataType)
%FILLLITERAL A sampled body's fill value, checked against its owner's data_type.
%
%   [LITERAL, WHY] = ndi.v2.writer.fillLiteral(GIVEN, DATATYPE) reads the
%   `@fill_value` cell GIVEN (text, or a number) as did-schema
%   sampled_body.json declares `fill_value`: "ONE value, written as a
%   literal read according to the owner's `data_type` (\"NaN\", \"-32768\",
%   \"1+2j\") -- exact for every datum type, which a double is not for
%   int64/uint64 or complex". DATATYPE is the statement's data_type, the
%   @data array's ('float64', 'float32', 'bool', 'int8' ... 'uint64').
%   LITERAL is the char literal written to the body; WHY is '' when GIVEN
%   is one value of DATATYPE, else a sentence for the report (LITERAL '').
%
%     float64, float32  a number, or NaN, Inf, -Inf (any case); a float32
%                       value within single's range
%     intN, uintN       a whole number, written in decimal, within the
%                       type's range (compared as digits, so int64 and
%                       uint64 are exact)
%     bool              0, 1, true or false (any case)
%
%   Builder's choice: the literal is written in one spelling per value, so
%   the same fill value given twice is the same body: a number as given
%   (trimmed), NaN/Inf as 'NaN', 'Inf', '-Inf', a whole number without a
%   sign '+' or leading zeros, a bool as '0' or '1'. A number given (not
%   text) is written with up to 17 significant digits, which is exact for
%   a double; give int64/uint64 values beyond 2^53 as text.
%
%   See also ndi.v2.writer.sampledData, ndi.v2.writer.plan.

literal = '';
why = '';
if isstring(given) && isscalar(given)
    given = char(given);
end
if (isnumeric(given) || islogical(given)) && isscalar(given) && isreal(given)
    if isinteger(given) || islogical(given)
        given = sprintf('%d', given);
    else
        given = sprintf('%.17g', double(given));
    end
end
if ~ischar(given) || isempty(strtrim(given))
    why = '@fill_value is one value, as text ("NaN", "255") or a number.';
    return;
end
s = strtrim(given);
dataType = char(dataType);
switch dataType
    case {'float64', 'float32'}
        [literal, why] = floatLiteral(s, dataType);
    case {'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32', 'int64', 'uint64'}
        [literal, why] = integerLiteral(s, dataType);
    case 'bool'
        switch lower(s)
            case {'0', 'false'}
                literal = '0';
            case {'1', 'true'}
                literal = '1';
            otherwise
                why = sprintf('@fill_value "%s" is not a bool: give 0, 1, true or false.', s);
        end
    otherwise
        why = sprintf('The writer does not check a fill value of data_type %s.', dataType);
end
end

function [literal, why] = floatLiteral(s, dataType)
literal = '';
why = '';
switch lower(s)
    case 'nan'
        literal = 'NaN';
        return;
    case {'inf', '+inf'}
        literal = 'Inf';
        return;
    case '-inf'
        literal = '-Inf';
        return;
end
if isempty(regexp(s, '^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$', 'once'))
    why = sprintf('@fill_value "%s" is not a number of data_type %s (give a number, NaN, Inf or -Inf).', ...
        s, dataType);
    return;
end
x = str2double(s);
if ~isfinite(x) || (strcmp(dataType, 'float32') && abs(x) > double(realmax('single')))
    why = sprintf('@fill_value "%s" is outside the range of data_type %s.', s, dataType);
    return;
end
literal = s;
end

function [literal, why] = integerLiteral(s, dataType)
literal = '';
why = '';
if isempty(regexp(s, '^[+-]?\d+$', 'once'))
    why = sprintf('@fill_value "%s" is not a whole number: data_type %s holds whole numbers.', s, dataType);
    return;
end
digits = regexprep(s, '^[+-]', '');
digits = regexprep(digits, '^0+(?=\d)', '');
negative = s(1) == '-' && ~strcmp(digits, '0');
[lo, hi] = integerRange(dataType);
if negative
    bound = lo(2:end);   % its digits, without the sign ('' for unsigned: none below 0)
else
    bound = hi;
end
if (negative && isempty(bound)) || exceeds(digits, bound)
    why = sprintf('@fill_value "%s" is outside the range of data_type %s (%s to %s).', ...
        s, dataType, lo, hi);
    return;
end
literal = digits;
if negative
    literal = ['-' digits];
end
end

function [lo, hi] = integerRange(dataType)
% the type's range as decimal text: exact for int64 and uint64, which a
% double is not
r = struct('int8', {{'-128', '127'}}, 'uint8', {{'0', '255'}}, ...
    'int16', {{'-32768', '32767'}}, 'uint16', {{'0', '65535'}}, ...
    'int32', {{'-2147483648', '2147483647'}}, 'uint32', {{'0', '4294967295'}}, ...
    'int64', {{'-9223372036854775808', '9223372036854775807'}}, ...
    'uint64', {{'0', '18446744073709551615'}});
lo = r.(dataType){1};
hi = r.(dataType){2};
end

function tf = exceeds(digits, bound)
% the whole number DIGITS (no sign, no leading zeros) is above BOUND
tf = numel(digits) > numel(bound) || ...
    (numel(digits) == numel(bound) && compareDigits(digits, bound) > 0);
end

function c = compareDigits(a, b)
% a and b of the same length: -1, 0 or 1 as their digits compare
c = 0;
k = find(a ~= b, 1);
if ~isempty(k)
    c = sign(double(a(k)) - double(b(k)));
end
end
