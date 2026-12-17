% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Palettes < handle
%PALETTES Named group and label palettes, independent of label/group data.
% Events carry Domain, Name, OldValue, and NewValue like DesmoSTORM.

    properties (Access=private)
        Group_ (1,1) string = "Dark2"
        Label_ (1,1) string = "Dark2"
        GroupCategory_ (1,1) string = "ColorBrewer"
        LabelCategory_ (1,1) string = "ColorBrewer"
        GroupNext_ (1,1) double {mustBeInteger,mustBePositive} = 1
        LabelNext_ (1,1) double {mustBeInteger,mustBePositive} = 1
    end

    properties (Dependent)
        Group
        Label
        GroupCategory
        LabelCategory
        GroupNext
        LabelNext
    end

    events
        Changed
        PalettesChanged
    end

    methods

        function v = get.Group(obj)
        %GET.GROUP Return the stored Group setting.

            v = obj.Group_;
        end

        function set.Group(obj,v)
        %SET.GROUP Validate, store, and notify a Palettes setting change.

            obj.setValue("Group",v);
        end

        function v = get.Label(obj)
        %GET.LABEL Return the stored Label setting.

            v = obj.Label_;
        end

        function set.Label(obj,v)
        %SET.LABEL Validate, store, and notify a Palettes setting change.

            obj.setValue("Label",v);
        end

        function v = get.GroupCategory(obj)
            v = obj.GroupCategory_;
        end

        function set.GroupCategory(obj,v)
            obj.setValue("GroupCategory",v);
        end

        function v = get.LabelCategory(obj)
            v = obj.LabelCategory_;
        end

        function set.LabelCategory(obj,v)
            obj.setValue("LabelCategory",v);
        end

        function v = get.GroupNext(obj)
            v = obj.GroupNext_;
        end

        function set.GroupNext(obj,v)
            obj.setValue("GroupNext",v);
        end

        function v = get.LabelNext(obj)
            v = obj.LabelNext_;
        end

        function set.LabelNext(obj,v)
            obj.setValue("LabelNext",v);
        end

        function colors = colorsFor(obj,kind)
        %COLORSFOR Resolve the project palette for the requested collection.
            colors = matlabx.colors.palettes.Registry.colors(obj.(kind),obj.(kind+"Category"));
        end

        function color = nextColor(obj,kind,offset)
        %NEXTCOLOR Preview an automatic swatch without consuming it.
            if nargin < 3, offset = 0; end
            colors = obj.colorsFor(kind);
            index = mod(obj.(kind+"Next")-1+offset,size(colors,1))+1;
            color = colors(index,:);
        end

        function advance(obj,kind)
        %ADVANCE Consume one swatch after an automatic color is assigned.
            name = kind+"Next";
            obj.(name) = obj.(name)+1;
        end

        function S = toStruct(obj)
        %TOSTRUCT Serialize values without listeners or graphics objects.

            % Plain settings snapshot containing values only, without listeners.
            S = struct('Group',obj.Group, ...
                'Label',obj.Label, ...
                'GroupCategory',obj.GroupCategory,'LabelCategory',obj.LabelCategory, ...
                'GroupNext',obj.GroupNext,'LabelNext',obj.LabelNext);
        end

        function fromStruct(obj,S)
        %FROMSTRUCT Restore recognized settings through their validated setters.

            validateattributes(S,{'struct'},{'scalar'});

            % Names of the serialized fields to apply through the public setters.
            names = fieldnames(obj.toStruct());

            % Apply serialized fields through their validated public setting setters.
            for k = 1:numel(names)

                if isfield(S,names{k})
                    obj.(names{k}) = S.(names{k});
                end

            end

        end

    end

    methods (Access=private)

        function setValue(obj,name,value)
        %SETVALUE Validate the backing property before emitting change events.

            try

                % Private storage property corresponding to the public setting name.
                property = char(name + "_");

                % Stored setting value before validation and assignment.
                old = obj.(property);
                obj.(property) = value;

                % Stored/coerced setting value used in the change-event payload.
                value = obj.(property);

                if isequaln(old,value)
                    return;
                end

                % Change event carrying the domain, setting name, and old/new values.
                ev = oops.config.ChangeEvent("Palettes",name,old,value);
                notify(obj,'PalettesChanged',ev);
                notify(obj,'Changed',ev);
            catch ME
                oops.Log.EXCEPTION(ME);
                rethrow(ME);
            end
        end

    end
end
