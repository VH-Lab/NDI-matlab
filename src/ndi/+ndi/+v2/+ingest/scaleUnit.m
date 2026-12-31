function [perVolt, sourceUnit, why] = scaleUnit(readerClass, ndrReaderString, type)
%SCALEUNIT What one unit of a reader's output for channel type TYPE is in volts.
%
%   [PERVOLT, SOURCEUNIT, WHY] = ndi.v2.ingest.scaleUnit(READERCLASS, NDRREADERSTRING, TYPE)
%   is what one unit of the output of the NDI reader READERCLASS (for
%   ndi.daq.reader.mfdaq.ndr, with NDR reader string NDRREADERSTRING; '' for
%   any other) for channel type TYPE ('analog_in', 'auxiliary_in', ...)
%   is in volts (PERVOLT), and that output unit as a term (SOURCEUNIT), where
%   NDI's reader for the system defines it; otherwise WHY says why not
%   (PERVOLT NaN, SOURCEUNIT empty). Decided by Jess Haley, 2026-11-17
%   [scale carries the reader's unit] (did-schema
%   did_v2_go_forward_class_audit.md). Both NDI's second pass
%   (ndi.migrate.internal.ingestedArchiveBodies) and the native v2 ingest
%   (ndi.v2.ingest.epochData) read it here, so the two write one scale.
%   Only a unit with positive evidence in the reader's code is listed:
%
%   Intan RHD (ndi.daq.reader.mfdaq.intan; ndi.daq.reader.mfdaq.ndr with an
%   NDR reader string of ndr.reader.intan_rhd: intan, RHD, intanRHD)
%     analog_in     microvolt. Both readers' underlying_datatype give
%                   [32768 0.195] (NDI +daq/+reader/+mfdaq/intan.m; NDR
%                   +ndr/+reader/intan_rhd.m), the Intan amplifier's
%                   resolution, and NDR's Intan file reader scales the
%                   amplifier block by 0.195 with shift 32768
%                   (+ndr/+format/+intan/Intan_RHD2000_blockinfo.m); Intan's
%                   own reader says "amplifier_data = 0.195 *
%                   (amplifier_data - 32768); % units = microvolts"
%                   (+ndr/+format/+intan/+manufacturer/read_Intan_RHD2000_file.m).
%     auxiliary_in  volt. underlying_datatype [0 3.74e-05]; "aux_input_data =
%                   37.4e-6 * aux_input_data; % units = volts" (the same
%                   file); blockinfo 'aux' scale 37.4e-6.
%   Blackrock (ndi.daq.reader.mfdaq.blackrock)
%     analog_in     microvolt. Its readchannels_epochsamples reads with
%                   openNSx(..., 'uV', ...) and it keeps the base class's
%                   [0 1] polynomial, so one count is one microvolt.
%
%   Every other reader and channel type (CED Spike2 whose unit is per
%   channel in the file, the other NDR readers, NDI's base reader) has no
%   unit defined by the reader: a gap. Digital channels (`di`, `do`) record a
%   logic level: the caller writes their scale with no unit and lists no gap
%   ([digital scale is unitless], Jess Haley, 2026-11-17).

perVolt = NaN;
sourceUnit = struct('node', '', 'name', '');
why = '';
cls = char(readerClass);
ndrString = char(ndrReaderString);
family = '';
if any(strcmp(cls, {'ndi.daq.reader.mfdaq.intan', 'ndi_daqreader_mfdaq_intan'}))
    family = 'intan';
elseif any(strcmp(cls, {'ndi.daq.reader.mfdaq.blackrock', 'ndi_daqreader_mfdaq_blackrock'}))
    family = 'blackrock';
elseif strcmp(cls, 'ndi.daq.reader.mfdaq.ndr') ...
        && any(strcmpi(ndrString, {'intan', 'RHD', 'intanRHD'}))
    family = 'intan';
end
microvolt = struct('node', 'om:microvolt', 'name', 'microvolt');
volt = struct('node', 'om:volt', 'name', 'volt');
switch [family '|' type]
    case 'intan|analog_in'
        perVolt = 1e-6; sourceUnit = microvolt;
    case 'intan|auxiliary_in'
        perVolt = 1; sourceUnit = volt;
    case 'blackrock|analog_in'
        perVolt = 1e-6; sourceUnit = microvolt;
    otherwise
        name = cls;
        if strcmp(cls, 'ndi.daq.reader.mfdaq.ndr')
            name = sprintf('%s (NDR reader "%s")', cls, ndrString);
        end
        if isempty(name); name = '(no class named)'; end
        why = sprintf(['NDI''s reader %s does not define the unit of its %s output, so ' ...
            'the per-channel scale (v1 channel_list.bin `scale`) is written with no ' ...
            'unit ([scale carries the reader''s unit])'], name, type);
end
end
