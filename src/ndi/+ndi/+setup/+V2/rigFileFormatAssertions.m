function docs = rigFileFormatAssertions(deviceId, formats, patterns, sessionId, options)
%RIGFILEFORMATASSERTIONS A rig device's epoch file format assertions, as NDI writes them.
%
%   DOCS = ndi.setup.V2.rigFileFormatAssertions(DEVICEID, FORMATS, PATTERNS,
%   SESSIONID) returns one did2 assertion body per kind of file the rig's
%   epochs hold, about the rig's device DEVICEID: `variable` "epoch file
%   format" (EMPTY:0000548), `term` FORMATS{k} (a {node, name} struct, or a
%   name), and one condition, variable "Regular expression" (EDAM:data_1352),
%   holding PATTERNS{k}, the kind's file pattern (an I-Regexp matched against
%   a file's path relative to the session folder). SESSIONID is used only
%   where the schema still stores a session (did2.build's 'SessionId').
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11: [rig output file format assertions], [epoch file format
%   variable], [terms owed by today's decisions] (1), [file patterns are
%   I-Regexp]. It is the shape DID-matlab's migration writes
%   (+migrators_j/daqsystem.m), and ndi.daq.rigFileFormats reads it back.
%   A pattern that is not a valid rig file pattern is an error
%   (did2.convert.rigfiles.isPattern, when DID-matlab is on the path).
%
%   ndi.setup.V2.rigFileFormatAssertions(..., 'Roles', ROLES) also writes
%   each kind's "epoch file role": ROLES is a cell array of the same size as
%   FORMATS, each a {node, name} term of ndi.daq.rigFileRoles, or [] for a
%   kind that states none. A kind with a role gets a second condition beside
%   its pattern condition, variable "epoch file role" (EMPTY:0000600)
%   holding the role term (Decided by Jess Haley, 2026-12-27 [rig file kinds
%   state their role]: "each epoch file format assertion of a rig gets a
%   second condition, an 'epoch file role' variable ... with one term from
%   a closed list"). It is the shape DID-matlab's migration writes
%   (VH-Lab/DID-matlab PR #757, +migrators_j/private/jRigFormatAssertion.m)
%   and ndi.daq.rigFileFormats reads back. A role that is not one of the
%   six (matched by node) is an error, never written.
%
%   See also ndi.daq.rigFileFormats, ndi.daq.rigFromFormats.

arguments
    deviceId {mustBeTextScalar, mustBeNonzeroLengthText}
    formats cell
    patterns cell
    sessionId {mustBeTextScalar} = ''
    % the id each assertion takes ('' or absent: a new one): the ids of the
    % rig's navigator, reader and metadata readers ([rig v1 ids go to their
    % assertions], Jess Haley, 2026-12-11; ndi.daq.system/statedDocuments)
    options.Ids cell = {}
    % each kind's epoch file role ({} or []: none), [rig file kinds state
    % their role]; ndi.daq.system/statedDocuments passes the roles the rig
    % holds, or ndi.daq.rigDerivedRoles for a rig whose roles are not known
    options.Roles cell = {}
end

if numel(formats) ~= numel(patterns)
    error('ndi:setup:V2:rigFileFormatAssertions:sizes', ...
        '%d formats but %d patterns.', numel(formats), numel(patterns));
end
if ~isempty(options.Roles) && numel(options.Roles) ~= numel(formats)
    error('ndi:setup:V2:rigFileFormatAssertions:sizes', ...
        '%d formats but %d roles.', numel(formats), numel(options.Roles));
end
variable = ndi.setup.V2.registeredTerm('EMPTY:0000548', 'epoch file format');
regex = ndi.setup.V2.registeredTerm('EDAM:data_1352', 'Regular expression');
roleVariable = ndi.setup.V2.registeredTerm('EMPTY:0000600', 'epoch file role');
R = ndi.daq.rigFileRoles();
docs = cell(1, numel(formats));
for k = 1:numel(formats)
    p = char(patterns{k});
    if ~isempty(which('did2.convert.rigfiles.isPattern'))
        [ok, why] = did2.convert.rigfiles.isPattern(p);
        if ~ok
            error('ndi:setup:V2:rigFileFormatAssertions:badPattern', ...
                'The file pattern %s is not a rig file pattern: %s', p, why);
        end
    end
    f = formats{k};
    if isstruct(f)
        term = ndi.setup.V2.registeredTerm(char(f.node), char(f.name));
    else
        term = ndi.setup.V2.registeredTerm('', char(f));
    end
    idOpt = {};
    if numel(options.Ids) >= k && ~isempty(options.Ids{k})
        idOpt = {'Id', char(options.Ids{k})};
    end
    conds = did2.build.condition(regex, 'Text', p);
    if ~isempty(options.Roles) && ~isempty(options.Roles{k})
        role = options.Roles{k};
        node = '';
        if isstruct(role) && isscalar(role) && isfield(role, 'node')
            node = char(role.node);
        end
        r = find(strcmp({R.node}, node), 1);
        if isempty(node) || isempty(r)
            error('ndi:setup:V2:rigFileFormatAssertions:badRole', ...
                ['The role of file kind %d (%s) is not an epoch file role ' ...
                '(ndi.daq.rigFileRoles; matched by node).'], k, p);
        end
        conds = did2.build.list(conds, did2.build.condition(roleVariable, 'Term', ...
            ndi.setup.V2.registeredTerm(R(r).node, R(r).name)));
    end
    docs{k} = did2.build.statement('assertion', char(deviceId), variable, term, ...
        'ValueKind', 'term', 'Conditions', conds, ...
        'SessionId', char(sessionId), idOpt{:});
end
end
