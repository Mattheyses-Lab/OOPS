# OOPS development guide

OOPS 2.0 runs the HTML workspace in a MATLAB figure. The `+oops` package
contains the project model, analysis pipeline, and application code. The
workspace and headless workflows use the same `oops.analysis.Analyzer` entry
points for correction, puncta and filament segmentation, and four-angle
polarization analysis.

See the [README](README.md#installation-and-usage) for the current workspace workflow.

## Clustering

**Objects → Label using k-means…** previews clustering from selected scalar
measurements before creating new project labels. Automatic mode compares mean
silhouette scores using the chosen distance. Applying a preview assigns the
new labels to clustered objects and preserves the existing label registry.
Objects missing any selected measurement retain their labels.

Each eligible object currently has equal weight. A future improvement is
balanced fitting by image or group, so fields or conditions with many objects
have less influence on the result. That design should consider weighting in
feature scaling, fitting, and automatic cluster-count evaluation together.

## Programmatic analysis

MATLABX and Bio-Formats are bundled. Image Processing Toolbox is required for
connected-component extraction in `oops.analysis.segment.objectsFromMask`.

From the repository root:

```matlab
oops.setup.run(SavePath=false);
settings = oops.config.Settings.load(); % creates <prefdir>/OOPS/settings.json on first use
project = oops.model.Project("Experiment", settings);
group = project.addGroup("Condition A");
input = oops.io.readInput("path/to/four-angle-stack.tif");
image = group.addImage(input, "Replicate 1");
project.setActiveImage(image);
frame0 = image.getFrame(1);
```

Frames are ordered 0°, 45°, 90°, 135° counterclockwise. A source must have exactly
four scalar frames along one component, Z, or time axis; mixed axes and RGB
inputs are rejected. `image.FrameLocations` records the mapping to Image5D's
`[component Z T]` coordinates. Input intensities are preserved. Auxiliary channels are imported separately and linked to the polarization image.

`readInput` opens file metadata without loading the full input buffer. Individual
`getFrame` calls can read lazily. `loadInput` and `unloadInput` control that buffer.
Selecting an active image loads its input and keeps the two most recently active
inputs across all groups, matching DesmoSTORM's active-plus-previous policy.
In-memory Image5D sources cannot release their arrays through `unload`; use
file-backed inputs for memory eviction. Each image must own a distinct source.
Numerical `image.Results` are stored separately from the input-pixel cache.

Objects are defined by their parent image's mask. For an already generated mask:

```matlab
pixelLists = oops.analysis.segment.objectsFromMask(mask); % 4-connected by default
image.setMask(mask, pixelLists);
```

Analysis computes the partition. The model validates that it covers the mask
exactly, stores it, replaces the objects, and emits `ObjectsChanged` and
`DataChanged`. Replacing a mask invalidates the previous object handles.
Image-level results are retained when replacing the mask. New objects start
with unavailable scalar measurements. Removing an image or group detaches it rather than deleting it;
deleting a project deletes its still-owned descendants.

Objects expose the non-reference scalar measurements from the original
`OOPSObject`: morphology, centroid coordinates, signal/background statistics,
order statistics, axial azimuth statistics, and midline statistics. These are
stored results initialized to `NaN`; accessing them does not run analysis.
Primary signal, local-background, and S/B measurements are derived exclusively
from the corrected average-intensity image. This intentionally replaces the
earlier raw/corrected duplicate measurements because correction changes signal
and background proportionally in the validated workflows while the resulting
S/B ratios remain effectively linear.
Angles are in degrees, lengths in pixels, and areas in pixels squared. Analysis
can update a subset through `object.setMeasurements(resultStruct)`. Validation
happens before any scalar is changed. Updating parent image results clears the
image-dependent scalar measurements while retaining morphology and midline-only
geometry. Object changes propagate to project `DataChanged` listeners with an
optional `ObjectID` in the event payload.

After setting a mask, for example:

```matlab
object = image.Objects(1);
object.setMeasurements(struct("Area", numel(object.PixelIdxList))); % example supplied result

% Numeric crops accept any array with matching parent-image Y/X dimensions.
[data, geometry, objectMask, validMask] = object.getCrop(image.getFrame(1));

% This returns a transient, in-memory Image5D suitable for a viewer.
[cropInput, geometry, objectMask, validMask] = object.getInputCrop();

% Work with just geometry/membership without reading input pixels.
[objectMask, geometry, validMask] = object.getMask(Margin=5, Square=true);
localPoints = geometry.toLocal([10 20]); % coordinates use [row column]
parentPoints = geometry.toParent(localPoints);
```

Crop windows default to square bounds with five pixels of context for data crops;
`getMask()` defaults to the tight rectangle. Specify `Margin` and `Square` to
change either behavior. The requested square is preserved at image edges, with
out-of-image pixels filled by zero (or `FillValue`). `validMask` identifies actual
parent pixels; `objectMask` identifies only the selected object's pixels,
excluding neighboring objects. `geometry` is an `oops.geometry.Crop` value
containing inclusive `BoundsRC`, `ImageSize`, and derived `OriginRC`/`Size`. Its
`extract` method preserves data class and trailing axes. No crop arrays are saved
on the object. `settings.ObjectDisplay.CropMargin` and `SquareCrop` remain programmatic developer
options. The **Active object** preset shows aligned crops alongside the object plots.

## Settings and application structure

Settings are organized into typed domains:

| Domain | Responsibility |
|---|---|
| `Segmentation` | Strategy, connectivity, area/border limits |
| `LocalBackground` | Buffer and background neighborhood rules |
| `Display`, `Colormaps`, `Palettes` | General appearance and named color choices |
| `AzimuthDisplay`, `ObjectDisplay`, `ObjectSelection` | Image/object appearance and crop preferences |
| `ScatterPlot`, `SwarmPlot`, `PolarHistogram`, `ObjectIntensityProfile`, `ObjectMidlineScan` | Plot options and variable selection |
| Plot-specific `Axes` domains | Axis limits, tick spacing, typography, and colors |
| `Theme` | Workspace theme ID and explicit role overrides |
| `Clustering` | Features and clustering parameters |
| `IO` | Import/export preferences |

Select a segmentation algorithm through `settings.Segmentation.Algorithm`.
The project snapshot stores analysis and display settings, with colormaps and
palettes identified by name. The live workspace layout and zoom stay in the
browser session.

Subsettings emit domain events and `Changed`; the root forwards both with
`Domain`, `Name`, `OldValue`, and `NewValue`, matching DesmoSTORM. Save app defaults
with `settings.save()`, load with `oops.config.Settings.load()`, and reset with
`oops.config.Settings.restore()`. Project files store their own settings
snapshot. `oops.app.html.launch` builds the main window and loads its HTML.
`oops.app.html.controller` owns the active session, UI listeners, and callbacks.

## Logging and tests

Logging uses a session facade over `matlabx.logging.Logger`, independently of
project settings. Command-window output starts lazily with the first log message.
Enable file logging explicitly:

```matlab
[logger, logPath] = oops.Log.startSession(); % timestamped file under logs/
oops.Log.INFO("Ready");
oops.Log.DEBUG("Detailed diagnostic"); % stored/file output; hidden from command window
% oops.Log.EXCEPTION(ME) forwards a caught exception, including identifier/stack.
oops.Log.close(); % flush pending entries and close the file
```

Use `WriteFile=false` for a command-window-only session, or specify
`LogFile="path/to/session.log"`. `oops.Log.configure(matlabx.config.Logging(...))`
changes session policy. Normal command-window output begins at INFO; file output
includes DEBUG messages and exception details. The underlying logger can accept
the workspace log as a UI sink. Runtime operation boundaries log caught exceptions and rethrow
them to preserve identifiers and stacks; validation helpers use explicit errors
rather than assertions. Method headers document these APIs in the DesmoSTORM
style. Vendored dependencies retain their existing conventions.

Run the foundation suite from the repository root in MATLAB R2026b:

```matlab
results = runtests("tests/foundation");
assertSuccess(results);
```

## HTML workspace

Run `OOPS` or `oops.launch()` from MATLAB. A second launch focuses the current
workspace. To open a saved file or use an existing model, close that workspace
first and pass `File` or `Project` to `oops.launch`.

The HTML controller owns the project session and dispatches browser events.
OOPS prepares frames and sample sources in `+app/+html/+image`. The browser's
`frameRenderer.js` connects the OOPS bridge to the shared MATLABX Image5D adapter,
which handles progressive transfer, decoded samples, and full-resolution upgrades. The HTML package also contains import and
collection dialogs, with browser views in `assets/` and plot adapters in
`+plot`. App export dialogs are in `+app/+export` and call the headless writers
in `+export`.

To construct a project without the file chooser:

```matlab
oops.setup.run(SavePath=false);
project = oops.model.Project("Experiment");
group = project.addGroup("Condition A");
images = group.addImage(oops.io.readInput("replicate1.tif"),"Replicate 1");
fig = oops.launch(Project=project);
```

Headless processing uses the same facade:

```matlab
cal = project.addCalibration(oops.io.readInput("flat-field.tif"), "Flat field");
oops.analysis.Analyzer.assignCalibrations(project, project.Groups, cal.ID);
oops.analysis.Analyzer.segmentImages(images, project.Settings);
oops.analysis.Analyzer.analyzeImages(images, project.Settings);
```

Models only store data/relationships and emit events. When a GUI is open, its
controller observes direct `group.setCalibrations(ids)` changes and corrects that
group automatically. For headless work use `Analyzer.assignCalibrations`, which
performs preflight and correction itself.

The workspace subscribes to the OOPS session logger. Use `oops.Log.startSession()`
to enable a timestamped file log under `logs/`. A supplied project survives UI
closure. Window helpers such as `getMainFigure()` and `focusMainFigure()`
live in `oops.app.window`.

Version control is centralized in `oops.Info`; the first beta release is
`2.0.0-beta.1`. The counters are intentionally independent:

| Marker | Bump when |
| --- | --- |
| `Version` | Releasing a new application version |
| `RequiredSetupVersion` | Launch must repeat installation/setup checks |
| `SettingsSchemaVersion` | Saved settings change shape or meaning |
| `FactoryDefaultsVersion` | App-level settings should adopt an explicit new generation of defaults |
| `ProjectSchemaVersion` | The project layout changes for future project-file persistence |

`oops.Version.compare` compares numeric major/minor/patch components; `2.0` and
`2.0.0` compare equally. New projects carry application and project-schema
metadata.

Settings snapshots include application, schema, and factory-default markers.
OOPS accepts the current settings schema for both app and project settings.
It loads recognized fields through their validated setters. Omitted fields
keep their constructor defaults when a fresh settings object is loaded.
Loading an existing app settings file leaves it intact. Use
`oops.config.Settings.restore()` to explicitly replace app defaults.

Launch compares the stored `SetupVersion` preference with
`Info.RequiredSetupVersion` and records the marker after successful setup.
Session paths and MATLABX services are initialized on each new launch, even when
full setup is already current.

Persistent session preferences are separate from project settings:

```matlab
oops.Preferences.describe();
oops.runtime.enableDeveloperMode(); % immediately applies DEBUG logging defaults
oops.runtime.disableDeveloperMode();
oops.Preferences.set("LoggingUILevel", "WARN");
oops.Log.applyConfigFromPreferences();
```

Explicit logging preferences override normal/developer defaults. Runtime helpers
also accept `ApplyLogging=false` and `Verbose=false`. Tests restore any existing
preferences after checking these APIs.

Threshold adjustment commits use the cached enhanced image and the saved
automatic threshold, matching the live preview filters. Local S/B rings are
computed within padded object crops; a shared buffer mask excludes neighboring
objects' buffers. Controller reconciliation refreshes the tree and boundary
state once while preserving intensity/FPM image data and display limits.
INFO logging reports input loading and the main calibration, segmentation, FPM,
and measurement stages without per-object messages.

## MATLABX subtree

MATLABX is a squashed Git subtree under `external/matlabx`, currently pinned to
`02d7d6aa53c55a7135912d2287d6dcdf0587700d`. Preserve its licenses and notices.
Update the dependency through the subtree workflow rather than editing vendored
files directly:

```sh
git subtree pull --prefix=external/matlabx https://github.com/will-f-dean-36/matlabx.git main --squash
```

`oops.setup.run()` follows DesmoSTORM's modular startup sequence:
`oops.setup.setupSearchPath()` adds the OOPS and bundled matlabx roots;
`oops.setup.matlabx()` initializes matlabx dependency paths, Bio-Formats, and
optional cached UI calibration; then saved OOPS settings are loaded/validated.
Each setup helper is independently callable. Setup saves the MATLAB search
path after initializing the dependency paths. Use `oops.setup.run(SavePath=false)`
for a temporary session. UI calibration is opt-in with `UI=true`. For
in-memory-only work, use `oops.setup.run(BioFormats=false,SavePath=false)`.
Development and verification use MATLAB R2026b.
