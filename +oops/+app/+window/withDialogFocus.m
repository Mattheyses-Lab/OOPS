function varargout = withDialogFocus(owner,callback,varargin)
%WITHDIALOGFOCUS Restore the owner when a blocking dialog returns or throws.

    restore = onCleanup(@() oops.app.window.focusWindow(owner)); %#ok<NASGU>
    [varargout{1:nargout}] = callback(varargin{:});
end
