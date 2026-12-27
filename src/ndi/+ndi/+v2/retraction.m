function [tf, reason] = retraction(doc)
%RETRACTION Is a document retracted, and why.
%
%   [TF, REASON] = ndi.v2.retraction(DOC): TF is true when DOC (an
%   ndi.document, a did2.document or a document struct) is retracted, its
%   top-level `retracted` true; REASON is then its `version_reason` (the
%   retraction's reason, '' when it holds none). For a document that is
%   not retracted TF is false and REASON is ''.
%
%   A link that reaches a retracted document shows it, with its reason
%   (ndi.v2.getDocument; did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-18 [v2 writer design] and 2026-12-20 [a retraction
%   lists its dependents]); this is how a reader tells.
%
%   See also ndi.v2.getDocument.

tf = false;
reason = '';
if isempty(doc)
    return;
end
p = ndi.v2.props(doc);
if isfield(p, 'retracted') && ~isempty(p.retracted) && logical(p.retracted)
    tf = true;
    if isfield(p, 'version_reason') && ~isempty(p.version_reason)
        reason = char(p.version_reason);
    end
end
end
