classdef Registry
%REGISTRY Resolve named UI themes using stable IDs.
%   themes = matlabx.ui.themes.Registry.catalog() lists the built-in themes.
%   theme = matlabx.ui.themes.Registry.get("dark") resolves a theme.
%   GET also accepts overrides using fields from theme.Colors and
%   optionally MATLABTheme and FontSize. A color override can be an RGB
%   triplet or "transparent". Theme.Colors provides native RGB fallbacks.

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

    methods (Static)
        function themes = catalog()
        %CATALOG Return the built-in themes in menu order.
            make = @matlabx.ui.themes.Theme;
            % Native fallbacks and HTML presets share the regular palette.
            dark = matlabx.ui.themes.Registry.baseColors("dark");
            light = matlabx.ui.themes.Registry.baseColors("light");
            dark.ToggleButtonOffBackgroundColor = "transparent";
            light.ToggleButtonOffBackgroundColor = "transparent";
            themes = [ ...
                make("dark","Default (dark)","dark",dark), ...
                make("light","Default (light)","light",light), ...
                make("midnight","Midnight","dark",roles( ...
                    [18 23 34],[15 20 30],[32 40 55],[25 32 45],[15 20 30], ...
                    [43 53 73],[48 58 78],[67 80 103],[159 170 249], ...
                    [230 230 230],[180 191 211],[21 28 48])), ...
                make("ember","Ember","dark",tintedRoles( ...
                    [28 19 21],[41 26 29],[53 33 38],[65 42 47],[105 75 81], ...
                    [240 138 98],[210 180 183])), ...
                make("forest","Forest","dark",tintedRoles( ...
                    [18 27 22],[27 41 31],[36 53 42],[46 65 53],[74 99 83], ...
                    [155 203 142],[179 200 183])), ...
                make("aubergine","Aubergine","dark",tintedRoles( ...
                    [25 21 33],[37 32 51],[48 40 63],[59 50 76],[93 79 115], ...
                    [184 161 232],[198 188 214]))];
        end

        function theme = get(id,overrides)
        %GET Resolve a built-in theme and apply optional instance overrides.
            arguments
                id (1,1) string
                overrides (1,1) struct = struct()
            end

            catalog = matlabx.ui.themes.Registry.catalog();
            theme = catalog([catalog.ID] == id);
            if isempty(theme)
                error('matlabx:ui:themes:UnknownTheme','Unknown UI theme "%s".',id);
            end
            if isempty(fieldnames(overrides)), return; end

            colors = theme.HTMLColors;
            base = theme.MATLABTheme;
            fontSize = theme.FontSize;
            for role = string(fieldnames(overrides)).'
                if role == "MATLABTheme"
                    base = overrides.(role);
                elseif role == "FontSize"
                    fontSize = overrides.(role);
                elseif isfield(colors,role)
                    colors.(role) = overrides.(role);
                else
                    error('matlabx:ui:themes:UnknownRole','Unknown UI theme role "%s".',role);
                end
            end
            if isfield(overrides,'AccentColor') && ~isfield(overrides,'ActiveIconColor')
                colors.ActiveIconColor = colors.AccentColor;
            end
            if isfield(overrides,'TextColor') && ~isfield(overrides,'IconColor')
                colors.IconColor = colors.TextColor;
            end
            if isfield(overrides,'MutedTextColor') && ~isfield(overrides,'MutedIconColor') && ...
                    ~isequal(colors.MutedTextColor,theme.HTMLColors.MutedTextColor)
                colors.MutedIconColor = colors.MutedTextColor;
            end
            % Follow the resolved regular button color unless explicitly overridden.
            if ~isfield(overrides,'ToggleButtonOnBackgroundColor')
                colors.ToggleButtonOnBackgroundColor = colors.ButtonBackgroundColor;
            end
            theme = matlabx.ui.themes.Theme(theme.ID,theme.Name,base,colors,fontSize);
        end

        function colors = baseColors(base)
        %BASECOLORS Return the RGB fallbacks for a native light or dark theme.
            arguments
                base (1,1) string {mustBeMember(base,["light","dark"])}
            end
            if base == "dark"
                % Give each structural role its own neutral shade, as in Midnight.
                colors = roles( ...
                    [24 24 24],[18 18 18],[37 37 37],[32 32 32],[18 18 18], ...
                    [44 44 44],[54 54 54],[70 70 70],[179 215 255], ...
                    [242 242 242],[184 184 184],[20 37 56]);
            else
                colors = roles( ...
                    [242 244 247],[252 253 255],[230 234 240],[220 227 237], ...
                    [252 253 255],[224 230 238],[213 223 236],[174 184 197], ...
                    [30 83 174],[35 43 55],[78 90 106],[255 255 255]);
            end
            % Transparent HTML toggles still need a numeric native fallback.
            colors.ToggleButtonOffBackgroundColor = colors.SurfaceColor;
            colors.ToggleButtonOnBackgroundColor = colors.ButtonBackgroundColor;
        end
    end
end

function colors = roles(window,surface,raised,header,input,button,hover,border,accent,text,muted,accentText)
%ROLES Convert a preset's 8-bit colors to normalized RGB roles.
    colors = struct('WindowBackgroundColor',window/255,'SurfaceColor',surface/255, ...
        'RaisedSurfaceColor',raised/255,'HeaderBackgroundColor',header/255, ...
        'InputBackgroundColor',input/255,'ButtonBackgroundColor',button/255, ...
        'HoverBackgroundColor',hover/255,'BorderColor',border/255, ...
        'AccentColor',accent/255,'ActiveIconColor',accent/255,'IconColor',text/255,'MutedIconColor',muted/255, ...
        'TextColor',text/255,'MutedTextColor',muted/255, ...
        'AccentTextColor',accentText/255, ...
        'ToggleButtonOffBackgroundColor',"transparent",'ToggleButtonOnBackgroundColor',button/255);
end

function colors = tintedRoles(window,header,raised,button,border,accent,muted)
%TINTEDROLES Derive the related surfaces and text for a tinted dark theme.
    surface = window - 3;
    colors = roles(window,surface,raised,header,surface,button,button+5,border, ...
        accent,[230 230 230],muted,window);
end
