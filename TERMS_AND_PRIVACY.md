# Terms of Service & Privacy Policy — Hello Notch

**Effective Date:** December 30, 2026  
**Application:** Hello Notch (macOS)  
**Developer:** Bang Damar  
**Contact:** Direct message via social media (`@bybangdamar`)

---

## Terms of Service

By downloading, installing, or using **Hello Notch**, you agree to the following terms:

### 1. License to Use
You are granted a personal, non-exclusive, non-transferable license to install and use Hello Notch on macOS devices you own or control, subject to these Terms.

### 2. Acceptable Use
You agree not to:
* Redistribute, resell, sublicense, or modify Hello Notch without prior written permission.
* Use the **Scan to Send** feature to transfer unlawful, harmful, or unauthorized content across networks you do not have permission to use.

### 3. Intellectual Property
The Hello Notch name, branding, original UI designs, source code, and bundled original assets are the intellectual property of the developer. Third-party open-source components (such as **Sparkle 2**) and fonts remain governed by their respective licenses, as listed in **About › License**.

### 4. Disclaimer of Warranties
Hello Notch is provided **"as is"** and **"as available"**, without warranties of any kind, express or implied, including fitness for a particular purpose, uninterrupted operation, or error-free performance. Local Wi-Fi transfer reliability depends on your network configuration (e.g., routers with AP/client isolation may block local connections).

### 5. Limitation of Liability
To the maximum extent permitted by applicable law, the developer shall not be liable for any indirect, incidental, or consequential damages, including data loss, interruption of work, or issues arising from the use of third-party services (such as LRCLIB or iTunes Search API) or local file transfers.

### 6. Updates & Changes to These Terms
Hello Notch may receive feature updates, bug fixes, or security improvements over time. These Terms and Privacy Policy may be updated as the application evolves; the latest effective date will always be shown at the top of this document.

### 7. Contact
If you have questions regarding these Terms or Privacy practices, feel free to reach out via **@bybangdamar** on social media.

---

## Privacy Policy

Hello Notch is built with an **offline-first, privacy-by-design** philosophy. The app does not require an account, does not display ads, and does **not** include telemetry, analytics, crash-tracking SDKs, or user profiling.

### 1. Data Stored Locally on Your Mac
All personal data and preferences generated while using Hello Notch stay exclusively on your device:

* **Application Data:** Settings, Clipboard history, Teleprompter scripts, Prayer Times preferences, Timers, Hydration logs, Music playback history, and cached lyrics are stored locally inside `~/Library/Application Support/Hello Notch/` with strict owner-only POSIX permissions (`0700` for directories, `0600` for files).
* **Received Files (Scan to Send / Local Wi-Fi Receive):** Files sent from your nearby devices over your local Wi-Fi network are saved directly to `~/Documents/Hello Notch/` (sorted into `image`, `document`, `music`, `video`, and `other`). No files pass through any cloud or third-party server.
* **Data Removal:** You can clear Clipboard history, Music history, and Lyrics cache anytime inside **Preferences**, or remove all stored data by deleting `~/Library/Application Support/Hello Notch/`.

### 2. Optional macOS Permissions
Hello Notch only uses permissions directly required by features you choose to activate:

* **Camera (`Mirror` module):** Accessed strictly on demand while the Mirror view is open. Video frames are processed locally and are never recorded or uploaded unless you explicitly capture and save a photo.
* **Local Network (`Scan to Send` / `Wi-Fi Transfer`):** Used only while you manually start a receive session to create a temporary, token-protected local HTTP server on your Wi-Fi network. Stopping the session, locking your screen, putting your Mac to sleep, or hitting the inactivity timeout terminates the server immediately.
* **Media Playback Metadata (`Music` module):** Read locally on your Mac to display the currently playing track, artwork, and playback controls.

### 3. Optional Network Requests (Third-Party Services)
Hello Notch works offline by default. External network connections occur only in the following cases:

* **Synced Lyrics (`LRCLIB`):** If you enable **Online Synced Lyrics** (opt-in) or use **Manual Search Lyrics**, Hello Notch sends the normalized artist, track title, and track duration to `https://lrclib.net` solely to fetch lyrics.
* **High-Res Artwork Fallback (`iTunes Search API`):** When Online Synced Lyrics is enabled and a browser provides a missing or low-resolution thumbnail, Hello Notch may send the normalized artist and track title to `https://itunes.apple.com/search` to fetch a higher-resolution cover image.
* **Auto-Update Checks (`Sparkle 2`):** When **Automatically check for updates** is enabled (default: on), Sparkle checks the app's official `appcast.xml` feed once per week (or when you click **Check for Updates**). No personal files or usage data are transmitted. Updates are downloaded and installed only when you choose to proceed.

Please note that third-party services (`lrclib.net`, `itunes.apple.com`, and update hosting) operate under their own privacy policies.

### 4. Data Sharing & Selling
We do not collect, sell, rent, trade, or share your personal data with third parties.
