function styleDialogButtons(grid,primary)
%STYLEDIALOGBUTTONS Match MATLABX dialog action colors and spacing.
    if nargin < 2, primary = []; end

    grid.ColumnSpacing = 5;
    for button = reshape(grid.Children,1,[])
        if ~isa(button,'matlab.ui.control.Button'), continue; end
        if isequal(button,primary)
            set(button,'BackgroundColor',[.18 .42 .68],'FontColor',[1 1 1]);
        else
            set(button,'BackgroundColor',[.3 .3 .3],'FontColor',[.9 .9 .9]);
        end
    end
end
