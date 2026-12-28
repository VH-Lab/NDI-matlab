classdef relation
    % ndi.relation - write v2 relations with the v2 batch writer
    %
    % A relation is a document (T4): child + relation + parent, with an
    % optional order, time, roles, conditions and notes. ndi.relation holds
    % the relation calls of the one hidden batch writer ([v2 writer design],
    % Jess Haley, 2026-12-18, did-schema
    % docs/plans/did_v2_go_forward_class_audit.md: "create, retract, template
    % and preview on ndi.entity, ndi.statement and a new ndi.relation
    % class"); reading relations is ndi.entity's relations, parents and
    % children.
    %
    % ndi.relation Methods (static):
    %   template - an empty table of relation rows (of one relation, or with
    %              relation columns)
    %   create   - write relation rows: create, or a new version where
    %              content changed
    %   preview  - what create would do, with nothing written
    %   retract  - withdraw relations, with a reason
    %   time     - when a stored relation holds: its shared or inline time
    %
    % THE KEY (spec section 4): child + relation + parent, + the time: its
    % shared time_reference_id, or its own inline time (the time_reference.*
    % columns with frame / frame_id, origin_id, clock_owner_id, as a
    % statement's inline time; [a relation carries its own time], Jess
    % Haley, 2026-12-27), so the same child, relation and parent at two
    % times (neuron 7 in ensemble E in epochs 1 and 3, each a time framed
    % by its epoch) are two relations. `order` is never part of the key: no relation
    % lets the same child appear twice under one parent, so changing the
    % order (a position in `member of`, a rank in "alternative for") writes
    % a new version of the same relation ([order is never part of a
    % relation key], Jess Haley, 2026-12-21).
    %
    % A child or parent is given by id (child_id, parent_id) or by
    % local_identifier (child, parent), with child_session / parent_session
    % for one keyed by its owning session; never by name.
    %
    % See also ndi.entity.relate, ndi.v2.batch, ndi.v2.writer.run.

    methods (Static)
        function [T, info] = template(relation, varargin)
            % TEMPLATE - an empty table of relation rows
            %
            % [T, INFO] = ndi.relation.template(RELATION): RELATION is a
            % relation term or the exact name of a bound relation ('member
            % of', 'participates in', 'alternative for', ...), then fixed by
            % the template; omitted or '' for a table with relation columns.
            if nargin < 1
                relation = '';
            end
            [T, info] = ndi.v2.writer.template(ndi.v2.writer.kindSpec('relation', relation, varargin{:}));
        end

        function report = create(where, rows, varargin)
            % CREATE - write relation rows (see ndi.entity.create for the options;
            % 'Relation' for rows not made by a template)
            report = ndi.v2.writer.call('relation', 'create', where, rows, varargin{:});
        end

        function report = preview(where, rows, varargin)
            % PREVIEW - what CREATE would do, with nothing written (a dry run)
            report = ndi.v2.writer.call('relation', 'preview', where, rows, varargin{:});
        end

        function report = retract(where, rows, varargin)
            % RETRACT - withdraw relations, with a reason; they are not deleted
            report = ndi.v2.writer.call('relation', 'retract', where, rows, varargin{:});
        end

        function t = time(container, doc)
            % TIME - when a relation holds, as ndi.interaction/time reads a statement's
            %
            % T = ndi.relation.time(CONTAINER, DOC): DOC is a directed
            % relation (ndi.document, did2 document or properties). T is the
            % struct ndi.v2.timeOf gives for its shared time
            % (time_reference_id, read from CONTAINER), or for its own
            % inline time, read as a time_reference document would be
            % (ndi.v2.inlineTime; [a relation carries its own time], Jess
            % Haley, 2026-12-27). Empty when the relation has no time.
            t = [];
            p = ndi.v2.props(doc);
            ids = ndi.v2.edgeIds(p, 'time_reference_id');
            for i = 1:numel(ids)
                d = ndi.v2.getDocument(container, ids{i});
                if isempty(d), continue; end
                r = ndi.v2.timeOf(container, d);
                if isempty(t), t = r; else, t(end+1) = r; end %#ok<AGROW>
            end
            d = ndi.v2.inlineTime(p);
            if isempty(ids) && ~isempty(d)
                t = ndi.v2.timeOf(container, d);
            end
        end
    end

    methods (Static, Hidden)
        function [S, opts] = rowsFor(child, parent, varargin)
            % ROWSFOR - the relation rows ndi.entity.relate writes, in the
            % struct form: one per (child, parent) pair. CHILD and PARENT
            % are ndi.entity objects, ids or local_identifiers (a cell for
            % several). Name-value pairs naming a relation column
            % ('ChildSession', 'ParentSession', or a column such as 'order',
            % 'notes', 'time_reference_id') fill every row; the rest are
            % returned in OPTS, for the writer.
            children = asList(child);
            parents = asList(parent);
            cols = struct();
            opts = {};
            for k = 1:2:numel(varargin)
                n = char(varargin{k});
                switch lower(n)
                    case 'childsession'
                        cols.child_session = varargin{k+1};
                    case 'parentsession'
                        cols.parent_session = varargin{k+1};
                    case {'order', 'notes', 'time_reference_id', 'epoch_id', 'distributive', 'value_id'}
                        cols.(lower(n)) = varargin{k+1};
                    otherwise
                        opts = [opts, varargin(k:k+1)]; %#ok<AGROW>
                end
            end
            S = struct([]);
            for c = 1:numel(children)
                for p = 1:numel(parents)
                    r = cols;
                    r = endOf(r, 'child', children{c});
                    r = endOf(r, 'parent', parents{p});
                    if isempty(S)
                        S = r;
                    else
                        S(end+1) = orderfields(r, S(1)); %#ok<AGROW>
                    end
                end
            end
        end
    end
end

function L = asList(x)
if iscell(x)
    L = x;
elseif isa(x, 'ndi.entity')
    L = num2cell(x);
else
    L = {x};
end
end

function r = endOf(r, which, x)
% an end by id (an entity object's document id, or a text in id form) or
% by local_identifier
r.([which '_id']) = '';
r.(which) = '';
if isa(x, 'ndi.entity')
    r.([which '_id']) = x.document_id;
elseif ischar(x) || isstring(x)
    x = char(x);
    if ~isempty(regexp(x, '^[0-9a-f]{16}_[0-9a-f]{16}$', 'once'))
        r.([which '_id']) = x;
    else
        r.(which) = x;
    end
end
end
