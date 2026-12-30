classdef TestWriterBlankForm < matlab.unittest.TestCase
%TESTWRITERBLANKFORM The writer stores an unordered relation as did2.build does.
%
%   did2.build.document leaves an optional field that is not given out of
%   the document (fillBlock; private/fillField: "sub-fields that are not
%   given are LEFT OUT, never filled with their blank_value"), with one
%   exception: did2.build.directedRelation writes `order` -1 when no 'Order'
%   is given ("An absent 'Order' writes -1 explicitly"), -1 being the
%   schema's blank ("-1 (the blank) means unordered", did-schema
%   directed_relation.json). The writer writes the same, so one unordered
%   relation has one stored form, and no stored or migrated document has to
%   change:
%     - a relation written with no order stores the JSON
%       did2.build.directedRelation builds with no 'Order';
%     - a did2.build relation written again by a writer row is unchanged.
%
%   Filtered when mksqlite, did2.build, the commit log or a v2 schema with
%   `entity` is missing.

    properties
        Db
    end

    methods (TestClassSetup)
        function needV2(testCase)
            testCase.assumeTrue(~isempty(which('mksqlite')), 'mksqlite is not on the path');
            testCase.assumeTrue(~isempty(which('did2.build.directedRelation')), ...
                'did2.build (DID-matlab V2) is not on the path');
            testCase.assumeTrue(ismember('commits', methods('did2.database.sqlitedb')), ...
                'the database has no commit log (DID-matlab claude/v2-writer)');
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
            testCase.Db = did2.database.sqlitedb(fullfile(d, 'writer.sqlite'));
            testCase.addTeardown(@() rmdir(d, 's'));
            testCase.addTeardown(@() testCase.Db.close());
        end
    end

    methods (Test)
        function testARelationWithNoOrderIsStoredAsDid2BuildWritesIt(testCase)
            db = testCase.Db;
            r = ndi.v2.batch(db, placedMouse(), 'By', 'test');
            testCase.assertEmpty(r.refusals);
            testCase.assertTrue(r.committed);
            pin = r.per_row(strcmp({r.per_row.class}, 'directed_relation')).id;
            written = props(db.get(pin));
            testCase.verifyEqual(ndi.v2.blockOf(written, 'directed_relation', 'order', []), -1, ...
                'no order given: the blank -1, as did2.build.directedRelation writes it');
            built = props(did2.build.directedRelation(oneEdge(written, 'child_id'), ...
                oneEdge(written, 'parent_id'), ndi.v2.blockOf(written, 'directed_relation', 'relation'), ...
                'SessionId', '', 'Id', pin, ...
                'CreationTimestamp', char(written.document_creation_timestamp)));
            testCase.verifyEqual(comparable(written), comparable(built), ...
                'the writer stores the JSON did2.build.directedRelation builds with no Order');
        end

        function testADid2BuildRelationWrittenAgainIsUnchanged(testCase)
            db = testCase.Db;
            rows = placedMouse();
            ents = rmfield(rows, 'relations');
            % the entities first (a session and an organism), then the
            % relation as did2.build writes it, outside the writer
            r = ndi.v2.batch(db, ents, 'By', 'test');
            testCase.assertEmpty(r.refusals);
            testCase.assertTrue(r.committed);
            mouse = r.per_row(strcmp({r.per_row.label}, 'mouse_0001')).id;
            session = r.per_row(strcmp({r.per_row.label}, 'session_2026_12_01')).id;
            rel = ndi.v2.vocabTerm('relation', 'participates_in');
            doc = did2.build.directedRelation(mouse, session, rel, 'SessionId', '');
            % did2.build gives the document's properties; the database adds a
            % did2.document (sqlitedb.add)
            db.add(did2.document(doc));
            id = ndi.document.idOf(doc);
            % the same relation as a writer row, with no order: found, unchanged
            r = ndi.v2.batch(db, rows, 'By', 'test');
            testCase.assertEmpty(r.refusals);
            pr = r.per_row(strcmp({r.per_row.class}, 'directed_relation'));
            testCase.assertNumElements(pr, 1);
            testCase.verifyEqual(pr.id, id, 'the writer finds the did2.build relation by its key');
            testCase.verifyEqual(pr.outcome, 'unchanged', ...
                'a re-write of a did2.build relation writes nothing');
            testCase.verifyEqual(db.currentVersion(id), 1);
        end
    end
end

function rows = placedMouse()
% a session, an organism, and the organism's participation, with no order
rows = struct();
rows.entities = {struct('rows', struct('at_row', 'session_2026_12_01', ...
                        'local_identifier', 'session_2026_12_01'), ...
                        'spec', ndi.v2.writer.kindSpec('entity', 'Session')), ...
                 struct('rows', struct('at_row', 'mouse_0001', 'local_identifier', 'mouse_0001'), ...
                        'spec', ndi.v2.writer.kindSpec('entity', 'organism'))};
rows.relations = struct('rows', struct('child', 'mouse_0001', 'parent', 'session_2026_12_01'), ...
    'spec', ndi.v2.writer.kindSpec('relation', 'participates in'));
end

function p = props(doc)
% the document as a database gives it back: through JSON
p = jsondecode(jsonencode(ndi.v2.props(doc)));
end

function t = comparable(p)
% canonical JSON without what the database stamps on a version, edges in
% name order
drop = intersect(fieldnames(p), {'version', 'version_reason', 'version_by', 'retracted'});
p = rmfield(p, drop);
if isfield(p, 'depends_on') && ~isempty(p.depends_on)
    d = p.depends_on;
    if iscell(d), d = [d{:}]; end
    [~, o] = sort({d.name});
    p.depends_on = d(o);
end
t = ndi.v2.writer.canonicalJson(p);
end

function id = oneEdge(p, name)
ids = ndi.v2.edgeIds(p, name);
assert(numel(ids) == 1, 'expected one %s edge, found %d', name, numel(ids));
id = ids{1};
end
