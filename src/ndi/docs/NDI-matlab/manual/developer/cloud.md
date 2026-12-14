# NDI Cloud Developer Manual

## Introduction

### NDI in the Cloud vs. NDI on Local Computers

NDI datasets and documents can exist both on local computers and in the NDI Cloud. Understanding the relationship between local and cloud representations is fundamental to working with NDI Cloud.

#### Dataset Identifiers

Every NDI dataset has a **local identifier** obtained via `D.id()`. When a dataset is uploaded to the cloud, it receives a distinct **cloud dataset identifier** (`cloudDatasetID`). These two identifiers are not the same. This intentional separation allows multiple independent copies of the same local dataset to exist in the cloud — for example, in different user accounts or organizational spaces — without conflict.

> In the examples throughout this manual, `D` refers to an `ndi.dataset` variable and `doc` refers to an `ndi.document` variable.

#### Document Identifiers

Similarly, every NDI document has a **local identifier** accessible via `doc.id()`, which is also stored in the `document_properties.base.id` field. When a document is represented in the cloud, it is referred to by its `ndiID` (corresponding to `base.id`), but it also receives a separate **cloud API document identifier** that is assigned by the cloud system. As with datasets, these two identifiers are different, permitting multiple cloud copies of the same logical document to coexist across different datasets or user spaces.

This dual-identifier design means you should be careful to distinguish between:

- `D.id()` — the local dataset identifier
- `cloudDatasetID` — the identifier assigned to the dataset's representation in the cloud
- `doc.id()` / `document_properties.base.id` / `ndiID` — the local (NDI-native) document identifier
- cloud document ID — the identifier assigned by the cloud API to a specific stored document

#### Organization of Cloud Functions

The NDI Cloud functions are organized into the following namespaces:

| Namespace | Purpose |
|---|---|
| `ndi.cloud.*` | Primary user-facing functions for authentication, downloading, uploading, and syncing |
| `ndi.cloud.download.*` | Functions for downloading datasets, documents, and files from the cloud |
| `ndi.cloud.upload.*` | Functions for uploading datasets, documents, and files to the cloud |
| `ndi.cloud.sync.*` | Functions for synchronizing local datasets with cloud counterparts |
| `ndi.cloud.api.*` | Direct wrappers around the NDI Cloud REST API endpoints |

The `ndi.cloud.*`, `ndi.cloud.download.*`, `ndi.cloud.upload.*`, and `ndi.cloud.sync.*` namespaces contain the high-level user functions intended for everyday use. The `ndi.cloud.api.*` namespace provides lower-level, one-to-one wrappers around the REST API, which are useful when you need precise control over API calls or are building higher-level tooling.

> **Note on `ndi.cloud.api.implementation.*`**: There is also an internal namespace `ndi.cloud.api.implementation.*` that contains the class-based implementations underlying each `ndi.cloud.api.*` function. These implementation classes are not intended for direct use; the `ndi.cloud.api.*` wrapper functions are the appropriate interface for developers.

---

## Authentication

Before calling any cloud function that requires network access, you must authenticate with the NDI Cloud.

### `ndi.cloud.authenticate`

```matlab
[token, organizationID] = ndi.cloud.authenticate()
ndi.cloud.authenticate("UserName", aUserName)
```

Authenticates the user with the NDI Cloud. Authentication is attempted in the following order:

1. If a valid token is already cached (from a previous call), it is reused.
2. If the MATLAB Vault (R2024a+) contains stored credentials under `NDICloud:Email` and `NDICloud:Password`, those are used.
3. If the environment variables `NDI_CLOUD_USERNAME` and `NDI_CLOUD_PASSWORD` are set, those are used.
4. Otherwise, a GUI login dialog is displayed.

**Optional name-value inputs:**
- `UserName` (string) — Force authentication with a specific username. If a token already exists for a different user, this triggers a re-login.
- `InteractionEnabled` (matlab.lang.OnOffSwitchState) — Set to `"off"` to disable interactive prompts (useful in automated/testing contexts).

**Outputs:**
- `token` — The authentication token retrieved after successful authentication.
- `organizationID` — *(deprecated)* An organization ID. A user may belong to several organizations, so there is no single "logged-in" organization: if the user belongs to exactly one, its ID is returned; otherwise `ndi.cloud.internal.chooseOrganization` decides (see below).

### Organizations

