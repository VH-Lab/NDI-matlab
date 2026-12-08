function [G,nodes,mdigraph] = docs2graph(ndi_document_obj)
    % DOCS2GRAPH - create a directed graph from a cell array of NDI_DOCUMENT objects
    %
    % [G,NODES,MDIGRAPH] = ndi.database.fun.docs2graph(NDI_DOCUMENT_OBJ)
    %
    % Given a cell array of ndi.document objects, this function creates a directed graph with the
    % 'depends_on' relationships. If an object A 'depends on' another object B, there will be an edge from B to A.
    % The adjacency matrix G, the node names (document ids) NODES, and the Matlab directed graph object MDIGRAPH are
    % all returned.
    %
    % See also: DIGRAPH
    %
    %

    nodes = {};

    for i=1:numel(ndi_document_obj)
        nodes{i} = ndi.document.idOf(ndi_document_obj{i}.document_properties);
    end

    % now we have all the nodes, build adjacency matrix

    G = sparse(numel(nodes),numel(nodes));

    for i=1:numel(ndi_document_obj)
        here = i;
        if isfield(ndi_document_obj{i}.document_properties,'depends_on')
            for j=1:numel(ndi_document_obj{i}.document_properties.depends_on)
                depTarget = ndi.document.i_readDependencyTarget(ndi_document_obj{i}.document_properties.depends_on(j));
                there = find(strcmp(depTarget, nodes));
                G(here,there) = 1;
            end
        end
    end

    mdigraph = digraph(G, nodes);
