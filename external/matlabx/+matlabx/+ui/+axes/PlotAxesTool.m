classdef PlotAxesTool < handle
%PLOTAXESTOOL Base class for tools hosted by matlabx.ui.axes.PlotAxes.
%
%   PlotAxesTool subclasses can add toolbar actions, interactive modes,
%   overlays, and host-event listeners to a PlotAxes instance.
%
%   Tool styles
%   -----------
%   push
%       Toolbar clicks call onPush().
%
%   state
%       Toolbar clicks toggle Enabled and call onEnabled()/onDisabled().
%
%   Figure-event routing
%   --------------------
%   PlotAxes receives normalized figure-level HubEvent objects from
%   matlabx.ui.interaction.FigureEventHub. Installed tools can participate in
%   routing in two ways:
%
%   Interceptor
%       An Enabled tool with InterceptsDown/Move/Up/Scroll/KeyPress/KeyRelease=true for an
%       event kind. The Host routes the event to the highest-priority
%       matching interceptor by calling onDown(), onMove(), etc.
%
%   PassiveInterceptor
%       An Installed tool with PassivelyInterceptsDown/Move/Up/Scroll/KeyPress/KeyRelease=true
%       for an event kind. The Host routes the event to every matching passive
%       interceptor, in priority order, before the active interceptor by calling
%       onPassiveDown(), onPassiveMove(), etc. Passive interceptors are useful
%       for persistent overlays or event observation that must continue even
%       while the tool is disabled. Simple tool toggle shortcuts should use
%       ToggleHotkey, which the Host registers when the tool is installed.
%
%   A tool can call E.stop() to prevent the active interceptor and downstream
%   Host behavior from receiving the event.
%
%   Tool hotkeys
%   ------------
%   ToggleHotkey declares the keypress that toggles or runs a tool while it is
%   installed. Prefer matlabx.keyboard.hotkey(...) for declarations:
%
%       ToggleHotkey = matlabx.keyboard.hotkey("z", "Modifiers", ["shift","meta"])
%
%   Tool help
%   ---------
%   getHelpInfo() returns a small struct used by host UI such as context-menu
%   Help commands. Subclasses can override getHelpSummary(), getUsageHelp(),
%   getBindingHelp(), and getNotesHelp() to document their interactive behavior
%   without requiring a fully declarative binding system.
%
%   Tools may also override onHostEnter(E) and onHostLeave(E) to clean up
%   transient interaction state when the pointer crosses the host PlotAxes
%   boundary. These hooks are distinct from FigureEventHub onEnter/onLeave:
%   they mean "entered/left my host", not "this tool claimed hover."