An NDI Cloud user may belong to more than one organization. At login, the list of the user's organizations (ID, name and whether datasets may be uploaded to it) is cached for the MATLAB session.

- `ndi.cloud.internal.getOrganizations()` returns that list as a struct array with fields `id`, `name` and `canUploadDataset`. Pass `'Refresh', true` to re-fetch it from the server.
- `ndi.cloud.internal.chooseOrganization(...)` decides which organization an operation should act on. Given `'organizationName'` or `'organizationID'`, it returns that organization (if the user belongs to it). Otherwise, if exactly one organization qualifies it is used; if several do, the user picks one by name in a dialog (in the MATLAB desktop), or an error lists the available organizations by name and ID (e.g. under `matlab -batch`). With `'RequireUpload', true`, only organizations that allow dataset upload qualify.
- `ndi.cloud.ui.dialog.selectOrganization()` always shows the picker.

Creating a dataset (`ndi.cloud.uploadDataset`, `ndi.cloud.api.datasets.createDataset`) accepts `'organizationName'` or `'organizationID'`; without them, `chooseOrganization` decides.

### `ndi.cloud.logout`

```matlab
ndi.cloud.logout()
```

Logs out the current user. This calls the NDI Cloud API to invalidate the session token server-side and clears the locally stored token (`NDI_CLOUD_TOKEN`) and the cached organization list. After calling this function, subsequent cloud calls will require re-authentication.

---

## Downloading Datasets and Documents

### Primary Download Function

#### `ndi.cloud.downloadDataset`

```matlab
ndiDataset = ndi.cloud.downloadDataset(cloudDatasetId, targetFolder, ...)
```

Downloads a dataset from the NDI Cloud to a local folder. This is the recommended high-level function for obtaining a cloud dataset locally.

**Inputs:**
- `cloudDatasetId` (string) — The cloud dataset identifier. If omitted, a GUI dialog prompts the user to select a dataset.
- `targetFolder` (string) — The local folder where the dataset will be saved. If omitted, a folder picker dialog is shown.

**Optional name-value inputs (via `ndi.cloud.sync.SyncOptions`):**
- `SyncFiles` (logical) — If `true`, binary data files associated with documents are also downloaded. Default: `false`.
- `Verbose` (logical) — If `true`, progress messages are printed. Default: `true`.

**Outputs:**
- `ndiDataset` — An `ndi.dataset` object representing the downloaded dataset.

The dataset is created in a subfolder named after the `cloudDatasetId` within `targetFolder`. A sync index is saved to track the download state, and a `dataset_remote` document recording the `cloudDatasetID` is added to the local dataset to link it to its cloud counterpart.

### Lower-Level Download Functions (`ndi.cloud.download.*`)

#### `ndi.cloud.download.downloadDatasetFiles`

```matlab
ndi.cloud.download.downloadDatasetFiles(cloudDatasetId, targetFolder)
ndi.cloud.download.downloadDatasetFiles(cloudDatasetId, targetFolder, fileUuids)
```

Downloads binary files associated with a cloud dataset to a local folder.

**Inputs:**
- `cloudDatasetId` (string) — The cloud dataset identifier.
- `targetFolder` (string) — The local directory where files will be written.
- `fileUuids` (string array, optional) — UUIDs of specific files to download. If omitted, all files in the dataset are downloaded.

**Optional name-value inputs:**
- `Verbose` (logical) — Enables verbose output. Default: `true`.
- `AbortOnError` (logical) — If `true`, an error during download raises an exception. If `false`, a warning is issued and the download continues. Default: `true`.

#### `ndi.cloud.download.downloadDocumentCollection`

```matlab
documents = ndi.cloud.download.downloadDocumentCollection(datasetId)
documents = ndi.cloud.download.downloadDocumentCollection(datasetId, documentIds)
documents = ndi.cloud.download.downloadDocumentCollection(datasetId, documentIds, ChunkSize=2000)
```

Downloads a collection of documents from a cloud dataset using the bulk download mechanism. Large collections are automatically split into chunks to avoid server-side limits.

**Inputs:**
- `datasetId` (string) — The cloud dataset identifier.
- `documentIds` (string array, optional) — Cloud API document IDs to download. If omitted or empty, all documents in the dataset are downloaded.

