function styleDialogButtons(grid,primary,style)
%STYLEDIALOGBUTTONS Match MATLABX dialog action colors and spacing.
    if nargin < 2, primary = []; end

    if nargin < 3, style = oops.config.GUIStyle(); end

    grid.ColumnSpacing = 5;
    for button = reshape(grid.Children,1,[])
        if ~isa(button,'matlab.ui.control.Button'), continue; end
        if isequal(button,primary)
            set(button,'BackgroundColor',style.DialogPrimaryButtonBackgroundColor,'FontColor',style.DialogPrimaryButtonFontColor);
        else
            set(button,'BackgroundColor',style.ButtonBackgroundColor,'FontColor',style.ButtonFontColor);
        end
    end
end
