classdef ido < did.ido
    % ndi.ido - identifier object class for ndi
    %
    % This class creates and retrieves unique identifiers.  The identifier is a hexadecimal string
    %  based on both the current date/time and a random number. When identifiers are sorted in
    %  alphabetical order, they are also sorted in the order of time of creation.
    %
    % **Example**:
    %   i = ndi.ido();
    %   id = i.id(), % view the id that was created
    %

    methods (Hidden)
        function obj = withIdentifier(obj, id)
            % WITHIDENTIFIER - the same object with the identifier ID
            %
            % OBJ = WITHIDENTIFIER(OBJ, ID)
            %
            % For an object NDI builds in code from facts a document states,
            % which takes the id of the document that states it:
            % ndi.daq.statedRigs gives a rig built from its device's epoch
            % file format assertions the device's id, and its navigator,
            % reader and metadata readers the ids of the assertions the v1
            % navigator, reader and metadata readers' ids went to (did-schema
            % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11 [rig v1
            % ids go to their assertions], [rig v1 ids by own file; syncgraph
            % rebuilt]).
            obj.identifier = char(id);
        end
    end
end