**Optional name-value inputs:**
- `Timeout` (double) — Timeout in seconds for the download operation. Default: `20`.
- `ChunkSize` (double) — Maximum number of document IDs per bulk download request. Default: the preference `Cloud.Download.Max_Document_Batch_Count` (2000 unless changed; see `ndi.preferences`). Values above the server's per-request limit of 5000 are reduced to 5000.

**Outputs:**
- `documents` — A cell array of `ndi.document` objects.

---

## Uploading Datasets

### Primary Upload Function

#### `ndi.cloud.uploadDataset`

```matlab
[success, cloudDatasetId, message] = ndi.cloud.uploadDataset(ndiDataset, ...)
```

Uploads an `ndi.dataset` object to NDI Cloud. This is the recommended high-level function for publishing a local dataset to the cloud.

**Inputs:**
- `ndiDataset` (ndi.dataset) — The local NDI dataset to upload.

**Optional name-value inputs (via `ndi.cloud.sync.SyncOptions`):**
- `SyncFiles` (logical) — Controls whether file data is synced. Default: `false` (files are always uploaded regardless).
- `Verbose` (logical) — Enables verbose progress output. Default: `true`.
- `FileUploadStrategy` (string) — `"batch"` (default, uses ZIP archives) or `"serial"` (uploads files one at a time). Use `"serial"` as a fallback if batch upload fails.

**Additional name-value inputs:**
- `uploadAsNew` (logical) — If `true`, a new remote dataset is always created even if one already exists for this local dataset. The local reference to the original remote dataset is removed, but the original remote dataset is not deleted. Default: `false`.
- `skipMetadataEditorMetadata` (logical) — If `true`, the new remote dataset is created with only a name (see `remoteDatasetName`). If `false`, its name and other metadata are generated from the dataset's metadata editor documents. Default: `true`.
- `remoteDatasetName` (char) — The name to assign to the dataset on the remote server when `skipMetadataEditorMetadata` is `true`. Default: the dataset's reference.

**Outputs:**
- `success` (logical) — `true` if the upload succeeded.
- `cloudDatasetId` (string) — The cloud dataset identifier of the uploaded (or existing) remote dataset.
- `message` (string) — An error message if `success` is `false`.

The function performs three steps: (1) creates a remote dataset record (or reuses an existing one), (2) uploads all NDI documents, and (3) uploads associated binary files.

### Lower-Level Upload Functions (`ndi.cloud.upload.*`)

#### `ndi.cloud.upload.uploadDocumentCollection`

```matlab
[b, report] = ndi.cloud.upload.uploadDocumentCollection(datasetId, documentList)
[b, report] = ndi.cloud.upload.uploadDocumentCollection(datasetId, documentList, maxDocumentChunk=N)
```

Uploads a collection of `ndi.document` objects to a cloud dataset. Uses bulk (ZIP-based) upload by default; falls back to serial upload if the environment variable `NDI_CLOUD_UPLOAD_NO_ZIP` is set to `'true'`.

**Inputs:**
- `datasetId` (string) — The cloud dataset identifier.
- `documentList` (cell array) — A cell array of `ndi.document` objects to upload.

**Optional name-value inputs:**
- `maxDocumentChunk` (double) — Maximum number of documents per ZIP batch. Default: the preference `Cloud.Upload.Max_Document_Batch_Count` (100000 unless changed; see `ndi.preferences`).
- `onlyUploadMissing` (logical) — If `true`, documents already present on the remote are skipped. Default: `true`.

**Outputs:**
- `b` (logical) — `true` if the entire upload succeeded.
- `report` (struct) — Upload report with fields:
  - `uploadType` — `'batch'` or `'serial'` or `'none'`.
  - `manifest` — Cell array of document IDs per batch.
  - `status` — `'success'` or `'failure'` for each batch.

#### `ndi.cloud.upload.newDataset`

```matlab
datasetId = ndi.cloud.upload.newDataset(D)
```

Creates a new dataset record on NDI Cloud from an `ndi.dataset` object and uploads its documents and files. Returns the `cloudDatasetID` of the newly created dataset.

A thin wrapper around `ndi.cloud.uploadDataset`; prefer calling that directly, since it reports success and a message rather than raising, and accepts sync options.

---

## Synchronization

Synchronization functions keep a local NDI dataset and its cloud counterpart in correspondence. The primary entry point is `ndi.cloud.syncDataset`; the individual mode functions in `ndi.cloud.sync.*` can also be called directly.

### Synchronization Options: `ndi.cloud.sync.SyncOptions`

