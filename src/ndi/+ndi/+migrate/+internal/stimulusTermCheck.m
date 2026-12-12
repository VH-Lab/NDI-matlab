function [armed, blocking] = stimulusTermCheck(cmd, value)
%STIMULUSTERMCHECK Whether stimulusMethod builds with DID's term check on, and what still blocks it.
%
%   [ARMED, BLOCKING] = ndi.migrate.internal.stimulusTermCheck() says
%   whether ndi.migrate.internal.stimulusMethod builds a stimulus `method`
%   with the T19 TermRegistry check ON (ARMED true), and lists in BLOCKING
%   (an n x 2 cell {term name, decision tag}) the decided terms the corpora's
%   stimuli write that have no node in did-schema's term registry yet.
%   ARMED is true exactly when BLOCKING is empty.
%
%   Decided by Jess Haley, 2026-12-11 [unreadable presentation file stays
%   attached; term check after nodes] (2) (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): "the term check at NDI's
%   `stimulusMethod` is switched back on once every term the corpora's
%   stimuli write has its node (guarded by NDI-matlab's test that fails while
%   a decided term lacks one); after that, a stimulus kind that is not
%   registered is refused and its presentation reported as not migrated
%   ([corpora first])". The refusal is stimulusPresentationToItem's (carry-084,
%   with the terms named); until then the check is off while the document is
%   built (ndi.migrate.internal.termRegistryOff), as before.
%
%   THE BLOCKING TERMS. The setting terms the recipes write are checked by
%   TestStimulusRecipe (testEveryTermTheRecipesWriteIsRegistered: every
%   {node, name} registered, no name-only variable), and a setting whose
%   term is decided but not yet in this repository's table with its node is
%   CARRIED, not written (ndi.migrate.internal.stimulusSettingTerm
%   '-pending'), so neither blocks the check. What blocks it is the
%   stimulus KIND term (`method.term`) of a corpus kind that the recipe does
%   not yet write as a registered {node, name}: a name alone is not the
%   registered term (did2.schema.termRegistered), so DID's check refuses it.
%   BLOCKING is {term name, decision}: of "grating" ([one grating kind],
%   EMPTY:0000584), "dense noise", "grid square flash", "shape movie" and
%   "blank screen" ([stimulus kinds defined], EMPTY:0000572-0000575), the
%   ones the term registry in use holds with no node. The recipes write
%   each as ndi.migrate.internal.stimulusKindTerm reads it from that
%   registry, so on a did-schema that registers all five nothing blocks and
%   the check is on; on one that does not (did-schema main before the
%   terms), the rows not registered block it. TestStimulusRecipe
%   (testTheStimulusTermCheckWaitsOnlyForCorpusKindTerms) fails while a
%   row's recipe term is registered, or while a corpus kind's recipe term
%   is not registered and has no row, so the check is switched on by that
%   edit and no other. The corpus kinds are those of [stimulus kinds
%   defined] (B, Dab, Soph, 20211116), [one grating kind] (B 33,873
%   gratings) and the flashed bars (registered, EMPTY:0000366).
%   Proposed (not decided): which kinds count as the corpora's.
%
%   PREV = ndi.migrate.internal.stimulusTermCheck('-force', TF) makes ARMED
%   TF regardless of BLOCKING (for a test of the armed path), and returns
%   the previous setting; TF [] clears it.
%
%   See also ndi.migrate.internal.stimulusMethod,
%   ndi.migrate.internal.stimulusPresentationToItem,
%   ndi.migrate.internal.stimulusSettingTerm.

persistent forced
if nargin >= 1 && strcmp(cmd, '-force')
    armed = forced;
    blocking = {};
    if nargin < 2 || isempty(value)
        forced = [];
    else
        forced = logical(value);
    end
    return;
end
candidates = {
    'grating',           'one grating kind';
    'dense noise',       'stimulus kinds defined';
    'grid square flash', 'stimulus kinds defined';
    'shape movie',       'stimulus kinds defined';
    'blank screen',      'stimulus kinds defined'};
% a row blocks while the term registry in use holds no node for it: the
% recipes write each as ndi.migrate.internal.stimulusKindTerm reads it
keep = cellfun(@(n) ~isstruct(ndi.migrate.internal.stimulusKindTerm(n)), candidates(:, 1));
blocking = candidates(keep, :);
if ~isempty(forced)
    armed = forced;
else
    armed = isempty(blocking);
end
end
