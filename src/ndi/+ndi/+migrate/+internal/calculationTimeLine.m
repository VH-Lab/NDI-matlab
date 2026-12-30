function txt = calculationTimeLine(rep)
%CALCULATIONTIMELINE The report of did2.convert.resolveCalculationTimes, as
%   one log line.
%
%   TXT = ndi.migrate.internal.calculationTimeLine(REP)
%
%   REP is the report resolveCalculationTimes returns (its
%   `calculation_time_fold`). TXT gives the denominators first
%   (documents_inspected, calculations_seen, already_framed,
%   on_session_time), then how many of the calculations on the session's
%   time were re-framed by their inputs' extent (by the inputs' own time,
%   during one epoch, during several epochs), then how many were not found
%   and why, each reason with its own counter, then the times added.
%   ([a calculation's time is its data's extent], Decided by Jess Haley,
%   2026-12-27, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#741: "Where the inputs' extent cannot be found, the
%   migration report lists the calculation"; the count is printed so a corpus
%   run measures it.)
%
%   A counter the report does not hold prints as `not measured`, never as 0.
%   An empty or non-struct REP gives one line saying the pass reported
%   nothing.

    if isempty(rep) || ~isstruct(rep)
        txt = 'calculation times: not measured (resolveCalculationTimes reported nothing)';
        return;
    end
    g = @(name) countText(rep, name);
    txt = sprintf(['calculation times: %s document(s) inspected, %s calculation(s) ' ...
        'seen, %s already framed, %s on the session''s time; re-framed by their ' ...
        'inputs'' extent %s (inputs'' own time %s, during one epoch %s, during ' ...
        'several epochs %s; readings not combined %s); not found %s (no input %s, ' ...
        'input absent %s, input during the session %s, input framed by no epoch %s, ' ...
        'input with no time %s, input unresolved %s, cycle %s); times added %s, ' ...
        're-validation quarantined %s'], ...
        g('documents_inspected'), g('calculations_seen'), g('already_framed'), ...
        g('on_session_time'), g('reframed'), g('reframed_input_time'), ...
        g('reframed_epoch_during'), g('reframed_several_epochs'), ...
        g('epoch_readings_not_combined'), g('not_found'), g('not_found_no_input'), ...
        g('not_found_input_absent'), g('not_found_input_session'), ...
        g('not_found_input_other_frame'), g('not_found_input_no_time'), ...
        g('not_found_input_unresolved'), g('not_found_cycle'), g('times_added'), ...
        g('rebuild_quarantined'));
end

function t = countText(rep, name)
    t = 'not measured';
    if isfield(rep, name) && isnumeric(rep.(name)) && isscalar(rep.(name)) ...
            && ~isnan(rep.(name))
        t = sprintf('%d', rep.(name));
    end
end