All synchronization functions accept options that conform to the `ndi.cloud.sync.SyncOptions` class. The available options are:

| Option | Type | Default | Description |
|---|---|---|---|
| `SyncFiles` | logical | `false` | If `true`, binary file data is downloaded along with document metadata. Files are always uploaded regardless of this setting. |
| `Verbose` | logical | `true` | If `true`, detailed progress messages are printed. |
| `DryRun` | logical | `false` | If `true`, actions are logged but not actually performed. |
| `FileUploadStrategy` | string | `"batch"` | `"batch"` uses ZIP archives for efficient bulk upload; `"serial"` uploads files one at a time (use as a fallback). |

### Primary Synchronization Function

#### `ndi.cloud.syncDataset`

```matlab
ndi.cloud.syncDataset(ndiDataset, 'SyncMode', syncMode, ...)
```

The primary entry point for synchronizing a local NDI dataset with its cloud counterpart. Dispatches to the appropriate sync mode function based on `SyncMode`.

**Inputs:**
- `ndiDataset` (ndi.dataset) — The local NDI dataset to synchronize.

**Name-value inputs:**
- `SyncMode` (ndi.cloud.sync.enum.SyncMode) — The synchronization strategy. Default: `"DownloadNew"`. Available modes:

  | Mode | Description |
  |---|---|
  | `"DownloadNew"` | Downloads documents added to the remote since the last sync. No deletions. |
  | `"UploadNew"` | Uploads documents added locally since the last sync. No deletions. |
  | `"MirrorFromRemote"` | Makes local an exact copy of remote: downloads missing docs, deletes local extras. Remote is unchanged. |
  | `"MirrorToRemote"` | Makes remote an exact copy of local: uploads missing docs, deletes remote extras. Local is unchanged. |
  | `"TwoWaySync"` | Bidirectional additive sync: uploads local-only docs and downloads remote-only docs. No deletions. |

- All `ndi.cloud.sync.SyncOptions` properties (`SyncFiles`, `Verbose`, `DryRun`, `FileUploadStrategy`) are accepted as additional name-value pairs.

**Example:**
```matlab
% Download new documents from the cloud
ndi.cloud.syncDataset(myDataset, 'SyncMode', "DownloadNew");

% Mirror local to remote without syncing file data
ndi.cloud.syncDataset(myDataset, 'SyncMode', "MirrorToRemote", 'SyncFiles', false);

% Simulate a two-way sync without making changes
ndi.cloud.syncDataset(myDataset, 'SyncMode', "TwoWaySync", 'DryRun', true);
```

### Individual Sync Mode Functions (`ndi.cloud.sync.*`)

#### `ndi.cloud.sync.downloadNew`

```matlab
[success, errorMessage, report] = ndi.cloud.sync.downloadNew(ndiDataset, ...)
```

Downloads documents that exist on the remote but were not present at the last sync. No documents are deleted locally or remotely.

Uses a sync index file (`[dataset.path]/.ndi/sync/index.json`) to track the remote document state at the last sync and identify what is new.

**Outputs:** `success` (logical), `errorMessage` (string), `report` (struct with field `downloaded_document_ids`).

#### `ndi.cloud.sync.uploadNew`

```matlab
[success, errorMessage, report] = ndi.cloud.sync.uploadNew(ndiDataset, ...)
```

Uploads documents that were added locally since the last sync. No documents are deleted locally or remotely.

**Outputs:** `success` (logical), `errorMessage` (string), `report` (struct with fields `uploaded_document_ids` and `uploaded_documents_report`).

#### `ndi.cloud.sync.mirrorFromRemote`

```matlab
[success, errorMessage, report] = ndi.cloud.sync.mirrorFromRemote(ndiDataset, ...)
```

Makes the local dataset an exact mirror of the remote:
1. Downloads remote documents not present locally.
2. Deletes local documents not present on the remote.

The remote dataset is not modified.

**Outputs:** `success` (logical), `errorMessage` (string), `report` (struct with fields `downloaded_document_ids` and `deleted_local_document_ids`).

#### `ndi.cloud.sync.mirrorToRemote`

```matlab
[success, errorMessage, report] = ndi.cloud.sync.mirrorToRemote(ndiDataset, ...)
```

Makes the remote dataset an exact mirror of the local dataset:
1. Uploads local documents not present on the remote.
2. Deletes remote documents not present locally.

