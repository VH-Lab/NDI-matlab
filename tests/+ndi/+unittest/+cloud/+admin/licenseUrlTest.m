classdef licenseUrlTest < matlab.unittest.TestCase
    % LICENSEURLTEST - tests for ndi.cloud.admin.crossref.conversion.licenseUrl
    %
    % The Creative Commons names are resolved without the openMINDS license
    % list, so these tests do not need it.

    properties (TestParameter)
        ccBy = {'CC-BY-4.0', 'CC-BY 4.0', 'CC BY 4.0', 'cc-by-4.0', 'ccBy4_0', ...
            'Creative Commons Attribution 4.0 International'}
    end

    methods (Test)
        function testCcByHoweverWritten(testCase, ccBy)
            url = ndi.cloud.admin.crossref.conversion.licenseUrl(ccBy);
            testCase.verifyEqual(url, "https://creativecommons.org/licenses/by/4.0/");
        end

        function testOtherCreativeCommonsLicenses(testCase)
            f = @ndi.cloud.admin.crossref.conversion.licenseUrl;
            testCase.verifyEqual(f('ccByNcSa4_0'), ...
                "https://creativecommons.org/licenses/by-nc-sa/4.0/");
            testCase.verifyEqual(f('CC-BY-NC-SA-4.0'), ...
                "https://creativecommons.org/licenses/by-nc-sa/4.0/");
            testCase.verifyEqual(f('Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International'), ...
                "https://creativecommons.org/licenses/by-nc-sa/4.0/");
            testCase.verifyEqual(f('CC-BY-SA-4.0'), ...
                "https://creativecommons.org/licenses/by-sa/4.0/");
            testCase.verifyEqual(f('CC-BY-NC-4.0'), ...
                "https://creativecommons.org/licenses/by-nc/4.0/");
            testCase.verifyEqual(f('CC-BY-ND-4.0'), ...
                "https://creativecommons.org/licenses/by-nd/4.0/");
            testCase.verifyEqual(f('CC-BY-NC-ND-4.0'), ...
                "https://creativecommons.org/licenses/by-nc-nd/4.0/");
            testCase.verifyEqual(f('CC0-1.0'), ...
                "https://creativecommons.org/publicdomain/zero/1.0/");
        end
    end
end
