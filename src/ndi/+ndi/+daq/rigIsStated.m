function tf = rigIsStated(schemaCache)
%RIGISSTATED True when a rig's acquisition setup is written as statements about the rig.
%
%   TF = ndi.daq.rigIsStated() is true when the loaded did-schema RETIRES the
%   acquisition configuration classes: `acquisition_configuration` (or its
%   old name `acquisition_system`) is listed as retired in the schema's
%   class_disposition_meta.json (did2.schema.retiredIndex), or the schema
%   declares `entity` but neither configuration class. Otherwise (did-schema
%   `main` today, and any schema that still holds the class) it is false and
%   the writers write today's shape exactly: acquisition_configuration,
%   acquisition_reader, epoch_file_pattern, epoch_parameter_reader and their
%   class-string software entities. With no DID-matlab schema cache it is
%   false.
%
%   TF = ndi.daq.rigIsStated(CACHE) asks the did2.schema.cache CACHE.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-10 [DAQ setup is statements about the rig]: "The four
%   configuration classes and the class-string software entities retire."
%   The siblings write the new shape before did-schema retires the classes
%   (CLAUDE.md, "Changes the siblings must follow land in the siblings
%   first"), so a writer asks the schema in use, as
%   ndi.vintage.acquisitionConfigurationClass does for the 2026-11-19 rename.
%
%   See also ndi.daq.rigStatementDocuments, ndi.vintage.acquisitionConfigurationClass.

arguments
    schemaCache = []
end

tf = false;
try
    if isempty(schemaCache)
        schemaCache = did2.schema.cache.shared();
    end
    names = {'acquisition_configuration', 'acquisition_system'};
    if ~isempty(fieldnames(schemaCache.classDisposition))
        ix = did2.schema.retiredIndex(schemaCache.classDisposition);
        if ix.present && any(cellfun(@(n) isKey(ix.byName, n), names))
            tf = true;
            return;
        end
    end
    tf = schemaCache.hasClass('entity') && ...
        ~any(cellfun(@(n) schemaCache.hasClass(n), names));
catch
    tf = false;   % no did2 schema cache: today's shape
end
end
