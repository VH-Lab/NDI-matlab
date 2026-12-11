function t = presentationFileNotAvailable(t, rep, manip, presId)
%PRESENTATIONFILENOTAVAILABLE List a folded presentation whose
%   presentation_time.bin cannot be read where migration runs. Decided by
%   Jess Haley, 2026-12-11 [unreadable presentation file stays attached;
%   term check after nodes] (1), amending [presentation file decoded]: "when
%   a v1 `presentation_time.bin` cannot be read where migration runs (the
%   corpus zips hold no binaries, VH-Lab/NDI-matlab#785 ...), the
%   presentation migrates what its JSON holds and keeps the reference to the
%   binary attached, and the run reports it by id as "presentation file not
%   available"". The file is cannot-be-read when the fold's status
%   (stimulusPresentationToItem REPORT.timing_file) is 'not on this
%   computer', 'declared, not located' or 'unreadable: ...'; the fold then
%   decodes nothing and keeps the file attached (its carryFiles). It is
%   listed in the run's migration report as an input not found
%   (did2.convert.migrationReport 'inputNotFound': document id, class, input
%   'presentation_time.bin', reason 'presentation file not available'),
%   which keeps it only while the document is a v2 document in the end, and
%   counted in the timing census T (T.file_not_available, with the ids in
%   T.file_not_available_ids). REP is the fold's report, MANIP the
%   manipulation or item it wrote ([] when it refused: nothing is listed),
%   PRESID the v1 presentation's id (used when MANIP gives none).
%
%   Called by ndi.migrate.local's resolveStimulusPresentations for each
%   folded presentation, while the run's migration report is held.
%
%   See also ndi.migrate.internal.stimulusPresentationToItem,
%   did2.convert.migrationReport.

if isempty(manip) || ~isfield(rep, 'timing_file')
    return;
end
st = char(rep.timing_file);
if ~(any(strcmp(st, {'not on this computer', 'declared, not located'})) ...
        || strncmp(st, 'unreadable', 10))
    return;
end
docId = '';
cls = 'stimulus_presentation';
try
    docId = char(did2.document.idOf(manip));
    if isfield(manip, 'document_class') && isfield(manip.document_class, 'class_name')
        cls = char(manip.document_class.class_name);
    end
catch
end
if isempty(docId)
    docId = char(presId);
end
did2.convert.migrationReport('inputNotFound', docId, cls, 'presentation_time.bin', ...
    'presentation file not available');
t.file_not_available = t.file_not_available + 1;
t.file_not_available_ids{end+1} = docId;
end
