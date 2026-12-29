function d = derivedFolder(folder, varargin)
%DERIVEDFOLDER The folder converted files go to: derived/, beside a template folder.
%
%   D = ndi.v2.writer.derivedFolder(FOLDER, 'Name', value, ...) returns the
%   derived folder of the template folder FOLDER: `derived`, in the folder
%   that holds FOLDER ([the template folder on disk], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-27:
%   "converted files in a separate `derived/` folder beside it, never
%   inside the lab's files"; VH-Lab/NDI-matlab#1509). A converter (an AVI
%   made an MP4, a Prism file made a CSV) writes there, never into the lab's
%   folder, and its provenance names the original and the converted file.
%
%   Options:
%     'LabFolder'  the lab's own files: FOLDER, and D, must not be inside
%                  it, or it inside them (ndi:v2:writer:insideLabFiles)
%     'Create'     true (default): make D when it is not there
%
%   See also ndi.v2.writer.writeFolder, ndi.v2.writer.readFolder.

p = inputParser;
p.addParameter('LabFolder', '');
p.addParameter('Create', true);
p.parse(varargin{:});
o = p.Results;
folder = fullPath(char(folder));
parent = fileparts(folder);
if isempty(parent)
    parent = pwd;
end
d = fullfile(parent, 'derived');
if strcmp(folder, d)
    error('ndi:v2:writer:badFolder', 'A template folder cannot be named derived: its derived/ folder is beside it.');
end
lab = char(o.LabFolder);
if ~isempty(lab)
    lab = fullPath(lab);
    if within(folder, lab) || within(d, lab) || within(lab, folder)
        error('ndi:v2:writer:insideLabFiles', ['The template folder "%s" and its derived folder "%s" ' ...
            'are kept apart from the lab''s files "%s": the pipeline never writes into them.'], ...
            folder, d, lab);
    end
end
if logical(o.Create) && ~isfolder(d)
    mkdir(d);
end
end

function tf = within(a, b)
% A is B or inside it
a = [regexprep(strrep(a, '\', '/'), '/+$', '') '/'];
b = [regexprep(strrep(b, '\', '/'), '/+$', '') '/'];
tf = startsWith(a, b);
end

function p = fullPath(p)
p = strtrim(p);
if ~(startsWith(p, '/') || startsWith(p, '\') || ~isempty(regexp(p, '^[A-Za-z]:[\\/]', 'once')))
    p = fullfile(pwd, p);
end
p = regexprep(p, '[\\/]+$', '');
end