% matlabx - MATLAB utilities for app building, image display, and analysis.
% Copyright (C) 2026 William Dean
%
% This program is free software; you can redistribute it and/or modify it
% under the terms of the GNU General Public License as published by the Free
% Software Foundation; either version 2 of the License, or (at your option)
% any later version.
%
% This program is distributed in the hope that it will be useful, but WITHOUT
% ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
% FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
% details.
%
% You should have received a copy of the GNU General Public License along
% with this program; if not, see <https://www.gnu.org/licenses/>.

    properties (SetAccess=protected)
        % PlotAxes host that owns this tool’s installation and event routing.
        Host
        % Name of the tool.
        Name (1,1) string = ""
        % Tooltip for toolbar buttons.
        Tooltip (1,:) = ''
        % Icon for toolbar buttons, question mark by default.
        Icon (1,:) char = matlabx.internal.Paths.icons('QuestionMark.png')
        % Optional icon paths for the figure theme. An empty path uses Icon.
        LightThemeIcon (1,:) char = ''
        DarkThemeIcon (1,:) char = ''
        % Hotkey that invokes or toggles the installed tool.
        ToggleHotkey (1,1) string = ""

        % Toolbar interaction style for this tool.
        Style (1,:) char {mustBeMember(Style,{'push','state'})} = 'state'

        % Priority for event routing to tools, highest priority claims event.
        Priority (1,1) double = 1
        % Enabling tool will disable tools with Enabled=true && IsExclusive=true.
        IsExclusive (1,1) logical = false

        % This tool actively receives 'Down' events when Enabled=true.
        InterceptsDown (1,1) logical = false
        % This tool actively receives 'Move' events when Enabled=true.
        InterceptsMove (1,1) logical = false
        % This tool actively receives 'Up' events when Enabled=true.
        InterceptsUp (1,1) logical = false
        % This tool actively receives 'Scroll' events when Enabled=true.
        InterceptsScroll (1,1) logical = false
        % This tool actively receives 'KeyPress' events when Enabled=true.
        InterceptsKeyPress (1,1) logical = false
        % This tool actively receives 'KeyRelease' events when Enabled=true.
        InterceptsKeyRelease (1,1) logical = false

        % This tool passively receives 'Down' events.
        PassivelyInterceptsDown (1,1) logical = false
        % This tool passively receives 'Move' events.
        PassivelyInterceptsMove (1,1) logical = false
        % This tool passively receives 'Up' events.
        PassivelyInterceptsUp (1,1) logical = false
        % This tool passively receives 'Scroll' events.
        PassivelyInterceptsScroll (1,1) logical = false
        % This tool passively receives 'KeyPress' events.
        PassivelyInterceptsKeyPress (1,1) logical = false
        % This tool passively receives 'KeyRelease' events.
        PassivelyInterceptsKeyRelease (1,1) logical = false

        % Listeners for host axes and interaction events.
        L event.listener
    end

    properties
        % These switches affect only UI contributed during installation. A
        % headless tool remains installed and keeps its hotkeys, lifecycle,
        % callbacks, and event-routing behavior.
        % Whether installation creates a toolbar button.
        ContributeToolbar (1,1) logical = true
        % Whether installation contributes context-menu commands.
        ContributeContextMenu (1,1) logical = true
    end

    properties (Dependent)
        % This tool actively receives at least one type of event when Enabled=true.
        IsInterceptor (1,1) logical
        % This tool passively receives at least one type of event.
        IsPassiveInterceptor (1,1) logical
    end

    properties (SetAccess=protected)
        % True/false (set by toggling toolbar buttons).
        Enabled (1,1) logical = false
        % True/false (whether the tool is installed in the Host).
        Installed (1,1) logical = false
        % Tool-owned logical states for subclasses.
        Mode struct = struct()
    end

    % special properties for development/debugging purposes
    properties (Access=protected)
        % Whether lifecycle transitions are logged for development.
        PrintStatusUpdates (1,1) logical = false
    end

    methods
        function icon = getToolbarIcon(obj, themeStyle)
        %GETTOOLBARICON Resolve the icon for the effective figure theme.
            icon = obj.Icon;
            if themeStyle == "light" && ~isempty(obj.LightThemeIcon)
                icon = obj.LightThemeIcon;
            elseif themeStyle == "dark" && ~isempty(obj.DarkThemeIcon)
                icon = obj.DarkThemeIcon;
            end
        end
    end

    methods
        function obj = PlotAxesTool(host, name, varargin)
        %PLOTAXESTOOL Configure the tool and register its host event listeners.
            obj.Host = host;
            obj.Name = string(name);

            % print status update
            obj.printStatus(sprintf('Loading "%s" tool...', obj.Name));

            % Parser for the tool’s appearance and event-routing options.
            p = inputParser;
            p.addParameter('Tooltip', '', @(x)ischar(x));
            p.addParameter('Icon', obj.Icon, @(x)ischar(x));
            p.addParameter('LightThemeIcon', obj.LightThemeIcon, @(x)ischar(x) || (isstring(x) && isscalar(x) && ~ismissing(x)));
            p.addParameter('DarkThemeIcon', obj.DarkThemeIcon, @(x)ischar(x) || (isstring(x) && isscalar(x) && ~ismissing(x)));
            p.addParameter('ToggleHotkey', "", @(x)isstring(x)&&isscalar(x));
            p.addParameter('Style', 'state', @(x)ischar(x));
            p.addParameter('Priority', 1, @(x)isnumeric(x)&&isscalar(x));
            p.addParameter('IsExclusive', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('InterceptsDown', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('InterceptsMove', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('InterceptsUp', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('InterceptsScroll', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('InterceptsKeyPress', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('InterceptsKeyRelease', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('PassivelyInterceptsDown', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('PassivelyInterceptsMove', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('PassivelyInterceptsUp', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('PassivelyInterceptsScroll', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('PassivelyInterceptsKeyPress', false, @(x)islogical(x)&&isscalar(x));
            p.addParameter('PassivelyInterceptsKeyRelease', false, @(x)islogical(x)&&isscalar(x));

            p.parse(varargin{:});

            obj.Tooltip = p.Results.Tooltip;
            obj.Icon = p.Results.Icon;
            obj.LightThemeIcon = char(p.Results.LightThemeIcon);
            obj.DarkThemeIcon = char(p.Results.DarkThemeIcon);
            obj.ToggleHotkey = p.Results.ToggleHotkey;
            obj.Style = p.Results.Style;
            obj.Priority = p.Results.Priority;
            obj.IsExclusive = p.Results.IsExclusive;
            obj.InterceptsDown = p.Results.InterceptsDown;
            obj.InterceptsMove = p.Results.InterceptsMove;
            obj.InterceptsUp = p.Results.InterceptsUp;
            obj.InterceptsScroll = p.Results.InterceptsScroll;
            obj.InterceptsKeyPress = p.Results.InterceptsKeyPress;
            obj.InterceptsKeyRelease = p.Results.InterceptsKeyRelease;
            obj.PassivelyInterceptsDown = p.Results.PassivelyInterceptsDown;
            obj.PassivelyInterceptsMove = p.Results.PassivelyInterceptsMove;
            obj.PassivelyInterceptsUp = p.Results.PassivelyInterceptsUp;
            obj.PassivelyInterceptsScroll = p.Results.PassivelyInterceptsScroll;
            obj.PassivelyInterceptsKeyPress = p.Results.PassivelyInterceptsKeyPress;
            obj.PassivelyInterceptsKeyRelease = p.Results.PassivelyInterceptsKeyRelease;
            obj.configureHostEventListeners();

            obj.printStatus(sprintf('"%s" tool loaded', obj.Name));
        end

        % Lifecycle toggles (host calls these)
        function push(obj) % "push" tools only
        %PUSH Dispatch a push-style toolbar action.
            % forward to subclass hook
            obj.onPush();
        end

        function enable(obj) % "state" tools only
        %ENABLE Activate the tool and synchronize the toolbar state.
            % if already enabled, exit
            if obj.Enabled, return; end
            % if tool is exclusive
            if obj.IsExclusive
                % disable active exclusive tool
                obj.Host.disableActiveExclusive;
                % set this tool as the active exclusive tool
                obj.Host.ActiveExclusiveTool = obj;
            end
            % set Enabled status
            obj.Enabled = true;
            % ensure that toolbar button (if valid) reflects Enabled status correctly
            if isfield(obj.Host.ToolbarButtons,obj.Name) && ...
                    isvalid(obj.Host.ToolbarButtons.(obj.Name))
                obj.Host.ToolbarButtons.(obj.Name).Value = obj.Enabled;
            end
            % forward to subclass hook
            obj.onEnabled();
        end

        function disable(obj) % "state" tools only
        %DISABLE Deactivate the tool and release exclusive routing.
            % if already disabled, exit
            if ~obj.Enabled, return; end
            % if tool is exclusive
            if obj.IsExclusive
                % set the active exclusive tool to empty
                obj.Host.ActiveExclusiveTool = [];
            end
            % set Enabled status
            obj.Enabled = false;
            % ensure that toolbar button (if valid) reflects Enabled status correctly
            if isfield(obj.Host.ToolbarButtons,obj.Name) && ...
                    isvalid(obj.Host.ToolbarButtons.(obj.Name))
                obj.Host.ToolbarButtons.(obj.Name).Value = obj.Enabled;
            end
            % forward to subclass hook
            obj.onDisabled();
        end

        function install(obj)
        %INSTALL Register the tool with its host and run the installation hook.
            if obj.Installed, return; end
            % indicate status in command window
            obj.printStatus(sprintf('Installing "%s" tool...', obj.Name));

            % register with the Host
            obj.Host.registerTool(obj);

            % set Installed status
            obj.Installed = true;
            % forward to subclass hook
            try
                obj.onInstall();
            catch exception
                try
                    obj.uninstall();
                catch
                    % Preserve the installation error after releasing UI.
                end
                rethrow(exception);
            end

            % indicate status in command window
            obj.printStatus(sprintf('"%s" tool installed', obj.Name));
        end


        function uninstall(obj)
        %UNINSTALL Release host registrations and run teardown hooks.
            if ~obj.Installed, return; end
            % indicate status in command window
            obj.printStatus(sprintf('Uninstalling "%s" tool...', obj.Name));

            % A failing application hook must not strand its UI/registry.
            disableError = [];
            try
                obj.disable();
            catch exception
                disableError = exception;
            end
            % remove self from Host registry
            obj.Host.unregisterTool(obj);

            % set Installed status
            obj.Installed = false;
            % forward to subclass hook
            obj.onUninstall();
            if ~isempty(disableError)
                rethrow(disableError);
            end

            % indicate status in command window
            obj.printStatus(sprintf('"%s" tool uninstalled', obj.Name));
        end

        % Hooks for subclasses (no-ops by default)
        function onPush(~)
        %ONPUSH Handle a toolbar push.
        end
        function onEnabled(~)
        %ONENABLED Handle tool activation.
        end
        function onDisabled(~)
        %ONDISABLED Handle tool deactivation.
        end
        function onInstall(~)
        %ONINSTALL Create resources needed while the tool is installed.
        end
        function onUninstall(~)
        %ONUNINSTALL Release resources associated with installation.
        end
        function onDelete(~)
        %ONDELETE Release subclass resources during deletion.
        end

        % Pointer routing (only active Interceptors get these)
        function onDown(~,~)
        %ONDOWN Handle a press event claimed by this tool.
        end
        function onMove(~,~)
        %ONMOVE Handle a movement event claimed by this tool.
        end
        function onUp(~,~)
        %ONUP Handle a release event claimed by this tool.
        end
        function onScroll(~,~)
        %ONSCROLL Handle a scroll event claimed by this tool.
        end
        function onKeyPress(~,~)
        %ONKEYPRESS Handle a key press event claimed by this tool.
        end
        function onKeyRelease(~,~)
        %ONKEYRELEASE Handle a key release event claimed by this tool.
        end

        % Pointer routing (only PassiveInterceptors get these)
        function onPassiveDown(~,~)
        %ONPASSIVEDOWN Observe a press event without claiming it.
        end
        function onPassiveMove(~,~)
        %ONPASSIVEMOVE Observe a movement event without claiming it.
        end
        function onPassiveUp(~,~)
        %ONPASSIVEUP Observe a release event without claiming it.
        end
        function onPassiveScroll(~,~)
        %ONPASSIVESCROLL Observe a scroll event without claiming it.
        end
        function onPassiveKeyPress(~,~)
        %ONPASSIVEKEYPRESS Observe a key press event without claiming it.
        end
        function onPassiveKeyRelease(~,~)
        %ONPASSIVEKEYRELEASE Observe a key release event without claiming it.
        end

        % Adjust pointer shape (override in subclass to set pointer - if empty, Host will set)
        function pointer = getPreferredPointer(~)
        %GETPREFERREDPOINTER Return an optional pointer shape while the tool is active.
            pointer = '';
        end

        % Optional host notification hooks
        function onHostAxesChanged(~,~)
        %ONHOSTAXESCHANGED Handle changes to host axes properties.
        end
        function onHostEnter(~,~)
        %ONHOSTENTER Handle pointer entry into the host.
        end
        function onHostLeave(~,~)
        %ONHOSTLEAVE Handle pointer exit from the host.
        end

        % Optional context-menu contribution hook
        function contributeContextMenu(~,~)
        %CONTRIBUTECONTEXTMENU Add owner-scoped commands to the host context menu.
        end

        function S = getHelpInfo(obj)
            %GETHELPINFO Return user-facing help information for this tool.
            S = struct( ...
                "Name", obj.Name, ...
                "Class", string(class(obj)), ...
                "Style", string(obj.Style), ...
                "Summary", obj.getHelpSummary(), ...
                "Usage", obj.getUsageHelp(), ...
                "Bindings", obj.getBindingHelp(), ...
                "Notes", obj.getNotesHelp());
        end

        function summary = getHelpSummary(obj)
            %GETHELPSUMMARY Return a one-line description for getHelpInfo.
            summary = string(obj.Tooltip);
        end

        function usage = getUsageHelp(~)
            %GETUSAGEHELP Return short usage notes for getHelpInfo.
            usage = strings(1,0);
        end

        function B = getBindingHelp(obj)
            %GETBINDINGHELP Return click/key binding descriptions for getHelpInfo.
            toggleHotkey = obj.ToggleHotkey;
            if strlength(toggleHotkey) == 0
                toggleHotkey = "none";
            end

            B = struct("ToggleTool", toggleHotkey);
        end

        function notes = getNotesHelp(~)
            %GETNOTESHELP Return optional additional notes for getHelpInfo.
            notes = strings(1,0);
        end

    end

    %% derived getters
    methods

        function value = get.IsInterceptor(obj)
        %GET.ISINTERCEPTOR Return whether the tool claims any active event kind.
            value = obj.InterceptsDown || obj.InterceptsMove || obj.InterceptsUp || ...
                obj.InterceptsScroll || obj.InterceptsKeyPress || obj.InterceptsKeyRelease;
        end

        function value = get.IsPassiveInterceptor(obj)
        %GET.ISPASSIVEINTERCEPTOR Return whether the tool observes any event kind.
            value = obj.PassivelyInterceptsDown || obj.PassivelyInterceptsMove || ...
                obj.PassivelyInterceptsUp || obj.PassivelyInterceptsScroll || ...
                obj.PassivelyInterceptsKeyPress || obj.PassivelyInterceptsKeyRelease;
        end

    end


    %% private helper methods

    methods(Access=protected)

        function addMode(obj, modeName)
        %ADDMODE Add a false-valued logical mode owned by this tool.
            modeName = char(modeName);

            if isfield(obj.Mode, modeName)
                warning('Could not add mode. "%s" mode already exists.', modeName)
                return
            end

            obj.Mode.(modeName) = false;
        end

        function setMode(obj, modeName, modeState)
        %SETMODE Set one tool-owned logical mode.
            modeName = char(modeName);

            if ~isfield(obj.Mode, modeName)
                warning('Could not set mode state. "%s" mode does not exist.', modeName)
                return
            end

            obj.Mode.(modeName) = logical(modeState);
        end

        function removeMode(obj, modeName)
        %REMOVEMODE Remove a tool-owned mode.
            modeName = char(modeName);

            if ~isfield(obj.Mode, modeName)
                warning('Could not remove mode. "%s" mode does not exist.', modeName)
                return
            end

            obj.Mode = rmfield(obj.Mode, modeName);
        end

        function tf = isMode(obj, modeName)
        %ISMODE Return true when a named tool-owned mode exists.
            tf = isfield(obj.Mode, char(modeName));
        end

        function configureHostEventListeners(obj)
        %CONFIGUREHOSTEVENTLISTENERS Initialize retained host listeners.
            obj.L = event.listener.empty;
        end

        function printStatus(obj,status)
        %PRINTSTATUS Emit a debug log message for this tool.
            if isempty(obj.Host) || ~isvalid(obj.Host), return; end
            matlabx.Log.DEBUG( ...
                strip(string(status)), ...
                "Source", class(obj), ...
                "Tag", obj.Host.Name, ...
                "AlsoPrint", obj.PrintStatusUpdates);
        end

    end


    %% teardown

    methods

        % subclass delete() will be called before this runs
        function delete(obj)
        %DELETE Release the tool’s host registrations and listeners.
            obj.printStatus(sprintf('Unloading "%s" tool...', obj.Name));

            % perform tool-specific teardown if needed (i.e. if subclass implements teardown())
            obj.teardown();

            % remove listeners first
            if ~isempty(obj.L), delete(obj.L(isvalid(obj.L))); end
            % replace listener property with empty array of event.listener
            obj.L = event.listener.empty;

            % if tool is installed
            if obj.Installed
                % uninstall before deletion
                obj.uninstall();
            end

            obj.printStatus(sprintf('"%s" tool unloaded', obj.Name));
        end

    end


    methods (Access = protected)

        % teardown hook for subclasses, implement to perform any needed cleanup before tool deletion
        function teardown(~)
        %TEARDOWN Hook for subclasses that need deletion cleanup.
        end

    end





end
