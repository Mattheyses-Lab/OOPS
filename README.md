# Object-Oriented Polarization Software (OOPS)

[![OOPS 2.0.0-beta.1](https://img.shields.io/badge/OOPS-2.0.0--beta.1-orange)](https://github.com/Mattheyses-Lab/OOPS/releases)
![MATLAB R2026b required](https://img.shields.io/badge/MATLAB-R2026b%20required-orange)
[![License GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)

OOPS is a MATLAB application for analyzing fluorescence polarization microscopy (FPM) images. It measures pixel-level **order** (the degree of in-plane alignment) and **azimuth** (the predominant in-plane orientation), then lets you compare those measurements across segmented objects, images, and experimental groups.

## Installation and usage

### Install and launch

Use **MATLAB R2026b** with Image Processing Toolbox, Signal Processing Toolbox, and Statistics and Machine Learning Toolbox.

Download the OOPS 2.0 archive from [GitHub Releases](https://github.com/Mattheyses-Lab/OOPS/releases) and extract it to a folder you plan to keep. In MATLAB, open the folder containing `OOPS.m` and enter `OOPS` in the Command Window. First launch sets up the dependencies and saves the MATLAB search path. After that, run `OOPS` or `oops.launch()` from any folder.

### Start an analysis

**Import.** Choose **File → New**, then **File → Import polarization stacks…**. Each stack needs four grayscale frames acquired at 0°, 45°, 90°, and 135° counterclockwise from horizontal. Store the frames in that order along a single channel, Z, or time axis. The **File** menu also lets you import flat-field calibration stacks, auxiliary fluorescence channels, and existing masks.

**Process.** Choose **Run → All** to detect objects and calculate order and azimuth. If you want to keep an imported mask, choose **Run → Polarization analysis**.

**Review and save.** Use **View** to switch between images, objects, and plots. Click a row to inspect it or check rows for batch operations. Save through **File → Save…** and export results through **File → Export**. Keep the original image files available because the project links to them.

### Navigate image viewers

Place the pointer over the image to use these gestures.

- **Zoom around the pointer.** Hold **Alt** (**Option** on macOS) and scroll.
- **Pan freely.** Hold **Space** and drag the image, or turn on the **Pan** tool and drag.
- **Pan vertically.** Scroll normally when the zoomed image extends above or below the pane.
- **Pan horizontally.** Hold **Shift** and scroll when the zoomed image extends beyond the sides of the pane.
- **Fit or reset the scale.** Use **Fit image** to show the whole image or **Actual size** to view it at 1:1.

## Key features

### Organize a microscopy experiment

- Group images by condition, replicate, or any other experimental grouping.
- Import auxiliary fluorescence channels alongside the polarization data so you can visualize them together and measure their intensity in the same objects.
- Assign flat-field calibrations by group and inspect how each image was processed.

### Detect and measure objects

- Detect bright puncta or elongated filaments with built-in segmentation algorithms, or import your own binary masks.
- Measure object shape, order, azimuth, signal-to-background ratio, and channel intensities.
- Trace midlines to examine orientation relative to an object’s shape.

### Classify and compare objects

- Label objects manually, by measured properties, or by grouping similar objects with k-means clustering.
- Compare distributions across groups or labels with scatterplots, swarm and violin plots, and polar histograms.

### Explore images and individual objects

- Use linked viewers to compare intensity, order, azimuth, masks, and multichannel or polarization composites.
- Adjust contrast and color interactively, and overlay object boundaries or orientation lines.
- Browse crops with **View → Object gallery** or use **View → Active object** to inspect one object’s crops, polarization fit, and midline scan. The **Objects** menu also offers intensity montages.

### Export data and figures

- Write Excel workbooks with project, image, and object summaries.
- Batch-export unscaled images as OME-TIFF or display-rendered images as PNG.
- Export supported image views and plots as SVG or PNG.

## Citation

Please cite the following if you use OOPS in published work.

Dean, W. F., Nawara, T. J., Albert, R. M., and Mattheyses, A. L. (2024). OOPS: Object-Oriented Polarization Software for analysis of fluorescence polarization microscopy images. PLOS Computational Biology, 20(8), e1011723. [Link](https://doi.org/10.1371/journal.pcbi.1011723)

For more information on acquisition and analysis methods, see the papers below.

- Dean, W. F., and Mattheyses, A. L. (2022). Defining domain-specific orientational order in the desmosomal cadherins. Biophysical Journal, 121(22), 4325–4341. [Link](https://doi.org/10.1016/j.bpj.2022.10.009)
- Dean, W. F., and Mattheyses, A. L. (2024). Illuminating cellular architecture and dynamics with fluorescence polarization microscopy. Journal of Cell Science, 137(20), jcs261947. [Link](https://doi.org/10.1242/jcs.261947)

## Sources

### Bundled software

[MATLABX](external/matlabx) provides the workspace, imaging, plotting, and I/O components. It includes [Bio-Formats](https://www.openmicroscopy.org/bio-formats/) for microscopy image import. [interparc](external/interparc) by John D’Errico supports midline interpolation. Bundled libraries retain their own licenses.

### Color palettes

OOPS includes color specifications and designs developed by Cynthia Brewer. [ColorBrewer](https://colorbrewer.org/)

See the [development guide](DEVELOPMENT.md) for programmatic workflows, testing, versioning, and dependency updates.