The local dataset is not modified.

**Outputs:** `success` (logical), `errorMessage` (string), `report` (struct with fields `uploaded_document_ids`, `deleted_remote_document_ids`, and `uploaded_documents_report`).

#### `ndi.cloud.sync.twoWaySync`

```matlab
[success, errorMessage, report] = ndi.cloud.sync.twoWaySync(ndiDataset, ...)
```

Performs a bidirectional additive synchronization:
1. Uploads local-only documents to the remote.
2. Downloads remote-only documents to local.

No documents are deleted from either side.

**Outputs:** `success` (logical), `errorMessage` (string), `report` (struct with fields `uploaded_document_ids`, `downloaded_document_ids`, and `uploaded_documents_report`).

#### `ndi.cloud.sync.validate`

```matlab
[comparison_report, local_comparison_structs, remote_comparison_structs] = ndi.cloud.sync.validate(ndiDataset, ...)
```

Compares a local NDI dataset against its cloud counterpart, identifying documents that exist only locally, only remotely, or on both sides — and for common documents, checking whether their content matches.

**Name-value inputs:**
- `Mode` (string) — `"bulk"` (default, downloads all remote docs at once for faster comparison) or `"serial"` (downloads and compares documents one at a time).
- `Verbose` (logical) — Enables verbose output. Default: `true`.

**Outputs:**
- `comparison_report` (struct) — Fields:
  - `local_only_ids` — NDI IDs of documents found only locally.
  - `remote_only_ids` — NDI IDs of documents found only on the remote.
  - `common_ids` — NDI IDs of documents found in both.
  - `mismatched_ids` — NDI IDs of common documents whose content does not match.
  - `mismatch_details` — Struct array with `ndiId`, `apiId`, and `reason` for each mismatch.
- `local_comparison_structs` — Cell array of local document property structs for mismatched documents.
- `remote_comparison_structs` — Cell array of remote document property structs for mismatched documents.

---

## NDI Cloud API Reference (`ndi.cloud.api.*`)

The `ndi.cloud.api.*` namespace provides direct, one-to-one wrappers around the NDI Cloud REST API. Each function follows the same return convention:

```matlab
[b, answer, apiResponse, apiURL] = ndi.cloud.api.<subpackage>.<function>(...)
```

Where:
- `b` (logical) — `true` if the API call succeeded, `false` otherwise.
- `answer` — On success, the parsed response body (struct, string, or value). On failure, an error struct.
- `apiResponse` — The full `matlab.net.http.ResponseMessage` object.
- `apiURL` — The URL that was called.

> **Note on `ndi.cloud.api.implementation.*`**: Each `ndi.cloud.api.*` function delegates to a corresponding class in `ndi.cloud.api.implementation.*`. These implementation classes handle the details of constructing HTTP requests and parsing responses. They are not intended to be used directly by application developers.

### Authentication (`ndi.cloud.api.auth.*`)

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.auth.login` | `login(email, password)` | Authenticates a user and retrieves a session token. Returns token and user info including organization ID. |
| `ndi.cloud.api.auth.logout` | `logout()` | Invalidates the current session token on the server. |
| `ndi.cloud.api.auth.changePassword` | `changePassword(oldPassword, newPassword)` | Updates the current user's password. |
| `ndi.cloud.api.auth.resetPassword` | `resetPassword(email)` | Sends a password reset email to the specified address. |
| `ndi.cloud.api.auth.resendConfirmation` | `resendConfirmation(email)` | Resends the account confirmation email. |
| `ndi.cloud.api.auth.verifyUser` | `verifyUser(token)` | Verifies a user account using a verification token. |

### Users (`ndi.cloud.api.users.*`)

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.users.me` | `me()` | Retrieves the current authenticated user's profile information. |
| `ndi.cloud.api.users.createUser` | `createUser(email, name, password)` | Registers a new user account. |
| `ndi.cloud.api.users.GetUser` | `GetUser(userId)` | Retrieves profile information for a user specified by ID. |

### Administration (`ndi.cloud.api.admin.*`)

