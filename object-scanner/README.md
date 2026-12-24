# Object Scanner

An iPhone app that scans an object with the LiDAR scanner and camera and turns it into a textured 3D model. It uses Apple's Object Capture and runs entirely on the phone.

## What you need

- An iPhone Pro with LiDAR (12 Pro or later) on iOS 17 or later
- A Mac with Xcode 16 or later
- An Apple Account. A free one works, but the app stops opening after 7 days until you run it from Xcode again.

## Install it

1. Open `ObjectScanner.xcodeproj` in Xcode.
2. Select the ObjectScanner target, then **Signing & Capabilities**. Choose your team and change the bundle identifier to something unique.
3. Connect the iPhone, select it as the run destination, and press Run. Turn on Developer Mode on the phone if asked.

The app doesn't run in the simulator, which has no LiDAR.

## Get a good scan

- Use soft, even light and a plain table with room to walk around it.
- Do three passes at different heights. Flip the object for the underside if the app allows it.
- Move slowly and keep the object still. Move yourself, not the object.
- Shiny, transparent, very thin or plain single-colour objects scan badly.

## Get the highest detail

iOS only builds models at "reduced" detail. The app also saves the original photos, so a Mac can do better:

1. Open the scan, choose **Photos for a Mac (ZIP)**, and AirDrop it to the Mac.
2. Unzip it and run `swift mac/reconstruct.swift <photos folder> model.usdz full`

The last option can be `reduced`, `medium`, `full` or `raw`.

## Exports

- **USDZ** keeps colour and opens in Quick Look, Blender and Reality Composer Pro.
- **STL** is for 3D printing, in millimetres. It has no colour. Check a dimension against the real object, and repair any holes in your slicer.
