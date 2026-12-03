function t = classCountsText(tbl, nameField)
%CLASSCOUNTSTEXT Every row of a by-class count table, as one line of text.
%
%   T = ndi.migrate.internal.classCountsText(TBL, NAMEFIELD)
%
%   TBL is a struct array with the fields NAMEFIELD (a class name) and
%   `count`. T is 'name1 3, name2 2, ...' in the order of TBL, holding EVERY
%   row: there is no cap. ([kept epoch-file documents cite carry rows], Jess
%   Haley, 2026-12-02, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/NDI-matlab#1352: the `carried, by class` line printed only the
%   first 8 classes, and so hid Dab's ninth, the class whose one document was
%   a carry citing no carry register row.) An empty TBL gives ''.

    arguments
        tbl struct
        nameField (1,:) char
    end
    parts = cell(1, numel(tbl));
    for k = 1:numel(tbl)
        parts{k} = sprintf('%s %d', char(tbl(k).(nameField)), tbl(k).count);
    end
    t = strjoin(parts, ', ');
end
