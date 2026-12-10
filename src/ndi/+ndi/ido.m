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
        function obj = setIdentifier(obj, id)
            % SETIDENTIFIER - an object rebuilt in memory takes the id of the document it stands for
            %
            %   OBJ = SETIDENTIFIER(OBJ, ID) returns OBJ with identifier ID.
            %
            %   For an object built from statements rather than from its own
            %   document: ndi.daq.rigSystem builds a rig's navigator, reader
            %   and metadata readers from the rig's assertions, and each takes
            %   the id of the assertion that replaced its v1 document, as the
            %   ingested-epoch documents name it (did-schema [DAQ setup is
            %   statements about the rig], Jess Haley, 2026-12-10: "the v1
            %   `filenavigator`, `daqreader` and `daqmetadatareader` ids go to
            %   the assertions that replace them").
            arguments
                obj
                id {mustBeTextScalar}
            end
            obj.identifier = char(id);
        end
    end
end
