function doc = stimulusMethod(recipe, sessionId, creationTimestamp)
%STIMULUSMETHOD One stimulus, given as a recipe, as a standalone `method`
%   document (did-schema #88, V_eta_method_plan.md, signed 2026-10-21).
%
%   DOC = ndi.migrate.internal.stimulusMethod(RECIPE, SESSIONID, TIMESTAMP)
%   builds the `method` document {term, parameters} for RECIPE (from
%   ndi.migrate.internal.stimulusRecipe / gratingRecipe, or a Hartley basis
%   entry built the same way) with did2.build.method, so the shape is read from the schema in
%   use and never written here. An `item`'s `item_id` names one of these per
%   distinct stimulus.
%
%   A recipe entry's form is 'quantity', 'matrix', 'count', 'term' or 'text';
%   its variable, unit and term are a {node, name} struct where a registered
%   term matches, else a name. Most are LABELS ({name}, no node): the plan
%   says so ("until the term registry carries them -- follow-up (a)"), so
%   the T19 TermRegistry check is off while the document is built, exactly as
%   DID-matlab's batch passes do, UNTIL every term the corpora's stimuli
%   write has its node: then it is on ([unreadable presentation file stays
%   attached; term check after nodes] (2), Jess Haley, 2026-12-11;
%   ndi.migrate.internal.stimulusTermCheck says which, and what still blocks
%   it), and a term that is not registered is refused
%   (did2:build:unregisteredTerm; stimulusPresentationToItem refuses the
%   presentation). Validation is left to the caller's v1_to_v2 fold, as for
%   every other second-pass document.

arguments
    recipe (1,1) struct
    sessionId (1,:) char
    creationTimestamp (1,:) char
end

if ~ndi.migrate.internal.stimulusTermCheck()
    restore = ndi.migrate.internal.termRegistryOff(); %#ok<NASGU>
end

params = ndi.migrate.internal.recipeParameterList(recipe.parameters);
doc = did2.build.method(recipe.term, params, 'SessionId', sessionId, ...
    'CreationTimestamp', creationTimestamp, 'Validate', false);
% where membership is stated, did2.build stores no session: kept for this run
ndi.migrate.internal.bodySessions('record', doc, sessionId);
end
