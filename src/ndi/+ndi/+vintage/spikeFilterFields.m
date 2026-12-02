function params = spikeFilterFields(params, before, after)
%SPIKEFILTERFIELDS The v1 filter settings of a migrated spike-extraction method.
%
%   PARAMS = ndi.vintage.spikeFilterFields(PARAMS, BEFORE, AFTER)
%
%   PARAMS is the struct ndi.vintage.appParameters read from a migrated
%   spike-extraction settings `method`. BEFORE and AFTER are the pipeline
%   steps (method documents, in order) before and after the settings method
%   (ndi.vintage.methodPipeline), {} for a method that is not in a pipeline.
%   The v1 filter fields (do_filter, filter_type, filter_low, filter_high,
%   filter_order, filter_ripple) that PARAMS does not already hold are
%   added, so both migrated shapes are read:
%
%     before VH-Lab/DID-matlab#568  the settings method holds 'filter.*'
%                                   entries; PARAMS already has the fields
%                                   and nothing is added.
%     since #568                    ([spike extractor filter is a method],
%                                   [multi-step methods are pipelines],
%                                   Decided by Jess Haley, 2026-12-01,
%                                   did-schema did_v2_go_forward_class_audit.md;
%                                   DID-matlab +migrators_j/private/
%                                   jSpikeFilterStep.m) do_filter 1 is one
%                                   filter `method` before the settings:
%                                   EMPTY:0000387 Chebyshev type I, filter
%                                   band (EMPTY:0000389) wikidata:Q262754
%                                   high-pass, passband low edge
%                                   (EMPTY:0000390, hertz) = filter_high,
%                                   filter order (EMPTY:0000394) =
%                                   filter_order, passband ripple
%                                   (EMPTY:0000395, decibels) =
%                                   filter_ripple; it reads as do_filter 1,
%                                   filter_type 'cheby1high'. do_filter 0
%                                   is no filter step, and the other filter
%                                   settings were the template's
%                                   (cheby1high, 300, 4, 0.8: anything else
%                                   is carried as v1, carry-186).
%                                   filter_low is never written (the writer
%                                   does not read it; only its template 0
%                                   migrates), so it reads 0.
%
%   A step this does not recognise (a filter step of another term, a filter
%   band that is not high-pass, a step after the settings, more than one
%   step before) adds nothing for it, so ndi.app.spikeextractor's
%   isvalid_appdoc_struct refuses the set rather than guessing.
%
%   See also ndi.vintage.methodPipeline, ndi.app.spikeextractor.

arguments
    params struct
    before cell = {}
    after cell = {}
end

if ~isempty(after) || numel(before) > 1
    return;
end
if isempty(before)
    defaults = {'do_filter', 0; 'filter_type', 'cheby1high'; 'filter_low', 0; ...
        'filter_high', 300; 'filter_order', 4; 'filter_ripple', 0.8};
    if isfield(params, 'do_filter') && ~isequal(double(params.do_filter), 0)
        % a 'filter.do filter' 1 written before #568 with a field missing:
        % no template stands in for it
        return;
    end
    for k = 1:size(defaults, 1)
        if ~isfield(params, defaults{k, 1})
            params.(defaults{k, 1}) = defaults{k, 2};
        end
    end
    return;
end

m = ndi.v2.props(before{1});
if ~isfield(m, 'method') || ~isstruct(m.method) || isempty(m.method)
    return;
end
[node, name] = termParts(fieldOr(m.method(1), 'term'));
if ~(strcmpi(node, 'EMPTY:0000387') || strcmpi(name, 'Chebyshev type I filter'))
    return;
end
f = struct('do_filter', 1, 'filter_type', 'cheby1high', 'filter_low', 0);
entries = fieldOr(m.method(1), 'parameters');
if isstruct(entries); entries = num2cell(entries); end
if ~iscell(entries); entries = {}; end
for k = 1:numel(entries)
    e = entries{k};
    if ~isstruct(e) || ~isfield(e, 'variable'); continue; end
    [vnode, vname] = termParts(e.variable);
    [v, ~, kind] = ndi.v2.entryValue(e);
    if strcmpi(vnode, 'EMPTY:0000389') || strcmpi(vname, 'filter band')
        [bnode, bname] = termParts(fieldOr(e, 'term'));
        if ~(strcmpi(bnode, 'wikidata:Q262754') || strcmpi(bname, 'high-pass filter') ...
                || (strcmp(kind, 'term') && strcmpi(char(v), 'high-pass filter')))
            return;   % not the high-pass filter the writer runs
        end
    elseif strcmpi(vnode, 'EMPTY:0000390') || strcmpi(vname, 'passband low edge')
        f.filter_high = double(v);
    elseif strcmpi(vnode, 'EMPTY:0000394') || strcmpi(vname, 'filter order')
        f.filter_order = double(v);
    elseif strcmpi(vnode, 'EMPTY:0000395') || strcmpi(vname, 'passband ripple')
        f.filter_ripple = double(v);
    end
end
for n = fieldnames(f)'
    if ~isfield(params, n{1})
        params.(n{1}) = f.(n{1});
    end
end
end

function [node, name] = termParts(t)
node = ''; name = '';
if iscell(t) && ~isempty(t); t = t{1}; end
if isstruct(t) && ~isempty(t)
    t = t(1);
    if isfield(t, 'value') && ~isfield(t, 'node') && isstruct(t.value)
        t = t.value(1);   % a term entry written as {value: term}
    end
    if isfield(t, 'node'); node = char(t.node); end
    if isfield(t, 'name'); name = char(t.name); end
elseif ischar(t) || isstring(t)
    name = char(t);
end
end

function v = fieldOr(s, f)
v = [];
if isstruct(s) && isfield(s, f)
    v = s.(f);
end
end
