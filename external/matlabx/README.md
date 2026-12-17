# matlabx

[![License: GPL-2.0-or-later](https://img.shields.io/badge/License-GPL--2.0--or--later-blue.svg)](LICENSE)

matlabx is a MATLAB framework for building richer apps, image viewers, and
interactive analysis tools. Its current center of gravity is custom app and
component development: normalized figure-level event routing, reusable UI
components, `Image5D` image-data normalization, and `ImageAxes`, an extensible
image-display component with pluggable tools and overlays.

The project is under active development. APIs may still move as the package
gets sharper.

> Note: matlabx is an independent project and is not affiliated with or
> endorsed by MathWorks.

## License

matlabx is free software licensed under the GNU General Public License, version
2 or later (`GPL-2.0-or-later`). See [LICENSE](LICENSE) for the full license
text. Third-party notices for bundled dependencies, lookup tables, colormaps,
and external utilities are listed in [NOTICE](NOTICE).

## Highlights

- **Custom app interaction infrastructure**: `FigureEventHub`, `HubEvent`, and
  keyboard helpers normalize MATLAB figure callbacks into a shared routing
  system for mouse, key, scroll, hover, drag, modifier, and hotkey behavior.
- **ImageAxes**: an `Image5D`-backed image display component with C/Z/T
  navigation, scalar/composite rendering, per-component display state,
  context menus, status/help windows, linked axes, and a pluggable tool system.
- **Image5D**: a normalization layer for in-memory and Bio-Formats-backed
  multi-component, Z-stack, and time-series image data.
- **Overlay and tool primitives**: first-party tools for zooming, display
  limits, colormaps, colorbars, boxes, points, lines, rectangles, and rectangle
  selection.
- **Reusable UI components**: custom containers and controls such as accordion
  panels and scalar/range sliders.
- **Small apps built from the pieces**: `quickshow`, `Viewer5D`,
  `ParamsDialog`, `ColormapSelector`, `TextWindow`, and early analysis/tuning
  apps.
- **Supporting utilities**: logging, settings, machine-state persistence, UI
  calibration, colormap registry, file/path helpers, string/struct helpers,
  keyboard normalization, plotting helpers, and image processing helpers.

Point detection, point clustering, and image-analysis utilities are present and
useful, but they are still evolving around current analysis needs. They are not
yet the primary stable API surface of the project.

## Package Map

- `matlabx.ui.interaction`: event hubs, normalized event payloads, command
  routing, and keyboard/mouse interaction plumbing
- `matlabx.ui.axes`: axes-backed visual components, `ImageAxes`, overlays,
  tools, context menus, display collaborators, and events
- `matlabx.image`: image data models, Bio-Formats-backed IO, processing, masks,
  ROIs, and measurement helpers
- `matlabx.ui.container`: custom container-style components
- `matlabx.ui.control`: custom value/input controls
- `matlabx.app`: complete apps and reusable dialogs
- `matlabx.colors`: colormap registry, color names, and color helpers
- `matlabx.config`: user settings and machine-local state
- `matlabx.logging`: structured logging runtime
- `matlabx.analysis.cluster`: evolving point-clustering models and metrics
- `matlabx.files`, `matlabx.keyboard`, `matlabx.struct`, `matlabx.string`,
  `matlabx.utils`: supporting utilities

## Installation And Setup

Clone or place this repository somewhere stable, then add the repository root
to the MATLAB path:

```matlab
addpath('/path/to/matlabx')
```

For a new install, run:

```matlab
matlabx.setup.run()
```

That setup routine:

- adds the matlabx root and bundled external libraries to the MATLAB path
- configures the bundled Bio-Formats dependency
- runs UI calibration
- saves the MATLAB path

For a lighter manual setup, run pieces individually:

```matlab
matlabx.setup.searchPath()
matlabx.setup.bioFormats()
matlabx.setup.uiCalibration()
```

The setup, settings, and machine-state files use MATLAB's `prefdir` under a
`matlabx` folder.

## Quick Usage

Show an image quickly:

```matlab
I = imread("rice.png");
[ax, fig] = matlabx.app.quickshow(I);
```

Open the 5D image viewer:

```matlab
I = matlabx.image.Image5D.fromComponents({imread("rice.png")});
viewer = matlabx.app.Viewer5D(I);
```

Use `ImageAxes` directly in a UI:

```matlab
fig = uifigure;
I = matlabx.image.Image5D.demo();

ax = matlabx.ui.axes.ImageAxes(fig, ...
    "ImageData", I, ...
    "Tools", ["Zoom", "Colorbar", "ChooseColormap", "DisplayLimits"], ...
    "Units", "normalized", ...
    "Position", [0 0 1 1]);
```

Create a demo multi-component image:

```matlab
I = matlabx.image.Image5D.demo(256, 256, 3, 10, 10, 'uint16');
[ax, fig] = matlabx.app.quickshow(I, "ComponentColorMode", "colors");
```

Open a parameter dialog:

```matlab
params = struct("Sigma", 1.5, "Threshold", 0.05, "UseMask", true);
out = matlabx.app.ParamsDialog(params);
```

## Custom Event Routing

Many matlabx components assume figure input is routed through
`matlabx.ui.interaction.FigureEventHub`. The hub installs one coordinated set
of figure callbacks, converts raw MATLAB callback data into normalized
`HubEvent` objects, and dispatches those events to registered components and
tools.

This matters because MATLAB apps often need several interactive behaviors at
once: ordinary clicks, context clicks, modifier-clicks, scroll zoom, drag
capture, hover state, keyboard shortcuts, and tool-specific hotkeys. Without a
shared router, those callbacks tend to fight each other.

The hub handles:

- mouse down, move, up, scroll, key press, and key release events
- synthetic enter and leave events when hover ownership changes
- priority-based claiming when multiple components match the same event
- optional drag capture so a component keeps receiving move/up events during a
  drag
- preserved pre-existing callbacks as low-priority listeners
- modifier-state tracking for mouse gestures
- shortcut-style modifier cleanup to avoid stale keys after menu accelerators,
  dialogs, or interrupted UI interaction
- a targeted alt/option menubar-focus workaround so alt can remain usable as an
  interaction modifier

`HubEvent` centralizes event normalization. Useful fields include:

- `Kind`: `"Down"`, `"Move"`, `"Up"`, `"Scroll"`, `"KeyPress"`,
  `"KeyRelease"`, `"Enter"`, or `"Leave"`
- `Target`, `CurrentAxes`, `CurrentObject`, and `CurrentPointFigure`
- `SelectionType`: raw MATLAB click type
- `MouseAction`: normalized actions such as `"click"`, `"contextclick"`,
  `"extendclick"`, `"doubleclick"`, `"move"`, `"up"`, or `"scroll"`
- `MouseChord`: modifiers plus action, such as `"meta+click"` or
  `"shift+extendclick"`
- `Key`, `Character`, `Modifier`, `ModifierState`, and normalized `Hotkey`
- `LastKey`, `LastHotkey`, and `LastKeyTimestamp`
- `VerticalScrollCount`
- `Handled` and `StopPropagation`

Modifier names are normalized to `shift`, `control`, `alt`, and `meta`.
`CurrentPointFigure` is stored in figure pixel coordinates, which is useful for
screen-pixel drag thresholds that feel consistent across image sizes and zoom
levels.

Registering a component directly:

```matlab
hub = matlabx.ui.interaction.FigureEventHub.ensure(fig);
id = hub.register(myComponent, ...
    "Priority", 10, ...
    "CaptureDuringDrag", true);
```

The registered object implements `matches(E)` and any event hooks it wants:

```matlab
function tf = matches(obj, E)
    tf = isequal(ancestor(E.Target, "axes"), obj.Axes);
end

function onDown(obj, E)
    if E.MouseChord == "control+contextclick"
        obj.deleteThingUnderCursor(E)
        E.stop()
    end
end
```

Print event payloads while debugging:

```matlab
E.print()
S = E.toStruct();
```

The event hub demo is useful when testing gestures and platform-specific
callback behavior:

```matlab
matlabx.ui.interaction.demos.HubEventDemo()
```

## Image5D

`matlabx.image.Image5D` is the image-data normalization layer used by
`ImageAxes`, `Viewer5D`, and `quickshow`. It gives apps a common way to work
with images that may come from ordinary MATLAB arrays, component arrays, or
file-backed sources.

Create an in-memory image from one or more components:

```matlab
I1 = imread("channel1.tif");
I2 = imread("channel2.tif");

I = matlabx.image.Image5D.fromComponents({I1, I2}, ...
    "Names", ["DAPI", "Actin"]);
```

Load a file through Bio-Formats:

```matlab
I = matlabx.image.Image5D.fromFile("experiment.czi", ...
    "SeriesIndex", 1, ...
    "LoadOnCreate", true);
```

Use a file picker for Bio-Formats-supported images:

```matlab
I = matlabx.image.Image5D.fromFileDialog("LoadOnCreate", true);
```

Useful image metadata and shape properties include:

```matlab
I.Size
I.NumComponents
I.SizeZ
I.SizeT
I.Components
I.AllMetadata
```

`Image5D` uses components as the primary abstraction. When the components are
compatible scalar channels, `ImageAxes` can display individual components or a
merged color composite.

## ImageAxes

`matlabx.ui.axes.ImageAxes` is the main reusable image-display component. It is
a `matlab.ui.componentcontainer.ComponentContainer` that displays the selected
`C/Z/T` plane or composite from an `Image5D` object, manages display state,
hosts overlays and tools, and routes normalized figure events to those tools.

Basic construction:

```matlab
fig = uifigure;
I = matlabx.image.Image5D.demo();

ax = matlabx.ui.axes.ImageAxes(fig, ...
    "ImageData", I, ...
    "Tools", ["Zoom", "Colorbar", "ChooseColormap"], ...
    "Units", "normalized", ...
    "Position", [0 0 1 1]);
```

Navigate through dimensions:

```matlab
ax.C = 2;
ax.Z = 5;
ax.T = 3;
ax.ShowComposite = "on";
```

Set current-component display properties:

```matlab
ax.C = 1;
ax.CLim = [100 2000];
ax.Colormap = gray(256);
```

For targeted per-component edits, prefer the helper methods:

```matlab
ax.setComponentCLim([100 2000]);          % current component
ax.setComponentCLim([100 2000], [1 3]);   % components 1 and 3
ax.setComponentColor("cyan", 1);
ax.setComponentColormap(hot(256), 2);
```

The full-state properties are useful for restoring saved display state or
synchronizing axes. They update stored values without automatically changing
`ComponentColorMode`:

```matlab
ax.ComponentCLims = {[0 500], [0 800], [0 1200]};
ax.ComponentColors = {'cyan', 'magenta', 'yellow'};
ax.ComponentColormaps{2} = hot(256);
ax.ComponentColorMode = 'colors';  % or 'luts'
```

Viewport/navigation API:

```matlab
S = ax.getViewport();
ax.setViewportCenter([128 256]);
ax.setViewportSize([128 256]);
ax.setZoomFactor(0.5);
ax.resetViewport();
```

`ImageAxes` maintains the image aspect ratio when setting viewport size or
limits. The visible viewport and zoom factor are two views of the same
underlying navigation state: changing one updates the other. Programmatic
viewport changes are center-anchored; interactive zoom gestures are
cursor-anchored when possible.

Useful status and diagnostics:

```matlab
ax.openStatusWindow()
status = ax.getStatusSummary();
ax.debug("IncludeSizeDiagnostics", true)
```

### Tools

Tools are installed by assigning names to `ax.Tools`. Reading `ax.Tools`
returns the installed tool objects:

```matlab
ax.Tools = ["Zoom", "Colorbar", "ChooseColormap", "DisplayLimits", ...
    "Box", "Point", "Line", "Rectangle", "RectangleSelect"];
ax.Tools.Box.BoxSize = 40;
```

Available tool names can be queried:

```matlab
matlabx.ui.axes.ImageAxes.getToolNames()
matlabx.ui.axes.ImageAxes.getDefaultTools()
```

Current first-party tools include:

- `Zoom`: zooming, cursor-follow navigation, zoom-level menu, and viewport-box
  display while active
- `Colorbar`: colorbar display support
- `ChooseColormap`: colormap selection
- `DisplayLimits`: opens the host-owned display-limits slider dialog
- `Box`: square box region creation, activation, selection, movement, and
  deletion
- `Point`: point overlay creation, activation, selection, movement, and
  deletion
- `Line`: line drawing, endpoint editing, midpoint translation,
  symmetric/fixed-angle extension, selection, and deletion
- `Rectangle`: axis-aligned rectangle drawing, body translation, handle
  resizing, square/center-constrained resizing, selection, and deletion
- `RectangleSelect`: drag-box selection of existing overlays, with shift
  toggling selection membership
- `LassoSelect`: select overlays with a freehand or click-by-click loop.
  Start on the image background, then click the first marker or release a
  stroke over it to close. Hold Shift or Alt when starting to toggle or
  remove enclosed overlays. Press Escape to cancel.
- `DrawRectangle`: specialized push-style rotated rectangle drawing and
  measurement annotations

Toolbar icons follow the parent figure's theme when a tool supplies
`LightThemeIcon` and `DarkThemeIcon`. These constructor options are available
on both `ImageAxesTool` and `PlotAxesTool`. An empty theme-specific path uses
the tool's `Icon` for that theme.

The interactive overlay tools share a deliberately consistent gesture grammar:

- click an existing overlay to activate it
- `alt+click` an overlay body to deactivate
- `shift+extendclick` an overlay to toggle selection membership
- `control+contextclick` an overlay to delete it
- drag a body, midpoint, point, or handle to move/edit geometry
- `shift+doubleclick` empty image space to clear selection for that tool

Line and rectangle creation use a small screen-pixel drag threshold, so an
accidental click does not leave an invisible zero-length line or zero-size
rectangle. Interactive overlay geometry is clamped to image bounds.

Image tool subclasses inherit from `matlabx.ui.axes.ImageAxesTool`. A custom
tool usually:

- calls the `ImageAxesTool` constructor with a name, style, icon, hotkey, and
  routing flags
- overrides lifecycle hooks such as `onInstall`, `onEnabled`, `onDisabled`, or
  `onPush`
- implements event hooks such as `onDown`, `onMove`, `onScroll`, or passive
  variants
- optionally contributes context-menu items with `contributeContextMenu`
- optionally contributes help text with `getHelpSummary`, `getUsageHelp`,
  `getBindingHelp`, and `getNotesHelp`

Minimal custom tool sketch:

```matlab
classdef MyTool < matlabx.ui.axes.ImageAxesTool
    methods
        function obj = MyTool(host)
            obj@matlabx.ui.axes.ImageAxesTool(host, "MyTool", ...
                "Style", "state", ...
                "ToggleHotkey", matlabx.keyboard.hotkey("m"), ...
                "InterceptsDown", true);
        end

        function onDown(obj, E)
            if E.MouseChord == "click"
                xy = obj.Host.mainAxes.CurrentPoint(1, 1:2);
                disp(xy)
                E.stop()
            end
        end
    end
end
```

Tool hotkeys should be declared with `matlabx.keyboard.hotkey` so tool authors
do not need to memorize normalized hotkey string syntax:

```matlab
matlabx.keyboard.hotkey("z", "Modifiers", ["shift", "meta"])
```

### Context Menus

`ImageAxes` owns a context-menu manager that builds a small set of built-in
menus and lets tools contribute their own commands. The default menu includes:

- `Image > Component Color`
- `Image > Color Mode`
- `Image > Colormap...`
- `Image > Properties...`
- `Image > Metadata...`
- `Display > Viewport Box`
- `Reset View`
- `Status...`
- tool menus such as `Zoom > Level`, `Box > Select All`, and
  `Rectangle > Delete Selected`

Choose which built-ins are available with `ContextMenuItems`:

```matlab
ax.ContextMenuItems = ["Image", "Display", "ResetView", "Status"];
matlabx.ui.axes.ImageAxes.getContextMenuItemNames()
```

You can also expose individual built-ins without their parent group:

```matlab
ax.ContextMenuItems = ["ResetView", "ComponentColor", "ViewportBox"];
```

The order of `ContextMenuItems` is honored for top-level built-ins. Tool menus
are contributed below the built-ins and separated from them automatically.

### Display masking

`Mask` is an optional logical Y-by-X array matching the image dimensions.
`MaskEnabled` controls display only: false pixels reveal the black axes
background, while image values, colormaps, and overlays remain unchanged.

```matlab
ax.Mask = mask;
ax.MaskEnabled = "on";
ax.toggleMask();                    % Flicker without recomputing the image
```

An empty mask leaves the image fully visible. Replacing `ImageData` or `CData`
clears the mask. The same mask applies across C/Z/T views until your app replaces
it; volume masks and segmentation-to-boundary conversion remain app-owned.
The Display context menu also includes a **Mask Image** toggle. Install the
`Mask` toolbar tool for one-click toggling; it is safe to enable without a mask:

```matlab
ax.loadTools({"Mask","Overlays"});
ax.installTool("Mask");
ax.installTool("Overlays");
ax.OverlaysVisible = "off";         % Hide all registered overlays
ax.toggleOverlays();               % Restore eligible overlays
```

The `Overlays` tool and **Display → Show Overlays** menu toggle
`OverlaysVisible` (default `"on"`). This preserves each overlay's own `Visible`
flag, C/Z/T applicability, and active/selected state. Newly added overlays also
respect the global visibility setting. Both toolbar toggles stay synchronized
with property and menu changes.

Try the complete rice segmentation demo (requires Image Processing Toolbox):

```matlab
ax = matlabx.ui.axes.ImageAxes.demoSegmentation();
```

It displays `rice.png` through `quickshow` with a background-corrected binary
mask and one shared `BoundaryCollection` for the grains. Use **Boundaries**
to interact with individual grains, or **Rectangle Select** and **Lasso Select**
for batch selection.

### Overlays

`ImageAxes` owns an overlay manager available as `ax.Overlays`. Overlays are
graphics objects tied to image coordinates and C/Z/T applicability. The manager
owns overlay lifetime and shared state such as active, hovered, and selected
IDs; tools and apps decide what user interactions mean.

Add many detected points as a display overlay:

```matlab
points = matlabx.image.measure.detectPoints(I, "Method", "log");

ov = ax.Overlays.add("PointSet", ...
    "Points", points, ...
    "Marker", "o", ...
    "MarkerEdgeColor", [0 0 0], ...
    "MarkerFaceColor", [1 1 1]);
```

Add interactive-style single-object overlays:

```matlab
pt = ax.Overlays.add("Point", ...
    "Position", [96 128]);

box = ax.Overlays.add("Box", ...
    "Center", [128 128], ...
    "BoxSize", 40, ...
    "Label", "ROI 1");

ln = ax.Overlays.add("Line", ...
    "Endpoints", [50 50; 200 120], ...
    "LineColor", [1 1 0]);

rect = ax.Overlays.add("Rectangle", ...
    "Position", [40 60 120 80]);
```

Overlay IDs are string identifiers. If the caller does not provide one,
overlays generate their own ID:

```matlab
ids = ax.Overlays.ids();
ax.Overlays.setActive(ids(1));
ax.Overlays.setSelected(ids(1:3));
ax.Overlays.remove(ids(1));
```

First-party overlays currently include:

- `matlabx.ui.axes.overlays.Box`
- `matlabx.ui.axes.overlays.Point`
- `matlabx.ui.axes.overlays.Line`
- `matlabx.ui.axes.overlays.Rectangle`
- `matlabx.ui.axes.overlays.Polygon`
- `matlabx.ui.axes.overlays.PointSet`
- `matlabx.ui.axes.overlays.PointClusters`

Polygon regions accept finite image-space `[x y]` vertices for one closed loop.
A single patch displays the coordinates unchanged and closes the boundary; the
app is responsible for their order and correctness. No geometry repair or hole
handling is performed. Rectangle selection uses the area-weighted centroid
(with a bounding-box center fallback for zero-area loops):

```matlab
ax.loadTools({"Polygon","RectangleSelect"});
ax.installTool("Polygon");
ax.installTool("RectangleSelect");
p = ax.Tools.Polygon.addPolygon("region-1", ...
    [20 20; 80 20; 80 80; 20 80], "EdgeColor", [0 1 0]);
ax.Tools.Polygon.selectAllPolygons();
ax.Tools.Polygon.clearPolygonSelection();
```

The Polygon tool controls all Polygon overlays registered with the host,
including those added directly through `ax.Overlays.add("Polygon",...)`.
Click activates; shift-click toggles selection; alt-click clears activation;
control-right-click deletes. Its context menu provides batch selection/deletion
and help. Its toolbar button opens help; interactions work while installed.
RectangleSelect uses each visible polygon's centroid as its selection point.
Polygons have no drawing or dragging behavior yet.

`PolygonDeletedFcn` receives `data.ID` for tool-requested deletions.
`PolygonActivatedFcn` receives `data.ID`, and `PolygonSelectionChangedFcn`
receives `data.IDs`, including changes made through rectangle selection or the
manager. The app decides whether deletion should update a segmentation mask.
Removing the tool preserves its overlays; `deleteAllPolygons()` removes them.

For application-owned models, use one deletion request for the complete set:

```matlab
ax.Tools.Polygon.PolygonsDeleteRequestedFcn = ...
    @(tool,event) deleteModelRegions(event.IDs);

% Inside your application, after updating the model:
ax.Overlays.removeMany(deletedIDs);
```

`PolygonsDeleteRequestedFcn` receives a stable, deduplicated row string array
in `event.IDs`. Single, active, selected, and all-polygon deletion actions use
this same path. Missing IDs and other overlay types are filtered out; an empty
request does nothing. With this callback installed, the tool does not delete
anything or change selection/activation first, and does not call the legacy
`PolygonDeletedFcn`. Callback errors propagate without an optimistic fallback;
changes the callback itself has already made are not rolled back.

Without the new callback, deletion retains the existing sequence: remove one
polygon, invoke `PolygonDeletedFcn` for that ID, and continue. Manager calls
such as `removeMany` never invoke either tool deletion callback, so application
reconciliation cannot recursively request deletion.

`removeMany` ignores duplicate/missing IDs and preserves unrelated overlays and
state. The whole batch is detached and deleted before manager notifications.
For compatibility, `OverlayRemoved` still fires once per removed ID (in request
order) with its existing empty payload, but each notification sees the final
batch state. Affected `ActiveChanged`, `HoverChanged`, and `SelectionChanged`
events fire at most once each, after the removal notifications. `remove(id)`
and `clear()` use this same path. Listeners doing expensive reconciliation
should not repeat it for every `OverlayRemoved` notification.

`setSelected` updates only added/removed members and emits one event when
membership changes. Reordering an unchanged set is a no-op. Surviving IDs keep
their existing order; additions follow in request order. Type-filtered changes
preserve selection in other overlay families. These manager improvements apply
to all overlays, but tools such as Box/Rectangle still own additional local
bookkeeping: continue using those tools' deletion APIs for their objects.

The overlay base class is intentionally small. Custom overlays inherit from
`matlabx.ui.axes.ImageAxesOverlay`, own their graphics handles, implement
`updateGeometry` and `updateAppearance`, and call `registerGraphics` for
hit-test ownership and manager lookup.

### Application-Owned Axes Tools

Applications can contribute toolbar buttons, hotkeys, context menus, and routed
interaction through an `ImageAxesTool` subclass outside MATLABX's built-in
`matlabx.ui.axes.tools.image` package:

```matlab
tool = myapp.ui.axes.tools.CustomTool(viewer);
viewer.installTool(tool);
viewer.uninstallTool(tool); % Removes UI/bindings; tool remains alive.
viewer.installTool(tool);   % Reinstall the same object.
```

The tool must be a valid scalar `matlabx.ui.axes.ImageAxesTool` constructed for
that viewer. Its `Name` must be a MATLAB identifier unique among installed tools.
Repeated installation of the same instance is a no-op; a different instance
with the same installed name is rejected. Tools cannot transfer between hosts.
`viewer.getInstalledTool("CustomTool")` returns the installed object or empty.
Uninstallation also accepts the name.

Use the existing `onInstall`, `onUninstall`, `onEnabled`, `onDisabled`, and
`contributeContextMenu` hooks. Give menu contributions `Owner=tool` so MATLABX
can remove them. Uninstallation disables the tool before removing its hotkeys,
menus, and toolbar button, then calls `onUninstall`. Deleting the tool also
unregisters it. Host teardown uninstalls tools while host graphics still exist;
application-owned instances survive and should be deleted by their application.
They remain bound to their original host.

Set `ContributeToolbar=false` or `ContributeContextMenu=false` before
installation to suppress either UI contribution independently. A tool with both
set to `false` still installs normally and retains its hotkeys, lifecycle hooks,
callbacks, and event routing. These settings are read during installation;
uninstall and reinstall to apply a changed setting.

Built-in name-based loading and installation are unchanged. Built-ins created
by `loadTools` remain manager-owned and are deleted when unloaded or when their
host is destroyed. Supplied instances are never added to that owning registry.

`Viewport` is also a linkable ImageAxes state:

```matlab
viewer1.addLink(viewer2,{'C','Z','T','Viewport'});
```

It synchronizes the image-space viewport center, zoom factor, and
`ZoomEnabled` atomically in both directions. When a linked viewer has an
installed Zoom tool, its enabled state and toolbar value remain consistent with
the displayed viewport. `FollowCursorEnabled` is part of the same linked state,
so locking the view in one viewer also locks every linked peer at that region.

### Passive Application Overlays

Applications can mount derived graphics without adding interactive overlay types.
Subclass `matlabx.ui.axes.ImageAxesOverlayContent` and implement just
`attach(parent,context)` and `detach()`:

```matlab
field = MyOrientationField(); % Application-defined content class.
mount = viewer.mountOverlay(field);
field.setData(...);          % Application-defined data API.
mount.Visible = false;
mount.remove();              % Detach; field remains reusable.
```

`attach` receives a dedicated `hggroup` and a struct containing `context.Host`.
Create or reparent primitives beneath that group with `HitTest="off"` and
`PickableParts="none"`. Coordinates are image axes coordinates, so graphics
follow zoom and pan automatically. The application updates its own content
when image data or view-dependent quantities change; there are no context
notifications in this initial API.

`detach` must tolerate repeated calls and partial attachment. It should delete
primitives or set their `Parent=[]` to preserve them for reuse. The mount deletes
its group afterwards. The application owns the content and is responsible for
finally disposing of any retained primitives when deleting the content.

`viewer.unmountOverlay(field)` and deleting the mount also detach content.
Deleting a viewer detaches content before its axes are destroyed. Mounting on
the same viewer returns the existing mount; mounting on another viewer removes
the old mount and creates a new one. Deleting content removes its mount.
Use the viewer methods to mount/unmount rather than calling lifecycle hooks
directly. Failed attachment cleans up the relationship and rethrows the error.

Mounted graphics sit above the image and below interactive overlays. They
remain independent of `OverlaysVisible`, which controls only overlays registered
with `ImageAxesOverlayManager`. Each application mount is controlled by its own
`mount.Visible` setting and does not participate in selection, tools, or event
routing.

## Transferable Plot Content

`matlabx.ui.axes.PlotAxes` is a stable UI host, similar to `ImageAxes` in its
separation of host and content. The host owns its layout and Cartesian UIAxes;
renderers own their data, style, and graphics. Applications supply normalized
values rather than passing model or settings objects into the plotting layer.

```matlab
fig = uifigure;
grid = uigridlayout(fig,[1 2]);
hostA = matlabx.ui.axes.PlotAxes(grid);
hostB = matlabx.ui.axes.PlotAxes(grid);

renderer = matlabx.ui.axes.plot.ScatterRenderer();
data = matlabx.ui.axes.plot.ScatterData( ...
    XData={[1 2 3]}, YData={[2 4 3]}, ...
    SeriesNames="Samples", CData={[0.2 0.5 0.8]});
style = matlabx.ui.axes.plot.ScatterStyle( ...
    Title="Measurements", XLabel="X", YLabel="Y", LegendVisible=true);
renderer.update(data,style);
hostA.mount(renderer);
hostB.mount(renderer);              % Same renderer and primitives; hosts stay put
```

Renderers expose read-only `Data` and `Style` properties and methods
`setData(data)`, `setStyle(style)`, `update(data,style)`, and `refresh()`.
`update` validates both values before assigning them and refreshes once.
Detached renderers retain their values; rendering resumes when mounted.

`ScatterData` contains X/Y cell arrays, `SeriesNames`, and `CData`.
`ViolinData` contains a `Values` cell array, `SeriesNames`, and `CData`.
Each cell is one logical group, with numeric vectors normalized to rows and
one name/color entry required per group. Colors can be scalar, an RGB triplet,
a point-aligned scalar vector, or an N-by-3 RGB array. As with MATLAB scatter,
a three-element color vector is interpreted as RGB. Data values have private
setters; construct a new value to change them. Style classes are ordinary value
objects containing labels, colors, marker/hull/violin options, and visibility.
They have no persistence, settings events, or application dependencies.

`PlotContent` provides the shared attach/detach lifecycle. `host.clear()` hides
and detaches content without destroying it. Detaching sets the owned primitives'
parents to `[]`, so they do not affect another renderer's limits and survive
closure of their former figure. The application owns renderer lifetime and
should call `delete(renderer)` when finished; this also clears its host.
Legends/proxies are recreated for the active axes. Host/content identities stay
synchronized whether you use `mount`/`clear` or `attach`/`detach`.

Before mounting different content, the host explicitly resets axes presentation
(ticks, labels, scales, limits, aspect ratios, grids, view, legends, and colorbars).
It never uses `cla reset` or reparents a ComponentContainer. Renderer Style
supplies background/foreground colors through the host's presentation properties.
`PlotAxes` has its own `PlotAxesTool` lifecycle, toolbar, hotkey registry, and
configurable context menu. Built-ins live in `matlabx.ui.axes.tools.plot`, while
application tools can be installed as objects:

```matlab
host.Tools = ["Export","CopyGraphics"];
host.ContextMenuItems = ["Display","AxesProperties","ResetView","Status"];
host.installTool(myapp.ui.axes.CustomPlotTool(host));
```

`Export` writes PDF/SVG vector graphics or PNG/TIFF raster graphics according
to the selected filename. `CopyGraphics` places vector graphics on the system
clipboard. Both contribute toolbar buttons and owner-scoped context-menu
commands. Hub events pass through installed plot tools before unconsumed events
reach the mounted renderer.

#### Shared axes appearance and view

Open **Axes Properties…** from the plot context menu, or call
`host.openAxesProperties()`. The dialog groups typography and visibility
under **Appearance**, stroke width and tick settings under **Ticks and Lines**,
and axis ranges under **Limits**. It shows controls supported by the mounted
plot. For example, Violin keeps its data-defined category ticks on the X axis,
and Scatter provides a legend visibility setting. Renderer styles still
provide chart-specific defaults, including marker and outline styling.
The PlotAxes export dialog uses the same tabs for temporary changes to the
export copy and adds a tab for file options.
Axes Properties previews edits on the live plot. Apply keeps them, while
Cancel or closing the window restores the opening state. Disabled limit
fields show the effective limits in both dialogs.
Both dialogs have **Restore defaults**, which uses renderer defaults where
supplied and host defaults for the other supported settings. **Revert changes**
restores the complete opening state. These
actions keep the dialog open. Export settings affect the copy, and restoring
plot defaults leaves the export dimensions, format, and resolution in place.

Set host typography, grid, box, and ruler styling directly on `PlotAxes`.
Use `setAxesView` for view overrides that survive renderer refreshes and stay
with the host when content is transferred.

```matlab
host.FontUnits = "points";
host.FontSize = 10;
host.GridVisible = "on";
host.AxisLineWidth = 0.75;           % Points
host.TickLength = [0.015 0.025];     % Fractions of axes size for 2-D and 3-D
host.TickDirection = "out";          % "in", "out", "both", or "none"
host.BackgroundColorOverride = [0.95 0.95 0.95];
host.AxesColorOverride = "none";      % Transparent plotting area
host.ForegroundColorOverride = [0.15 0.15 0.15];
host.setAxesView(XLim=[0 10], YLim="auto", XTickInterval=2);
host.setAxesView(LegendVisible="off");  % For a plot that supports legends
host.setAxesView(XLim=[], XTickInterval=[], LegendVisible="default");
```

Set a color override to `[]` to restore the renderer or host color. The
background color covers the plot container, the axes color covers the data
area, and the foreground applies to axes rulers and annotations.

Omitted options keep their previous values. A two-element limit fixes that
range. **Auto** uses MATLAB's automatic limits or a renderer's automatic
framing. **Plot default** (`[]` in the API) delegates to the renderer's
configured limits, including existing Scatter and Violin style values.
Tick intervals are positive distances in data units for linear axes and are
anchored at zero. Use `"auto"` for MATLAB tick placement or `[]` to restore
plot-defined ticks. The dialogs show Auto and Manual modes for ranges and
tick spacing, and a checkbox for legend visibility. Canvas background is
under Export Options.
Legend visibility
accepts `"on"`, `"off"`, or `"default"`. Read the current overrides from
`host.AxesView` and the displayed limits from `host.Axes.XLim` and
`host.Axes.YLim`.

For content that uses `yyaxis`, `YLim` always configures the left ruler and
`RightYLim` configures the right ruler. Both accept a fixed range, `"auto"`,
or `[]` to inherit. Read the displayed limits from
`host.Axes.YAxis(1).Limits` and `host.Axes.YAxis(2).Limits`.
`LeftYColor` and `RightYColor` accept RGB triples or `[]` for the renderer's
color. The Axes Properties and export dialogs expose these settings for
dual-Y content, with shared typography and grid controls.

Apps can save one complete settings snapshot per plot type and restore it
after mounting that plot on any host:

```matlab
settings = host.getAxesSettings();
serialized = jsonencode(settings);
otherHost.mount(renderer);
otherHost.applyAxesSettings(jsondecode(serialized));
```

The snapshot stores requested view modes and appearance overrides. It contains
plain values suitable for serialization. The displayed range of a zoomed or
automatically framed plot is independent of the stored view settings.
Restoring a snapshot replaces prior settings and clears controls the mounted
renderer does not support.

Save the complete field set returned by `getAxesSettings()`, including every
field in `AxesView`. Existing single-Y snapshots that predate the dual-Y
fields still load, with the missing fields set to inherited defaults. Apps
should plan to migrate older snapshots to the exact field set returned by the
installed MATLABX version. A future release may require an exact match.

Listen to `AxesPropertiesCommitted` to save settings after the user clicks
**Apply** in the native dialog. The source is the `PlotAxes` host, whose
`Content` identifies the mounted plot. The event data's read-only `Settings`
property contains the accepted snapshot. Live editing and programmatic
`applyAxesSettings` calls leave the event silent.

New renderers should implement the protected `PlotContent.refreshGraphics`
method. The inherited `refresh` calls it and then applies the host's view.
Use `axesCapabilities()` to customize which controls a renderer exposes.
Start with `PlotAxes.cartesianAxesCapabilities()` and omit tokens that do
not apply. For example, a polar chart drawn on Cartesian axes can return
`"Typography"` to expose typography alone. Override
`automaticAxesLimits(axisName)` to return renderer-defined automatic bounds,
or return `[]` for MATLAB automatic limits. For legend-aware renderers, declare
`"Legend"` and use `host.resolveLegendVisibility(default)` when constructing
the chart's legend. Existing renderers that override `refresh` directly may
call `host.applyAxesView()` after applying their defaults.
Implement `axesViewDefaults()` to expose configured limits, tick intervals,
and legend visibility. Omitted fields use automatic limits, automatic tick
spacing, or a hidden legend when the user restores defaults. Renderer
capabilities determine which controls are available.

Dual-Y renderers should attach their graphics to the intended `yyaxis` side
and detach the graphics they own when leaving a host. They can supply the
default ruler colors by overriding `yAxisDefaultColors()` and returning a
2-by-3 RGB array in left, right order. The host's default color order is used
when the hook returns empty.

Low-level `matlabx.ui.axes.plot.Scatter` and `Violin` each own one logical dataset
and several graphics primitives. `setParent(axes)` moves every owned primitive;
`setParent([])` detaches them. Violin density estimation uses `ksdensity` from
Statistics and Machine Learning Toolbox. Rendering algorithms otherwise follow
the original prototype, including mean ± standard deviation error bars.

Try both renderers and transfer their content interactively:

```matlab
[hosts,renderers,fig] = matlabx.ui.axes.PlotAxes.demo();
hosts.Second.mount(renderers.Scatter); % Displaces, but retains, Violin
hosts.First.mount(renderers.Violin);
```

## Reusable Components And Apps

matlabx includes smaller UI pieces that are useful outside `ImageAxes`.

`matlabx.ui.control.Slider` supports both range and scalar slider behavior. It
can show or hide edit fields at construction time:

```matlab
fig = uifigure;
g = uigridlayout(fig, [1 1]);

s = matlabx.ui.control.Slider(g, ...
    "Title", "Intensity", ...
    "Limits", [0 255], ...
    "Value", [20 180], ...
    "ShowFill", "on");
```

Create a simple one-thumb slider without edit fields:

```matlab
s = matlabx.ui.control.Slider(g, ...
    "ValueMode", "scalar", ...
    "ShowEditFields", "off", ...
    "ShowFill", "on", ...
    "Limits", [0 100], ...
    "Value", 40);
```

Useful general apps and dialogs include:

- `matlabx.app.quickshow`: quick image inspection with an `ImageAxes`
- `matlabx.app.Viewer5D`: viewer app for `Image5D` images
- `matlabx.app.ParamsDialog`: quick parameter editing from structs/settings
- `matlabx.app.ColormapSelector`: colormap picker backed by the registry
- `matlabx.app.TextWindow`: reusable formatted text/status window
- `matlabx.app.SliderGroupDialog`: grouped slider dialog used by display
  limits controls

## Cached SVG Icons

Generate a transparent circle icon for UI components such as tree nodes:

```matlab
node.Icon = matlabx.ui.icon.get( ...
    Shape="circle", Color=[0 0.4470 0.7410], Size=16);
```

`Color` is an RGB triplet in `[0,1]`, rounded to eight-bit RGB. `Size` is a
positive integer specifying the square SVG canvas size. The filled circle
has no border and occupies 75 percent of the canvas diameter.

Identical rendering options reuse an SVG beneath
`fullfile(prefdir,'matlabx','cache','icons')`. Missing files are regenerated
on the next call, so the cache can be deleted. Store colors and other icon
options in application data; generated paths are disposable runtime values.
Currently, only `Shape="circle"` is supported.

Encode or decode icon styles without reading or writing files:

```matlab
name = matlabx.ui.icon.encode(Color=[0 0.4470 0.7410], Size=16);
% "v1-circle-0072BD-16.svg"
style = matlabx.ui.icon.decode(name);
file = matlabx.ui.icon.get(name); % Regenerate in the local cache if missing.
```

`decode` returns a struct with `Shape`, `Color`, and `Size`; `Color` contains
quantized eight-bit RGB values divided by 255. Both `decode` and the encoded
form of `get` accept a full path but use only its basename, including for
paths from another platform. They do not read the supplied file. Names use
uppercase hexadecimal colors and canonical positive integer sizes. Malformed
names, unsupported versions, and unsupported shapes raise errors.

Storing styles remains convenient for editing. Encoded basenames can also be
stored as versioned icon descriptions; absolute cache paths are not portable.
The encoded form of `get` does not accept additional style overrides.


## Colormaps And Colors

`matlabx.colors.maps.Registry` discovers bundled colormaps and exposes a common
lookup API. File-backed maps live under `assets/colormaps/<Category>/*.mat`.
The `MATLAB` category is generated at runtime from the user's installed MATLAB
built-in colormap functions; matlabx does not redistribute MathWorks colormap
data.

List categories and maps:

```matlab
cats = matlabx.colors.maps.Registry.categories();
names = matlabx.colors.maps.Registry.names("Brewer");
allNames = matlabx.colors.maps.Registry.names();
```

Load a map:

```matlab
M = matlabx.colors.maps.Registry.map("Viridis", "Matplotlib");
M = matlabx.colors.maps.Registry.map("parula", "MATLAB");
```

Use the registry with `ImageAxes`:

```matlab
ax.setComponentColormap( ...
    matlabx.colors.maps.Registry.map("Inferno", "Matplotlib"));
```

If a colormap name is unique across categories, one-argument lookup is allowed.
If not, specify the category:

```matlab
obj = matlabx.colors.maps.Registry.get("Fire", "Fiji");
```

Third-party colormap attributions are documented in [NOTICE](NOTICE). The
`Colors` and `Custom` categories are matlabx-authored maps.

### Discrete color palettes

`matlabx.colors.palettes.Registry` exposes ordered RGB swatches for categorical
colors. Use `categories()` and `names()` to discover palettes, `get()` to access
a palette's metadata, or `colors()` to retrieve its RGB rows directly.

```matlab
colors = matlabx.colors.palettes.Registry.colors("Set2", "ColorBrewer");
palette = matlabx.colors.palettes.Registry.get("Distinguishable");
colors = palette.getColors();
```

The `MATLAB` category uses the installed version's `orderedcolors` function.
Specify a category when a name appears in more than one. To add a file-backed
palette, place a MAT-file containing an N-by-3 RGB array named `Colors` in
`assets/palettes/<Category>/` and call the registry's `refresh()`.

## UI Themes

Use `matlabx.ui.themes.Registry.catalog()` to populate a theme menu with the
display names and stable IDs. Save the ID in app settings and resolve it when
opening a window. The catalog includes Dark, Light, Midnight, Ember, Forest,
and Aubergine.

```matlab
theme = matlabx.ui.themes.Registry.get("forest");
matlabx.ui.themes.applyControls(fig,theme);
sidebar.BackgroundColor = theme.Colors.RaisedSurfaceColor;
header.BackgroundColor = theme.Colors.HeaderBackgroundColor;
primaryButton.BackgroundColor = theme.Colors.AccentColor;
primaryButton.FontColor = theme.Colors.AccentTextColor;
```

`applyControls` styles native controls and supported MATLABX components in
place. Pass a figure to apply the native MATLAB theme and window background.
Assign the surface roles to the app's own layout containers where needed.
Apply the theme again after building new controls or changing the selected
theme.

For custom appearance, save the base theme ID and a struct containing only
the overrides. Pass those values to `Registry.get(themeID,overrides)`.
Overrides use fields from `theme.Colors` and can also specify `MATLABTheme`
or `FontSize` for supported controls.

Associate a theme with an app figure so MATLABX windows opened from it inherit
the same theme. Use `Owner` for a shared dialog or viewer, and use `Theme` to
override the inheritance for a particular window.

```matlab
selection = struct("ID","forest","Overrides",struct("BorderColor",[.3 .4 .3]));
matlabx.ui.themes.associate(fig,selection);
matlabx.app.TextWindow(Title="Report",Owner=fig);
matlabx.app.TextWindow(Title="Light report",Owner=fig,Theme="light");
```

The association stores the resolved theme on that figure. Use
`applyControls` separately to restyle an app-owned subtree. Axes tools pass
their figure as the owner when opening shared dialogs.

For standalone MATLABX windows, use
`matlabx.ui.themes.setDefault("forest")` to save a fallback in
`matlabx.Settings.UI("WindowTheme")`. An
optional second argument supplies overrides. `setDefault("")` clears the
preference. Explicit themes and owner themes take precedence over this setting.

## Logging

For simple app and library messages, use the static facade:

```matlab
matlabx.Log.INFO("Opening viewer")
matlabx.Log.WARN("Using fallback colormap")
matlabx.Log.EXCEPTION(ME)
```

The facade owns a session logger and applies a `matlabx.config.Logging` policy.
The logger stores structured entries in memory and can write to command-window,
UI, and file sinks.

Configure policy:

```matlab
matlabx.Log.configure("Level", "INFO", "Detail", "normal")
matlabx.Log.configure("CommandWindowLevel", "INFO", ...
    "FileLevel", "DEBUG", ...
    "FileDetail", "debug")
matlabx.Log.configure("SourceDetail", "full")
```

`Level` is the minimum emitted level: `DEBUG`, `INFO`, `WARN`, or `ERROR`.
`Detail` controls formatted output only; structured entries retain full data.
`SourceDetail` controls compact versus full auto-detected source names.
`ShowDebugOutput` remains for older settings, but new code should use
`Level="DEBUG"`.

Get the underlying logger when needed:

```matlab
log = matlabx.Log.get();
log.setFileSink(fullfile(tempdir, "matlabx.log"), true);
log.setUISink(@(lines) disp(strjoin(lines, newline)), true);
```

Export stored entries:

```matlab
T = matlabx.Log.asTable();
lines = matlabx.Log.exportText();
```

An app can create its own facade over `matlabx.logging.Logger` while still
using the same policy object. The usual pattern is:

1. Keep app preferences/settings in the app.
2. Build or load a `matlabx.config.Logging` object from those preferences.
3. Call `logger.configure(config)`.
4. Expose app-specific convenience methods such as `MyApp.Log.INFO(...)`.

That keeps the app-level facade thin while leaving filtering, formatting,
structured entries, and sink behavior in `matlabx.logging.Logger`.

## Settings, Machine State, And UI Calibration

User settings are managed by `matlabx.config.Settings` and saved as JSON:

```matlab
settings = matlabx.config.Settings.get();
settings.UI.WindowTheme = struct("ID","forest","Overrides",struct());
matlabx.config.Settings.saveActive();
```

For everyday use, the `matlabx.Settings` facade provides one-line get/set
helpers:

```matlab
settings = matlabx.Settings.get();

level = matlabx.Settings.Logging("Level");
matlabx.Settings.Logging("Level", "DEBUG");
matlabx.Settings.Logging("Detail", "verbose");

theme = matlabx.Settings.UI("WindowTheme");

matlabx.Settings.save();
```

Print current settings:

```matlab
matlabx.Settings.print()
matlabx.Settings.print("Logging")
```

Machine-local state is for computer-specific values such as calibration:

```matlab
matlabx.config.MachineState.set('LastDataFolder', pwd)
folder = matlabx.config.MachineState.get('LastDataFolder', pwd);
matlabx.config.MachineState.print()
```

Some MATLAB UI measurements vary by platform, display scaling, and release.
matlabx stores machine-local calibration data so app sizing and placement can
be more predictable.

Run calibration manually with:

```matlab
matlabx.setup.uiCalibration()
```

For common values and measurements, use the `matlabx.UICal` facade:

```matlab
ppi = matlabx.UICal.pixelsPerInch();
px = matlabx.UICal.pt2px(12);
h = matlabx.UICal.panelChromeHeight(14, "FontUnits", "pixels");

matlabx.UICal.print()
```

Cached calibration is checked against the current MATLAB version, display
scale, and monitor geometry. If the display setup changes, matlabx will
recalibrate automatically when needed. You can force it with:

```matlab
matlabx.UICal.recalibrate()
```

## Image Analysis Utilities

matlabx includes early but useful image-analysis helpers. This area will grow
as analysis needs evolve.

Point detection:

```matlab
[points, info] = matlabx.image.measure.detectPoints(I, ...
    "Method", "log", ...
    "Sigma", 1.5, ...
    "MinDistance", 3);
```

Supported methods include:

- `"regionalMaxima"`: reconstruction/open-close puncta detector implemented by
  `detectPuncta`
- `"extendedMaxima"`: `imextendedmax`-based detector with an `H` prominence
  threshold
- `"surf"`: SURF feature detector wrapper around `detectSURFFeatures`
- `"log"`: Laplacian-of-Gaussian blob response plus local maxima
- `"dog"`: Difference-of-Gaussians blob response plus local maxima

Method-specific helpers are available when a direct call is clearer:

```matlab
points = matlabx.image.measure.detectPuncta(I, "DiskRadius", 2);
points = matlabx.image.measure.detectLogPuncta(I, "Sigma", 1.5);
points = matlabx.image.measure.detectDogPuncta(I, "Sigma1", 1, "Sigma2", 2);
points = matlabx.image.measure.detectExtendedMaximaPuncta(I, "H", 0.05);
points = matlabx.image.measure.detectSurfPoints(I, "MetricThreshold", 50);
```

Lower-level processing helpers include:

```matlab
Rlog = matlabx.image.process.laplacianOfGaussian(I, "Sigma", 1.5);
Rdog = matlabx.image.process.differenceOfGaussians(I, "Sigma1", 1, "Sigma2", 2);
[points, mask, values] = matlabx.image.measure.findLocalMaxima(Rlog);
```

Point clustering is available through `matlabx.analysis.cluster.PointClusters`,
but should be treated as an evolving analysis model rather than a settled core
API:

```matlab
C = matlabx.analysis.cluster.PointClusters(points, ...
    "ClusterMethod", "dbscan", ...
    "MinPointsPerCluster", 5);

metrics = C.exportClusterMetrics();
```

The early tuning app wires point detection, clustering, overlays, and metrics
together:

```matlab
app = matlabx.app.PointClusterTuner(I);
```

## Tips

- Prefer package-qualified names in library code, for example
  `matlabx.ui.axes.ImageAxes`.
- Prefer `ImageData` over `CData` in new `ImageAxes` code. `CData` remains a
  convenience input for raw MATLAB image arrays.
- Use `matlabx.app.quickshow` for fast inspection and
  `matlabx.app.Viewer5D` when working with `Image5D`.
- Use `matlabx.keyboard.hotkey` for tool hotkey declarations and compare
  against normalized `HubEvent.Hotkey` or `HubEvent.MouseChord`.
- Use `FigureEventHub` and `CommandRouter` when an app needs coordinated
  figure-level mouse/key behavior.
- Use `matlabx.config.Settings` for user preferences and
  `matlabx.config.MachineState` for machine-specific cached state.
- Use `matlabx.struct.prettyPrint(S, "StringArrayStyle", "lines")` for
  readable status/help structs that contain string arrays.

## Roadmap

Near-term directions include:

- Continued maturation of `ImageAxes`, overlays, and first-party tools
- A clearer public pattern and examples for custom overlay subclasses
- Tool-contributed context menus and help docs with less hardcoding over time
- More custom UI containers, controls, and layout managers
- A customizable data-plotting axes component with the same pluggable tool
  model as `ImageAxes`
- More example apps built from the reusable UI pieces
- More image-analysis functions for processing, measurement, masks, ROIs, and
  workflows around `Image5D`
- Continued point-detection and clustering work as downstream analysis needs
  become clearer
- Serialization/restoration of `ImageAxes` view and display state
- More polish around setup, documentation, demos, and compatibility checks
