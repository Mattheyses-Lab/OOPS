# MATLABX HTML workspace

The workspace components run in a single MATLAB `uihtml` document. MATLAB owns
files, project state, analysis, and source pixels. JavaScript owns layout, pointer
interaction, and rendering. The image viewer demo connects these layers using sample
plot data and a real MATLAB image loader.

```matlab
fig = matlabx.ui.html.demos.imageViewerDemo();
fig = matlabx.ui.html.demos.imageViewerDemo("data.tif",Theme="midnight");
```

The default demo lists bundled MATLAB sample images and opens `rice.png`
with a threshold mask enabled.
Toggle it with the mask toolbar button or the viewport's **View** submenu
to compare masked and unmasked copy and export.
For file-backed images, the demo title uses the bit depth reported by
`imfinfo` or Bio-Formats. Bio-Formats exposes its per-sample precision as
`Image5D.CoreMetadata.BitsPerSample`. The decoded MATLAB class remains in
Properties.
Use **Settings → Themes** to preview registry palettes in the demo and
**Startup appearance** to restore the original palette.
Run `matlabx.ui.html.demos.themeDemo()` for labeled theme samples and a
sidebar with live color and transparency controls for every role.
Shared text, search, and number fields use the same border geometry in
every appearance. Themes supply the field colors.
HTML theme roles accept RGB triples or `"transparent"`. For example,
`matlabx.ui.themes.Registry.get("midnight",struct("ButtonBackgroundColor","transparent"))`
uses transparent HTML buttons. `theme.HTMLColors` preserves transparency.
`theme.Colors` supplies native RGB fallbacks based on the theme's light or
dark MATLAB appearance.
`ActiveIconColor` controls icon tint on pressed buttons and selected rail icons. It defaults to
`AccentColor` in all built-in presets. Override it independently to tune
active icons without changing the focus or primary button accent.
`IconColor` styles ordinary button icons.
`MutedIconColor` styles unselected rail icons. These roles fall back to
the control foreground and muted text settings when omitted.
Regular buttons use `ButtonBackgroundColor`. Buttons with `aria-pressed`
use `ToggleButtonOffBackgroundColor` (transparent by default) and
`ToggleButtonOnBackgroundColor` (inherits the resolved button background by
default). Side rail buttons use those backgrounds based on `aria-expanded`.
Menubar items, menu rows, and popup actions show their surrounding surface
at rest and retain hover feedback.
Use `flush-accordion` on a sidebar or its direct accordion wrapper to opt
into flush sections with divider borders.

## Load the shared components

Call `dispose()` before removing a dropdown, color picker, viewport, or
plot host from the DOM. Disposal is terminal and safe to call twice.
Use the dropdown's `close()` to dismiss its popup while keeping the control
available, and use `refresh()` after changing its backing select.
`createHTMLColorPicker(input, popupHost?)` returns `{trigger, dispose}`.
Its popup defaults to the input's enclosing dialog or the document body.
Set `trigger.disabled` when the app needs to disable the picker.

Pass trusted app markup and source to `matlabx.ui.html.document`. Markup is a
complete HTML document with closing `</head>` and `</body>` tags. Supply the
app's `setup(htmlComponent)` function through `Scripts` and keep application
data in `uihtml.Data` or named events. The document function embeds MATLABX
styles, scripts, and the shared HTML icon catalog. `IncludePlotly=true` adds the local,
MIT-licensed Plotly.js Basic bundle. It requires no CDN.

Find the source SVGs under `assets/icons/html`. Call
`setHTMLIcon(slot, "histogram")` to place a catalog icon in an element.
Use the `toolbar-` prefix for the `matlabx-toolbar` subfolder, for example
`setHTMLIcon(slot, "toolbar-pan")`. Icons inherit the surrounding text color.

```matlab
source = matlabx.ui.html.document(markup,Styles=appCSS,Scripts=appJS, ...
    IncludePlotly=true,Theme="midnight");
component = uihtml(parent,HTMLSource=source,HTMLEventReceivedFcn=@onUIEvent);
```

All JavaScript factories are available to the app's script in that document.
Mount each component once and update it through its API. Components share
the lifetime of their `uihtml` document. Use the demo as a reference for assembling a full workspace.

## App shell

`createAppShell(root, panes, options)` binds an app-authored header, workspace,
and rails. `panes` is an array of elements already mounted under `.views`.
The layout picker is an empty `.layout-controls` element. Inside `.workspace`,
each side can have a `[data-rail="left"]` or `[data-rail="right"]` element, a
matching `[data-resize-side]` separator, and sidebar elements. Rail buttons
use `aria-controls` to name a sidebar ID, and `aria-expanded="true"` opens an
initial panel. Use `.left-panel` and `.right-panel` for sidebar sizing.

