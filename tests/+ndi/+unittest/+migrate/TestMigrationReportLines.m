classdef TestMigrationReportLines < matlab.unittest.TestCase
%TESTMIGRATIONREPORTLINES The migration log lines of [kept epoch-file
%   documents cite carry rows] (Decided by Jess Haley, 2026-12-02, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1352):
%   the by-class lines list every class (the 8-class cap hid Dab's ninth),
%   the carries citing no carry register row are listed by class, and
%   resolveEpochProbemap's keep counters are printed, with `not measured`
%   for a counter the report does not hold.
%
%   Run with:  runtests('ndi.unittest.migrate.TestMigrationReportLines')

    methods (Test)

        function testEveryClassIsListedWithNoCap(testCase)
            tbl = struct('class_name', {}, 'count', {});
            for k = 1:9
                tbl(end+1) = struct('class_name', sprintf('c%d', k), 'count', 10 - k); %#ok<AGROW>
            end
            t = ndi.migrate.internal.classCountsText(tbl, 'class_name');
            testCase.verifyTrue(contains(t, 'c9 1'), ['the ninth class is listed: ' t]);
            testCase.verifyEqual(numel(strsplit(t, ', ')), 9);
            testCase.verifyTrue(startsWith(t, 'c1 9, c2 8'), t);
            testCase.verifyEqual(ndi.migrate.internal.classCountsText( ...
                struct('class', {}, 'count', {}), 'class'), '');
        end

        function testUncitedCarriesAreTheReportsOwnCount(testCase)
            r = struct();
            r.counts = struct('carried_citing_no_row_by_class', ...
                struct('class', {'a', 'b'}, 'count', {2, 1}));
            r.carried_as_v1 = struct('document_id', {}, 'class', {}, 'carry', {}, 'reason', {});
            tbl = ndi.migrate.internal.uncitedCarriesByClass(r);
            testCase.verifyEqual({tbl.class}, {'a', 'b'});
            testCase.verifyEqual([tbl.count], [2 1]);
        end

        function testUncitedCarriesAreCountedWhenTheReportHasNoCount(testCase)
            % a report from a DID-matlab before carried_citing_no_row_by_class
            r = struct();
            r.counts = struct('carried_as_v1', 4, 'carried_citing_a_row', 1);
            r.carried_as_v1 = struct('document_id', {'1', '2', '3', '4'}, ...
                'class', {'epochfiles_ingested', 'epochfiles_ingested', ...
                'daqreader_mfdaq_epochdata_ingested', 'ontologyTableRow'}, ...
                'carry', {'', '', '', 'carry-026'}, 'reason', {'', '', '', ''});
            tbl = ndi.migrate.internal.uncitedCarriesByClass(r);
            testCase.verifyEqual({tbl.class}, ...
                {'daqreader_mfdaq_epochdata_ingested', 'epochfiles_ingested'});
            testCase.verifyEqual([tbl.count], [1 2]);
            testCase.verifyEqual(sum([tbl.count]), ...
                r.counts.carried_as_v1 - r.counts.carried_citing_a_row, ...
                'the counts sum to the carries citing no row');
            testCase.verifyEmpty(ndi.migrate.internal.uncitedCarriesByClass(struct()));
        end

        function testTheKeepCountersArePrinted(testCase)
            rep = struct('epochfiles_ingested_seen', 1604, 'manifests_renamed', 1579, ...
                'refused_no_epoch', 3, 'rename_skipped_no_filenavigator', 0, ...
                'rename_skipped_rows_without_home', 22, 'rename_quarantined', 0, ...
                'epochfiles_kept_carry_noted', 25, 'archive_docs_inspected', 1605, ...
                'archive_docs_retired', 1604, 'archive_docs_kept_unowned_files', 1, ...
                'archive_files_unowned', 2, 'archive_kept_clock_not_carried', 0, ...
                'archive_kept_referenced', 0, 'archives_kept_carry_noted', 1);
            lines = ndi.migrate.internal.epochProbemapKeepLines(rep);
            testCase.verifyNumElements(lines, 3);
            testCase.verifyTrue(startsWith(lines{1}, ['epochfiles_ingested: 1604 seen, ' ...
                '1579 renamed to ingestion_manifest; kept whole: refused_no_epoch 3']), lines{1});
            testCase.verifyTrue(contains(lines{1}, 'rename_skipped_rows_without_home 22'), lines{1});
            testCase.verifyTrue(endsWith(lines{1}, 'carry notes written 25'), lines{1});
            testCase.verifyTrue(startsWith(lines{2}, ['ingested archives: 1605 inspected, ' ...
                '1604 retired; kept: archive_docs_kept_unowned_files 1 (2 file(s) unowned)']), lines{2});
            testCase.verifyTrue(endsWith(lines{2}, 'carry notes written 1'), lines{2});
        end

        function testTheRetireCountersArePrinted(testCase)
            % [ingested epochs keep their source files] (Jess Haley,
            % 2026-12-29; VH-Lab/DID-matlab#741): no manifest is written, so
            % the report says how many epochfiles_ingested retired, how many
            % were kept and why, and the source-file bodies made, denominators
            % first; a 0 is printed as 0, never as `not measured`
            rep = struct('epochfiles_ingested_seen', 1604, 'manifests_renamed', 0, ...
                'epochfiles_retire_candidates', 1579, 'epochfiles_retired', 1570, ...
                'retire_kept_files_not_carried', 4, 'retire_kept_nothing_made', 5, ...
                'source_files_inspected', 3200, 'ingested_epochs_source_files', 3100, ...
                'ingested_source_file_bodies', 3090, 'source_file_bodies_by_presentation', 12, ...
                'source_file_bodies_role_recorded', 1570, 'source_file_bodies_role_probe_map', 1520, ...
                'source_file_bodies_role_other', 0, 'source_file_bodies_role_not_placed', 10);
            lines = ndi.migrate.internal.epochProbemapKeepLines(rep);
            testCase.verifyNumElements(lines, 3);
            testCase.verifyTrue(contains(lines{1}, '0 renamed to ingestion_manifest'), lines{1});
            testCase.verifyTrue(startsWith(lines{3}, ['epochfiles_ingested retired: 1579 ' ...
                'candidate(s), 1570 retired; kept whole: retire_kept_files_not_carried 4, ' ...
                'retire_kept_nothing_made 5']), lines{3});
            testCase.verifyTrue(contains(lines{3}, ['source files: 3200 inspected (3100 of ' ...
                'ingested epochs), 3090 ingested-epoch by-location bodies, 12 owned by a ' ...
                'presentation']), lines{3});
            testCase.verifyTrue(endsWith(lines{3}, ['by role: recorded 1570, probe map 1520, ' ...
                'other 0, not placed 10']), lines{3});
        end

        function testAMissingCounterIsNotMeasured(testCase)
            % a DID-matlab from before the carry-note counters: never a 0
            lines = ndi.migrate.internal.epochProbemapKeepLines( ...
                struct('epochfiles_ingested_seen', 2, 'manifests_renamed', 2));
            testCase.verifyTrue(contains(lines{1}, 'carry notes written not measured'), lines{1});
            testCase.verifyTrue(startsWith(lines{2}, 'ingested archives: not measured inspected'), lines{2});
            testCase.verifyTrue(startsWith(lines{3}, ['epochfiles_ingested retired: ' ...
                'not measured candidate(s), not measured retired']), lines{3});
            none = ndi.migrate.internal.epochProbemapKeepLines([]);
            testCase.verifyNumElements(none, 1);
            testCase.verifyTrue(contains(none{1}, 'not measured'), none{1});
        end

    end
end
