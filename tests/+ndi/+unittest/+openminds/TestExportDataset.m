classdef TestExportDataset < matlab.unittest.TestCase
%TESTEXPORTDATASET ndi.openminds.exportDataset on a small made-up v2 dataset.
%
%   The dataset is built with the public v2 builders (did2.build.*,
%   ndi.setup.V2.entityDocuments / registeredTerm, ndi.v2.vocabTerm):
%
%     dataset   a Data Set entity with a name, notes and a DOI, a short
%               name, a version number and a release date, and a
%               copyrightYear date assertion (2024)
%     people    Ada Lovelace (ORCID, affiliated with the organization),
%               Grace Hopper, Alan Turing
%     relations author Ada (order 0) and Grace (order 1, with CRediT roles
%               writing - original draft and conceptualization on the
%               author edge, as the Haley import writes them); contributor Alan with roles data
%               curation, visualization and corresponding author;
%               maintainer Grace; copyrightHolder the organization;
%               subjectOf a publication with a DOI; hosted_by the
%               organization (no crosswalk row reads it)
%
%   and checks the decided lines of did-schema
%   docs/plans/did_v2_go_forward_class_audit.md: [one dataset exports as
%   Dataset and version], [unmapped roles not exported], [custodian exports
%   as custodianship], [copyright year is a date assertion], [documentation
%   from subjectOf], [openMINDS export answers] (the corresponding
%   author is not exported; a person's affiliations are those listed within
%   the dataset; DatasetVersion's fields from the dataset's assertions),
%   [author roles read from author edges] (here and on the Haley import's
%   own dataset metadata, ndi.setup.V2.datasetMetadata over
%   import_V2_spec.json), [dataset DOI on the version], [first
%   documentation exported] and [documentation identifier prefers a DOI].
%
%   Needs DID-matlab's did2.build, a v2 schema with the openMINDS crosswalk
%   on DID_SCHEMA_PATH, and openMINDS_MATLAB (`latest`) on the path;
%   without them every test is filtered with the reason.

    properties
        Docs
        Id
    end

    methods (TestClassSetup)
        function build(testCase)
            testCase.assumeTrue(~isempty(which('did2.build.document')), ...
                'did2.build (DID-matlab V2) is not on the path');
            schemaPath = getenv('DID_SCHEMA_PATH');
            testCase.assumeTrue(~isempty(schemaPath) && ...
                isfile(ndi.v2.schemaFile(schemaPath, 'entity.json')), ...
                'DID_SCHEMA_PATH does not hold a v2 schema with `entity`');
            testCase.assumeTrue(isfile(ndi.v2.schemaFile(schemaPath, ...
                'did_v2_openminds_crosswalk.json')), ...
                'DID_SCHEMA_PATH holds no openMINDS crosswalk');
            testCase.assumeTrue(exist('openminds.core.products.DatasetVersion', 'class') == 8, ...
                'openMINDS_MATLAB (`latest` types) is not on the path');
            [testCase.Docs, testCase.Id] = buildDataset(true, true);
        end
    end

    methods (Test)
        function testOneDatasetIsDatasetAndVersion(testCase)
            [ds, dv, report] = ndi.openminds.exportDataset(testCase.Docs);
            testCase.verifyClass(ds, 'openminds.core.products.Dataset');
            testCase.verifyClass(dv, 'openminds.core.products.DatasetVersion');
            testCase.verifyClass(dv.isVersionOf, 'openminds.core.products.Dataset');
            testCase.verifyEqual(dv.isVersionOf.fullName, ds.fullName);
            testCase.verifyEqual(ds.fullName, "Example foraging dataset");
            testCase.verifyEqual(dv.fullName, "Example foraging dataset");
            testCase.verifyEqual(ds.description, "Worms foraging on food patches.");
            testCase.verifyEqual(dv.shortName, "Foraging");
            testCase.verifyEqual(ds.shortName, "Foraging");
            testCase.verifyEqual(dv.versionIdentifier, "1.0.0");
            testCase.verifyEqual(dv.releaseDate, datetime(2025, 3, 1));
            doi = dv.digitalIdentifier;
            testCase.verifyClass(doi, 'openminds.core.digitalidentifier.DOI');
            testCase.verifyEqual(doi.identifier, "https://doi.org/10.5555/dataset.1");
            % the denominator, first
            testCase.verifyEqual(report.documents, numel(testCase.Docs));
            testCase.verifyEqual(report.datasetId, testCase.Id.dataset);
            testCase.verifyGreaterThan(report.statements, 0);
            testCase.verifyGreaterThan(report.relations, 0);
        end

        function testContributionsThroughTheCrosswalk(testCase)
            [ds, dv, report] = ndi.openminds.exportDataset(testCase.Docs);
            types = {report.contributions.type};
            % author: one ordered authoring contribution, then one per
            % mapped CRediT role on the author edges ([author roles read
            % from author edges]); contributor: one per mapped CRediT role;
            % maintainer: custodianship
            testCase.verifyEqual(types, {'authoring', 'scientificWriting', 'curation', 'custodianship'});
            author = report.contributions(strcmp(types, 'authoring'));
            testCase.verifyEqual(author.contributors, {testCase.Id.ada, testCase.Id.grace});
            writing = report.contributions(strcmp(types, 'scientificWriting'));
            testCase.verifyEqual(writing.contributors, {testCase.Id.grace});
            testCase.verifyEqual(writing.edge, 'author');
            custodian = report.contributions(strcmp(types, 'custodianship'));
            testCase.verifyEqual(custodian.contributors, {testCase.Id.grace});
            c = dv.contribution;
            testCase.verifyNumElements(c, 4);
            names = arrayfun(@(x) string(x.type.name), c);
            % openMINDS' own label of the scientificWriting instance
            testCase.verifyEqual(names, ["authoring", "scientific writing", "curation", "custodianship"]);
            testCase.verifyNumElements(ds.contribution, 4);
        end

        function testUnmappedRolesReportedNotExported(testCase)
            [~, ~, report] = ndi.openminds.exportDataset(testCase.Docs);
            n = report.notExported;
            onContribution = n(strcmp({n.property}, 'contribution'));
            items = {onContribution.item};
            % conceptualization/visualization ([unmapped roles not exported])
            % and the corresponding author (G108(3)) are left out, and said so
            testCase.verifyTrue(any(startsWith(items, 'visualization')), strjoin(items, ' | '));
            testCase.verifyTrue(any(startsWith(items, 'corresponding author')), strjoin(items, ' | '));
            testCase.verifyFalse(any(startsWith(items, 'data curation')), strjoin(items, ' | '));
            % a mapped role on an author edge is exported ([author roles
            % read from author edges]), an unmapped one reported
            testCase.verifyFalse(any(startsWith(items, 'writing - original draft')), strjoin(items, ' | '));
            concept = onContribution(startsWith(items, 'conceptualization'));
            testCase.verifyNumElements(concept, 1, strjoin(items, ' | '));
            testCase.verifyTrue(contains(concept.why, 'export: false'), concept.why);
            testCase.verifyTrue(contains(concept.item, testCase.Id.grace), concept.item);
        end

        function testHaleyAuthorRolesExport(testCase)
            % the Haley import's own dataset metadata: the CRediT roles are
            % on its `has_author` edges ([author roles read from author edges])
            specFile = fullfile(fileparts(which('ndi.setup.conv.haley.import_V2')), ...
                'import_V2_spec.json');
            testCase.assumeTrue(isfile(specFile), 'the Haley import spec is not on the path');
            spec = jsondecode(fileread(specFile));
            result = ndi.setup.V2.datasetMetadata(spec, did.ido.unique_id());
            docs = result.documents;
            authors = spec.dataset.authors;
            if isstruct(authors)
                authors = num2cell(authors);
            end
            testCase.assumeGreaterThan(numel(authors), 0, 'the Haley spec lists no authors');
            dsId = result.ids('#dataset');
            % the shape: one has_author edge per author, carrying its roles
            nRoleEdges = 0;
            for k = 1:numel(docs)
                p = ndi.v2.props(docs{k});
                if ~ndi.v2.hasBlock(p, 'directed_relation') || ...
                        ~ndi.v2.vocabIs('relation', ndi.v2.blockOf(p, 'directed_relation', 'relation'), 'has_author')
                    continue;
                end
                testCase.verifyEqual(ndi.v2.edgeIds(p, 'child_id'), {dsId});
                if isfield(ndi.v2.blockStruct(p, 'directed_relation'), 'roles') && ~isempty(ndi.v2.blockOf(p, 'directed_relation', 'roles'))
                    nRoleEdges = nRoleEdges + 1;
                end
            end
            testCase.assumeGreaterThan(nRoleEdges, 0, 'the Haley import puts no roles on has_author');

            [~, dv, report] = ndi.openminds.exportDataset(docs);
            testCase.verifyEqual(report.datasetId, dsId);
            cw = ndi.openminds.crosswalk();
            roleRows = cw.contribution_types.roles;
            if isstruct(roleRows)
                roleRows = num2cell(roleRows);
            end
            c = report.contributions;
            n = report.notExported;
            expected = 1;   % the authoring contribution
            for k = 1:numel(authors)
                pid = result.ids(authors{k}.person);
                for r = reshape(cellstr(authors{k}.roles), 1, [])
                    rr = roleRows(cellfun(@(x) strcmpi(x.role.name, r{1}), roleRows));
                    testCase.assertNumElements(rr, 1, r{1});
                    rr = rr{1};
                    if isfield(rr, 'export') && rr.export
                        expected = expected + 1;
                        hit = strcmp({c.type}, char(rr.openminds.name)) & strcmp({c.edge}, 'author') ...
                            & cellfun(@(x) isequal(x, {pid}), {c.contributors});
                        testCase.verifyEqual(nnz(hit), 1, sprintf('%s of %s', r{1}, authors{k}.person));
                    else
                        hit = strcmp({n.property}, 'contribution') & startsWith({n.item}, r{1}) ...
                            & contains({n.item}, pid);
                        testCase.verifyEqual(nnz(hit), 1, sprintf('%s of %s reported', r{1}, authors{k}.person));
                    end
                end
            end
            onAuthor = strcmp({c.edge}, 'author');
            testCase.verifyEqual(nnz(onAuthor), expected);
            authoring = c(strcmp({c.type}, 'authoring'));
            testCase.verifyEqual(authoring.contributors, ...
                cellfun(@(a) result.ids(a.person), authors(:)', 'UniformOutput', false));
            testCase.verifyGreaterThanOrEqual(numel(dv.contribution), expected);
            % no role on an author edge is left unread
            testCase.verifyFalse(any(contains({n.why}, 'roles are read from')));
        end

        function testDatasetDoiOnTheVersionOnly(testCase)
            [ds, dv, report] = ndi.openminds.exportDataset(testCase.Docs);
            testCase.verifyClass(dv.digitalIdentifier, 'openminds.core.digitalidentifier.DOI');
            testCase.verifyEmpty(ds.digitalIdentifier);
            n = report.notExported;
            testCase.verifyFalse(any(strcmp({n.type}, 'Dataset') & strcmp({n.property}, 'digitalIdentifier')), ...
                'the DOI is not a value left out: it is the version''s');
        end

        function testFirstDocumentationExported(testCase)
            [base, id] = buildDataset(false, false);
            pubs = {};
            pubIds = cell(1, 2);
            for k = 1:2
                p = ndi.setup.V2.entityDocuments('publication', struct('name', ...
                    sprintf('Paper %d', k), 'global_identifier', struct('scheme', 'doi', ...
                    'value', sprintf('10.5555/paper.%d', 10 + k))), struct(), 'SessionId', id.session);
                pubIds{k} = ndi.document.idOf(p{1});
                pubs = [pubs, p]; %#ok<AGROW>
            end
            rel = @(parent, varargin) did2.build.directedRelation(id.dataset, parent, ...
                ndi.v2.vocabTerm('relation', 'documented_by'), 'SessionId', id.session, varargin{:});
            edges = {rel(pubIds{1}), rel(pubIds{2})};
            sorted = sort(pubIds);
            first = find(strcmp(pubIds, sorted{1}));
            other = 3 - first;
            % no `order`: the first by document id, whatever order the
            % documents are given in
            for flip = [false, true]
                e = edges;
                if flip, e = fliplr(e); end
                docs = [base, pubs, e];
                if flip, docs = fliplr(docs); end
                [~, dv, report] = ndi.openminds.exportDataset(docs);
                testCase.verifyEqual(dv.documentation.identifier, ...
                    "https://doi.org/" + sprintf('10.5555/paper.%d', 10 + first));
                n = report.notExported;
                onDoc = n(strcmp({n.property}, 'documentation'));
                testCase.verifyNumElements(onDoc, 1);
                testCase.verifyTrue(contains(onDoc.item, pubIds{other}), onDoc.item);
                testCase.verifyTrue(contains(onDoc.why, pubIds{first}), onDoc.why);
                m = report.missing;
                testCase.verifyFalse(any(strcmp({m.type}, 'DatasetVersion') & ...
                    strcmp({m.property}, 'documentation')));
            end
            % an edge `order` comes first
            docs = [base, pubs, {rel(pubIds{first}), rel(pubIds{other}, 'Order', 0)}];
            [~, dv, report] = ndi.openminds.exportDataset(docs);
            testCase.verifyEqual(dv.documentation.identifier, ...
                "https://doi.org/" + sprintf('10.5555/paper.%d', 10 + other));
            n = report.notExported;
            onDoc = n(strcmp({n.property}, 'documentation'));
            testCase.verifyNumElements(onDoc, 1);
            testCase.verifyTrue(contains(onDoc.item, pubIds{first}), onDoc.item);
        end

        function testDocumentationIdentifierPrefersDoi(testCase)
            % [documentation identifier prefers a DOI]: a document with
            % several identifiers exports its DOI, otherwise its first URL;
            % every other identifier it carries is reported not exported
            [base, id] = buildDataset(false, false);
            url1 = 'https://example.org/paper/one';
            url2 = 'https://example.org/paper/two';
            % a DOI after two URLs and a PubMed id: the DOI
            [dv, onDoc] = exportWithIdentifiers(testCase, base, id, struct( ...
                'scheme', {'url', 'pubmed', 'url', 'doi'}, ...
                'value', {url1, '12345678', url2, '10.5555/paper.3'}));
            testCase.verifyClass(dv.documentation, 'openminds.core.digitalidentifier.DOI');
            testCase.verifyEqual(dv.documentation.identifier, "https://doi.org/10.5555/paper.3");
            testCase.verifyNumElements(onDoc, 3);
            testCase.verifyTrue(any(contains({onDoc.item}, url1)));
            testCase.verifyTrue(any(contains({onDoc.item}, url2)));
            testCase.verifyTrue(any(contains({onDoc.item}, '12345678')));
            testCase.verifyTrue(all(contains({onDoc.why}, 'prefers a DOI')));
            % no DOI: the first URL
            [dv, onDoc] = exportWithIdentifiers(testCase, base, id, struct( ...
                'scheme', {'pubmed', 'url', 'url'}, 'value', {'12345678', url1, url2}));
            testCase.verifyClass(dv.documentation, 'openminds.core.miscellaneous.WebResource');
            testCase.verifyEqual(string(dv.documentation.IRI), string(url1));
            testCase.verifyNumElements(onDoc, 2);
            testCase.verifyTrue(any(contains({onDoc.item}, url2)));
            testCase.verifyTrue(any(contains({onDoc.item}, '12345678')));
            % one identifier: that one, nothing reported
            [dv, onDoc] = exportWithIdentifiers(testCase, base, id, ...
                struct('scheme', 'url', 'value', url2));
            testCase.verifyEqual(string(dv.documentation.IRI), string(url2));
            testCase.verifyEmpty(onDoc);
        end

        function testCopyrightYearFromDateAssertion(testCase)
            [~, dv, report] = ndi.openminds.exportDataset(testCase.Docs);
            cr = dv.copyright;
            testCase.verifyClass(cr, 'openminds.core.data.Copyright');
            testCase.verifyEqual(cr.year, "2024");
            holder = cr.holder;
            testCase.verifyClass(holder, 'openminds.core.actors.Organization');
            testCase.verifyEqual(holder.name, "Example University");
            m = report.missing;
            testCase.verifyFalse(any(strcmp({m.type}, 'Copyright')), ...
                'Copyright has its holder and its year');
        end

        function testDocumentationFromSubjectOf(testCase)
            [~, dv, report] = ndi.openminds.exportDataset(testCase.Docs);
            d = dv.documentation;
            testCase.verifyClass(d, 'openminds.core.digitalidentifier.DOI');
            testCase.verifyEqual(d.identifier, "https://doi.org/10.5555/paper.2");
            m = report.missing;
            testCase.verifyFalse(any(strcmp({m.type}, 'DatasetVersion') & ...
                strcmp({m.property}, 'documentation')));
        end

        function testNoSubjectOfReportsDocumentationMissing(testCase)
            docs = buildDataset(false, false);
            [~, dv, report] = ndi.openminds.exportDataset(docs);
            testCase.verifyEmpty(dv.documentation);
            m = report.missing;
            testCase.verifyTrue(any(strcmp({m.type}, 'DatasetVersion') & ...
                strcmp({m.property}, 'documentation')));
        end

        function testAffiliationsWithinTheDataset(testCase)
            [~, dv, ~] = ndi.openminds.exportDataset(testCase.Docs);
            a = dv.contributorAffiliation;
            testCase.verifyNumElements(a, 1);
            person = a.person;
            testCase.verifyEqual(person.preferredName, "Ada Lovelace");
            testCase.verifyEqual(person.givenName, "Ada");
            testCase.verifyEqual(person.familyName, "Lovelace");
            org = a.organization;
            testCase.verifyEqual(org.name, "Example University");
            orcid = person.digitalIdentifier;
            testCase.verifyClass(orcid, 'openminds.core.digitalidentifier.ORCID');
            testCase.verifyEqual(orcid.identifier, "https://orcid.org/0000-0002-1825-0097");
            ror = org.digitalIdentifier;
            testCase.verifyClass(ror, 'openminds.core.digitalidentifier.RORID');
            testCase.verifyEqual(ror.identifier, "https://ror.org/03yrm5c26");
        end

        function testRequiredWithoutSourceIsMissingNotInvented(testCase)
            [~, dv, report] = ndi.openminds.exportDataset(testCase.Docs);
            m = report.missing;
            isDv = strcmp({m.type}, 'DatasetVersion');
            % deferred in the crosswalk: no v2 source, so reported missing
            testCase.verifyTrue(any(isDv & strcmp({m.property}, 'versionSpecification')));
            % an unset openMINDS string reads as "" (never filled in)
            testCase.verifyEqual(strlength(dv.versionSpecification), 0);
            % present in the dataset, so not missing
            for p = {'fullName', 'shortName', 'description', 'releaseDate', ...
                    'versionIdentifier', 'digitalIdentifier', 'contribution', 'isVersionOf'}
                testCase.verifyFalse(any(isDv & strcmp({m.property}, p{1})), p{1});
            end
        end

        function testUnreadRelationIsReported(testCase)
            [~, ~, report] = ndi.openminds.exportDataset(testCase.Docs);
            u = report.unread;
            testCase.verifyTrue(any(strcmp({u.id}, testCase.Id.hostedBy)), ...
                'a relation from the dataset that no crosswalk row reads is listed');
        end

        function testSeveralDatasetsNeedAnId(testCase)
            sid = did.ido.unique_id();
            other = ndi.setup.V2.entityDocuments('dataset', struct('name', 'Another dataset'), ...
                struct(), 'SessionId', sid, 'Id', sid);
            docs = [testCase.Docs, other];
            testCase.verifyError(@() ndi.openminds.exportDataset(docs), ...
                'ndi:openminds:exportDataset:datasetCount');
            [ds, ~, report] = ndi.openminds.exportDataset(docs, 'DatasetId', testCase.Id.dataset);
            testCase.verifyEqual(ds.fullName, "Example foraging dataset");
            testCase.verifyEqual(report.datasetId, testCase.Id.dataset);
            testCase.verifyError(@() ndi.openminds.exportDataset(docs, 'DatasetId', 'nope'), ...
                'ndi:openminds:exportDataset:noDataset');
        end
    end
end

function [dv, onDoc] = exportWithIdentifiers(testCase, base, id, identifiers)
% export BASE with one `documented_by` publication carrying IDENTIFIERS; the
% DatasetVersion and the report's notExported rows on `documentation`
p = ndi.setup.V2.entityDocuments('publication', struct('name', 'A paper', ...
    'global_identifier', identifiers), struct(), 'SessionId', id.session);
e = did2.build.directedRelation(id.dataset, ndi.document.idOf(p{1}), ...
    ndi.v2.vocabTerm('relation', 'documented_by'), 'SessionId', id.session);
[~, dv, report] = ndi.openminds.exportDataset([base, p, {e}]);
n = report.notExported;
onDoc = n(strcmp({n.property}, 'documentation'));
m = report.missing;
testCase.verifyFalse(any(strcmp({m.type}, 'DatasetVersion') & ...
    strcmp({m.property}, 'documentation')), 'documentation is exported');
end

function [docs, id] = buildDataset(withDocumentation, withExtras)
%BUILDDATASET The fixture's documents (cell of structs) and their ids.
arguments
    withDocumentation (1,1) logical
    withExtras (1,1) logical
end
sid = did.ido.unique_id();
id.session = sid;
common = {'SessionId', sid};
rel = @(child, parent, handle, varargin) did2.build.directedRelation(child, parent, ...
    ndi.v2.vocabTerm('relation', handle), common{:}, varargin{:});

ds = ndi.setup.V2.entityDocuments('dataset', struct('name', 'Example foraging dataset', ...
    'notes', 'Worms foraging on food patches.', 'short_name', 'Foraging', ...
    'version', '1.0.0', 'release_date', '2025-03-01', ...
    'global_identifier', struct('scheme', 'doi', 'value', '10.5555/dataset.1')), ...
    struct(), common{:}, 'Id', sid);
id.dataset = ndi.document.idOf(ds{1});
ada = ndi.setup.V2.entityDocuments('person', struct('given_name', 'Ada', ...
    'family_name', 'Lovelace', 'global_identifier', ...
    struct('scheme', 'orcid', 'value', '0000-0002-1825-0097')), struct(), common{:});
grace = ndi.setup.V2.entityDocuments('person', struct('given_name', 'Grace', ...
    'family_name', 'Hopper'), struct(), common{:});
alan = ndi.setup.V2.entityDocuments('person', struct('given_name', 'Alan', ...
    'family_name', 'Turing'), struct(), common{:});
org = ndi.setup.V2.entityDocuments('organization', struct('name', 'Example University', ...
    'global_identifier', struct('scheme', 'ror', 'value', '03yrm5c26')), struct(), common{:});
id.ada = ndi.document.idOf(ada{1});
id.grace = ndi.document.idOf(grace{1});
id.alan = ndi.document.idOf(alan{1});
id.org = ndi.document.idOf(org{1});

docs = [ds, ada, grace, alan, org];
docs{end+1} = rel(id.dataset, id.ada, 'has_author', 'Order', 0);
docs{end+1} = rel(id.dataset, id.grace, 'has_author', 'Order', 1, ...
    'Fields', struct('roles', did2.build.label({'writing - original draft', 'conceptualization'})));
docs{end+1} = rel(id.dataset, id.alan, 'contributed_by', 'Fields', struct('roles', ...
    did2.build.label({'data curation', 'visualization', 'corresponding author'})));
docs{end+1} = rel(id.dataset, id.grace, 'has_custodian');
docs{end+1} = rel(id.dataset, id.org, 'copyright_holder');
docs{end+1} = rel(id.ada, id.org, 'affiliated_with');
% the copyright year: a date assertion about the dataset entity
% (on the date leaf the loaded schema declares: [the date leaf becomes
% datetime], Jess Haley, 2026-12-03)
if strcmp(ndi.v2.dateLeaf(), 'datetime')
    yearCells = did2.build.valueCell('datetime', {'2024'});
else
    yearCells = did2.build.valueCell('date', {'2024'}, 'Fields', struct('precision', 'year'));
end
docs{end+1} = did2.build.statement('assertion', id.dataset, ...
    ndi.setup.V2.registeredTerm('schema:copyrightYear', 'copyrightYear'), ...
    yearCells, common{:}, 'ValueKind', ndi.v2.dateLeaf());
if withDocumentation
    pub = ndi.setup.V2.entityDocuments('publication', struct('name', 'A foraging paper', ...
        'global_identifier', struct('scheme', 'doi', 'value', '10.5555/paper.2')), ...
        struct(), common{:});
    id.publication = ndi.document.idOf(pub{1});
    docs = [docs, pub];
    docs{end+1} = rel(id.dataset, id.publication, 'documented_by');
end
if withExtras
    docs{end+1} = rel(id.dataset, id.org, 'hosted_by');
    id.hostedBy = ndi.document.idOf(docs{end});
end
end
