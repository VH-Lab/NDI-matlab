function [sub, submitted] = suggestTerms(where, options)
%SUGGESTTERMS The staged terms of a v2 dataset or session, as one submission.
%
%   SUB = ndi.v2.suggestTerms(WHERE) gathers the staged terms the v2
%   database of WHERE (an ndi.dataset or an ndi.session) holds into one
%   submission: per term, the label, the definition, the optional ontology
%   and node, the fields that use it, how many current documents use it, an
%   example, the registered terms like it, and `unsupported`, true when
%   its ontology is one NDI cannot look up (no lookup in
%   ndi-ontology-matlab under the prefix did-schema spells it as), so the
%   relay files a lookup issue ([an
%   unsupported ontology files a lookup issue], Jess Haley, 2026-12-21;
%   [lookups for every prefix did-schema knows], Jess Haley, 2026-12-26;
%   ndi.v2.writer.markUnsupported). It writes nothing. The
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
%   [SUB, SUBMITTED] = ndi.v2.suggestTerms(WHERE, 'Submit', true, ...
%       'CloudDatasetId', ID, 'ConfirmNoPHI', true) also sends SUB to NDI
%   Cloud's term-suggestion relay (ndi.cloud.api.datasets.submitTermSuggestion;
%   [term suggestions go through NDI Cloud], Jess Haley, 2026-12-21). ID is
%   the dataset's NDI Cloud id. SUBMITTED has the stored submission's `id`,
%   `link` (the did-schema issue), `submissionUrl` and `issues`. The relay
%   files public GitHub issues carrying each term's label and ontology ids,
%   so nothing is sent unless 'ConfirmNoPHI' is logical true, the
%   submitter's confirmation that the submission contains no protected
%   health information ([a term suggestion from an unpublished dataset
%   needs the submitter's no-PHI confirmation], Jess Haley, 2026-12-22);
%   without it this refuses before reading anything. A refusal by the
%   relay (403, 422) or any other failure raises an error naming the field
%   and the reason; nothing is retried.
%
%   SUB = ndi.v2.suggestTerms(WHERE, 'File', PATH) also saves SUB to the
%   file PATH, as JSON ([term suggestions go through NDI Cloud], Jess
%   Haley, 2026-12-21: "`ndi.v2.suggestTerms` builds the submission and,
%   for now, saves it to a file"). Saving sends nothing. A file that is
%   already there is refused unless 'Overwrite' is true. With 'Submit' too,
%   the file is saved first, so a refused submission is still on disk.
%
%   Example:
%     sub = ndi.v2.suggestTerms(ds);
%     ndi.v2.suggestTerms(ds, 'File', 'term_suggestions.json');
%     struct2table(sub.terms)
%     [~, s] = ndi.v2.suggestTerms(ds, 'Submit', true, ...
%         'CloudDatasetId', cloudId, 'ConfirmNoPHI', true);
%     web(s.link)
%
%   See also ndi.v2.writer.suggestTerms, ndi.v2.resolveStagedTerms,
%   ndi.cloud.api.datasets.submitTermSuggestion.

arguments
    where
    options.Submit (1,1) logical = false
    options.CloudDatasetId (1,1) string = ""
    options.ConfirmNoPHI = false
    options.File (1,1) string = ""
    options.Overwrite (1,1) logical = false
end
submitted = [];
if options.Submit
    ndi.cloud.api.implementation.datasets.requireNoPhiConfirmation(options.ConfirmNoPHI);
    if strlength(options.CloudDatasetId) == 0
        error('ndi:v2:suggestTerms:noCloudDatasetId', ...
            'Not sent: ''Submit'', true needs ''CloudDatasetId'', the dataset''s NDI Cloud id.');
    end
end
if strlength(options.File) > 0 && isfile(options.File) && ~options.Overwrite
    error('ndi:v2:suggestTerms:fileExists', ...
        'Not saved: %s is already there (give ''Overwrite'', true to replace it).', options.File);
end
sub = ndi.v2.writer.suggestTerms(where);
if strlength(options.File) > 0
    saveSubmission(sub, char(options.File));
end
if options.Submit
    [b, submitted] = ndi.cloud.api.datasets.submitTermSuggestion( ...
        options.CloudDatasetId, sub, 'ConfirmNoPHI', options.ConfirmNoPHI);
    if ~b
        filed = '';
        if ~isempty(submitted.id)
            filed = sprintf(' NDI Cloud stored it as %s and filed %d issue(s) before failing: %s.', ...
                submitted.id, numel(submitted.issues), strjoin({submitted.issues.url}, ', '));
        end
        error('ndi:v2:suggestTerms:submitFailed', ...
            'NDI Cloud did not file the term suggestion (HTTP %d): %s.%s Not retried.', ...
            submitted.status, submitted.error, filed);
    end
end
end

function saveSubmission(sub, file)
% SUB as JSON in FILE (UTF-8)
arguments
    sub (1,1) struct
    file (1,:) char
end
txt = jsonencode(sub, 'PrettyPrint', true);
fid = fopen(file, 'w', 'n', 'UTF-8');
if fid < 0
    error('ndi:v2:suggestTerms:fileNotWritten', 'Not saved: %s cannot be opened for writing.', file);
end
closer = onCleanup(@() fclose(fid));
fprintf(fid, '%s', txt);
end