- `shell.setLayout(id)` applies the layout. Call it once after construction.
  `htmlShellLayouts()` lists the 12 standard presets and their IDs. The shell
  offers the presets supported by the supplied pane count.
- To define custom presets, pass `options.layouts` as
  `{id, label, tiles}` records. `tiles` is a rectangular matrix of one-based
  pane IDs. Repeated IDs must describe a rectangle. For example,
  `[[1,1,2,3],[1,1,4,5]]` gives a single left pane and four right panes.
  Supply app content separately so a preset can set both layout and content.
- `onLayoutChange({id, visible, revealed})` runs after visibility is updated.
  Pane IDs stay stable and hidden panes keep their state. Use `visible` to
  decide which renderers to refresh and which panes are eligible for linking.
- `shell.sidebars.left/right` expose `activate(panelID)`, `setVisible(panelID,
  visible)`, `setWidth(px)`, and read-only `width`. Pass a null ID to close.
  Hiding an open rail item closes its sidebar and retains the width. Opening
  a different panel on the same side uses that side's remembered width.
  The default bounds are 180–440 CSS px, with 235 px left and 240 px right.
  Override through `options.sidebars.left/right` using `width`, `minimum`,
  and `maximum`.

The shell leaves command handlers, pane contents, log records, and sidebar
controls to the app. The demo's HTML shows the expected DOM structure.

### Menubar

Provide an empty `.menu-bar` element and pass
`options.menuBar = { menus, onCommand, label }` to `createAppShell`. Each
menu or command has a unique `id` and a `label`. An `items` array creates a
submenu at any level. A leaf calls `onCommand(id)`. Set `enabled`, `visible`,
and optional boolean `checked` on the definitions or update them with
`shell.menuBar.setItem(id, patch)`. The app owns checked state and may clear
the check indicator by setting `checked: null`. Call `shell.menuBar.close()`
to dismiss all menus. Use `createAppMenuBar(element, options)` to mount a
menubar independently.
Use `{separator: true}` in any menu's `items` array, including submenus.
Dividers have no command ID. Keyboard navigation skips them, and the menu
keeps one divider between visible items even after `setItem` changes visibility.

Nested menus open on hover and also support click or touch. The menu supports
arrow keys, Home, End, Enter, Space, Escape, and dismissal when focus or the
pointer action moves outside the bar. The demo uses
**File → Export → Save Image As…** to exercise a nested command.

## Image viewport

Set `lockViewAspectRatio: true` in the viewport options to keep the visible
area at the source image's aspect ratio while zoomed. The viewport centers
that area in the pane. Panning, Copy, and **Visible area only** export use
the same bounds. Apps can call `setLockViewAspectRatio(enabled)` and read
`viewport.lockViewAspectRatio`. Users can toggle **Lock viewport aspect
ratio** in the viewport's **View** submenu.

For browser-side contrast and LUT updates, load a scalar plane once using
`viewport.showScalarPlane({sourceSize, samples, sampleType, limits, lut?, ...frame})`.
`sourceSize` is `[width, height]`. From MATLAB, use
`matlabx.ui.html.encodeScalarPlane(plane)` to create the transport fields
and add `limits` and frame metadata such as `file`, `name`, `indices`, and
`calibration`. The helper supports `uint8`, `uint16`, `int16`, `single`,
and `double`. JavaScript callers can also pass the corresponding typed array
in row-major order. The viewport retains that array until the next frame.

`viewport.setScalarDisplay({limits?, lut?})` updates either display setting
using the cached samples. Limits are a finite increasing pair. A LUT is an
array of RGB rows with values from 0 to 1. Omit it for grayscale on load;
use `lut: null` to restore grayscale on an update. Values outside the limits
map to the end colors, and nonfinite samples render black. The viewport
updates its colorbar and reads pixel values directly from the plane. Keep
navigation, channel settings, and autoscaling policy in the app.

Display updates preserve the view, masks, and overlays. Copy and export
capture the current Canvas raster and preserve SVG overlay geometry.
`showImage` remains the entry point for RGB, composites, and pre-rendered
PNG frames. The `image` getter returns the active image or Canvas element.

### Image5D stack presentation

