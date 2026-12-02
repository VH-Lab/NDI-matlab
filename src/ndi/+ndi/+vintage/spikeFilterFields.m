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
%                                   jSpikeFilterStep.m) the filter is one
%                                   `method` before the settings:
%                                   EMPTY:0000387 Chebyshev type I, filter
%                                   band (EMPTY:0000389) wikidata:Q262754
%                                   high-pass, passband low edge
%                                   (EMPTY:0000390, hertz) = filter_high,
%                                   filter order (EMPTY:0000394) =
%                                   filter_order, passband ripple
%                                   (EMPTY:0000395, decibels) =
%                                   filter_ripple; it reads as filter_type
%                                   'cheby1high'.
%
%   THE STEP IS THE do_filter RECORD. Decided by Jess Haley, 2026-12-02 [a
%   filter step's presence is the do_filter record]: no 'do filter' entry is
%   written. A migrated pipeline has the filter step exactly when v1's
%   do_filter and filter_type agreed on filtering (do_filter 1 with
%   cheby1high); with both saying no filter there is no step; a preset where
%   they contradict is carried whole as v1, so it is read as v1. So:
%     - a filter step reads as do_filter 1, filter_type 'cheby1high', and
%       the step's settings;
%     - no filter step reads as do_filter 0, filter_type 'none', and the
%       template's other numbers (300, 4, 0.8), which no document holds then
%       and makefilterstruct does not read for 'none'.
%   filter_low is never written (the writer does not read it; only its
%   template 0 migrates), so it reads 0. ndi.app.spikeextractor's
%   makefilterstruct, which reads filter_type, then filters exactly when v1
%   NDI did.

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
    if isfield(params, 'filter_type')
        % the 'filter.*' entries written before #568: read as stored
        return;
    end
    % [a filter step's presence is the do_filter record] (Jess Haley,
    % 2026-12-02): no filter step, so v1 said no filter
    params.do_filter = 0;
    params.filter_type = 'none';
    defaults = {'filter_low', 0; 'filter_high', 300; 'filter_order', 4; 'filter_ripple', 0.8};
    for k = 1:size(defaults, 1)
        if ~isfield(params, defaults{k, 1})
            params.(defaults{k, 1}) = defaults{k, 2};
        end
    end
    return;
end

m = ndi.v2.blockStruct(ndi.v2.props(before{1}), 'method');   % either layout
if ~isstruct(m) || isempty(m)
    return;
end
m = m(1);
[node, name] = termParts(fieldOr(m, 'term'));
if ~(strcmpi(node, 'EMPTY:0000387') || strcmpi(name, 'Chebyshev type I filter'))
    return;
end
% [a filter step's presence is the do_filter record]: the step is do_filter 1
f = struct('do_filter', 1, 'filter_type', 'cheby1high', 'filter_low', 0);
entries = fieldOr(m, 'parameters');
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
    % the step is the record: what it states replaces any settings-method
    % entry of the same name (none is written since [a filter step's
    % presence is the do_filter record])
    params.(n{1}) = f.(n{1});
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
