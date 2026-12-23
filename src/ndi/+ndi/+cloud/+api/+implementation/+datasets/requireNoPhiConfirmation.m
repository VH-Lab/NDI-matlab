function requireNoPhiConfirmation(confirmed)
%REQUIRENOPHICONFIRMATION Refuse a term suggestion the submitter has not confirmed holds no PHI.
%
%   ndi.cloud.api.implementation.datasets.requireNoPhiConfirmation(CONFIRMED)
%   returns when CONFIRMED is logical true and otherwise raises
%   NDI:cloud:termSuggestion:noPhiConfirmation. It is called before
%   anything is sent: the relay refuses a submission without the
%   submitter's confirmation (403, field noPhiAttestation), and the client
%   refuses it first, locally, so that no request is made at all.
%
%   It builds did-schema docs/plans/did_v2_go_forward_class_audit.md [a
%   term suggestion from an unpublished dataset needs the submitter's
%   no-PHI confirmation] (Jess Haley, 2026-12-22): a suggestion may come
%   from any dataset the submitter can write to, published or not, "if
%   the submitter confirms that the submission contains no protected
%   health information".
%
%   Only logical true counts: 1, 'yes', "true" and an empty value do not.
%
%   See also: ndi.cloud.api.datasets.submitTermSuggestion, ndi.v2.suggestTerms

    if ~(islogical(confirmed) && isscalar(confirmed) && confirmed)
        error('NDI:cloud:termSuggestion:noPhiConfirmation', ['%s'], ...
            ['Not sent. A term suggestion is stored on NDI Cloud, and its labels and ', ...
             'ontology ids are posted as public GitHub issues. Confirm that this ', ...
             'submission contains no protected health information (in its labels, ', ...
             'definitions, ontology ids, example documents or field paths) by passing ', ...
             '''ConfirmNoPHI'', true. Nothing was sent to NDI Cloud.']);
    end
end
