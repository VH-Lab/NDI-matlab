classdef RigStatementFixture
%RIGSTATEMENTFIXTURE A small rig stated by assertions, and a fake session that answers searches.
%
%   Built here, not migrated: a rig `device` entity, its assertions (recording
%   file pattern, epoch file grouping, probe map file pattern and format,
%   recording file format, stimulus parameter file format with its `file
%   name pattern` condition), a `read by` directed relation and the software
%   entity it names. The shape is the mapping spec's section 2 (scratchpad
%   daq_B_spec.md, Proposed, 2026-12-10) for the decision [DAQ setup is
%   statements about the rig] (Jess Haley, 2026-12-10; did-schema #414).
%   Every term comes from ndi.daq.rigTerm, so the fixture follows the term
%   table when its placeholders are swapped.
%
%   The values are corpus B's VH-Lab Intan rig (spec section 0.1):
%   fileparameters {'reference.txt', '.*\.rhd\>',
%   'vhintan_channelgrouping.txt', 'vhintan_intan2spike2time.txt'},
%   navigator epochdir, probe map class epochprobemap_daqsystem_vhlab,
%   metadata reader NewStimStims with 'stims.mat'.
%
%   See also ndi.unittest.daq.TestRigStatements, ndi.unittest.vintage.FakeSearchSession.

    properties (Constant)
        DeviceId = 'v1_daqsystem_vhintan'
        NavigatorId = 'v1_filenavigator_vhintan'
        ReaderId = 'v1_daqreader_vhintan'
        MetadataReaderId = 'v1_daqmetadatareader_vhintan'
        Patterns = {'reference.txt', '.*\.rhd\>', 'vhintan_channelgrouping.txt', 'vhintan_intan2spike2time.txt'}
    end

    methods (Static)

        function docs = intanRig(options)
            % the documents of one rig; options.Software 'NDI', 'NDR' or '' (no relation)
            arguments
                options.Software = 'NDI'
                options.Name = 'vhintan'
                options.DeviceId = ndi.unittest.daq.RigStatementFixture.DeviceId
                options.StimulusAsCondition = true
            end
            F = ndi.unittest.daq.RigStatementFixture;
            dev = options.DeviceId;
            suffix = '';
            if ~strcmp(dev, F.DeviceId), suffix = ['_' dev]; end
            docs = { ...
                F.device(dev, options.Name), ...
                F.textAssertion([F.NavigatorId suffix], dev, 'recordingFilePattern', F.Patterns), ...
                F.termAssertion(['a_grouping' suffix], dev, 'epochFileGrouping', ndi.daq.rigTerm('grouping:epochPerSubfolder')), ...
                F.textAssertion(['a_probemap_pattern' suffix], dev, 'probeMapFilePattern', {'vhintan_channelgrouping.txt'}), ...
                F.termAssertion(['a_probemap_format' suffix], dev, 'probeMapFileFormat', ndi.daq.rigTerm('format:vhlabProbeMap')), ...
                F.termAssertion([F.ReaderId suffix], dev, 'recordingFileFormat', ndi.daq.rigTerm('format:intanRHD'))};
            if options.StimulusAsCondition
                docs{end+1} = F.termAssertion([F.MetadataReaderId suffix], dev, 'stimulusFileFormat', ...
                    ndi.daq.rigTerm('format:newStimStims'), {F.textEntry('fileNamePattern', {'stims.mat'})});
            else
                docs{end+1} = F.termAssertion([F.MetadataReaderId suffix], dev, 'stimulusFileFormat', ...
                    ndi.daq.rigTerm('format:newStimStims'));
                docs{end+1} = F.textAssertion(['a_stim_pattern' suffix], dev, 'stimulusFilePattern', {'stims.mat'});
            end
            if ~isempty(options.Software)
                names = struct('NDI', 'NDI-matlab', 'NDR', 'NDR-matlab');
                sw = ['sw_' lower(options.Software)];
                docs{end+1} = F.software(sw, names.(options.Software));
                docs{end+1} = F.readBy(['r_readby' suffix], dev, sw);
            end
        end

        function S = session(docs)
            % a fake session whose database_search answers from DOCS (property structs)
            held = cellfun(@(p) ndi.document(p), docs, 'UniformOutput', false);
            S = ndi.unittest.vintage.FakeSearchSession(@(q) ndi.unittest.daq.RigStatementFixture.answer(q, held));
        end

        % ---- documents ------------------------------------------------------

        function p = base(id, className, superNames, deps)
            p = struct();
            sup = struct('class_name', [{'base'}, superNames], 'class_version', '1.0.0');
            p.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
                'superclasses', sup, 'schema_version', 'did_v2');
            p.depends_on = [struct('name', 'session_id', 'value', 'sess_1'), deps];
            p.base = struct('id', id, 'creation_timestamp', '2026-01-01T00:00:00.000Z');
        end

        function p = device(id, name)
            p = ndi.unittest.daq.RigStatementFixture.base(id, 'entity', {}, struct('name', {}, 'value', {}));
            p.entity = struct('type', ndi.daq.rigTerm('device'), 'local_identifier', '', 'name', name);
            p = ndi.v2.layoutBody(p);
        end

        function p = software(id, name)
            p = ndi.unittest.daq.RigStatementFixture.base(id, 'entity', {}, struct('name', {}, 'value', {}));
            p.entity = struct('type', ndi.daq.rigTerm('software'), 'local_identifier', '', 'name', name, ...
                'version', '');
            p = ndi.v2.layoutBody(p);
        end

        function p = textAssertion(id, deviceId, variableKey, texts)
            p = ndi.unittest.daq.RigStatementFixture.base(id, 'assertion', {'statement', 'text'}, ...
                struct('name', 'entity_id', 'value', deviceId));
            p.statement = struct('variable', ndi.daq.rigTerm(variableKey), 'conditions', {{}});
            p.text = struct('value', struct('text', texts, 'language', ''));
            p = ndi.v2.layoutBody(p);
        end

        function p = termAssertion(id, deviceId, variableKey, value, conditions)
            if nargin < 5, conditions = {}; end
            p = ndi.unittest.daq.RigStatementFixture.base(id, 'assertion', {'statement', 'term'}, ...
                struct('name', 'entity_id', 'value', deviceId));
            p.statement = struct('variable', ndi.daq.rigTerm(variableKey), 'conditions', {conditions});
            p.term = struct('value', value);
            p = ndi.v2.layoutBody(p);
        end

        function e = textEntry(variableKey, texts)
            % one `conditions` entry holding text
            e = struct('variable', ndi.daq.rigTerm(variableKey), 'text', {texts});
        end

        function p = readBy(id, childId, parentId)
            p = ndi.unittest.daq.RigStatementFixture.base(id, 'directed_relation', {'relation'}, ...
                [struct('name', 'child_id', 'value', childId), struct('name', 'parent_id', 'value', parentId)]);
            p.directed_relation = struct('relation', ndi.daq.rigTerm('readBy'));
            p = ndi.v2.layoutBody(p);
        end

        function p = acquisitionConfiguration(id, deviceId, name)
            % an old-shape configuration naming the device by `device_id`
            p = ndi.unittest.daq.RigStatementFixture.base(id, 'acquisition_configuration', {}, ...
                struct('name', 'device_id', 'value', deviceId));
            p.acquisition_configuration = struct('name', name);
            p = ndi.v2.layoutBody(p);
        end

        % ---- the fake search (as ndi.unittest.v2.TestMethodPipeline) ---------

        function d = answer(q, held)
            ss = q.searchstructure;
            pick = cellfun(@(x) ndi.unittest.daq.RigStatementFixture.matches(x.document_properties, ss), held);
            d = held(pick);
        end

        function tf = matches(p, ss)
            % ss is a search-structure array (ANDed); isa, depends_on and or
            % here, every other operation by did.datastructures.fieldsearch
            F = ndi.unittest.daq.RigStatementFixture;
            tf = true;
            for k = 1:numel(ss)
                e = ss(k);
                op = char(e.operation);
                neg = startsWith(op, '~');
                b = op(1 + neg:end);
                switch b
                    case 'or'
                        r = F.matches(p, e.param1) || F.matches(p, e.param2);
                    case 'isa'
                        r = F.isaDoc(p, char(e.param1));
                    case 'depends_on'
                        r = F.dependsOn(p, char(e.param1), e.param2);
                    otherwise
                        if strcmp(char(e.field), 'base.id') && ~isfield(p, 'base') && isfield(p, 'id')
                            e.field = 'id';
                        end
                        r = logical(did.datastructures.fieldsearch(p, e));
                        neg = false;
                end
                if neg, r = ~r; end
                if ~r
                    tf = false;
                    return;
                end
            end
        end

        function tf = isaDoc(p, cls)
            tf = false;
            if ~isfield(p, 'document_class'); return; end
            dc = p.document_class;
            if strcmp(char(dc.class_name), cls)
                tf = true;
                return;
            end
            if isfield(dc, 'superclasses')
                for k = 1:numel(dc.superclasses)
                    if strcmp(char(dc.superclasses(k).class_name), cls)
                        tf = true;
                        return;
                    end
                end
            end
        end

        function tf = dependsOn(p, name, value)
            tf = false;
            if ~isfield(p, 'depends_on'); return; end
            want = cellstr(value);
            for k = 1:numel(p.depends_on)
                dep = p.depends_on(k);
                if ~isempty(name) && ~strcmp(name, '*') && ~strcmp(char(dep.name), name)
                    continue;
                end
                v = '';
                if isfield(dep, 'value'); v = char(dep.value); end
                if isfield(dep, 'document_id'); v = char(dep.document_id); end
                if any(strcmp(v, want))
                    tf = true;
                    return;
                end
            end
        end
    end
end
