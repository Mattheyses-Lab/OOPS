function styleControls(container,style,paneColor)
%STYLECONTROLS Style native controls owned by an OOPS layout.

    if nargin < 3, paneColor = []; end

    if isa(container,'matlab.ui.Figure')
        theme = oops.config.themes.Preset.sharedTheme(style);
        matlabx.ui.themes.applyControls(container,theme);
        matlabx.ui.themes.associate(container,theme);
    end

    for child = reshape(container.Children,1,[])
        % Custom component containers own their internal graphics and palette.
        switch class(child)
            case {'matlab.ui.container.GridLayout','matlab.ui.container.TabGroup', ...
                    'matlab.ui.container.Tab','matlab.ui.container.Panel', ...
                    'matlab.ui.container.ButtonGroup'}
                if ~isempty(paneColor) && (isa(child,'matlab.ui.container.GridLayout') || ...
                        isa(child,'matlab.ui.container.Tab'))
                    child.BackgroundColor = paneColor;
                end
                oops.app.styleControls(child,style,paneColor);
            case 'matlabx.ui.container.TabGroup'
                if isempty(paneColor)
                    tabColor = style.DialogTitleBackgroundColor;
                    contentColor = style.DialogContentBackgroundColor;
                else
                    tabColor = style.AccordionTitleBackgroundColor;
                    contentColor = paneColor;
                end
                borderColor = style.BorderColor;
                if child.BorderWidth == 0
                    % Match the exposed backing if the fitted pane rounds down.
                    borderColor = contentColor;
                end
                set(child,TabColor=tabColor,SelectedTabColor=contentColor, ...
                    PaneBackgroundColor=contentColor,BorderColor=borderColor);
                for name = child.TabNames
                    oops.app.styleControls(child.getPane(name),style,paneColor);
                end
            case 'matlabx.ui.control.ControlTable'
                set(child,CellBackgroundColor=style.DialogContentBackgroundColor, ...
                    AlternateRowColor=style.DialogContentBackgroundColor, ...
                    HeaderBackgroundColor=style.DialogTitleBackgroundColor, ...
                    HeaderFontColor=style.DialogTitleFontColor,FontColor=style.LabelFontColor, ...
                    EditFieldBackgroundColor=style.EditfieldBackgroundColor, ...
                    EditFieldFontColor=style.EditfieldFontColor, ...
                    DropdownBackgroundColor=style.DropdownBackgroundColor, ...
                    DropdownFontColor=style.DropdownFontColor);
            case 'matlabx.ui.control.Slider'
                if ~isempty(paneColor)
                    child.BackgroundColor = paneColor;
                end
                child.EditFieldBackgroundColor = style.EditfieldBackgroundColor;
                child.EditFieldFontColor = style.EditfieldFontColor;
            case {'matlab.ui.control.EditField','matlab.ui.control.NumericEditField', ...
                    'matlab.ui.control.TextArea'}
                set(child,BackgroundColor=style.EditfieldBackgroundColor, ...
                    FontColor=style.EditfieldFontColor);
            case 'matlab.ui.control.DropDown'
                set(child,BackgroundColor=style.DropdownBackgroundColor, ...
                    FontColor=style.DropdownFontColor);
            case 'matlab.ui.control.ColorPicker'
                child.BackgroundColor = style.DropdownBackgroundColor;
            case 'matlab.ui.control.ListBox'
                set(child,BackgroundColor=style.ListboxBackgroundColor, ...
                    FontColor=style.ListboxFontColor);
            case {'matlab.ui.container.Tree','matlab.ui.container.CheckBoxTree'}
                set(child,BackgroundColor=style.TreeBackgroundColor,FontColor=style.TreeFontColor);
            case {'matlab.ui.control.Button','matlab.ui.control.StateButton'}
                set(child,BackgroundColor=style.ButtonBackgroundColor,FontColor=style.ButtonFontColor);
            case {'matlab.ui.control.Label','matlab.ui.control.CheckBox', ...
                    'matlab.ui.control.RadioButton','matlab.ui.control.Table'}
                if isprop(child,'FontColor'), child.FontColor = style.LabelFontColor; end
        end
    end
end
