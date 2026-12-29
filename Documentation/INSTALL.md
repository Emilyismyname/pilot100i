# Installing on the owner's iPhone, for free

The iMac builds the app file, GitHub is the backup. AltServer on the iMac signs it with a free Apple ID and installs it. The owner reported on 2026-12-23 that the app is on the iPhone. Which computer was used is not recorded.

Checked on 2026-12-23:
- AltServer for Mac needs macOS 11 or later ([altstore.io](https://altstore.io)). The iMac has 15.8.5 since 2026-12-29. It does not need Xcode for this.
- AltServer 1.8.7 for Windows does not work on the owner's PC: Smart App Control blocks its signing library `ldid.dll`, which is not signed. Leave Smart App Control on.

## Make the app file
On the iMac: `Tools/imac.sh app-file`, about 2 minutes, makes `/tmp/pilot100i-app-file/Pilot100i.ipa`.

On GitHub: `git push -f origin main:build-app`, wait about 3 minutes, `git fetch origin app-file`, then `git show origin/app-file:Pilot100i.ipa > Pilot100i.ipa`. The commit message on `app-file` is the commit it was built from. In the owner's Jude Vault, `Files`, every build gets the next number and the older ones stay: `Pilot100i rev 2.ipa` (66c283f, 2026-12-28), `Pilot100i rev 3.ipa` (942cde5, 2026-12-29, built on the iMac), then rev 4.

## First time, about 20 minutes, by the owner
1. On the iMac, go to altstore.io and download **AltServer macOS**. Move it to Applications and open it. A small icon appears in the menu bar at the top.
2. Connect the iPhone by cable, unlock it and tap **Trust**.
3. In Finder, click the iPhone in the side bar, tick **Show this iPhone when on Wi-Fi** and click **Apply**.
4. Click the AltServer icon, **Install AltStore**, then the iPhone. Sign in with an Apple ID. A separate free one keeps the main account out of it.
5. On the iPhone: Settings, General, **VPN & Device Management**, tap the Apple ID, tap **Trust**.
6. On the iPhone: Settings, Privacy & Security, turn on **Developer Mode**. The iPhone restarts.
7. Get `Pilot100i.ipa` onto the iPhone: in the OneDrive app, open Jude Vault, Files, the `Pilot100i rev` file with the highest number, and save it to the Files app.
8. Open AltStore, **My Apps**, tap **+**, and choose that file.

## Keeping it working
An app signed with a free Apple ID opens for 7 days. AltStore renews it by itself when the iMac is awake, AltServer is open there and both are on the same Wi-Fi. By hand: AltStore, My Apps, **Refresh All**.

A newer rev goes over the old one in the same way. Do not delete the app first: that also deletes the aircraft and flights in it.
