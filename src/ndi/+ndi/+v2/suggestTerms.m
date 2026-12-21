function sub = suggestTerms(where)
%SUGGESTTERMS The staged terms of a v2 dataset or session, as one submission.
%
%   SUB = ndi.v2.suggestTerms(WHERE) gathers the staged terms the v2
%   database of WHERE (an ndi.dataset or an ndi.session) holds into one
%   submission: per term, the label, the definition, the optional ontology
%   and node, the fields that use it, how many current documents use it, an
%   example, and the registered terms like it. It writes nothing. The
%   submission's form and where it goes are
%   Waltham-Data-Science/did-schema#605; the flow's look is mockups to Jess
%   Haley ([v2 writer design], Jess Haley, 2026-12-18: "terms not in the
%   registry may be staged (label + definition) and submitted with
%   `suggestTerms`"; did-schema docs/plans/did_v2_writer_spec.md section 10).
%
%   A term is staged by a write call's 'StagedTerms' option (ndi.entity.create,
%   ndi.statement.create, ndi.relation.create, ndi.v2.batch). Once it is
%   registered, ndi.v2.resolveStagedTerms writes its documents again with
%   its node. A release refuses while any current document holds one.
%
%   Example:
%     sub = ndi.v2.suggestTerms(ds);
%     struct2table(sub.terms)
%
%   See also ndi.v2.writer.suggestTerms, ndi.v2.resolveStagedTerms.

sub = ndi.v2.writer.suggestTerms(where);
end
