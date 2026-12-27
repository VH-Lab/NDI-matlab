function report = resolveStagedBindings(where, varargin)
%RESOLVESTAGEDBINDINGS Mark resolved the staged bindings the binding registry now admits.
%
%   REPORT = ndi.v2.resolveStagedBindings(WHERE, 'Name', value, ...) reads
%   the staged-binding list of WHERE's v2 database (an ndi.dataset or an
%   ndi.session), and marks resolved, in one commitBatch ('ResolvedBindings'),
%   every open staged binding the binding registry the writer has loaded now
%   admits. A release waits for a staged binding in use until then ([adding
%   a value to a fixed list is a widening], Jess Haley, 2026-12-21).
%   Options: 'By', 'Preview'. REPORT: ndi.v2.writer.resolveStagedBindings.
%
%   Example:
%     r = ndi.v2.resolveStagedBindings(ds, 'Preview', true);
%
%   See also ndi.v2.writer.resolveStagedBindings, ndi.v2.resolveStagedTerms.

report = ndi.v2.writer.resolveStagedBindings(where, varargin{:});
end
