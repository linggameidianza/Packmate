<p align="center">
  <img src="PackMate/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="160" alt="PackMate icon">
</p>

<h1 align="center">PackMate</h1>

<p align="center">
  Turn any macOS <code>.app</code> into a polished, ready-to-ship <code>.dmg</code> installer — with a custom Finder layout, background, read-me, license, code signing, and AI-written descriptions.
</p>

---

## Overview

Distributing a Mac app outside the App Store usually means wrestling with `hdiutil`, AppleScript, and Finder window settings. **PackMate** wraps that whole workflow in a native SwiftUI app: drop in your `.app`, tweak how the installer window should look, and click **Create DMG**.

## Interface

PackMate uses a three-column layout:

- **Sidebar** — the selected app's details, a summary of the output settings (click any row to jump to its setting), and build activity.
- **Canvas** — a large live preview of the Finder window your users will see, scaled to fit and updated as you change options. Drop an app anywhere on it to begin.
- **Inspector** — every option, organized into **General**, **Contents**, **Appearance**, and **Signing** tabs.

Build progress and results appear in a panel at the bottom of the canvas, with quick actions to show the DMG in Finder, open it, or copy its checksum.

## Features

### 📦 Packaging
- Drag & drop an `.app` bundle (or pick one) — name, version, build, bundle ID, minimum macOS, and size are read automatically
- Multiple disk image formats: **UDZO**, **ULFO**, **ULMO**, **UDBZ**, **UDRO**, **UDRW**
- Built-in **Disk Image Formats Guide** (Help menu or **⌘?**) comparing compression, compatibility, file size, speed, and best use for each format
- **HFS+** or **APFS** volumes
- Custom volume name and output file name
- App bundle is copied with `ditto`, preserving symlinks, extended attributes, and the existing code signature

### 🎨 Finder Window Customization
- Window size, icon size, and label text size
- Backgrounds: none, solid color, gradient, or your own image
- Optional headline and "drag to Applications" arrow drawn on the background
- Icons arranged automatically, with a **live preview** of the installer window
- Retina-ready backgrounds (multi-resolution 1x + 2x TIFF)
- App icon used as the volume icon

### 📝 Contents & Description
- **Applications** folder shortcut for drag-to-install
- Optional **Read Me** file containing your description, installation steps, and version info
- Optional **License** file

### ✨ Write with Apple Intelligence
Generate or polish the app description using the **on-device** Foundation Models framework — nothing leaves your Mac.
- **Generate** a new description from the app's metadata plus your own key points
- **Improve Text** to fix grammar and structure while keeping your facts
- Choose tone (Professional, Friendly, Concise & Technical, Promotional), length, and language (English or Indonesian)
- Text streams live into the editor, with **Stop** and **Undo**

### 🔏 Signing & Verification
- Sign the DMG with any code signing identity found in your Keychain (Developer ID recommended)
- Signature is verified automatically after signing
- SHA-256 checksum, ready to copy
- Detailed build log of every command that runs

## Requirements

| | |
|---|---|
| **macOS** | 27 or later |
| **Xcode** | 27 or later (to build from source) |
| **Apple Intelligence** | Optional — required only for AI-written descriptions, on a supported Mac with Apple Intelligence turned on |

## Getting Started

1. Clone the repository:
   ```bash
   git clone https://github.com/linggameidianza/Packmate.git
   ```
2. Open `PackMate.xcodeproj` in Xcode.
3. In **Signing & Capabilities**, set your own **Team** and change the bundle identifier (`com.example.PackMate`) to one you own.
4. Build and run (**⌘R**).

## Usage

1. Drop an `.app` onto the canvas, or click **Choose App** (**⌘O**).
2. Adjust the options in the inspector — the preview updates as you go. Not sure which format to choose? Click the **ⓘ** button next to **Format**.
3. Optionally write a description in the **Contents** tab, or let Apple Intelligence draft one for you.
4. Click **Create DMG** (**⌘B**).

The first time you build with a custom layout, macOS asks for permission to let PackMate control **Finder**. You can change this later in **System Settings › Privacy & Security › Automation**. If permission is denied, the DMG is still created — just without the custom window layout.

## How It Works

1. A temporary staging folder is assembled with the app, the Applications link, text files, and the background image.
2. A read/write image is created and mounted with `hdiutil`.
3. The volume icon is applied, and Finder lays out the window via AppleScript.
4. The image is ejected and converted to the selected final format.
5. Optionally, the DMG is signed with `codesign` and a SHA-256 checksum is calculated.

## Project Structure

| File | Purpose |
|---|---|
| `PackMateApp.swift` | App entry point |
| `ContentView.swift` | Main window layout, toolbar, and inspector |
| `SidebarViews.swift` | Sidebar summary and the live DMG window preview |
| `CanvasView.swift` | Canvas, empty state, build status panel, and build log |
| `OptionsForm.swift` | Inspector tabs with all customization options |
| `DMGBuilder.swift` | The conversion pipeline (`hdiutil`, Finder layout, signing) |
| `DMGOptions.swift` | Options model and automatic icon layout |
| `DMGBackgroundView.swift` | Background rendering for the preview and the DMG |
| `DescriptionAssistant.swift` | Apple Intelligence description writer |
| `FormatGuideView.swift` | Disk image format guide window and Help menu |
| `AppBundleInfo.swift` | Reads metadata from the selected `.app` |
| `Shell.swift` | Runs command-line tools and computes checksums |

## Notes

- PackMate runs **without the App Sandbox** because it needs to run `hdiutil`, `codesign`, and control Finder. For that reason it's meant for direct distribution, not the Mac App Store.
- Apple Intelligence doesn't officially support Indonesian yet. It usually produces good results, but review the output before using it.
