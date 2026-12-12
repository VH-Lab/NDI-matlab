function T = readerFormats()
%READERFORMATS The file-format terms of the NDR reader strings, one row per term.
%
%   T = readerFormats() is a struct array with fields
%     readers   cellstr: the NDR reader strings (ndr.known_readers, compared
%               ignoring case) whose files are in this format
%     node      the format term's node (EDAM)
%     name      the format term's name, as the term registry spells it
%     reader    the NDR reader string a reader built from the term uses
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-01 [field renames for consistency]:
%   "acquisition_reader.reader_string -> format, a file-format term (EDAM
%   where it exists, else a new EMPTY term; code maps the term to NDR's
%   reader string, siblings first)". The flat layout makes the rename
%   (Waltham-Data-Science/did-schema#414).
%
%   Only formats EDAM has a term for are rows. Checked on OLS4 (EDAM),
%   2026-12-10: TIFF (format_3591), MPEG-4 (format_3997) and AVI
%   (format_3990) exist; EDAM has no term for the other NDR readers' files
%   (Intan RHD, CED SMR/SON, SpikeGadgets REC, TDT SEV, Axon ABF, White
%   Matter, BJG, Neuropixels/SpikeGLX, PrairieView, VH-Lab LabVIEW VLD,
%   NANSEN image stacks, Neo), and the EMPTY terms the decision calls for are
%   not minted yet: a reader of one of those has no format term, and
%   ndi.daq.readerFormatTerm says so. The `dabrowska` reader reads MATLAB
%   .mat files (EDAM MAT, format_3626) of one lab's layout; MAT is not mapped
%   back to that reader here, as it would name every .mat reader.
%
%   The `video` reader reads .mp4, .avi and .mov files, so `video` alone
%   names no one format: its format is the files' (ndi.daq.readerFormatTerm
%   'FileExtension'), and a reader built from MPEG-4 or AVI is the `video`
%   reader. Its .mov files have no EDAM term.
%
%   See also ndi.daq.readerFormatTerm, ndi.daq.readerStringOf.

T = struct( ...
    'readers', {{'tiffstack', 'tiff', 'tif', 'multipagetiff'}, {'mp4'}, {'avi'}}, ...
    'node',    {'EDAM:format_3591', 'EDAM:format_3997', 'EDAM:format_3990'}, ...
    'name',    {'TIFF', 'MPEG-4', 'AVI'}, ...
    'reader',  {'tiffstack', 'video', 'video'});
end