In `matlabx.ui.html.demos.imageViewerDemo()`, use **Settings → Image rendering**
to switch between **MATLAB PNG**, **Browser direct**, and **Browser progressive**.
Set `RenderingMode="browser-progressive"` when launching to start in that mode.
The footer shows the progressive load and upgrade stages. The browser choices
support scalar planes, opaque RGB, and merged composites. Images with native
alpha continue to use MATLAB PNG.

Create one `createImage5DAdapter({requestBlock, foregroundBusy, onError})`
per app workspace and call `adapter.attach(viewport)` for each pane. Each
handle accepts the following records through `await handle.present(record)`:

| `mode` | Record |
| --- | --- |
| `"matlab-direct"` | `{frame, mask?}` with a MATLAB-rendered PNG. This is the viewer demo's path. |
| `"browser-direct"` | `{frame, mask?, browser:{type, frame}}` where `type` is `"scalar"` or `"rendered"` and the browser frame contains the corresponding viewport samples and render inputs. |
| `"browser-progressive"` | `{frame, mask?, browser, progressive}` with a capped PNG in `frame`, the full `sourceSize`, and browser display parameters and callbacks. |

In progressive mode, provide `progressive.scope` (source ID and revision),
`progressive.key` (the pane's sample set within that revision),
`progressive.identities` (plane names mapped to equivalence IDs or `null`
for pane-local samples), `progressive.request` (bridge routing metadata),
and optionally `progressive.isCurrent()` and `progressive.onUpgrade()`.
Use `progressive.shouldUpgrade()` to defer mounting completed samples
while a full-resolution MATLAB result is pending. `handle.upgrade()`
explicitly mounts a completed transfer, and a browser drag can use it
through `handle.update(parameters)`.
The adapter calls `requestBlock({...request, row, names}, signal)` and
expects a promise resolving to `{planes, nextRow}`. Rows are one-based.
Bind replies to their original requests before resolving them. Resolve with
no planes to end an invalid transfer. The adapter waits 300 ms before
prefetching, yields 8 ms between blocks, and checks foreground activity
before sending each block. It reuses completed equivalent planes only
within the active scope and keeps rendering state pane-local.

On the MATLAB side, use `matlabx.ui.html.image5DSamples(image, [c z t])` or
pass a struct of app-derived planes. `source.encode()` returns direct
records, and `source.block(row,names)` returns one progressive reply using
the requested planes' transport classes and a 256 KiB raw sample budget,
with at least one complete row. Set `Precision` explicitly for derived
planes. `matlabx.ui.html.image5DPreview` supplies the reference nearest-neighbor
geometry for navigation and composite drags (256 px) and scalar drags
(512 px). Keep app-specific quantization, colormaps and PNG encoding in the app.

Use `handle.update(parameters)` for live edits. If it returns false while
loading, request a capped MATLAB preview and submit it through
`handle.preview(frame,mask)`. The latest parameters are retained for the
upgrade, and late capped previews are ignored once the browser has full
samples. A progressive scalar transfer uses the plane name `Scalar` and
`browser.parameters = {limits,lut}`. A rendered transfer uses
`browser.frame = {render,readPixel}` and app-defined `browser.parameters`.
`createImage5DTransformCache()` can reuse unchanged channel transforms
within a renderer mount. Preserve the app's merge arithmetic and use its
single-pixel implementation for hover. Pass a new mask only when it
changes. A same-source upgrade keeps the installed mask and viewport state.

Apps can keep their foreground request queue and supply `foregroundBusy`,
or use `handle.enqueue(job,fetch,receive)` with a stable `job.key`, an
optional `job.live` flag, and `job.isCurrent()`. This queues only the newest
pending request and lets a same-source live reply display while a newer
live edit is queued. `receive(reply,isCurrent)` can recheck the guard after
an await. Invalidate on app-side source switches or when hiding a pane;
dispose the handle when removing its viewport. `adapter.reset()` cancels
transfers and drops the shared cache. The app owns overlays and persistent
display policy.

### Built-in Image5D blends

Pass `blend` to `showRenderedPlanes` in place of `render`. For a stack
adapter, use `browser.type: "rendered"` and set `browser.frame.blend`.
Use the same named plane inputs and parameter record in
`matlabx.ui.html.renderImage5DBlend(blend, planes, parameters)` to get a
uint8 RGB preview for PNG encoding. Sample each plane on the same grid
with `image5DPreview` when making a capped preview.

The MATLAB preview adapter delegates to the standalone functions in
`matlabx.image.compose`. Call those functions directly for array-based
compositing outside the viewport. `blendAdditive` defaults to double
accumulation for existing MATLAB merges. The HTML preview adapter requests
single accumulation to match the browser.

A mapped channel is `{plane, limits?, color?, lut?}`. The color is an
RGB triple in `[0, 1]` and defines a black-to-color ramp. A LUT is an N-by-3
array in `[0, 1]` and takes precedence over color. The default is a grayscale
ramp. Ramps have 256 entries. Mapping uses the nearest row.

| `blend` | Parameters |
| --- | --- |
| `"alpha"` | `{foreground, background, opacity?}` or `{foreground, background, alpha}`. Each layer is a mapped channel or `{rgb: [redPlane, greenPlane, bluePlane], limits?}`. The foreground is composited source-over an opaque background. `alpha` names a plane in `[0, 1]` and takes precedence over constant opacity. Default opacity is 1. |
| `"additive"` | `{channels}` is an ordered list of mapped channels. Contributions accumulate in float32 in list order and clamp at output. |
| `"intensity-weighted"` | `{color, weight: {plane, limits?}}`. The mapped `color` contribution is multiplied by the independently normalized weight. |
| `"hsv"` | `{h, s, v}`, each `{plane, limits?}`. Hue wraps over the normalized unit interval. Saturation and value clamp to it. |
| `"difference"` | `{a, b, limits?, color?, lut?}`. Subtraction and absolute value happen in floating point before mapping the result. |
| `"screen"` | `{channels}` uses the same descriptors as additive. Each component is `1 - prod(1 - RGB)`. |

Limits default to `[0, 1]`. Supply finite limits in increasing order or
equal endpoints for a constant range. Constant ranges and nonfinite
samples normalize to zero. For mapped channels, zero selects the first
LUT entry. A nonfinite difference also maps to zero. RGB output is opaque
and clamps to `[0, 1]` before rounding to uint8.

For example, the browser can reuse decoded planes while display parameters
change:

```js
viewport.showRenderedPlanes({
    sourceKey, sourceSize, planes, blend: "intensity-weighted",
    parameters: {
        color: { plane: "Order", limits: [0, 1], lut },
        weight: { plane: "Intensity", limits: [100, 1200] }
    },
    readPixel: ({ samples }) => samples.Order
});
```

All six modes default to a readout of the original named samples. An
override gets `samples` at the cursor plus the current `parameters`,
one-based `x` and `y`, zero-based `index`, dimensions, and full `planes`.
The browser uses that callback after a progressive upgrade. The PNG
preview continues to use its existing pixel-readout path.

### App-rendered scalar planes

`matlabx.ui.html.demos.renderedPlanesDemo()` blends two synthetic planes with
a slider and includes a mask and vector boundary for copy and export checks.
To supply your own renderer, call `showRenderedPlanes` with:

```js
viewport.showRenderedPlanes({
    sourceKey: "image-1",
    sourceSize: [width, height],
    planes: {
        first: { key: "channel-a", revision: 1, ...encodedPlaneA },
        second: { key: "channel-b", revision: 1, ...encodedPlaneB }
    },
    parameters: { blend: 0.5 },
    render({ planes, parameters, width, height, rgba }) {
        // Fill every RGBA byte in source row order using the app's rendering math.
    },
    readPixel({ planes, parameters, x, y, index }) {
        return `A ${planes.first[index]} · B ${planes.second[index]}`;
    }
});
viewport.setRenderParameters({ blend: 0.75 }, "image-1");
```

Use `encodeScalarPlane` records or typed arrays for samples. Each named
plane has a stable string `key` and a string or integer `revision`.
Within a mounted `sourceKey`, matching keys and revisions reuse their
decoded typed arrays and can omit `samples`. Local arrays are shared with
the renderer and should be treated as read-only. Changing source identity
or dimensions, replacing the rendered source with another input type, or
disposing the viewport releases this cache.

`render` is synchronous and writes into a reused `Uint8ClampedArray`.
`setRenderParameters` replaces the parameter record and coalesces updates
to one render per animation frame. The optional second argument rejects
updates intended for a previous source. Copy and export flush the latest
update before capturing the Canvas, using the normal crop, mask, overlay,
and decoration pipeline. Frame metadata can include `file`, `name`,
`calibration`, and the other viewport fields. With `file` omitted, the
`sourceKey` identifies the image for masks and overlays. The optional
synchronous `readPixel` callback returns the status value supplied by the
app. Its coordinates are one-based and its row-major sample index is
zero-based.

`createImageViewport(parent, onPlaneChange, onPixel, onAction, options)`
mounts the image, toolbar, title, pixel info, decorations, and editable ROIs.
The default toolstrip is above the viewport. It can float over the visible image
via `setToolbarPlacement("overlay")`; use `"docked"` to restore the row.
The toolbar can collapse in either placement. Fit uses smooth scaling and
manual zoom at 200% and above displays pixelated previews.
Viewport and plot toolbars scroll horizontally in narrow panes. The
scrollbar is hidden and edge shadows indicate tools outside the visible strip.

- Pass `options.imageRendering: "pixelated"` to show crisp pixels at every
  zoom, including Fit. Use `"smooth"` to keep interpolation at every zoom
  or `"auto"` for the default switch. Call `setImageRendering(mode)` to
  change this on a mounted viewport without reloading the image.

- `showImage({png, sourceSize, token, file, name, type, channel, channelColor, integer,
  calibration, colorbar})` decodes a base64 PNG. Only `png` is required to
  show an image. `sourceSize` is `[width,height]` in source pixels. Supply it
  if a live preview is subsampled. Use a stable `file` key for editable ROIs
  and a new `token` when source pixel replies must be invalidated.
  Pass an optional CSS `channelColor` to tint the entire top info label
  on either the PNG or scalar-plane path.
  The promise resolves to `"ready"`, `"stale"`, `"empty"`, or `"error"`.
- `updateNavigation([nC,nZ,nT], enabled, [c,z,t])` sets the plane counts and
  current indices. Navigation calls `onPlaneChange([c,z,t], {composite})` with one-based
  indices. Implement coalescing and stale reply rejection at the bridge.
- Call `setCompositeAvailable(true)` for compatible scalar components. The
  context menu, Meta+Shift+M, or `setComposite(enabled)` requests a new frame.
  The app renders the combined plane and returns it through `showImage` with
  `composite: true` and no scalar colorbar. The demo combines components
  additively, each with its own limits and tint or LUT, and keeps the focused
  channel's histogram and pixel values available for inspection.
- `onPixel({token,x,y})` requests one-based source pixels. Reply with
  `showPixel({Token,X,Y,Value})`. Text formatting and native precision stay
  with the app.
- `getView()` returns `{fit,scale,center}` once an image is visible. Scale is
  CSS pixels per source pixel. Center is normalized to the source extent.
  `options.onViewChange` is coalesced per browser animation frame.
  `setView(state)` applies a linked view silently by default. Use an explicit
  coordinate transform when linking crops or resampled images.
- `setLayer(id, svg)` attaches an app-owned SVG behind the editable ROIs,
  with a `0 0 width height` viewBox in source pixel-edge coordinates.
  Update the SVG when the app's data changes. `setLayerVisible(id, visible)`
  toggles it and `setLayer(id, null)` removes it. Passive layers have no
  pointer targets by default. An app can opt individual SVG elements into
  pointer events and own their interactions and IDs. For mask boundaries
  that should respond to the viewport's selection tools, use the separate
  registration API below.
- After loading the source image, call `viewport.roi.setBoundaries(records)`
  with `{id, points, visible?, stroke?}` records in source pixel-edge coordinates.
  An optional CSS `stroke` color overrides the base outline. Hover and
  selection styles take precedence. Updating colors reuses paths for
  matching IDs and preserves their active and selected state.
  Use unique string IDs. Supply `rings` in place of `points` for multiple
  contours or holes, which use even-odd fill. Registering a new list
  replaces the geometry, keeps state for matching IDs, and clears it for
  removed IDs. Loading a different file clears the registrations.
- Boundaries participate in click activation, modifier-click selection,
  marquee, and lasso. `options.onBoundaryStateChange({activeID, selectedIDs})`
  reports user changes, and `viewport.roi.setBoundaryState(state)` applies
  app state silently. `getBoundaryState()` returns the current registered
  state. Hide the collection with `setBoundariesVisible(false)` or an
  individual record with `visible: false`. Hidden boundaries retain their
  state and are excluded from hits and area selection. The built-in tools
  cannot move, resize, or delete registered boundaries.
- `setToolGroupVisible(name, visible)` supports `view`, `pan`, `selection`,
  `drawing`, and `decorations`. The decoration buttons are independent
  toggles and `setToolGroupVisible("decorations", visible)` controls their
  toolbar visibility as a set. `setToolMode(mode)` activates `select`,
  `pan`, `marquee`, `lasso`, `line`, `rect`, `circle`, `polygon`, `point`,
  or `square`. The built-in tools operate on the viewport's editable ROIs.
  `addToolbarButton({label, icon, onClick})`
  adds an app action. Its returned button can be updated at runtime. Pass a
  DOM element for an icon. The app can set its pressed state with
  `aria-pressed`. Custom gestures should use the exposed viewport scroll
  element and coordinate their input with the existing ROI tools.
- `addToolbarGroup({id, label, tools, onSelect})` adds a square tool button
  with a narrow dropdown button to its right, like the built-in groups. Supply an ordered
  list of `{id, label, icon}` tools. Each icon can be a DOM element or short
  text. `onSelect(toolID)` runs on dropdown selection or a primary-button
  click. The primary button repeats the most recently chosen tool.
  The returned group's `update(toolID, pressed)` changes its active
  appearance without running a tool. Use `setToolGroupVisible(id, visible)`
  to show or hide the group.
- `setDecoration` and `setDecorationStyle` control the indicator, colorbar,
  scale bar, and pixel info. A calibration is `{Value, Unit}` per source
  pixel. The action callback handles requests such as properties, metadata,
  display color mode, and pane activation.
- Call `await viewport.setMask(png)` after loading an image to associate a
  base64 alpha PNG at source resolution. In MATLAB, use
  `matlabx.ui.html.encodeMask(logicalMask)` to encode opaque true pixels and
  transparent false pixels. The mask clips only the displayed image and
  stays aligned during zoom, pan, and reduced-resolution preview swaps.
  It is cleared when the file identity or source dimensions change.
  For plane-dependent masks within one file, update the mask when the
  plane changes. Pass null to remove it. The toolbar and image context menu
  toggle the mask, and the app can call `setMaskVisible(visible)` directly.
  User toggles emit `onAction("maskChanged")`. Read `viewport.maskVisible`
  to synchronize linked views without triggering another user event.
- To present a frame and its mask together, call
  `await viewport.showFrame(frame, {type: "png", mask: alphaPNG})`.
  Use `"scalar"` or `"rendered"` with the existing scalar or rendered-plane
  frame records. All three types require `sourceSize: [width, height]`.
  The mask must match those source dimensions even if a PNG preview is
  smaller. Omit `mask` to retain the installed mask for the same source
  identity and dimensions, for example when upgrading a capped preview.
  Pass `mask: null` to remove it explicitly. The mask visibility toggle
  follows the viewport across source changes.
  The promise resolves to `"ready"`, `"stale"` when superseded, or
  `"error"` with a viewport message if preparation fails. The previous
  image and mask remain installed on decode failure. The existing
  `showScalarPlane()` and `showRenderedPlanes()` calls stay synchronous.
- `options.contextActions` and `setContextActions(actions)` accept an array
  of `{label, run, section?, enabled?, visible?}` items or a function that
  returns that array each time the image menu opens. The function and
  `run(context)` receive `{file, indices, composite, boundaryID, imagePoint}`.
  `boundaryID` is the registered boundary under the pointer, or null.
  `imagePoint` uses source pixel-edge coordinates, or null outside the
  image. Use an existing section title to append to it. New sections appear
  after the built-in sections, and the default section is **Actions**.
- Supply `getChannelDisplayMode(context)` to show the app's current
  `"color"` or `"lut"` setting in the **Channel display** flyout. Selecting
  either entry still invokes the viewport's corresponding action callback.
- Pass `hiddenContextActions: ["copy", "view.mask"]` at construction, or call
  `setContextActionVisible(id, visible)` at runtime. This affects only the
  context menu. Hiding a submenu ID hides the entire flyout. A flyout with
  no remaining commands is omitted automatically.
- Add `{separator: true, section: "Overlays"}` between contributed actions
  to create a divider. Use `section: "Image"` for top-level contributions.
  Sections accept their displayed title or built-in ID. An optional `id`
  lets the visibility API address an app-contributed command.

| Viewport submenu ID | Built-in command IDs |
| --- | --- |
| `view` | `view.fit`, `view.actual`, `view.lockAspectRatio`, `view.pan`, `view.toolbarAboveImage`, `view.toolbarOnImage`, `view.mask`, `view.colorbar`, `view.info`, `view.indicator`, `view.scale` |
| `select` | `select.select`, `select.marquee`, `select.lasso` |
| `draw` | `draw.line`, `draw.rect`, `draw.circle`, `draw.polygon`, `draw.point`, `draw.square` |
| `overlays` | `overlays.selectAll`, `overlays.deselectAll`, `overlays.invertSelection`, `overlays.deleteSelected`, `overlays.deleteAll` |
| `channelDisplay` | `channelDisplay.composite`, `channelDisplay.color`, `channelDisplay.lut` |
| Top level | `copy`, `export`, `properties`, `metadata` |

Pass `onAdjustImage(context, dismiss)` to add the **Adjust image** flyout
(ID `adjustImage`) and the matching sliders button in the viewport toolbar.
The toolbar button opens the same panel below the button. Return
`{element, close}`, where `element` is the
interactive panel and `close()` restores app state when the flyout closes.
App-owned footer buttons can call `dismiss()`. The demo mounts its Image
Display editor in this flyout and returns it to the sidebar on close.
Apply keeps the live settings. Cancel and dismissal restore the settings
from before the flyout opened.
- The **Overlays** menu selects or inverts selection for drawn overlays and
  visible registered boundaries. **Deselect all** also clears hidden
  selections. Changes to boundary selection use `onBoundaryStateChange`.
  **Delete selected** and **Delete all** remove viewport-drawn overlays on
  the current image. Apps retain ownership of registered boundaries and can
  supply their own deletion command through `contextActions`.

## Plot host

The plot host also accepts `hiddenContextActions` and exposes
`setContextActionVisible(id, visible)`. Built-in IDs are `copy`, `export`,
`zoom`, `pan`, `select`, `lasso`, `reset`, `toolbarAbovePlot`, and `toolbarOnPlot`. A plot
specification can contribute `{separator: true}` and commands with an
optional `id` in its `contextActions` array.

`createPlotHost(element,{onEvent,onToolbarPlacement})` mounts Plotly in a
sized pane and owns its custom toolbar and context menu. The app supplies
plot specifications through `host.setSource(id, build)`, where `build`
receives `{revision}` and returns Plotly `traces`, `layout`, and optional
`config`.

- Reuse the source ID and call `host.request()` when data or settings
  change. Use the host revision in any explicit per-axis `uirevision`
  so reset restores the configured limits. Include app data and settings
  revisions when a change should discard interactive zoom. Call
  `host.setSource("", undefined)` when unmounting the content from a pane.
- Set `interactions` to a subset of `zoom`, `pan`, `select`, and `lasso`
  supported by the plot. An empty array leaves only Reset. Set
  `interactionRevision` when a settings update should clear a toolbar-selected
  drag mode. Toolbar placement (`docked` or `overlay`) and visibility
  (`show`, `hover`, `hide`) also come from the plot specification. Add
  app-specific entries with `contextActions: [{label,run}]`.
- `onEvent` forwards Plotly click, hover, unhover, selected, deselect, and
  relayout events. Use trace `customdata` to carry app-defined object IDs and let
  the app decide what to select. Keep app settings separate from
  interactive ranges unless the user explicitly saves those ranges.
- `host.toImage({format:"svg",width,height})` returns a Plotly data URL
  for the last completed render. The app owns file writing, clipboard
  integration, and export sizing policy. The bundled Basic build supports
  the trace types exercised by the demo. Verify new trace types in that build.

### Copy and export

Both `createImageViewport` and `createPlotHost` return an asynchronous
`toSVG()` method for collecting SVG markup directly. Viewport `toSVG()`
and `copySVG()` capture the visible image area at source-pixel dimensions.
Viewport export defaults to the full plane. Choose **Visible area only**
in the export dialog or pass `visibleAreaOnly: true` to `exportGraphic`
to export the same crop as Copy. The displayed
PNG is embedded in the SVG. With a mask enabled, the image pixels are
composited against black before embedding. Visible SVG layers and ROIs
remain vector geometry. The pen preview, resize handles, and viewport
chrome are excluded. A reduced preview exports the currently displayed
pixels at their source extent. The plot host exports the completed plot
using Plotly's SVG renderer. Plot copy and export omit the outer paper
background and trim the canvas to the drawn artwork, including titles,
labels, and the plot-area fill. The dialog sizes that artwork for both
SVG and PNG. A locked export scales it uniformly.

Pass `options.onOutput` to enable the toolbar and right-click **Copy** and
**Export** actions. Both copy actions use SVG.
Export opens an HTML dialog to choose SVG or PNG and dimensions in pixels,
inches, centimeters, millimeters, or points. PNG uses the selected DPI to
convert physical units to pixels and embeds that resolution in the file.
Enable **Preserve physical style sizes** for PNG exports whose text and
strokes should stay the same physical size across output dimensions.
Plots reflow with their existing font, line, and marker sizes. Viewport
exports preserve the styled stroke and text sizes of visible SVG overlays.
Programmatic callers can pass `preservePhysicalStyle: true`.
The image viewport locks its aspect ratio and exposes the longest side.
Plots offer a **Lock aspect ratio** checkbox. A plot specification can
require the lock with `lockExportAspectRatio: true`. The host also accepts
that property as a default in its constructor options. The demo's polar renderer locks its
aspect ratio. The dialog uses the document theme or an optional
`exportTheme` record from `matlabx.ui.html.themeData`.

Call `exportGraphic()` to open the dialog programmatically, or supply
`{format, width, height, filename, units?, dpi?, lockAspectRatio?}` to skip it. Use `longest` instead of
width and height for a locked ratio. `copySVG()` and `exportSVG(filename?)`
use the current artwork size. The handler receives `{action, format?, svg?,
png?, filename?}`. MATLAB apps can forward it to
`matlabx.ui.html.outputGraphic(event.HTMLEventData,Owner=figure)`. A native
save dialog opens when the filename is omitted. Copy supplies native SVG
data and text on macOS. Other platforms receive SVG markup as text.

Viewport output includes the visible viewport indicator, colorbar, and scale
bar by default. The export dialog lets users omit them individually. To omit
decorations from a programmatic export, pass a `decorations` record in
the export settings, for example `{indicator: false, colorbar: false, scale: false}`.
Hidden decorations are excluded from copy and export.

The demo has example histogram, scatter, violin/swarm, and polar histogram
specification providers. Each app supplies its own plot specifications and data.

## Display controls, log and themes

- Use `createHTMLLUTPicker(container, {onSelect, requestPreviews})` to mount
  a searchable LUT picker with a swatch trigger. Call
  `setEntries([{Name, Category}])` to populate it, `setSelection(entry)` to
  reflect app state, and `previews([{Name, Category, Colors}])` to supply
  gradients as the app loads them. `onSelect(entry)` reports a user choice.
  Call `dispose()` when removing the picker.
- `createImageDisplayControls(parent, options)` provides the channel editor,
  color/LUT picker, histogram, dual-thumb slider, numeric limits, and Auto,
  Keep Auto, Lock, and Reset actions. Use `sections` to hide channel, color
  or limits controls and `methods` to supply autoscale choices. Implement
  `onChannel`, `onStyle(channel, live)`, `onAuto(channel, method)`, and
  `requestPreviews` to connect to app rendering. The controller takes one-based
  channel records with `Name`, `Scalar`, `Integer`, `Range`, `NativeRange`,
  `Color`, and optional `Limits`; LUT records use `Category` and `Name`.
  Histograms use `{Counts,Domain}`, and LUT previews use `{Category,Name,Colors}`.
  See the demo for the `load`, `settings`, `result`, and `previews` flow.
  Color/LUT opens the mode selector and the relevant color or searchable LUT
  picker. The histogram button only hides the histogram. Lock, Reset, and
  manual limits remain available. Auto and Keep auto share the method menu.
  Use `onPolicy(state)` to observe user policy changes, `getPolicy()` to read
  `{mode, method, limits}`, and `setPolicy(state)` to load app-owned policy
  silently. The mode is `""`, `"auto"`, or `"lock"`. Use
  `setHistogramVisible(visible)` to change histogram visibility.
  The app computes limits and owns persistence across images and planes.
- To use just the visual building blocks, call `createHTMLDropdown` on an
  app-owned select, use `paintContrastIcons` for the `data-contrast-icon`
  markers, and reuse the dual-range CSS with `--range-start`, `--range-end`,
  and `--limits-color`. Each remains usable without the full display editor.
- `createLogConsole(detailsElement, entriesElement)` accepts `setHistory`
  and `append` with plain text records. `matlabx.ui.html.logRecord` converts a
  MATLABX logger entry. Subscribe to `Logger.EntryAdded`, retain the
  listener, and delete it when the app closes. The console does not modify
  existing sinks. `renderImageInspector` and `createHTMLColorPicker` are also
  included in the bundle. Place the log's `details` directly in a full-width
  shell row to let its header paint to the workspace edges.
- Call `showImageInspectorDialog(title, nodes)` with the same tree data used
  by `renderImageInspector` to open a themed modal within the app window.
- The default palette matches the prototype's browser light/dark styling.
  An explicit MATLABX theme applies registry roles to the document.
  For live changes send `matlabx.ui.html.themeData(selection)` and call
  `applyHTMLTheme(document.documentElement, event.Data)`. Call `request()`
  on plots that use the host's theme-derived default colors. Pass a registry
  ID or a customized MATLABX Theme. The theme is
  document-local, so multiple apps can use different themes simultaneously.
  Apply the same theme separately to MATLAB-owned dialogs if desired.