These call the `/admin` endpoints and require an account with administrator rights; other accounts get `b = false` and a 403 response. The one exception is `getUserOrganizations()` with no input, which lists the logged-in user's own organizations. Users must already have an NDI Cloud account to be added to an organization; there is no invitation by email. The API cannot delete organizations.

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.admin.listOrganizations` | `listOrganizations('query', q, 'page', p, 'pageSize', n)` | Lists organizations, optionally filtered by a substring of the name. |
| `ndi.cloud.api.admin.getOrganization` | `getOrganization(orgId)` | Retrieves an organization with its members (`memberID`, `memberName`, `memberEmail`). |
| `ndi.cloud.api.admin.createOrganization` | `createOrganization(name, 'canUploadDataset', tf)` | Creates an organization with no members. |
| `ndi.cloud.api.admin.updateOrganization` | `updateOrganization(orgId, 'name', name, 'canUploadDataset', tf)` | Renames an organization or changes its upload permission. |
| `ndi.cloud.api.admin.addOrganizationMember` | `addOrganizationMember(orgId, userId)` | Adds a user to an organization. |
| `ndi.cloud.api.admin.removeOrganizationMember` | `removeOrganizationMember(orgId, userId)` | Removes a user from an organization. |
| `ndi.cloud.api.admin.addOrganizationMemberByEmail` | `addOrganizationMemberByEmail(orgId, email)` | Adds a user to an organization by exact email address. |
| `ndi.cloud.api.admin.removeOrganizationMemberByEmail` | `removeOrganizationMemberByEmail(orgId, email)` | Removes a user from an organization by exact email address. |
| `ndi.cloud.api.admin.listUsers` | `listUsers('query', q, 'page', p, 'pageSize', n)` | Lists active users, optionally filtered by a substring of the name or email. |
| `ndi.cloud.api.admin.getUser` | `getUser(userId)` | Retrieves a user, including the organizations they belong to. |
| `ndi.cloud.api.admin.findUserByEmail` | `findUserByEmail(email)` | Finds the one active user with this exact email address (any case). |
| `ndi.cloud.api.admin.getUserOrganizations` | `getUserOrganizations()` or `getUserOrganizations(userIdOrEmail)` | Lists the organizations of the logged-in user (no admin rights needed) or of another user. |

### Datasets (`ndi.cloud.api.datasets.*`)

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.datasets.createDataset` | `createDataset(datasetInfoStruct, 'organizationName', name)` or `createDataset(datasetInfoStruct, 'organizationID', id)` | Creates a new dataset record in the given organization (chosen by `ndi.cloud.internal.chooseOrganization` if omitted). Returns the new `cloudDatasetID`. |
| `ndi.cloud.api.datasets.getDataset` | `getDataset(cloudDatasetID)` | Retrieves a dataset's metadata. The response reports `fileCount` (and a document count) but does **not** embed the file list — use `ndi.cloud.api.files.listFilesAll` to enumerate files. |
| `ndi.cloud.api.datasets.updateDataset` | `updateDataset(cloudDatasetID, datasetInfoStruct)` | Updates a dataset's metadata. |
| `ndi.cloud.api.datasets.deleteDataset` | `deleteDataset(cloudDatasetID, 'when', '7d')` | Marks a dataset for deletion. The `when` option specifies when deletion occurs (e.g., `'7d'`, `'now'`). |
| `ndi.cloud.api.datasets.listDatasets` | `listDatasets()` or `listDatasets('cloudOrganizationID', id, 'page', P, 'pageSize', PS)` | With no organization, lists all datasets in all of the user's organizations (each tagged with `organizationId` and `organizationName`). With an organization, lists one page of that organization's datasets. |
| `ndi.cloud.api.datasets.listDeletedDatasets` | `listDeletedDatasets()` | Lists datasets that have been marked for deletion. |
| `ndi.cloud.api.datasets.undeleteDataset` | `undeleteDataset(cloudDatasetID)` | Restores a dataset that was marked for deletion. |
| `ndi.cloud.api.datasets.publishDataset` | `publishDataset(cloudDatasetID)` | Marks a dataset as publicly published. |
| `ndi.cloud.api.datasets.unpublishDataset` | `unpublishDataset(cloudDatasetID)` | Reverts a dataset to unpublished status. |
| `ndi.cloud.api.datasets.submitDataset` | `submitDataset(cloudDatasetID)` | Submits a dataset for administrative review. |
| `ndi.cloud.api.datasets.getPublished` | `getPublished('page', P, 'pageSize', PS)` | Retrieves a paginated list of published datasets. |
| `ndi.cloud.api.datasets.getUnpublished` | `getUnpublished('page', P, 'pageSize', PS)` | Retrieves a paginated list of unpublished datasets. |
| `ndi.cloud.api.datasets.getBranches` | `getBranches(cloudDatasetID)` | Retrieves the list of branches for a given dataset. |
| `ndi.cloud.api.datasets.createDatasetBranch` | `createDatasetBranch(cloudDatasetID, branchInfo)` | Creates a new branch for a dataset. |

