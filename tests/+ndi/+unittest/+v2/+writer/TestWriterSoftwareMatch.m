classdef TestWriterSoftwareMatch < matlab.unittest.TestCase
%TESTWRITERSOFTWAREMATCH The v2 writer builds with its database, so did2.build can warn about software.
%
%   [two software links] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): "the builder warns when the
%   programs differ". VH-Lab/DID-matlab#783 gives did2.build.document a
%   'Database' option: given one, it reads an interaction's shared method
%   (`method_id`) and both software entities there and warns
%   did2:build:softwareDiffers, never refusing, when the interaction's
%   software and its method's name different programs.
%   ndi.v2.writer.context passes its database as that option
%   (CTX.buildDatabase) only when the did2.build.document on the path
%   declares it, so an older DID-matlab builds as before.
%
%   The cases: CTX.buildDatabase is the database exactly when DID-matlab
%   declares the option; with it, CTX.build warns for different programs
%   and still builds, and is quiet for two versions of one program.
%   The builder cases are filtered when DID-matlab predates #783, and the
%   class when mksqlite, did2.build or a v2 schema with `entity` is missing.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).

    properties
        Db
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
        end
    end

    methods (TestMethodSetup)
        function openDb(testCase)
            d = tempname;
            mkdir(d);
            testCase.Db = did2.database.sqlitedb(fullfile(d, 'software.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
            % made-up method terms, as DID-matlab's testBuildSoftwareMatch
            prev = did2.schema.cache.strictMode('TermRegistry', false);
            testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
        end
    end

    methods (Test)
        function testTheDatabaseIsPassedOnlyWhenDIDTakesIt(testCase)
            ctx = ndi.v2.writer.context(testCase.Db);
            if declaresDatabase()
                testCase.verifySameHandle(ctx.buildDatabase, testCase.Db, ...
                    'did2.build.document declares Database: the writer passes its database');
            else
                testCase.verifyEmpty(ctx.buildDatabase, ...
                    'an older did2.build.document: no option is passed');
            end
        end

        function testDifferentProgramsWarnAndStillBuild(testCase)
            testCase.assumeTrue(declaresDatabase(), ...
                'did2.build.document has no Database option (DID-matlab#783 not on the path)');
            [ctx, args] = testCase.observation('Kilosort', 'Kilosort@2.5', 'JRCLUST', 'JRCLUST@4.0');
            testCase.verifyWarning(@() ctx.build(args{:}), 'did2:build:softwareDiffers');
            w = warning('off', 'did2:build:softwareDiffers');
            restore = onCleanup(@() warning(w));
            [doc, code, msg] = ctx.build(args{:});
            clear restore
            testCase.verifyEmpty(code, msg);
            testCase.verifyNotEmpty(doc, 'a warning, never a refusal');
        end

        function testTwoVersionsOfOneProgramAreQuiet(testCase)
            testCase.assumeTrue(declaresDatabase(), ...
                'did2.build.document has no Database option (DID-matlab#783 not on the path)');
            [ctx, args] = testCase.observation('Kilosort', 'Kilosort@2.5', 'Kilosort', 'Kilosort@3.0');
            [doc, code, msg] = testCase.verifyWarningFree(@() ctx.build(args{:}));
            testCase.verifyEmpty(code, msg);
            testCase.verifyNotEmpty(doc);
        end
    end

    methods
        function [ctx, args] = observation(testCase, ranName, ranId, cfgName, cfgId)
            % the stored software that ran and the software a stored shared
            % method's settings are for, and CTX.build's arguments for an
            % observation that names both
            db = testCase.Db;
            ran = software(ranName, ranId);
            cfg = software(cfgName, cfgId);
            m = did2.build.method('whole-cell patch clamp', ...
                did2.build.parameter(did2.build.term('NCIT:C48228', 'Threshold'), 'Value', 100), ...
                'SoftwareId', idOf(cfg));
            db.add({did2.document(ran), did2.document(cfg), did2.document(m)});
            ctx = ndi.v2.writer.context(db);
            spec = struct('className', 'observation', 'valueKind', 'voltage');
            fields = struct('variable', did2.build.term('AFO:AFR_0001916', 'voltage'), ...
                'value', did2.build.valueCell('voltage', 0.01));
            edges = {'entity_id', did.ido.unique_id(), []; ...
                'time_reference_id', did.ido.unique_id(), []; ...
                'method_id', idOf(m), []; ...
                'software_id', idOf(ran), []};
            args = {spec, fields, edges, did.ido.unique_id(), ctx.now, []};
        end
    end
end

function tf = declaresDatabase()
% whether did2.build.document declares 'Database' (VH-Lab/DID-matlab#783)
f = which('did2.build.document');
tf = ~isempty(f) && ~isempty(regexp(fileread(f), '^\s*options\.Database\s*=', 'once', 'lineanchors'));
end

function e = software(name, lid)
node = did2.build.vocabulary('entity_type', 'software');
fields = struct('type', did2.build.term(node, 'software'), 'local_identifier', lid, 'name', name);
e = did2.build.document('entity', fields);
end

function id = idOf(d)
id = did2.document.idOf(d);
end
