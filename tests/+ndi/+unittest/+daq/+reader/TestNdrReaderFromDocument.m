classdef TestNdrReaderFromDocument < matlab.unittest.TestCase
%TESTNDRREADERFROMDOCUMENT The two NDR readers built from a v1 reader document.
%
%   VH-Lab/NDI-matlab#1449: #1448 (648fd012) changed ndi.daq.readerStringOf
%   and the two `ndr` readers' error for a reader document with no reader
%   string, and codecov/patch reported none of the changed lines run. On V2
%   at 76704003 Codecov reports readerStringOf covered (4 of 4 lines, by
%   ndi.unittest.v2.TestFlatFieldRenames) and the error line of each reader
%   missed. This class runs the session-and-document constructor of
%   ndi.daq.reader.mfdaq.ndr and ndi.daq.reader.image.ndr in the No Cloud
%   suite, whose coverage report is the one uploaded to Codecov
%   (run-tests.yml, testToolboxNoCloud): the reader string is read from the
%   v1 `daqreader_ndr` document, and a document with none is refused with
%   each reader's own error. It needs no v2 schema and no DID-matlab V2.

    properties
        Session
    end

    methods (TestMethodSetup)
        function makeSession(testCase)
            d = tempname;
            mkdir(d);
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.Session = ndi.session.dir('ndr_from_document', d);
        end
    end

    methods (Test)
        function testTheMfdaqReaderTakesTheDocumentsReaderString(testCase)
            r = ndi.daq.reader.mfdaq.ndr(testCase.Session, ndi.document(v1Reader('RHD')));
            testCase.verifyEqual(r.ndr_reader_string, 'RHD');
            testCase.verifyEqual(r.id(), 'r_1', 'the reader is the document');
        end

        function testTheMfdaqReaderRefusesADocumentWithNoReaderString(testCase)
            testCase.verifyError(@() ndi.daq.reader.mfdaq.ndr(testCase.Session, ...
                ndi.document(v1Reader(''))), 'NDI:daqreaderndr:noReaderString');
        end

        function testTheImageReaderTakesTheDocumentsReaderString(testCase)
            r = ndi.daq.reader.image.ndr(testCase.Session, ndi.document(v1Reader('tiffstack')));
            testCase.verifyEqual(r.ndr_reader_string, 'tiffstack');
            testCase.verifyEqual(r.id(), 'r_1', 'the reader is the document');
        end

        function testTheImageReaderRefusesADocumentWithNoReaderString(testCase)
            testCase.verifyError(@() ndi.daq.reader.image.ndr(testCase.Session, ...
                ndi.document(v1Reader(''))), 'NDI:daqreaderimagendr:noReaderString');
        end
    end
end

function r = v1Reader(readerString)
% a v1 `daqreader_ndr` document (as ndi.unittest.v2.TestFlatFieldRenames
% builds one); READERSTRING '' = the field is absent
arguments
    readerString {mustBeText}
end
r = struct();
r.document_class = struct('class_name', 'daqreader_ndr', 'class_version', 1, ...
    'superclasses', struct('class_name', {'base', 'daqreader'}));
r.depends_on = struct('name', {}, 'value', {});
r.base = struct('id', 'r_1', 'session_id', 's_1', 'name', '', ...
    'datestamp', '2026-12-10T00:00:00Z');
r.daqreader = struct();
r.daqreader_ndr = struct();
if ~isempty(readerString)
    r.daqreader_ndr.ndr_reader_string = char(readerString);
end
end
