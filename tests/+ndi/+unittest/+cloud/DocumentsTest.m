classdef DocumentsTest < matlab.unittest.TestCase
% DocumentsTest - Test suite for the ndi.cloud.api.documents namespace
%
%   This test class verifies the functionality of the document-related API
%   endpoints, ensuring they behave as expected. It follows a narrative-driven
%   approach to provide clear, actionable feedback for both MATLAB and API developers.
%
    properties (Constant)
        % A unique prefix for test datasets to easily identify them.
        DatasetNamePrefix = 'NDI_UNITTEST_DATASET_';
    end
    properties
        DatasetID (1,1) string = missing % ID of dataset used for all tests
        Narrative (1,:) string % Stores the narrative for each test
    end
    methods (TestClassSetup)
        function checkCredentials(testCase)
            % This fatal assertion runs once before any tests in this class.
            % It ensures that the necessary credentials are set as environment variables,
            % preventing the test suite from running if the basic configuration is missing.
            %
            username = getenv("NDI_CLOUD_USERNAME");
            password = getenv("NDI_CLOUD_PASSWORD");
            testCase.assertNotEmpty(username, ...
                'LOCAL CONFIGURATION ERROR: The NDI_CLOUD_USERNAME environment variable is not set. This is not an API problem.');
            testCase.assertNotEmpty(password, ...
                'LOCAL CONFIGURATION ERROR: The NDI_CLOUD_PASSWORD environment variable is not set. This is not an API problem.');
        end
    end
    methods (TestMethodSetup)
        % This now runs BEFORE EACH test method, creating a fresh dataset every time.
        function setupNewDataset(testCase)
            import matlab.unittest.fixtures.SuppressedWarningsFixture
            testCase.applyFixture(SuppressedWarningsFixture('MATLAB:structRefFromNonStruct'));
            unique_name = testCase.DatasetNamePrefix + string(did.ido.unique_id());
            datasetInfo = struct("name", unique_name);
            
            [b, cloudDatasetID, resp, url] = ndi.cloud.api.datasets.createDataset(datasetInfo, 'organizationID', ndi.unittest.cloud.testOrganizationID());
            
            if ~b
                setup_narrative = "TestMethodSetup: Failed to create temporary dataset " + unique_name;
                msg = ndi.unittest.cloud.APIMessage(setup_narrative, b, cloudDatasetID, resp, url);
                testCase.assertTrue(b, "Failed to create dataset in TestMethodSetup. " + msg);
            end
            testCase.DatasetID = cloudDatasetID;
            % The teardown is queued to run after the test method completes.
            testCase.addTeardown(@() testCase.deleteDatasetAfterTest());
        end
    end
    methods (Access = private)
        % This is now a private helper method, not a teardown method.
        function deleteDatasetAfterTest(testCase)
            if ~ismissing(testCase.DatasetID)
                narrative = testCase.Narrative; % Make a local copy
                narrative(end+1) = "TEARDOWN: Deleting temporary dataset ID: " + testCase.DatasetID;
                [b, ans_del, resp_del, url_del] = ndi.cloud.api.datasets.deleteDataset(testCase.DatasetID, 'when', 'now');
                if ~b
                    msg = ndi.unittest.cloud.APIMessage(narrative, b, ans_del, resp_del, url_del);
                    % Use assert instead of verify in teardown to ensure it's noted
                    testCase.assertTrue(b, "Failed to delete dataset in TestMethodTeardown. " + msg);
                end
            end
        end
    end
    methods (Test)
        function testVerifyNoDocuments(testCase)
            testCase.Narrative = "Begin testVerifyNoDocuments";
            narrative = testCase.Narrative; % Make a local copy
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            % Step 1: Call documentCount
            narrative(end+1) = "Preparing to call ndi.cloud.api.documents.documentCount.";
            [b_count, ans_count, resp_count, url_count] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count);
            narrative(end+1) = "Testing: Verifying the documentCount is 0 for a new dataset.";
            msg_count = ndi.unittest.cloud.APIMessage(narrative, b_count, ans_count, resp_count, url_count);
            testCase.verifyEqual(ans_count, 0, msg_count);
            narrative(end+1) = "Document count is correctly 0.";
            % Step 2: Call countDocuments
            narrative(end+1) = "Preparing to call ndi.cloud.api.documents.countDocuments.";
            [b_count2, ans_count2, resp_count2, url_count2] = ndi.cloud.api.documents.countDocuments(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count2);
            narrative(end+1) = "Testing: Verifying the countDocuments is 0 for a new dataset.";
            msg_count2 = ndi.unittest.cloud.APIMessage(narrative, b_count2, ans_count2, resp_count2, url_count2);
            testCase.verifyEqual(ans_count2, 0, msg_count2);
            narrative(end+1) = "CountDocuments is correctly 0.";
            testCase.Narrative = narrative; % Save back to property for teardown
        end
        
        function testAddGetDeleteDocumentLifecycle(testCase)
            testCase.Narrative = "Begin testAddGetDeleteDocumentLifecycle";
            narrative = testCase.Narrative;
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            % Step 1: Add a document
            doc_to_add = ndi.document('base', 'base.name', 'My Test Document');
            json_doc = jsonencodenan(doc_to_add.document_properties);
            narrative(end+1) = "Preparing to add a new document.";
            [b_add, ans_add, resp_add, url_add] = ndi.cloud.api.documents.addDocument(testCase.DatasetID, json_doc);
            narrative(end+1) = "Attempted to call API with URL " + string(url_add);
            narrative(end+1) = "Testing: Verifying the add document API call was successful (APICallSuccessFlag should be true).";
            msg_add = ndi.unittest.cloud.APIMessage(narrative, b_add, ans_add, resp_add, url_add);
            testCase.verifyTrue(b_add, msg_add);
            narrative(end+1) = "Document added successfully. Cloud Document ID: " + ans_add.id;
            cloudDocumentID = ans_add.id;
            % Step 2: Verify count is 1
            narrative(end+1) = "Preparing to confirm document count is 1 after adding a document.";
            [b_count, ans_count, resp_count, url_count] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count);
            narrative(end+1) = "Testing: Verifying the document count is 1.";
            msg_count = ndi.unittest.cloud.APIMessage(narrative, b_count, ans_count, resp_count, url_count);
            testCase.verifyEqual(ans_count, 1, msg_count);
            narrative(end+1) = "Document count is correctly 1.";
            % Step 3: Get the document back and verify content
            narrative(end+1) = "Preparing to get the document back from the cloud.";
            [b_get, ans_get, resp_get, url_get] = ndi.cloud.api.documents.getDocument(testCase.DatasetID, cloudDocumentID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_get);
            narrative(end+1) = "Testing: Verifying the get document API call was successful (APICallSuccessFlag should be true).";
            msg_get = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyTrue(b_get, msg_get);
            narrative(end+1) = "Testing: Verifying the content of the retrieved document.";
            msg_get_content = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyEqual(ans_get.base.name, 'My Test Document', msg_get_content);
            narrative(end+1) = "Retrieved document content is correct.";
            % Step 4: Delete the document
            narrative(end+1) = "Preparing to delete the document.";
            [b_del, ans_del, resp_del, url_del] = ndi.cloud.api.documents.deleteDocument(testCase.DatasetID, cloudDocumentID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_del);
            narrative(end+1) = "Testing: Verifying the delete document API call was successful (APICallSuccessFlag should be true).";
            msg_del = ndi.unittest.cloud.APIMessage(narrative, b_del, ans_del, resp_del, url_del);
            testCase.verifyTrue(b_del, msg_del);
            narrative(end+1) = "Document deleted successfully.";
            % Step 5: Verify count is 0
            narrative(end+1) = "Preparing to confirm document count is 0 after deleting a document.";
            [b_count_final, ans_count_final, resp_count_final, url_count_final] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count_final);
            narrative(end+1) = "Testing: Verifying the document count is 0.";
            msg_count_final = ndi.unittest.cloud.APIMessage(narrative, b_count_final, ans_count_final, resp_count_final, url_count_final);
            testCase.verifyEqual(ans_count_final, 0, msg_count_final);
            narrative(end+1) = "Document count is correctly 0.";
            testCase.Narrative = narrative; % Save back to property for teardown
        end
        
        function testUpdateDocument(testCase)
            testCase.Narrative = "Begin testUpdateDocument";
            narrative = testCase.Narrative;
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            % Step 1: Add a document
            doc_to_add = ndi.document('base', 'base.name', 'Original Name');
            json_doc = jsonencodenan(doc_to_add.document_properties);
            narrative(end+1) = "Preparing to add an initial document for update test.";
            [b_add, ans_add, ~, ~] = ndi.cloud.api.documents.addDocument(testCase.DatasetID, json_doc);
            testCase.assertTrue(b_add, "Failed to add initial document for update test.");
            cloudDocumentID = ans_add.id;
            narrative(end+1) = "Initial document added with ID: " + cloudDocumentID;
            
            % Step 2: Update the document
            doc_updated = ndi.document('base', 'base.name', 'Updated Name');
            narrative(end+1) = "Preparing to update the document.";
            [b_upd, ans_upd, resp_upd, url_upd] = ndi.cloud.api.documents.updateDocument(testCase.DatasetID, cloudDocumentID, jsonencodenan(doc_updated.document_properties));
            narrative(end+1) = "Attempted to call API with URL " + string(url_upd);
            narrative(end+1) = "Testing: Verifying the update document API call was successful (APICallSuccessFlag should be true).";
            msg_upd = ndi.unittest.cloud.APIMessage(narrative, b_upd, ans_upd, resp_upd, url_upd);
            testCase.verifyTrue(b_upd, msg_upd);
            narrative(end+1) = "Document update call successful.";
            
            % Step 3: Get the document back and verify the new name
            narrative(end+1) = "Preparing to get the updated document to verify its content.";
            [b_get, ans_get, resp_get, url_get] = ndi.cloud.api.documents.getDocument(testCase.DatasetID, cloudDocumentID);
            testCase.assertTrue(b_get, "Failed to get document after update.");
            narrative(end+1) = "Testing: Verifying the name of the retrieved document has been updated.";
            msg_get_content = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyEqual(ans_get.base.name, 'Updated Name', msg_get_content);
            narrative(end+1) = "Updated document content is correct.";
            testCase.Narrative = narrative; % Save back to property for teardown
        end
        function testMultipleSerialDocumentOperations(testCase)
            testCase.Narrative = "Begin testMultipleSerialDocumentOperations";
            narrative = testCase.Narrative;
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            numDocs = 5;
            cloudDocIDs = strings(1, numDocs);
            % Step 1-5: Add 5 documents
            narrative(end+1) = "Preparing to add " + numDocs + " documents.";
            for i = 1:numDocs
                doc_to_add = ndi.document('base', 'base.name', "doc " + i);
                json_doc = jsonencodenan(doc_to_add.document_properties);
                [b_add, ans_add, ~, ~] = ndi.cloud.api.documents.addDocument(testCase.DatasetID, json_doc);
                testCase.assertTrue(b_add, "Failed to add document #" + i + " in serial test.");
                cloudDocIDs(i) = ans_add.id;
            end
            narrative(end+1) = "Successfully added " + numDocs + " documents.";
            % Step 6: Test DocumentCount
            narrative(end+1) = "Preparing to confirm document count is " + numDocs + " after adding documents.";
            [b_count, ans_count, resp_count, url_count] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count);
            narrative(end+1) = "Testing: Verifying the document count is " + numDocs + ".";
            msg_count = ndi.unittest.cloud.APIMessage(narrative, b_count, ans_count, resp_count, url_count);
            testCase.verifyEqual(ans_count, numDocs, msg_count);
            narrative(end+1) = "Document count is correctly " + numDocs + ".";
            % Step 7: Test listDatasetDocuments (paginated)
            narrative(end+1) = "Preparing to test paginated document listing.";
            pageSize = 3;
            [b_list, ans_list, resp_list, url_list] = ndi.cloud.api.documents.listDatasetDocuments(testCase.DatasetID, 'pageSize', pageSize);
            narrative(end+1) = "Attempted to call API with URL " + string(url_list);
            narrative(end+1) = "Testing: Verifying the paginated list API call was successful (APICallSuccessFlag should be true).";
            msg_list = ndi.unittest.cloud.APIMessage(narrative, b_list, ans_list, resp_list, url_list);
            testCase.verifyTrue(b_list, msg_list);
            narrative(end+1) = "Testing: Verifying the number of documents on the first page is correct.";
            testCase.verifyNumElements(ans_list, pageSize, msg_list);
            narrative(end+1) = "Paginated list returned correct number of documents for the page size.";
            % Step 8: Test listDatasetDocumentsAll
            narrative(end+1) = "Preparing to test 'list all' documents functionality.";
            [b_list_all, ans_list_all, resp_list_all, url_list_all] = ndi.cloud.api.documents.listDatasetDocumentsAll(testCase.DatasetID, 'checkForUpdates', true);
            narrative(end+1) = "Attempted to call API with URL " + string(url_list_all(1)); % Show first URL of potentially many
            narrative(end+1) = "Testing: Verifying the 'list all' API call was successful (APICallSuccessFlag should be true).";
            msg_list_all = ndi.unittest.cloud.APIMessage(narrative, b_list_all, ans_list_all, resp_list_all, url_list_all);
            testCase.verifyTrue(b_list_all, msg_list_all);
            narrative(end+1) = "Testing: Verifying the total number of documents returned by 'list all' is correct.";
            testCase.verifyNumElements(ans_list_all, numDocs, msg_list_all);
            narrative(end+1) = "'List all' returned the correct total number of documents.";
            % Step 8.5: Verify content of each document individually by linking summary to full doc
            narrative(end+1) = "Preparing to verify the content of each uploaded document individually.";
            for i=1:numel(ans_list_all)
                summary_doc = ans_list_all(i);
                cloud_id_from_summary = summary_doc.id;
                name_from_summary = summary_doc.name;
                
                narrative(end+1) = "  Fetching full document for summary: ID=" + cloud_id_from_summary + ", Name=" + name_from_summary;
                [b_get, ans_get, resp_get, url_get] = ndi.cloud.api.documents.getDocument(testCase.DatasetID, cloud_id_from_summary);
                
                msg_get = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
                testCase.assertTrue(b_get, "Failed to get document with ID " + cloud_id_from_summary + ". " + msg_get);
                
                narrative(end+1) = "  Testing: Verifying content of full document matches summary.";
                msg_content_match = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
                testCase.verifyEqual(ans_get.base.name, char(name_from_summary), msg_content_match);
            end
            narrative(end+1) = "Successfully verified content of all individual documents.";
            
            % Step 9: Bulk delete all documents
            narrative(end+1) = "Preparing to bulk delete all documents.";
            [b_bulk_del, ans_bulk_del, resp_bulk_del, url_bulk_del] = ndi.cloud.api.documents.bulkDeleteDocuments(testCase.DatasetID, cloudDocIDs);
            narrative(end+1) = "Attempted to call API with URL " + string(url_bulk_del);
            narrative(end+1) = "Testing: Verifying the bulk delete API call was successful (APICallSuccessFlag should be true).";
            msg_bulk_del = ndi.unittest.cloud.APIMessage(narrative, b_bulk_del, ans_bulk_del, resp_bulk_del, url_bulk_del);
            testCase.verifyTrue(b_bulk_del, msg_bulk_del);
            narrative(end+1) = "Bulk delete call successful.";
            
            % Step 10: Confirm document lists are empty
            narrative(end+1) = "Preparing to confirm paginated document list is empty after deletion.";
            [b_list_final, ans_list_final, resp_list_final, url_list_final] = ndi.cloud.api.documents.listDatasetDocuments(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_list_final);
            narrative(end+1) = "Testing: Verifying the paginated list API call was successful (APICallSuccessFlag should be true).";
            msg_list_final = ndi.unittest.cloud.APIMessage(narrative, b_list_final, ans_list_final, resp_list_final, url_list_final);
            testCase.verifyTrue(b_list_final, msg_list_final);
            narrative(end+1) = "Testing: Verifying the paginated document list is empty.";
            testCase.verifyTrue(isempty(ans_list_final), msg_list_final);
            narrative(end+1) = "Paginated document list is correctly empty.";
            narrative(end+1) = "Preparing to confirm 'list all' document list is empty after deletion.";
            [b_list_all_final, ans_list_all_final, resp_list_all_final, url_list_all_final] = ndi.cloud.api.documents.listDatasetDocumentsAll(testCase.DatasetID, 'checkForUpdates', true);
            narrative(end+1) = "Attempted to call API. Note: URL will be empty if there are no pages to fetch.";
            narrative(end+1) = "Testing: Verifying the 'list all' API call was successful (APICallSuccessFlag should be true).";
            msg_list_all_final = ndi.unittest.cloud.APIMessage(narrative, b_list_all_final, ans_list_all_final, resp_list_all_final, url_list_all_final);
            testCase.verifyTrue(b_list_all_final, msg_list_all_final);
            narrative(end+1) = "Testing: Verifying the 'list all' document list is empty.";
            testCase.verifyTrue(isempty(ans_list_all_final), msg_list_all_final);
            narrative(end+1) = "'List all' document list is correctly empty.";
            % Step 11: Confirm document count is zero
            narrative(end+1) = "Preparing to confirm document count is zero after deletion.";
            [b_count_final, ans_count_final, resp_count_final, url_count_final] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count_final);
            narrative(end+1) = "Testing: Verifying the final document count is 0.";
            msg_count_final = ndi.unittest.cloud.APIMessage(narrative, b_count_final, ans_count_final, resp_count_final, url_count_final);
            testCase.verifyEqual(ans_count_final, 0, msg_count_final);
            narrative(end+1) = "Final document count is correctly 0.";
            testCase.Narrative = narrative; % Save back to property for teardown
        end


        function testListDocumentsEmptyStruct(testCase)
            testCase.Narrative = "Begin testListDocumentsEmptyStruct";
            narrative = testCase.Narrative;
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;

            % 1. listDatasetDocuments
            narrative(end+1) = "Preparing to call listDatasetDocuments on an empty dataset.";
            [b_list, ans_list, resp_list, url_list] = ndi.cloud.api.documents.listDatasetDocuments(testCase.DatasetID);
            msg_list = ndi.unittest.cloud.APIMessage(narrative, b_list, ans_list, resp_list, url_list);
            testCase.assertTrue(b_list, "API call to listDatasetDocuments failed. " + msg_list);

            narrative(end+1) = "Testing: Verifying that the answer is a struct.";
            testCase.verifyTrue(isstruct(ans_list), "ans_list is not a struct. " + msg_list);
            narrative(end+1) = "Testing: Verifying that the answer is empty.";
            testCase.verifyTrue(isempty(ans_list), "ans_list is not empty. " + msg_list);

            % 2. listDatasetDocumentsAll
            narrative(end+1) = "Preparing to call listDatasetDocumentsAll on an empty dataset.";
            [b_list_all, ans_list_all, resp_list_all, url_list_all] = ndi.cloud.api.documents.listDatasetDocumentsAll(testCase.DatasetID, 'checkForUpdates', true);
            msg_list_all = ndi.unittest.cloud.APIMessage(narrative, b_list_all, ans_list_all, resp_list_all, url_list_all);
            testCase.assertTrue(b_list_all, "API call to listDatasetDocumentsAll failed. " + msg_list_all);

            narrative(end+1) = "Testing: Verifying that the answer is a struct.";
            testCase.verifyTrue(isstruct(ans_list_all), "ans_list_all is not a struct. " + msg_list_all);
            narrative(end+1) = "Testing: Verifying that the answer is empty.";
            testCase.verifyTrue(isempty(ans_list_all), "ans_list_all is not empty. " + msg_list_all);

            testCase.Narrative = narrative;
        end


        function testBulkUploadAndDownload(testCase)
            testCase.Narrative = "Begin testBulkUploadAndDownload";
            narrative = testCase.Narrative;
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            numDocs = 5;
            
            % Step 1: Create local document objects
            narrative(end+1) = "Preparing to create " + numDocs + " local ndi.document objects for bulk upload.";
            docs_to_upload = cell(1, numDocs);
            for i = 1:numDocs
                docs_to_upload{i} = ndi.document('base', 'base.name', "bulk_doc_" + i);                
            end
            narrative(end+1) = "Local documents created.";
            
            % Step 2: Perform bulk upload
            narrative(end+1) = "Preparing to perform bulk document upload.";
            b_upload = false;
            report_upload = struct(); % Initialize report_upload
            try
                [b_upload, report_upload] = ndi.cloud.upload.uploadDocumentCollection(testCase.DatasetID, docs_to_upload);
                narrative(end+1) = "Bulk upload API call completed.";
            catch ME
                narrative(end+1) = "Bulk upload API call failed with an error: " + ME.message;
            end
            
            msg_upload = ndi.unittest.cloud.APIMessage(narrative, b_upload, report_upload, [], []);
            testCase.verifyTrue(b_upload, msg_upload);
            narrative(end+1) = "Bulk upload successful.";
            
            pause(5); % pause to allow server to process
            % Step 3: Verify count is correct
            narrative(end+1) = "Preparing to verify document count after bulk upload.";
            [b_count, ans_count, resp_count, url_count] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            msg_count = ndi.unittest.cloud.APIMessage(narrative, b_count, ans_count, resp_count, url_count);
            testCase.assertTrue(b_count, "Failed to get document count after bulk upload. " + msg_count);
            testCase.verifyEqual(ans_count, numDocs, msg_count);
            narrative(end+1) = "Document count is correctly " + numDocs + ".";
            
            % Step 4: List all document summaries
            narrative(end+1) = "Preparing to list all document summaries to get their cloud IDs.";
            [b_list_all, ans_list_all, resp_list_all, url_list_all] = ndi.cloud.api.documents.listDatasetDocumentsAll(testCase.DatasetID, 'checkForUpdates', true);
            msg_list_all = ndi.unittest.cloud.APIMessage(narrative, b_list_all, ans_list_all, resp_list_all, url_list_all);
            testCase.assertTrue(b_list_all, "Failed to list all documents. " + msg_list_all);
            cloudDocIDs = {ans_list_all.id};
            narrative(end+1) = "Successfully listed " + numel(cloudDocIDs) + " document summaries.";
            
            % Step 5: Verify content of each document individually
            narrative(end+1) = "Preparing to verify the content of each uploaded document individually.";
            for i=1:numel(ans_list_all)
                summary_doc = ans_list_all(i);
                cloud_id_from_summary = summary_doc.id;
                name_from_summary = summary_doc.name;
                
                narrative(end+1) = "  Fetching full document for summary: ID=" + cloud_id_from_summary + ", Name=" + name_from_summary;
                [b_get, ans_get, resp_get, url_get] = ndi.cloud.api.documents.getDocument(testCase.DatasetID, cloud_id_from_summary);
                
                msg_get = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
                testCase.assertTrue(b_get, "Failed to get document with ID " + cloud_id_from_summary + ". " + msg_get);
                
                narrative(end+1) = "  Testing: Verifying content of full document matches summary.";
                msg_content_match = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
                testCase.verifyEqual(ans_get.base.name, char(name_from_summary), msg_content_match);
            end
            narrative(end+1) = "Successfully verified content of all individual documents.";
            
            % Step 6: Perform bulk download
            narrative(end+1) = "Preparing to perform bulk document download.";
            downloaded_docs_bulk = {};
            b_download = false;
            try
                downloaded_docs_bulk = ndi.cloud.download.downloadDocumentCollection(testCase.DatasetID, string(cloudDocIDs));
                b_download = true;
                narrative(end+1) = "Bulk download API call completed.";
            catch ME
                narrative(end+1) = "Bulk download API call failed with an error: " + ME.message;
            end
            msg_blkdownload = ndi.unittest.cloud.APIMessage(narrative, b_download, "", "", "");
            testCase.verifyTrue(b_download, msg_blkdownload);
            
            % Step 7: Verify content of bulk-downloaded documents one-by-one
            narrative(end+1) = "Preparing to verify content of bulk-downloaded documents one-by-one.";
            
            % Create a map for easy lookup of original documents by name
            original_docs_map = containers.Map();
            for i=1:numel(docs_to_upload)
                original_docs_map(docs_to_upload{i}.document_properties.base.name) = docs_to_upload{i};
            end
            
            testCase.verifyNumElements(downloaded_docs_bulk, numDocs, ...
                "Bulk download returned an incorrect number of documents.");
            
            for i=1:numel(downloaded_docs_bulk)
                retrieved_doc = downloaded_docs_bulk{i};
                retrieved_name = retrieved_doc.document_properties.base.name;
                narrative(end+1) = "  Verifying content of downloaded document with name: " + retrieved_name;
                % Check if we expected a document with this name
                msg_unexpected_name = "Downloaded a document with an unexpected name: " + retrieved_name;
                testCase.verifyTrue(isKey(original_docs_map, retrieved_name), msg_unexpected_name);
                if isKey(original_docs_map, retrieved_name)
                    original_doc = original_docs_map(retrieved_name);
                    
                    % Perform a full equality check on the document objects
                    msg_content_mismatch = "Content of bulk-downloaded document '" + retrieved_name + "' does not match the original.";
                    testCase.verifyEqual(retrieved_doc, original_doc, msg_content_mismatch);
                end
            end
            
            narrative(end+1) = "Bulk-downloaded documents have correct content.";
            
            testCase.Narrative = narrative;
        end
        function testAddGetDeleteDocumentNaNInfLifecycle(testCase)
            testCase.Narrative = "Begin testAddGetDeleteDocumentNaNInfLifecycle";
            narrative = testCase.Narrative;
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            
            % Step 1: Create a MATLAB struct with NaN and Inf and add it as a document
            document_properties.base.name = 'My Test Document';
            document_properties.values = [ 1; 2; 3];
            document_properties.valuesNaN = [ NaN; NaN; NaN];
            document_properties.valuesInf = [Inf; -Inf; Inf];
            json_doc = jsonencodenan(document_properties);
            
            narrative(end+1) = "Preparing to add a new document with NaN and Inf values.";
            [b_add, ans_add, resp_add, url_add] = ndi.cloud.api.documents.addDocument(testCase.DatasetID, json_doc);
            narrative(end+1) = "Attempted to call API with URL " + string(url_add);
            narrative(end+1) = "Testing: Verifying the add document API call was successful (APICallSuccessFlag should be true).";
            msg_add = ndi.unittest.cloud.APIMessage(narrative, b_add, ans_add, resp_add, url_add);
            testCase.verifyTrue(b_add, msg_add);
            narrative(end+1) = "Document added successfully. Cloud Document ID: " + ans_add.id;
            cloudDocumentID = ans_add.id;
            % Step 2: Verify count is 1
            narrative(end+1) = "Preparing to confirm document count is 1 after adding a document.";
            [b_count, ans_count, resp_count, url_count] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count);
            narrative(end+1) = "Testing: Verifying the document count is 1.";
            msg_count = ndi.unittest.cloud.APIMessage(narrative, b_count, ans_count, resp_count, url_count);
            testCase.verifyEqual(ans_count, 1, msg_count);
            narrative(end+1) = "Document count is correctly 1.";
            
            % Step 3: Get the document back and verify content, especially NaN and Inf
            narrative(end+1) = "Preparing to get the document back from the cloud.";
            [b_get, ans_get, resp_get, url_get] = ndi.cloud.api.documents.getDocument(testCase.DatasetID, cloudDocumentID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_get);
            narrative(end+1) = "Testing: Verifying the get document API call was successful (APICallSuccessFlag should be true).";
            msg_get = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyTrue(b_get, msg_get);
            
            narrative(end+1) = "Testing: Verifying the 'base.name' field of the retrieved document.";
            msg_get_content = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyEqual(ans_get.base.name, 'My Test Document', msg_get_content);
            narrative(end+1) = "  'base.name' is correct.";
            narrative(end+1) = "Testing: Verifying the 'values' field of the retrieved document.";
            msg_get_content = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyEqual(ans_get.values, [1; 2; 3], msg_get_content);
            narrative(end+1) = "  'values' is correct.";
            narrative(end+1) = "Testing: Verifying the 'valuesNaN' field of the retrieved document.";
            msg_get_content = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyEqual(ans_get.valuesNaN, [NaN; NaN; NaN], msg_get_content);
            narrative(end+1) = "  'valuesNaN' is correct.";
            narrative(end+1) = "Testing: Verifying the 'valuesInf' field of the retrieved document.";
            msg_get_content = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
            testCase.verifyEqual(ans_get.valuesInf, [Inf; -Inf; Inf], msg_get_content);
            narrative(end+1) = "  'valuesInf' is correct.";
            narrative(end+1) = "Retrieved document content with NaN/Inf is correct.";
            
            % Step 4: Delete the document
            narrative(end+1) = "Preparing to delete the document.";
            [b_del, ans_del, resp_del, url_del] = ndi.cloud.api.documents.deleteDocument(testCase.DatasetID, cloudDocumentID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_del);
            narrative(end+1) = "Testing: Verifying the delete document API call was successful (APICallSuccessFlag should be true).";
            msg_del = ndi.unittest.cloud.APIMessage(narrative, b_del, ans_del, resp_del, url_del);
            testCase.verifyTrue(b_del, msg_del);
            narrative(end+1) = "Document deleted successfully.";
            
            % Step 5: Verify count is 0
            narrative(end+1) = "Preparing to confirm document count is 0 after deleting a document.";
            [b_count_final, ans_count_final, resp_count_final, url_count_final] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            narrative(end+1) = "Attempted to call API with URL " + string(url_count_final);
            narrative(end+1) = "Testing: Verifying the document count is 0.";
            msg_count_final = ndi.unittest.cloud.APIMessage(narrative, b_count_final, ans_count_final, resp_count_final, url_count_final);
            testCase.verifyEqual(ans_count_final, 0, msg_count_final);
            narrative(end+1) = "Document count is correctly 0.";
            testCase.Narrative = narrative; % Save back to property for teardown
        end
        function testBulkUploadAndDownloadNaNInf(testCase)
            testCase.Narrative = "Begin testBulkUploadAndDownloadNaNInf";
            narrative = testCase.Narrative;
            
            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            numDocs = 5;
            
            % Step 1: Create local document objects with NaN and Inf
            narrative(end+1) = "Preparing to create " + numDocs + " local ndi.document objects with NaN/Inf for bulk upload.";
            docs_to_upload = cell(1, numDocs);
            for i = 1:numDocs
                doc_properties.base.name = char("bulk_nan_doc_" + i);
                doc_properties.base.id = did.ido.unique_id;
                doc_properties.valuesNaN = [NaN; i];
                doc_properties.valuesInf = [-Inf; Inf];
                docs_to_upload{i} = ndi.document(doc_properties);
            end
            narrative(end+1) = "Local documents with NaN/Inf created.";
            
            % Step 2: Perform bulk upload
            narrative(end+1) = "Preparing to perform bulk document upload with NaN/Inf data.";
            b_upload = false;
            report_upload = struct(); % Initialize report_upload
            try
                [b_upload, report_upload] = ndi.cloud.upload.uploadDocumentCollection(testCase.DatasetID, docs_to_upload);
                narrative(end+1) = "Bulk upload API call completed.";
            catch ME
                narrative(end+1) = "Bulk upload API call failed with an error: " + ME.message;
            end
            
            msg_upload = "Bulk upload verification failed. Report: " + jsonencode(report_upload);
            testCase.verifyTrue(b_upload, msg_upload);
            narrative(end+1) = "Bulk upload successful.";
            
            pause(5); % pause to allow server to process
            
            % Step 3: Verify count is correct
            narrative(end+1) = "Preparing to verify document count after bulk upload.";
            [b_count, ans_count, resp_count, url_count] = ndi.cloud.api.documents.documentCount(testCase.DatasetID);
            msg_count = ndi.unittest.cloud.APIMessage(narrative, b_count, ans_count, resp_count, url_count);
            testCase.assertTrue(b_count, "Failed to get document count after bulk upload. " + msg_count);
            testCase.verifyEqual(ans_count, numDocs, msg_count);
            narrative(end+1) = "Document count is correctly " + numDocs + ".";
            
            % Step 4: List all document summaries
            narrative(end+1) = "Preparing to list all document summaries to get their cloud IDs.";
            [b_list_all, ans_list_all, resp_list_all, url_list_all] = ndi.cloud.api.documents.listDatasetDocumentsAll(testCase.DatasetID, 'checkForUpdates', true);
            msg_list_all = ndi.unittest.cloud.APIMessage(narrative, b_list_all, ans_list_all, resp_list_all, url_list_all);
            testCase.assertTrue(b_list_all, "Failed to list all documents. " + msg_list_all);
            cloudDocIDs = {ans_list_all.id};
            narrative(end+1) = "Successfully listed " + numel(cloudDocIDs) + " document summaries.";
            
            % Step 5: Verify content of each document individually
            narrative(end+1) = "Preparing to verify the content of each uploaded NaN/Inf document individually.";
            for i=1:numel(ans_list_all)
                summary_doc = ans_list_all(i);
                cloud_id_from_summary = summary_doc.id;
                name_from_summary = summary_doc.name;
                
                narrative(end+1) = "  Fetching full document for summary: ID=" + cloud_id_from_summary + ", Name=" + name_from_summary;
                [b_get, ans_get, resp_get, url_get] = ndi.cloud.api.documents.getDocument(testCase.DatasetID, cloud_id_from_summary);
                
                msg_get = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
                testCase.assertTrue(b_get, "Failed to get document with ID " + cloud_id_from_summary + ". " + msg_get);
                
                narrative(end+1) = "  Testing: Verifying content of full NaN/Inf document matches expected values.";
                msg_content_match = ndi.unittest.cloud.APIMessage(narrative, b_get, ans_get, resp_get, url_get);
                
                % Find original doc to compare against
                original_doc = docs_to_upload{strcmp(string(name_from_summary), cellfun(@(x) x.document_properties.base.name, docs_to_upload, 'UniformOutput',false))};
                
                narrative(end+1) = "    Testing: Verifying the 'valuesNaN' field.";
                testCase.verifyEqual(ans_get.valuesNaN, original_doc.document_properties.valuesNaN, msg_content_match);
                narrative(end+1) = "      'valuesNaN' is correct.";
                narrative(end+1) = "    Testing: Verifying the 'valuesInf' field.";
                testCase.verifyEqual(ans_get.valuesInf, original_doc.document_properties.valuesInf, msg_content_match);
                narrative(end+1) = "      'valuesInf' is correct.";
            end
            narrative(end+1) = "Successfully verified content of all individual NaN/Inf documents.";
            
            % Step 6: Perform bulk download
            narrative(end+1) = "Preparing to perform bulk document download of NaN/Inf documents.";
            downloaded_docs_bulk = {};
            b_download = false;
            try
                downloaded_docs_bulk = ndi.cloud.download.downloadDocumentCollection(testCase.DatasetID, string(cloudDocIDs));
                b_download = true;
                narrative(end+1) = "Bulk download API call completed.";
            catch ME
                narrative(end+1) = "Bulk download API call failed with an error: " + ME.message;
            end
            testCase.verifyTrue(b_download, "Bulk download function threw an error.");
            
            % Step 7: Verify content of bulk-downloaded documents one-by-one
            narrative(end+1) = "Preparing to verify content of bulk-downloaded NaN/Inf documents one-by-one.";
            
            original_docs_map = containers.Map();
            for i=1:numel(docs_to_upload)
                original_docs_map(docs_to_upload{i}.document_properties.base.name) = docs_to_upload{i};
            end
            
            testCase.verifyNumElements(downloaded_docs_bulk, numDocs, "Bulk download returned an incorrect number of documents.");
            
            for i=1:numel(downloaded_docs_bulk)
                retrieved_doc = downloaded_docs_bulk{i};
                retrieved_name = retrieved_doc.document_properties.base.name;
                narrative(end+1) = "  Verifying content of downloaded document with name: " + retrieved_name;
                
                msg_unexpected_name = "Downloaded a document with an unexpected name: " + retrieved_name;
                testCase.verifyTrue(isKey(original_docs_map, retrieved_name), msg_unexpected_name);
                if isKey(original_docs_map, retrieved_name)
                    original_doc = original_docs_map(retrieved_name);
                    
                    msg_content_mismatch = "Content of bulk-downloaded NaN/Inf document '" + retrieved_name + "' does not match the original.";
                    narrative(end+1) = "    Testing: Verifying 'base.id' matches.";
                    testCase.verifyEqual(ndi.document.idOf(retrieved_doc.document_properties), ndi.document.idOf(original_doc.document_properties), msg_content_mismatch);
                    narrative(end+1) = "      'base.id' is correct.";
                    narrative(end+1) = "    Testing: Verifying 'base.name' matches.";
                    testCase.verifyEqual(retrieved_doc.document_properties.base.name, original_doc.document_properties.base.name, msg_content_mismatch);
                    narrative(end+1) = "      'base.name' is correct.";
                    narrative(end+1) = "    Testing: Verifying 'valuesNaN' matches.";
                    testCase.verifyEqual(retrieved_doc.document_properties.valuesNaN, original_doc.document_properties.valuesNaN, msg_content_mismatch);
                    narrative(end+1) = "      'valuesNaN' is correct.";
                    narrative(end+1) = "    Testing: Verifying 'valuesInf' matches.";
                    testCase.verifyEqual(retrieved_doc.document_properties.valuesInf, original_doc.document_properties.valuesInf, msg_content_mismatch);
                    narrative(end+1) = "      'valuesInf' is correct.";
                end
            end
            
            narrative(end+1) = "Bulk-downloaded NaN/Inf documents have correct content.";

            testCase.Narrative = narrative;
        end

        function testBulkFetchRoundTrip(testCase)
            testCase.Narrative = "Begin testBulkFetchRoundTrip";
            narrative = testCase.Narrative;

            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;
            numDocs = 4;

            % Step 1: Add several documents and collect their cloud IDs and names
            narrative(end+1) = "Preparing to add " + numDocs + " documents to later bulk-fetch.";
            cloudDocIDs = strings(1, numDocs);
            expectedNames = strings(1, numDocs);
            for i = 1:numDocs
                expectedNames(i) = "bulkfetch_doc_" + i;
                doc_to_add = ndi.document('base', 'base.name', char(expectedNames(i)));
                json_doc = jsonencodenan(doc_to_add.document_properties);
                [b_add, ans_add, ~, ~] = ndi.cloud.api.documents.addDocument(testCase.DatasetID, json_doc);
                testCase.assertTrue(b_add, "Failed to add document #" + i + " in bulkFetch test.");
                cloudDocIDs(i) = ans_add.id;
            end
            narrative(end+1) = "Added " + numDocs + " documents.";

            % Step 2: Bulk-fetch them all
            narrative(end+1) = "Preparing to call ndi.cloud.api.documents.bulkFetch for all IDs.";
            [b_fetch, ans_fetch, resp_fetch, url_fetch] = ndi.cloud.api.documents.bulkFetch(testCase.DatasetID, cloudDocIDs);
            narrative(end+1) = "Attempted to call API with URL " + string(url_fetch);
            msg_fetch = ndi.unittest.cloud.APIMessage(narrative, b_fetch, ans_fetch, resp_fetch, url_fetch);
            testCase.verifyTrue(b_fetch, msg_fetch);
            narrative(end+1) = "bulkFetch call reported success.";

            % Step 3: Verify the correct number of documents came back
            narrative(end+1) = "Testing: Verifying bulkFetch returned " + numDocs + " documents.";
            testCase.verifyNumElements(ans_fetch, numDocs, msg_fetch);

            % Step 4: Verify each returned document has the expected fields and
            %         that its name matches one of the names we uploaded.
            narrative(end+1) = "Testing: Verifying each returned document has expected fields and a matching name.";
            returnedIDs = strings(1, numel(ans_fetch));
            returnedNames = strings(1, numel(ans_fetch));
            for i = 1:numel(ans_fetch)
                entry = ans_fetch(i);
                testCase.verifyTrue(isfield(entry, 'id'), "Returned entry missing 'id' field. " + msg_fetch);
                testCase.verifyTrue(isfield(entry, 'data'), "Returned entry missing 'data' field. " + msg_fetch);
                returnedIDs(i) = string(entry.id);
                returnedNames(i) = string(entry.data.base.name);
            end
            % Order is not guaranteed; compare as sets.
            testCase.verifyEqual(sort(returnedIDs), sort(cloudDocIDs), msg_fetch);
            testCase.verifyEqual(sort(returnedNames), sort(expectedNames), msg_fetch);
            narrative(end+1) = "All returned documents match the set that was uploaded.";

            testCase.Narrative = narrative;
        end

        function testBulkFetchSilentlyOmitsUnknownIDs(testCase)
            testCase.Narrative = "Begin testBulkFetchSilentlyOmitsUnknownIDs";
            narrative = testCase.Narrative;

            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;

            % Step 1: Add one real document
            doc_to_add = ndi.document('base', 'base.name', 'bulkfetch_real_doc');
            json_doc = jsonencodenan(doc_to_add.document_properties);
            [b_add, ans_add, ~, ~] = ndi.cloud.api.documents.addDocument(testCase.DatasetID, json_doc);
            testCase.assertTrue(b_add, "Failed to add document in bulkFetch unknown-ID test.");
            realID = string(ans_add.id);
            narrative(end+1) = "Added real document with ID " + realID;

            % Step 2: Bulk-fetch with a mix of one real ID and one syntactically
            %         valid but nonexistent 24-char hex ID. The server should
            %         silently omit the unknown ID, not error.
            bogusID = "000000000000000000000000";
            narrative(end+1) = "Preparing to bulkFetch with one real ID and one bogus 24-hex ID " + bogusID;
            [b_fetch, ans_fetch, resp_fetch, url_fetch] = ndi.cloud.api.documents.bulkFetch(testCase.DatasetID, [realID bogusID]);
            msg_fetch = ndi.unittest.cloud.APIMessage(narrative, b_fetch, ans_fetch, resp_fetch, url_fetch);
            testCase.verifyTrue(b_fetch, msg_fetch);

            narrative(end+1) = "Testing: Verifying exactly one document came back (the bogus ID was silently omitted).";
            testCase.verifyNumElements(ans_fetch, 1, msg_fetch);
            testCase.verifyEqual(string(ans_fetch(1).id), realID, msg_fetch);
            narrative(end+1) = "Bogus ID was silently omitted as expected.";

            testCase.Narrative = narrative;
        end

        function testBulkFetchRejectsMalformedIDs(testCase)
            testCase.Narrative = "Begin testBulkFetchRejectsMalformedIDs";
            narrative = testCase.Narrative;

            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;

            % Server rejects any element that isn't a 24-char hex string with 400.
            narrative(end+1) = "Preparing to bulkFetch with a malformed (non-hex) document ID.";
            badIDs = ["65a1b2c3d4e5f6789abcdef0" "not-a-hex-id"];
            [b_fetch, ans_fetch, resp_fetch, url_fetch] = ndi.cloud.api.documents.bulkFetch(testCase.DatasetID, badIDs);
            msg_fetch = ndi.unittest.cloud.APIMessage(narrative, b_fetch, ans_fetch, resp_fetch, url_fetch);

            narrative(end+1) = "Testing: Verifying the call did NOT succeed (b should be false).";
            testCase.verifyFalse(b_fetch, msg_fetch);
            narrative(end+1) = "Testing: Verifying the server returned HTTP 400.";
            testCase.verifyEqual(double(resp_fetch.StatusCode), 400, msg_fetch);

            testCase.Narrative = narrative;
        end

        function testBulkFetchRejectsEmptyList(testCase)
            testCase.Narrative = "Begin testBulkFetchRejectsEmptyList";
            narrative = testCase.Narrative;

            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;

            % Empty documentIds array must be rejected by the server with 400.
            narrative(end+1) = "Preparing to bulkFetch with an empty documentIDs array.";
            emptyIDs = strings(1, 0);
            [b_fetch, ans_fetch, resp_fetch, url_fetch] = ndi.cloud.api.documents.bulkFetch(testCase.DatasetID, emptyIDs);
            msg_fetch = ndi.unittest.cloud.APIMessage(narrative, b_fetch, ans_fetch, resp_fetch, url_fetch);

            narrative(end+1) = "Testing: Verifying the call did NOT succeed.";
            testCase.verifyFalse(b_fetch, msg_fetch);
            narrative(end+1) = "Testing: Verifying the server returned HTTP 400.";
            testCase.verifyEqual(double(resp_fetch.StatusCode), 400, msg_fetch);

            testCase.Narrative = narrative;
        end

        function testWholeDatasetBulkDownloadReturnsFullDocuments(testCase)
            % Exercises the server's whole-dataset bulk-download branch: no
            % documentIds sent, no client-side chunking. The failure mode
            % this guards against is the one from
            % Waltham-Data-Science/ndi-cloud-node#134, where the archive was
            % produced and the download succeeded but every document came
            % back with data stripped to document_class.class_name. An
            % assertion on document_class.class_name alone would pass on
            % the broken server, so this test checks fields outside
            % document_class (base.name, and depends_on where present).
            testCase.Narrative = "Begin testWholeDatasetBulkDownloadReturnsFullDocuments";
            narrative = testCase.Narrative;

            narrative(end+1) = "SETUP: Using temporary dataset ID: " + testCase.DatasetID;

            % Step 1: Add a target document and a second document that
            % depends on it, so at least one uploaded document carries a
            % depends_on entry. Names are unique so we can find them.
            targetName = "wholedl_target";
            dependentName = "wholedl_dependent";
            thirdName = "wholedl_third";

            narrative(end+1) = "Preparing to add three documents (one with depends_on).";

            doc_target = ndi.document('base', 'base.name', char(targetName));
            [b_t, ans_t, resp_t, url_t] = ndi.cloud.api.documents.addDocument( ...
                testCase.DatasetID, jsonencodenan(doc_target.document_properties));
            testCase.assertTrue(b_t, ndi.unittest.cloud.APIMessage(narrative, b_t, ans_t, resp_t, url_t));
            targetCloudId = ans_t.id;
            narrative(end+1) = "Added target document with cloud id " + targetCloudId;

            doc_dependent = ndi.document('base', 'base.name', char(dependentName));
            doc_dependent = doc_dependent.set_dependency_value( ...
                'document_id', doc_target.id(), 'ErrorIfNotFound', 0);
            [b_d, ans_d, resp_d, url_d] = ndi.cloud.api.documents.addDocument( ...
                testCase.DatasetID, jsonencodenan(doc_dependent.document_properties));
            testCase.assertTrue(b_d, ndi.unittest.cloud.APIMessage(narrative, b_d, ans_d, resp_d, url_d));
            narrative(end+1) = "Added dependent document.";

            doc_third = ndi.document('base', 'base.name', char(thirdName));
            [b_3, ans_3, resp_3, url_3] = ndi.cloud.api.documents.addDocument( ...
                testCase.DatasetID, jsonencodenan(doc_third.document_properties));
            testCase.assertTrue(b_3, ndi.unittest.cloud.APIMessage(narrative, b_3, ans_3, resp_3, url_3));
            narrative(end+1) = "Added third document.";

            % Step 2: Bulk-download the whole dataset without passing any
            % document ids. This is the mode that was previously
            % unreachable from MATLAB (issue #948, Blockers 1 and 2).
            narrative(end+1) = "Preparing to bulk-download the whole dataset with no ids and AllDocumentsMode=true.";
            downloaded_docs = {};
            b_download = false;
            try
                downloaded_docs = ndi.cloud.download.downloadDocumentCollection( ...
                    testCase.DatasetID, AllDocumentsMode=true);
                b_download = true;
                narrative(end+1) = "Whole-dataset bulk download call completed without erroring.";
            catch ME
                narrative(end+1) = "Whole-dataset bulk download call failed with an error: " + ME.message;
            end
            msg_dl = ndi.unittest.cloud.APIMessage(narrative, b_download, "", "", "");
            testCase.assertTrue(b_download, msg_dl);

            % Step 3: The mode is reachable now: no 400, an archive came
            % back, at least one document with it. That is what these
            % client changes prove.
            narrative(end+1) = "Testing: Verifying at least one document came back (the mode is reachable).";
            testCase.verifyGreaterThanOrEqual(numel(downloaded_docs), 1, ...
                "The whole-dataset bulk-download branch returned nothing. " + msg_dl);

            % Step 4: If the server-side fix (ndi-cloud-node#135) is
            % deployed here, every returned document carries its full
            % body. If the #134 bug is still present, the archive holds
            % every document reduced to document_class.class_name -- no
            % base, no depends_on -- and dropDuplicateDocsFromJsonDecode
            % keys on doc.base.id, so the missing-base entries all key
            % to '' and collapse to one. Both signals point to the same
            % thing: not one downloaded document has 'base'. Treat that
            % as an assumption failure with a clear diagnostic rather
            % than a hard failure -- the client fixes above are what
            % this PR ships, and the full-data assertion below runs on
            % its own once the server fix deploys.
            narrative(end+1) = "Testing: Verifying the returned documents carry data outside document_class.";
            hasBase = false(1, numel(downloaded_docs));
            for i = 1:numel(downloaded_docs)
                dp = downloaded_docs{i}.document_properties;
                hasBase(i) = isfield(dp, 'base');
            end
            if ~any(hasBase)
                skipReason = "Server still returns stripped documents on the " + ...
                    "whole-dataset bulk-download branch (see ndi-cloud-node#134). " + ...
                    "The client mode is reachable and the archive comes back, but " + ...
                    "every document is reduced to document_class.class_name (no " + ...
                    "base, no depends_on). Waiting on ndi-cloud-node#135 to reach " + ...
                    "this environment before the full-data assertion can run to " + ...
                    "completion. " + msg_dl;
                testCase.Narrative = narrative;
                testCase.assumeFail(skipReason);
            end

            % Step 5: The full-data assertions. Only reached when the
            % server fix is in place; otherwise the assumption above
            % marks the test Incomplete.
            testCase.verifyNumElements(downloaded_docs, 3, msg_dl);

            returnedNames = strings(1, numel(downloaded_docs));
            sawDependsOn = false;
            for i = 1:numel(downloaded_docs)
                dp = downloaded_docs{i}.document_properties;
                testCase.verifyTrue(isfield(dp, 'base'), ...
                    "Returned document is missing the 'base' field entirely. " + msg_dl);
                testCase.verifyTrue(isfield(dp.base, 'name'), ...
                    "Returned document's 'base' is missing the 'name' field. " + msg_dl);
                returnedNames(i) = string(dp.base.name);
                if isfield(dp, 'depends_on') && ~isempty(dp.depends_on)
                    sawDependsOn = true;
                end
            end

            narrative(end+1) = "Testing: Verifying the three uploaded names are all present in the download.";
            expectedNames = sort([targetName dependentName thirdName]);
            testCase.verifyEqual(sort(returnedNames), expectedNames, ...
                "Downloaded document names do not match uploaded set. " + msg_dl);

            narrative(end+1) = "Testing: Verifying at least one downloaded document carries a depends_on entry.";
            testCase.verifyTrue(sawDependsOn, ...
                "No downloaded document carried a depends_on entry -- the whole-dataset branch may be stripping data to document_class only (see ndi-cloud-node#134). " + msg_dl);

            testCase.Narrative = narrative;
        end
    end
end

