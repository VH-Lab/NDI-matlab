function v = dependencyValue(doc, name)
% DEPENDENCYVALUE - The value of a named dependency of an ndi.document, or '' if it has none
%
% V = ndi.fun.doc.dependencyValue(DOC, NAME)
%
% Returns the id that the ndi.document DOC lists for its dependency NAME (for
% example 'element_id'). Unlike the method of the document, this does not
% give an error if DOC has no dependency with that name; V is then ''.

    arguments
        doc (1,1)
        name (1,:) char
    end

    v = '';
    if ~isfield(doc.document_properties, 'depends_on')
        return;
    end
    d = doc.document_properties.depends_on;
    k = find(strcmp(name, {d.name}), 1);
    if ~isempty(k)
        v = d(k).value;
    end
end