### Documents (`ndi.cloud.api.documents.*`)

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.documents.addDocument` | `addDocument(cloudDatasetID, jsonDocument)` | Adds a single document (provided as a JSON string) to a dataset. |
| `ndi.cloud.api.documents.addDocumentAsFile` | `addDocumentAsFile(cloudDatasetID, jsonDocument)` | Adds a single document to a dataset by uploading it as a file. |
| `ndi.cloud.api.documents.getDocument` | `getDocument(cloudDatasetID, cloudDocumentID)` | Retrieves the content of a single document by its cloud API document ID. |
| `ndi.cloud.api.documents.updateDocument` | `updateDocument(cloudDatasetID, cloudDocumentID, jsonDocument)` | Replaces the content of an existing document. |
| `ndi.cloud.api.documents.deleteDocument` | `deleteDocument(cloudDatasetID, cloudDocumentID, 'when', '7d')` | Marks a single document for deletion. |
| `ndi.cloud.api.documents.bulkDeleteDocuments` | `bulkDeleteDocuments(cloudDatasetID, cloudDocumentIDs, 'when', '7d')` | Marks multiple documents for deletion in a single call. |
| `ndi.cloud.api.documents.listDatasetDocuments` | `listDatasetDocuments(cloudDatasetID, 'page', P, 'pageSize', PS)` | Retrieves a paginated list of document summaries (ID, ndiID, name, className) from a dataset. |
| `ndi.cloud.api.documents.listDatasetDocumentsAll` | `listDatasetDocumentsAll(cloudDatasetID, 'pageSize', PS)` | Retrieves all document summaries from a dataset by automatically handling pagination. |
| `ndi.cloud.api.documents.listDeletedDocuments` | `listDeletedDocuments(cloudDatasetID)` | Lists documents that have been marked for deletion in a dataset. |
| `ndi.cloud.api.documents.countDocuments` | `countDocuments(cloudDatasetID)` | Returns the total number of documents in a dataset (via a dedicated count endpoint). |
| `ndi.cloud.api.documents.documentCount` | `documentCount(cloudDatasetID)` | Returns the total number of documents via an alternative count endpoint. |
| `ndi.cloud.api.documents.getBulkDownloadURL` | `getBulkDownloadURL(cloudDatasetID, 'cloudDocumentIDs', ids)` | Returns a pre-signed URL for downloading a ZIP archive of specified documents (or all documents if none specified). |
| `ndi.cloud.api.documents.getBulkUploadURL` | `getBulkUploadURL(cloudDatasetID)` | Returns a pre-signed URL for uploading a ZIP archive of documents to a dataset. |
| `ndi.cloud.api.documents.ndiquery` | `ndiquery(scope, query_obj, 'page', P, 'pageSize', PS)` | Executes an `ndi.query` against the cloud database within the given scope (`'public'`, `'private'`, or `'all'`). Returns a paginated result. |
| `ndi.cloud.api.documents.ndiqueryAll` | `ndiqueryAll(scope, query_obj, 'pageSize', PS)` | Executes an `ndi.query` against the cloud database and automatically paginates to return all matching documents. |

#### Signed URL sets and file uids

The `ndi.cloud.api.files.getSignedURLSet*` functions return the uid → URL
mapping as a `containers.Map`, not as the struct the server's JSON decodes to. A DID file uid is
`NUM2HEX(<serial date>) '_' NUM2HEX(<random>)`, so it usually begins with a
digit, and a MATLAB struct field name cannot. `jsondecode` silently renames such
fields, so reading uids off the decoded struct would hand back uids that do not
exist. The client recovers the real uids from the raw payload and pairs them
with the decoded values; it errors rather than guessing if the two disagree.

Prefer `ndi.cloud.api.files.getSignedURLSetAll` for sets of a few thousand
files and the asynchronous job (`createSignedURLSetJob` → `waitForSignedURLSetJob`
→ `getSignedURLSetResult`) for larger ones, where paging is the wrong shape for
the access pattern. A viewer wants one resident hashmap so that panning a
pyramid level is an O(1) uid lookup rather than another round trip.


### Files (`ndi.cloud.api.files.*`)

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.files.getFileDetails` | `getFileDetails(cloudDatasetID, cloudFileUID)` | Retrieves metadata for a single file, including a pre-signed download URL and `crc32` (see below). |
| `ndi.cloud.api.files.getFile` | `getFile(downloadURL, downloadedFile, 'useCurl', true)` | Downloads a file from a pre-signed URL and saves it to a local path. `useCurl` defaults to `true` (curl requests identity encoding so already-compressed archives are not corrupted); set it to `false` to use MATLAB's native `websave`. |
| `ndi.cloud.api.files.getFileUploadURL` | `getFileUploadURL(cloudDatasetID, cloudFileUID, 'checksumCRC32', crc)` | Returns a pre-signed URL for uploading a single file. With `checksumCRC32` (from `ndi.fun.file.crc32`) the URL signs the `x-amz-checksum-crc32` header, so pass the same value to `putFiles(..., 'checksumCRC32', crc)`; S3 then rejects an upload whose content does not match, and the cloud records the value as the file's `crc32`. `ndi.cloud.uploadSingleFile` does both by default. |
| `ndi.cloud.api.files.getFileCollectionUploadURL` | `getFileCollectionUploadURL(cloudDatasetID)` | Returns a pre-signed URL for uploading a ZIP archive of multiple files. |
| `ndi.cloud.api.files.putFiles` | `putFiles(preSignedURL, filePath, 'useCurl', true)` | Uploads a local file to a pre-signed URL via HTTP PUT. `useCurl` defaults to `true` (consistent S3 object headers); set it to `false` to use MATLAB's native HTTP client. |
| `ndi.cloud.api.files.listFiles` | `listFiles(cloudDatasetId, 'limit', L, 'after', cursor)` | Lists a single keyset page of a dataset's files. Returns the page plus a `cursor`/`hasMore` envelope; pass `cursor` back as `after` for the next page. |
| `ndi.cloud.api.files.listFilesAll` | `listFilesAll(cloudDatasetId, 'limit', L)` | Lists **all** of a dataset's files by following the keyset cursor across pages, with optional polling for newly uploaded files. The whole-dataset counterpart to `listFiles`. |
| `ndi.cloud.api.files.lookupFiles` | `lookupFiles(cloudDatasetID, uids)` | Returns `uploaded`, `size` and `crc32` for the given file uids (`files`), and the uids the dataset has no record of (`missing`). No URLs are signed. Lists longer than the server's 5000-uid limit are split into several calls. Use it to check one document's or import batch's files, e.g. to resume an interrupted upload. |

