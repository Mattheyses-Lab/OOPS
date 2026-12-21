function filename = outputGraphic(request,options)
%OUTPUTGRAPHIC Handle HTML viewport or plot host copy and export.
%   matlabx.ui.html.outputGraphic(REQUEST) accepts action and optional
%   filename. The format field selects SVG markup in svg or base64 PNG
%   bytes in png. Export opens a native save dialog
%   when filename is omitted. Copy places SVG data and text on the macOS
%   clipboard. Other platforms receive the SVG markup as clipboard text.
%
%   FILENAME is the output path for a completed export and empty for copy
%   or a cancelled dialog. Owner can bring the originating figure forward
%   when the dialog closes.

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
% with this program. If not, see <https://www.gnu.org/licenses/>.

    arguments
        request (1,1) struct
        options.Owner = []
    end

    % Decode plain fields from either a uihtml event or a MATLAB caller.
    action = string(request.action);
    filename = "";
    switch action
        case "export"
            % Serialized image data uses PNG bytes or UTF-8 SVG markup.
            format = "svg";
            if isfield(request,'format'), format = string(request.format); end
            mustBeMember(format,["svg","png"]);
            if isfield(request,'filename') && ~isempty(request.filename)
                filename = string(request.filename);
            end
            if filename == ""
                extension = "." + format;
                [file,folder] = uiputfile(char("*" + extension),'Export Graphic',char("render" + extension));
                if ~isempty(options.Owner) && isvalid(options.Owner), focus(options.Owner); end
                if isequal(file,0), return; end
                filename = string(fullfile(folder,file));
            end
            if format == "svg"
                writeUTF8(filename,string(request.svg));
            else
                writeBytes(filename,matlab.net.base64decode(request.png));
            end
        case "copy"
            svg = string(request.svg);
            mustBeTextScalar(svg);
            if ismac
                copyMacSVG(svg);
            else
                clipboard('copy',char(svg));
            end
        otherwise
            error('matlabx:ui:html:UnknownGraphicAction','Unknown graphic output action "%s".',action);
    end
end

function writeUTF8(filename,text)
%WRITEUTF8 Encode SVG markup without altering line endings.
    writeBytes(filename,unicode2native(char(text),'UTF-8'));
end

function writeBytes(filename,bytes)
%WRITEBYTES Write all encoded bytes and close the output file.
    [stream,message] = fopen(filename,'wb');
    assert(stream > 0,'%s',message);
    cleanup = onCleanup(@() fclose(stream));
    assert(fwrite(stream,bytes,'uint8') == numel(bytes),'Could not write the complete graphic.');
end

function copyMacSVG(svg)
%COPYMACSVG Publish the SVG as image data and as UTF-8 text.
    % Pass the SVG through a temporary file so quotes and markup stay out of the shell.
    file = string(tempname) + ".svg";
    cleanup = onCleanup(@() deleteTemporary(file));
    writeUTF8(file,svg);
    script = join([
        "ObjC.import('AppKit');"
        "function run(args) {"
        "    const data = $.NSData.dataWithContentsOfFile(args[0]);"
        "    const board = $.NSPasteboard.generalPasteboard;"
        "    board.clearContents;"
        "    if (!board.setDataForType(data, 'public.svg-image')) throw Error('Could not copy SVG data');"
        "    if (!board.setDataForType(data, 'public.utf8-plain-text')) throw Error('Could not copy SVG text');"
        "}"
    ],newline);
    [status,result] = system("osascript -l JavaScript -e " + quoteShell(script) + " " + quoteShell(file));
    assert(status == 0,'Could not copy SVG to the clipboard. %s',result);
end

function quoted = quoteShell(value)
%QUOTESHELL Quote one argument for a POSIX shell.
    quoted = "'" + replace(value,"'","'""'""'") + "'";
end

function deleteTemporary(path)
%DELETETEMPORARY Remove the temporary SVG after the clipboard operation.
    if isfile(path), delete(path); end
end
