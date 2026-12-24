function focusWindow(owner)
%FOCUSWINDOW Bring a live, visible OOPS window to the front.

    if ~isempty(owner) && isvalid(owner) && owner.Visible == "on" && owner.BeingDeleted == "off"
        figure(owner);
    end
end
