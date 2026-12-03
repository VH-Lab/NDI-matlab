function name = dateLeaf()
%DATELEAF The date value leaf the loaded did-schema declares: 'datetime' or 'date'.
%
%   NAME = ndi.v2.dateLeaf() asks the shared DID schema cache.
%
%   [the date leaf becomes datetime] (Decided by Jess Haley, 2026-12-03,
%   did-schema did_v2_go_forward_class_audit.md; tracked in did-schema #306):
%   the `date` value leaf is renamed `datetime`; its `instant` becomes
%   `datetime` (written at the precision the source had, never forced to
%   UTC), it gains an optional `zone`, and its `precision` field is dropped
%   (the text carries it). Writers change before the schema does (siblings
%   first), so a writer asks which leaf the loaded schema declares:
%   'datetime' when it has that class, else 'date' (today's did-schema main).
%
%   See also ndi.v2.dateText, did2.schema.cache.
name = 'date';
if did2.schema.cache.shared().hasClass('datetime')
    name = 'datetime';
end
end
