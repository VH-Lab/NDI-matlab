function v = elem(x, varargin)
%ELEM X(VARARGIN{:}), for indexing the value a layout-aware reader returns.
%
%   V = ndi.unittest.flat.elem(X, K) is X(K). A test that read
%   `D.<block>.<field>(K)` reads ndi.unittest.flat.elem(ndi.v2.blockOf(D,
%   '<block>', '<field>'), K): MATLAB does not index a function's result
%   with parentheses, and ndi.v2.blockOf reads the field in either document
%   layout (did-schema #414, [flat document layout is the target]).
%
%   See also ndi.v2.blockOf, ndi.v2.valueCell.
v = x(varargin{:});
end
