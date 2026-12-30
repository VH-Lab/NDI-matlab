function ids = ingestedClockEpochIds(E, heldIngested)
%INGESTEDCLOCKEPOCHIDS The ingested epochs whose clocks a navigator's epoch table asks its reader for.
%
%   IDS = ndi.vintage.ingestedClockEpochIds(E, HELDINGESTED). E is the
%   struct array ndi.vintage.ingestedEpochs returns for a navigator's
%   ingested documents (either vintage: a v1 `epochfiles_ingested`, a
%   migrated `ingestion_manifest`), HELDINGESTED the ids of the ingested
%   epochs ndi.vintage.heldEpochs holds besides those. IDS is a row cellstr:
%   the epoch ids of E, of every vintage, then HELDINGESTED, each once
%   (first seen), none empty.
%
%   These are the ingested epochs of the navigator's epoch table, the ids
%   ndi.daq.system/buildepochtable passes to
%   ndi.daq.reader/ingested2epochs_t0t1_epochclock, so
%   ndi.vintage.epochIndexBuild keeps a clock row for each epoch a read
%   asks about. It used to keep only the V_eta ones and the held ones: the
%   epochs kept whole as v1 (Dab's 25 `epochfiles_ingested`, carry-170) had
%   none, and the first read of every migrated Dab session built and wrote
%   their rows (ndi.vintage.ingestedArchives/fromIndexOrRead, where that
%   happens, took 3.5 s of the 11.6 s v2 probe read, NDI-matlab run
%   52744713634).
%
%   See also ndi.vintage.epochIndexBuild, ndi.vintage.ingestedArchives.

ids = {};
if ~isempty(E)
    ids = reshape({E.epoch_id}, 1, []);
end
ids = [ids, reshape(cellstr(heldIngested), 1, [])];
ids = ids(~cellfun(@isempty, ids));
ids = unique(ids, 'stable');
end
