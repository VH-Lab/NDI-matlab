function [ok, t, why] = termCheck(ix, t)
%TERMCHECK Is a term the writer is given registered? Its registered form if so.
%
%   [OK, T, WHY] = ndi.v2.writer.termCheck(IX, T) checks the term T (a struct
%   with `node` and `name`) against the term registry index IX (a
%   did2.schema.termIndex). It is what ndi.v2.writer.context's CTX.terms
%   runs. A term given by its node alone has the registered name filled in,
%   and one given by its name alone the registered node, before
%   did2.schema.termRegistered checks it; OK is that check, WHY its reason
%   when it fails. With no registry in use (IX.present false) OK is true:
%   the builder's TermRegistry strict mode is the check then.
%
%   A NAME SEVERAL REGISTERED TERMS SHARE is refused, not filled: two terms
%   may share a name when no one value list holds both (did-schema
%   did_v2_go_forward_class_audit.md [one name per term, per value list],
%   Jess Haley, 2026-12-31; VH-Lab/NDI-matlab#1577), e.g. 'software'
%   (IAO:0000010, an entity type, and credit:software, a contributor role).
%   CTX.terms has no value list to choose by (a column with a fixed list
%   matches the name inside its own list before it asks:
%   ndi.v2.writer.plan), so OK is false, T is as given and WHY is
%     "software" names several terms; give the node: IAO:0000010 software;
%     credit:software software
%   The writer never writes a node picked for a shared name.
%
%   See also ndi.v2.writer.context, ndi.v2.termsNamed,
%   did2.schema.termRegistered.

ok = false;
why = '';
if ~ix.present
    % a schema with no registry registers nothing; the builder's TermRegistry
    % strict mode is the check then
    ok = true;
    return;
end
node = strtrim(char(t.node));
name = strtrim(char(t.name));
if isempty(node) && ~isempty(name)
    [rows, listed] = ndi.v2.termsNamed(name, ix);
    if numel(rows) > 1
        why = sprintf('"%s" names several terms; give the node: %s', name, listed);
        return;
    elseif isscalar(rows)
        t = struct('node', char(rows{1}.node), 'name', char(rows{1}.name));
    end
elseif ~isempty(node) && isempty(name)
    k = did2.schema.curieKey(node);
    if isKey(ix.byNode, k)
        t = struct('node', node, 'name', char(ix.byNode(k).name));
    end
end
[ok, why] = did2.schema.termRegistered(t, ix);
end
