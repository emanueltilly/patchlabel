<div align="center">

<img src="docs/images/icon.png" width="128" alt="PatchLabel app icon">

# PatchLabel

**Design and print patch panel labels that fit, on your Mac.**

[![Checks](https://github.com/emanueltilly/patchpanel-label-maker/actions/workflows/check.yml/badge.svg)](https://github.com/emanueltilly/patchpanel-label-maker/actions/workflows/check.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111?logo=apple)
![Swift](https://img.shields.io/badge/Swift-AppKit%20%2B%20SwiftUI-FF6A13?logo=swift&logoColor=white)

[Install](#install) · [Make a label](#make-a-label) · [Printing](#printing) · [Shortcuts](#shortcuts) · [Development](#development)

<img src="docs/images/editor.png" width="900" alt="The PatchLabel editor with a 24-port panel in coloured zones">

</div>

PatchLabel makes label strips for network, audio, video and fibre patch panels. You enter the panel's real size in millimetres, type the names, pick a look and print at 100 %. Everything stays on your Mac.

## Features

- **Real sizes.** Set the exact width, height and number of connectors, or start from a template such as 1U 12× Neutrik D, a 24-port panel or a fibre tray.
- **Fast naming.** Type and press Tab, paste a column from a spreadsheet, or fill a series such as `SRV-{01}`.
- **Group labels.** Give neighbouring connectors a shared top label, and drag its ends to resize it.
- **63 looks and 27 quick styles.** Safety, stage, colour zones, clean office and more. Save your own for use in every project.
- **Economical printing.** All panels in a project share as few sheets as possible, with cutting guides. A panel wider than the paper is split between connectors.
- **Scale check.** Every page has a reference line to measure, and the correction is remembered for each printer.

## Install

You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`). Xcode is not needed.

```sh
git clone https://github.com/emanueltilly/patchpanel-label-maker.git
cd patchpanel-label-maker
scripts/build-app.sh --install --open
```

This builds the app, copies it to Applications and opens it. An existing copy of PatchLabel there is replaced.

To try it without installing, use `./run.sh`. It rebuilds only when the source has changed.

## Make a label

*File ▸ New Example Project* shows a finished set of labels. To make your own:

1. **Set the size.** A new project starts with a 1U panel of 12 Neutrik D connectors (402 × 12 mm, 33.5 mm per slot). **Add panel** offers other sizes. Set the exact width, height and number of connectors under **Panel**; the width is divided equally. Port numbers are off unless you turn them on there.
2. **Name the connectors.** Click one and type. Tab goes to the next. **Names** (⌘L) takes a whole list, a spreadsheet column or a series.
3. **Group them.** Drag across connectors and press ⌘G to give them a shared top label.
4. **Choose a look** under **Looks**. Select connectors or groups and use **Style** to change only those.
5. **Print** with **Print labels** (⌘P).

| Style connectors and groups | Name a whole panel at once |
| :---: | :---: |
| <img src="docs/images/styles.png" alt="A selected group with the quick styles beside it"> | <img src="docs/images/names.png" alt="The connector names sheet with a list and a series pattern"> |

<details>
<summary><b>See all 63 looks</b></summary>
<br>
<img src="docs/images/looks.png" alt="Sample strips showing every built-in look">
</details>

## Printing

<img src="docs/images/print.png" width="700" alt="Print preview with labels, cutting marks and a 200 mm reference line">

### Get the size right

Every page has a 200 mm reference line (shorter on paper too small for it). Print at 100 % and measure it. If it is not 200 mm, enter what you measured under *Print ▸ Scale check*. The correction is remembered for each printer.

### Paper and margins

The print sheet lists the paper sizes the selected printer reports, up to A0 on a plotter, and *Custom size…* if the printer takes it. You can also export a PDF. Labels are placed at least 10 mm apart.

In the preview, the dashed line is the margin and the grey edge is where the printer cannot print. If a project uses a size the selected printer does not have, A4 is used and the sheet says so. The project keeps its own size.

## Shortcuts

| Keys | What it does |
| --- | --- |
| <kbd>⌘L</kbd> | Opens the list of names |
| <kbd>⌘G</kbd> | Groups the selected connectors |
| <kbd>⌘P</kbd> | Prints the labels |
| <kbd>⌘C</kbd> / <kbd>⌘V</kbd> | Copies panels, or the selected connectors with names, groups and styles. Works between projects. |
| <kbd>⌥⌘C</kbd> / <kbd>⌥⌘V</kbd> | Copies only the style: a whole panel's look, or one connector's style |
| <kbd>⌥⌘R</kbd> | Resets styles to the panel's look |
| <kbd>⌘D</kbd> | Duplicates the selected panels |

Select several panels in the sidebar to change size or look on all of them. *Looks ▸ Save current look* and *Style ▸ Save as quick style* keep your own presets for every project.

## Files

Projects are `.patchlabel` files (readable JSON). Your presets are in `~/Library/Application Support/PatchLabel/library.json`.

## Development

There are no dependencies and no Xcode project. The scripts call `swiftc` directly.

| Path | Contents |
| --- | --- |
| `Sources/LabelCore` | Model, presets, page layout and the renderer used for both screen and paper |
| `Sources/PatchLabel` | The app: AppKit documents and canvas, SwiftUI panels |
| `Sources/Checks` | Checks for the core |

```sh
scripts/check.sh                # core checks, including measuring the reference line in a generated PDF
scripts/ui-test.sh <folder>     # drives a test copy of the app with real events and saves screenshots
```

The folder for `ui-test.sh` must already exist. Its print screenshots show the names of your printers, so check them before sharing.