#### File checksums (`crc32`)

NDI Cloud records a CRC-32 for each uploaded file: the value sent as
`checksumCRC32` for single-file uploads, or the zip entry's CRC-32 for bulk
uploads. It is the base64 of the 4-byte big-endian CRC-32 (IEEE), the same
encoding S3 uses, and `ndi.fun.file.crc32(filePath)` computes it for a local
file. `getFileDetails`, `listFiles`/`listFilesAll`, `lookupFiles` and the
`fileInfo` array of `getSignedURLSet`/`getSignedURLSetAll` return it. Files
uploaded without a checksum have `crc32` empty (`''`); compare `size` instead.

### Compute (`ndi.cloud.api.compute.*`)

The compute API supports running cloud-side computational pipelines against NDI datasets.

| Function | Signature | Description |
|---|---|---|
| `ndi.cloud.api.compute.startSession` | `startSession(pipelineId, inputParameters)` | Starts a new compute session for the specified pipeline. `inputParameters` is an optional struct. |
| `ndi.cloud.api.compute.getSessionStatus` | `getSessionStatus(sessionId)` | Retrieves the current status and details of a compute session. |
| `ndi.cloud.api.compute.listSessions` | `listSessions()` | Lists all compute sessions associated with the current user. |
| `ndi.cloud.api.compute.abortSession` | `abortSession(sessionId)` | Aborts a running compute session. |
| `ndi.cloud.api.compute.finalizeSession` | `finalizeSession(sessionId)` | Finalizes a compute session. |
| `ndi.cloud.api.compute.triggerStage` | `triggerStage(sessionId, stageId)` | Triggers a specific stage within a running compute session. |
