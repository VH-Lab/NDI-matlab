function report = removeDuplicateOpenMindsDocs(S, options)
% REMOVEDUPLICATEOPENMINDSDOCS - Remove repeated openMINDS documents from a session
%
% REPORT = REMOVEDUPLICATEOPENMINDSDOCS(S, ...)
%
% Finds the 'openminds' documents of the ndi.session (or ndi.dataset) S that
% repeat one another, and removes all but the oldest of each set. Two
% documents repeat one another if they have the same document class, the
% same session, the same openMINDS type and fields (the openMINDS identifier,
% which differs for every document, is not compared), the same epoch (if they
% have one), and the same dependencies.
%
% Importers that were run more than once on a session could leave such
% repeats: one species document per run for the subject, and one stimulus
% approach document per run for each label of each epoch.
%
% REPORT is a table with one row per set of repeated documents and the
% variables documentType, name (the openMINDS name field), epochid,
% numFound, numRemoved, keptDocumentId.
%
% This function takes name/value pairs that modify its behavior:
% |--------------------------|----------------------------------------------------|
% | 'DryRun' (true)          | Only report; remove nothing. Set to false to       |
% |                          | remove the repeated documents.                     |
% |--------------------------|----------------------------------------------------|
%
% Example:
%   report = ndi.setup.conv.vhlab.removeDuplicateOpenMindsDocs(S) % look
%   report = ndi.setup.conv.vhlab.removeDuplicateOpenMindsDocs(S, 'DryRun', false) % remove
%

    arguments
        S (1,1) {mustBeA(S, ["ndi.session" "ndi.dataset"])}
        options.DryRun (1,1) logical = true
    end

    docs = S.database_search(ndi.query('', 'isa', 'openminds'));
    n = numel(docs);
    key = strings(n, 1);
    documentTypeAll = strings(n, 1);
    nameAll = strings(n, 1);
    epochidAll = strings(n, 1);
    stamp = NaT(n, 1, 'TimeZone', 'UTCLeapSeconds');
    for i = 1:n
        p = docs{i}.document_properties;
        documentTypeAll(i) = string(p.document_class.class_name);
        if isfield(p.openminds, 'fields') && isfield(p.openminds.fields, 'name')
            nameAll(i) = string(p.openminds.fields.name);
        end
        if isfield(p, 'epochid')
            epochidAll(i) = string(p.epochid.epochid);
        end
        dependencies = "";
        if isfield(p, 'depends_on')
            d = p.depends_on;
            names = string({d.name});
            [~, order] = sort(names);
            values = string({d.value});
            dependencies = strjoin(names(order) + "=" + values(order), ";");
        end
        key(i) = strjoin([documentTypeAll(i), string(p.base.session_id), epochidAll(i), ...
            dependencies, string(p.openminds.openminds_type), string(jsonencode(p.openminds.fields))], "|");
        stamp(i) = datetime(p.base.datestamp, 'TimeZone', 'UTCLeapSeconds');
    end

    documentType = strings(0,1); name = strings(0,1); epochid = strings(0,1);
    numFound = zeros(0,1); numRemoved = zeros(0,1); keptDocumentId = strings(0,1);
    [g, ~] = findgroups(key);
    for k = 1:max([g; 0])
        members = find(g == k);
        if numel(members) < 2
            continue;
        end
        [~, order] = sort(stamp(members));
        members = members(order);
        extra = docs(members(2:end));
        if ~options.DryRun
            S.database_rm(extra);
        end
        documentType(end+1,1) = documentTypeAll(members(1)); %#ok<AGROW>
        name(end+1,1) = nameAll(members(1)); %#ok<AGROW>
        epochid(end+1,1) = epochidAll(members(1)); %#ok<AGROW>
        numFound(end+1,1) = numel(members); %#ok<AGROW>
        numRemoved(end+1,1) = numel(extra) * double(~options.DryRun); %#ok<AGROW>
        keptDocumentId(end+1,1) = string(docs{members(1)}.id()); %#ok<AGROW>
    end
    report = table(documentType, name, epochid, numFound, numRemoved, keptDocumentId);
end
