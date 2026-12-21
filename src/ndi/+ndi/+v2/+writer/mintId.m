function id = mintId(kind, keyText)
%MINTID The id the v2 writer gives a new document: derived from its natural key.
%
%   ID = ndi.v2.writer.mintId(KIND, KEYTEXT) is an id in did.ido's form
%   (16 lowercase hex digits, '_', 16 lowercase hex digits) derived from the
%   row's natural key, so two writes of the same key from different machines
%   give the same id (did-schema docs/plans/did_v2_writer_spec.md section
%   4.2; [documents are versioned] (vii): ids from stable source keys). With
%   H the SHA-256 (hex) of 'writer|<KIND>|<KEYTEXT>', the second half is
%   H(1:16) and the first half H(17:32), as did2.convert.mintId mints
%   (KEYTEXT is the key in canonical JSON: ndi.v2.writer.canonicalJson).
%
%   See also ndi.v2.writer.sha256hex, did2.convert.mintId.

h = ndi.v2.writer.sha256hex(['writer|' char(kind) '|' char(keyText)]);
id = [h(17:32) '_' h(1:16)];
end
