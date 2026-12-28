function type = imagingProbeType(node)
%IMAGINGPROBETYPE The NDI probe type an imaging method's term names, or ''.
%
%   TYPE = ndi.vintage.imagingProbeType(NODE) is the NDI probe type
%   (ndi_common/probe/probetype2object.json) of the imaging method whose
%   ontology node is NODE (a CURIE; compared by ndi.v2.curieKey, so a prefix
%   is read by any of its spellings), or '' when NODE is not an imaging
%   method this reader knows:
%
%     EMPTY:0000300  brightfield imaging            -> brightfield-imaging
%     EMPTY:0000348  oblique illumination imaging   -> brightfield-imaging
%                    (a camera image, as brightfield's)
%     NCIT:C19827    brightfield microscopy         -> brightfield-imaging
%     NCIT:C16856    fluorescence microscopy        -> one-photon-imaging
%                    (ndi.setup.conv.haley import_V2_decisions.md #161,
%                    Jess Haley, 2026-12-28: "the Axio Zoom's fluorescence
%                    images (NCIT:C16856) are one-photon-imaging"; it was
%                    wide-field-imaging, #49)
%
%   This is where a recording statement's method names its probe type: the
%   Haley v2 import carries the probe type as the recording statement's
%   `method` (ndi.setup.conv.haley import_V2_decisions.md #51: "probe map =
%   the system's name, the statement's `method` as the probe type, and the
%   statement's subject"; the nodes are #97, #103 and #108;
%   ndi.setup.conv.haley.sessionDocuments probeType), and its
%   instruments state their device kind (#161: the cameras OBI:0001048
%   "digital camera", the Axio Zoom OBI:0400169 "microscope"), from which,
%   with the method, ndi.vintage.elementTypeOfKindAndMode rebuilds the same
%   types. ndi.file.navigator.bodies reads a recording's probe type here,
%   and so does ndi.vintage.ingestedEpochs for an element whose own fields
%   (ndi.vintage.elementFields) give no type (an element with no device
%   kind, or a microscope whose recordings have two modes), so the two
%   probe maps of one recording agree.
%
%   See also ndi.file.navigator.bodies, ndi.vintage.ingestedEpochs,
%   ndi.vintage.elementTypeOfKindAndMode.

arguments
    node = ''
end

type = '';
if ~(ischar(node) || isstring(node)) || strlength(string(node)) == 0
    return;
end
known = struct('key', {'empty:0000300', 'empty:0000348', 'ncit:C19827', 'ncit:C16856'}, ...
    'type', {'brightfield-imaging', 'brightfield-imaging', 'brightfield-imaging', 'one-photon-imaging'});
k = ndi.v2.curieKey(char(node));
hit = strcmp({known.key}, k);
if any(hit)
    type = known(find(hit, 1)).type;
end
end
