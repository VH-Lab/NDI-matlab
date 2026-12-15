classdef TestDaqReaderWriterV2 < matlab.unittest.TestCase
%TESTDAQREADERWRITERV2 ndi.daq.reader writes its v1 document into a v1 database.
%
%   A v1 database keeps the v1 `daqreader` / `daqreader_ndr` document of a reader.
%
%   This file also tested the `acquisition_reader` record a v2 database
%   got: the configuration shape, which is gone with its tests (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]).
%   That the reader loads again under its own id from a v2 database is
%   TestDaqSystemWriterV2/testAV2DatabaseGetsTheStatedRigAndLoadsIt.
%
%   Filtered (never passed) when did2.build or a v2 schema with `entity` is
%   missing.

    properties
        Dir
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity` (did-schema #88)');
        end
    end

    methods (TestMethodSetup)
        function makeDir(testCase)
            testCase.Dir = tempname;
            mkdir(testCase.Dir);
            testCase.addTeardown(@() rmdir(testCase.Dir, 's'));
        end
    end

    methods (Test)
        function testAV1DatabaseKeepsTheV1Reader(testCase)
            S = ndi.session.dir('ref1', testCase.Dir);
            testCase.assertFalse(S.writesV2(), 'a new folder was given a v2 database');
            d = ndi.daq.reader.mfdaq.intan().newdocument(S);
            testCase.verifyClass(d, 'ndi.document');
            testCase.verifyEqual(d.document_properties.document_class.class_name, 'daqreader');
            d = ndi.daq.reader.mfdaq.ndr('RHD').newdocument(S);
            testCase.verifyClass(d, 'ndi.document');
            testCase.verifyEqual(d.document_properties.document_class.class_name, 'daqreader_ndr');
        end
    end

end
