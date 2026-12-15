function url = licenseUrl(licenseName)
% LICENSEURL - the web page of a license, from the name stored on NDI Cloud
%
% URL = ndi.cloud.admin.crossref.conversion.licenseUrl(LICENSENAME)
%
% Returns the web page (a string) of the license called LICENSENAME.
%
% The Creative Commons 4.0 licenses and CC0 1.0 are recognized here
% directly, however they are written: 'CC-BY-4.0', 'CC-BY 4.0',
% 'CC BY 4.0', 'ccBy4_0', 'ccByNcSa4_0', or the full name
% 'Creative Commons Attribution 4.0 International'. Any other name is
% looked up in the openMINDS license list
% (openminds.core.License.fromName).
%
% Example:
%   url = ndi.cloud.admin.crossref.conversion.licenseUrl('CC-BY-4.0')
%   % url = "https://creativecommons.org/licenses/by/4.0/"

    arguments
        licenseName (1,1) string
    end

    url = creativeCommonsUrl(licenseName);
    if ~ismissing(url)
        return;
    end

    licenseDetails = openminds.core.License.fromName(licenseName);
    webpage = string(licenseDetails.webpage);
    url = webpage(1);
end

function url = creativeCommonsUrl(licenseName)
% CREATIVECOMMONSURL - web page of a Creative Commons license, or missing
    url = string(missing);

    key = lower(licenseName);
    key = replace(key, "creative commons", "cc");
    key = replace(key, "international", "");
    key = replace(key, "universal", "");
    key = replace(key, "noncommercial", "nc");
    key = replace(key, "non-commercial", "nc");
    key = replace(key, "noderivatives", "nd");
    key = replace(key, "no derivatives", "nd");
    key = replace(key, "sharealike", "sa");
    key = replace(key, "share alike", "sa");
    key = replace(key, "attribution", "by");
    key = regexprep(key, '[^a-z0-9]', ''); % drop spaces, hyphens, dots, underscores

    switch key
        case "ccby40",     url = "https://creativecommons.org/licenses/by/4.0/";
        case "ccbysa40",   url = "https://creativecommons.org/licenses/by-sa/4.0/";
        case "ccbync40",   url = "https://creativecommons.org/licenses/by-nc/4.0/";
        case "ccbyncsa40", url = "https://creativecommons.org/licenses/by-nc-sa/4.0/";
        case "ccbynd40",   url = "https://creativecommons.org/licenses/by-nd/4.0/";
        case "ccbyncnd40", url = "https://creativecommons.org/licenses/by-nc-nd/4.0/";
        case {"cc010", "cc0"}
            url = "https://creativecommons.org/publicdomain/zero/1.0/";
    end
end
