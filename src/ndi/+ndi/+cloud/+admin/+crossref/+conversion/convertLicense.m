function licenseObj = convertLicense(cloudDataset)
% CONVERTLICENSE - make the Crossref license element from a cloud dataset's license
%
% LICENSEOBJ = ndi.cloud.admin.crossref.conversion.convertLicense(CLOUDDATASET)
%
% Returns a crossref.model.AiProgram that points to the web page of the
% license named in CLOUDDATASET.license, or an empty AiProgram if the
% dataset has no license.
%
% The web page is found with ndi.cloud.admin.crossref.conversion.licenseUrl.

    if ~isfield(cloudDataset, 'license') || isempty(cloudDataset.license)
        licenseObj = crossref.model.AiProgram.empty;
    else
        licenseUrl = ndi.cloud.admin.crossref.conversion.licenseUrl(cloudDataset.license);

        licenseObj = crossref.model.AiProgram(...
            "LicenseRef", crossref.model.AiLicenseRef(...
                "Value", licenseUrl));
    end
end
