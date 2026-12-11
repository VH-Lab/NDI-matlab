function T = subjectAge(S)
% SUBJECTAGE - The subjects of a session, with date of birth, experiment date and age
%
% T = ndi.fun.docTable.subjectAge(S)
%
% T has one row for each 'subject' document of the ndi.session S, with the
% variables:
%   subjectId       : the id of the subject document
%   subjectName     : its local identifier (e.g. 'f576@fitzpatricklab.org')
%   dateOfBirth     : the string of its 'date of birth' measurement ("" if none)
%   experimentDate  : the string of its 'non-survival experiment time'
%                     treatment ("" if none)
%   ageDays         : experimentDate minus dateOfBirth, in days (NaN if either
%                     is missing or is not a yyyy-MM-dd date)
%   eyeOpeningDate  : the string of its eye opening treatment (natural or
%                     premature; "" if none)
%   daysEyesOpen    : experimentDate minus eyeOpeningDate, in days. It is 0
%                     for eyes that were opened on the day of the experiment.

    arguments
        S (1,1)
    end

    docs = S.database_search(ndi.query('', 'isa', 'subject'));
    n = numel(docs);
    subjectId = strings(n,1); subjectName = strings(n,1);
    dateOfBirth = strings(n,1); experimentDate = strings(n,1); ageDays = NaN(n,1);
    for i = 1:n
        subjectId(i) = string(docs{i}.id());
        subjectName(i) = string(docs{i}.document_properties.subject.local_identifier);
    end

    dateOfBirth = fill(dateOfBirth, S.database_search(ndi.query('', 'isa', 'measurement')), ...
        'measurement', 'date of birth', subjectId);
    experimentDate = fill(experimentDate, S.database_search(ndi.query('', 'isa', 'treatment')), ...
        'treatment', 'non-survival experiment time', subjectId);

    eyeOpeningDate = fill(strings(n,1), S.database_search(ndi.query('', 'isa', 'treatment')), ...
        'treatment', 'eye opening', subjectId);
    daysEyesOpen = NaN(n,1);
    for i = 1:n
        try
            daysEyesOpen(i) = days(datetime(experimentDate(i), 'InputFormat', 'yyyy-MM-dd') - ...
                datetime(eyeOpeningDate(i), 'InputFormat', 'yyyy-MM-dd'));
        catch
        end
    end

    for i = 1:n
        try
            ageDays(i) = days(datetime(experimentDate(i), 'InputFormat', 'yyyy-MM-dd') - ...
                datetime(dateOfBirth(i), 'InputFormat', 'yyyy-MM-dd'));
        catch
        end
    end
    T = table(subjectId, subjectName, dateOfBirth, experimentDate, ageDays, eyeOpeningDate, daysEyesOpen);
end

function values = fill(values, docs, field, namePart, subjectId)
% FILL - the string value of the documents whose name contains NAMEPART, per subject
    for i = 1:numel(docs)
        p = docs{i}.document_properties.(field);
        if ~contains(lower(string(p.name)), namePart)
            continue;
        end
        k = find(subjectId == string(ndi.fun.doc.dependencyValue(docs{i}, 'subject_id')), 1);
        if ~isempty(k)
            values(k) = string(p.string_value);
        end
    end
end
