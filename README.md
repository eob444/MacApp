# Mac Timer App – Digital + Analog Countdown Timer

Beautiful countdown timer for **macOS Monterey 12+** (Intel & Apple Silicon).

Works on your Intel MacBook Air running Monterey.

---

## You don’t have enough space for Xcode? → Build it for FREE with GitHub Actions

You do **not** need to install Xcode on your Mac.

### Step-by-step (completely free)

1. Create a free account at [github.com](https://github.com) if you don’t have one.

2. Create a **new public repository** (name it e.g. `MacTimerApp`).

3. Upload **all the files** from this folder into the repository  
   (you can drag & drop the whole folder contents on the GitHub website, or use the upload files button).

   Make sure the structure looks like this on GitHub:
   ```
   ├── .github/
   │   └── workflows/
   │       └── build.yml
   ├── MacTimerApp/
   │   ├── MacTimerAppApp.swift
   │   ├── ContentView.swift
   │   ├── MacTimerApp.entitlements
   │   └── Assets.xcassets/
   ├── MacTimerApp.xcodeproj/
   │   └── project.pbxproj
   └── README.md
   ```

4. After the files are uploaded, go to the **Actions** tab of your repository.

5. You will see a workflow called **“Build Mac Timer App (Intel + Monterey compatible)”**.  
   Click it → on the right click **Run workflow** → **Run workflow**.

6. Wait 2–5 minutes. When it finishes (green checkmark), open that run.

7. Scroll to the bottom → **Artifacts** section.  
   Download **MacTimerApp-Monterey-Intel**.

8. Unzip the downloaded file. You will get `MacTimerApp.app`.

9. On your MacBook Air:
   - Put the app anywhere (Applications folder is fine).
   - **First launch**: Right-click the app → **Open** → click the Open button  
     (needed because the app is unsigned – completely normal and safe for personal use).

Done! You now have a native Intel app that runs on Monterey.

---

## Features

- Large clear digital MM:SS display
- Attractive analog face (progress arc + sweeping hand + ticks)
- Minutes (0-99) & Seconds (0-59) steppers
- Start / Pause / Reset buttons
- System sound + alert when finished
- Soft modern UI, works in Dark Mode
- Built specifically for macOS 12 Monterey + Intel

---

## Other free options

**A. Free up disk space**
- Apple menu → About This Mac → Storage → Manage…
- Delete large downloads, empty Trash, clear caches
- Then download Xcode 14.2 (the last good version for Monterey) from developer.apple.com (free Apple ID)

**B. External drive**
Plug in a USB SSD / hard drive and install Xcode there. Xcode works fine from external storage.

**C. Build on another Mac**
Copy the project folder to any Mac that has Xcode and press ⌘R.

---

## Notes

- The GitHub Action builds an **x86_64** binary → perfect for Intel Macs.
- Deployment target is set to **macOS 12.0**.
- No paid Apple Developer account needed.
- The app is ad-hoc / unsigned so Gatekeeper will ask you to right-click → Open the first time.

Enjoy your timer!
