function t = imageLabelTerm(node)
%IMAGELABELTERM What a v1 `ontologyLabel` node on an image means in v2 (NDI's copy).
%
%   T = ndi.migrate.internal.imageLabelTerm(NODE): T.role is 'image' (the
%   label is the image observation's variable), 'mask' (a `logical`
%   calculation with T.variable and the condition Location = T.location),
%   'map' (a closest identifier map: carried, waits for the dataset map) or
%   '' (not an image label these decisions name); T.variable and T.location
%   are {node, name} terms or []; T.node is NODE.
%
%   Decided by Jess Haley, 2026-12-11 [an image's label is its variable] and
%   2026-12-12 [labelled masks migrate; maps wait for the dataset map]
%   (did-schema did_v2_go_forward_class_audit.md; did-schema #535):
%   EMPTY:0000130 arena mask -> NCIT:C85402 with Location = arena
%   (EMPTY:0000326); EMPTY:0000131 bacterial patch mask -> NCIT:C85402 with
%   Location = bacterial patch (EMPTY:0000325); EMPTY:0000132 closest
%   identifier map (waits for the dataset map); EMPTY:0000129 video recording
%   -> Video Recording (NCIT:C91063); EMPTY:0000133 is kept.
%
%   THE SAME TABLE AS DID-matlab's did2.convert.imageLabelTerm, which
%   migrators_j.image_stack writes from. It is copied here, as
%   ndi.migrate.internal.registryNode is, because NDI-matlab's CI puts the
%   DID-matlab V2 toolbox on the path, which need not hold the DID function
%   yet (assemblers run 48908324427: "Unable to resolve the name
%   'did2.convert.imageLabelTerm'"). TestOntologyLabelSubjects compares the
%   two where both are on the path.
%
%   See also ndi.migrate.internal.ontologyLabelSubjects.
node = strtrim(char(string(node)));
t = struct('role', '', 'variable', [], 'location', [], 'node', node);
roi = struct('node', 'NCIT:C85402', 'name', 'Imaging Region of Interest');
switch upper(node)
    case 'EMPTY:0000130'
        t.role = 'mask';
        t.variable = roi;
        t.location = struct('node', 'EMPTY:0000326', 'name', 'arena');
    case 'EMPTY:0000131'
        t.role = 'mask';
        t.variable = roi;
        t.location = struct('node', 'EMPTY:0000325', 'name', 'bacterial patch');
    case 'EMPTY:0000132'
        t.role = 'map';
    case 'EMPTY:0000129'
        t.role = 'image';
        t.variable = struct('node', 'NCIT:C91063', 'name', 'Video Recording');
    case 'EMPTY:0000133'
        t.role = 'image';
        t.variable = struct('node', 'EMPTY:0000133', ...
            'name', 'bacterial patch fluorescence image (normalized)');
end
end
