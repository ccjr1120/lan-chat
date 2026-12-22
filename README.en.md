# LAN Chat

[中文](README.md) | English

Share text, images, and files between Android devices, Macs, Windows PCs, and browsers on the same Wi-Fi network or personal hotspot. No account or external server is required.

One device hosts a session. Other devices can choose it from the nearby list, enter its address, or scan its QR code. Chat history and received files are stored on the host.

The Mac download is an Apple Silicon (arm64) DMG. Open it and drag LAN Chat to Applications.

## Preview (v1.0.1)

<img src="docs/screenshots/macos-home-en.png" alt="macOS home screen" width="720">

<img src="docs/screenshots/android-home-en.png" alt="Android home screen" width="280">

## Get started

1. Connect the devices to the same local network, or connect them to the host's hotspot.
2. Open the app on an Android device, Mac, or Windows PC and select **Create a session**.
3. The host shows a QR code and connection address automatically.
4. On another device, select the host under **Nearby sessions** or enter its address. You can also scan the QR code or open the address in a browser.
5. Once connected, send messages and files.

Each new session starts with an empty chat. Previous history is archived locally on the host, and previously received files are kept.

## Invite and connect

The initial invitation closes when another device joins. Use the QR button in the chat header to show the code again, copy the address, or change **Require my approval**.

When approval is enabled, new devices must wait for the host to accept them. When it is disabled, devices on the network that can reach the address can join directly. A device already approved during the current session can reconnect without another approval.

After switching networks or enabling a hotspot, select the refresh icon in the invitation panel. Use the address and port shown on the screen.

## Messages and files

- Type a message or select the attachment button to choose files.
- Select the folder icon to see synced files, newest first. In a wide Mac or Windows window, the files open in a side panel next to the chat. When reading older messages, use the down arrow to jump to the latest message.
- Select a received file to open it. On phones, use its share button to send it to another app.
- On Mac and Windows, right-click a file to open, copy (then paste it in Finder or File Explorer), show it in Finder or File Explorer, or share it. Saved files have a folder button that shows them directly.
- On Mac, Windows and in a browser, drag files into the chat to send them. You can also paste files copied in Finder or File Explorer, or screenshots, into the message box and confirm to send. Press Enter to send text or Shift+Enter for a new line.
- If a transfer is interrupted, send the file again.
- The device button in the chat header lists connected devices.

When the host returns to the home screen, the session ends. If other devices are connected, the host is asked to confirm first. A client disconnects when it returns home.

## Settings

Select the gear on the home or chat screen (or press ⌘, on Mac, Ctrl+, on Windows) to open Settings:

- General: device name (select Save; it takes effect the next time you create or join a session) and interface language.
- Appearance: light, dark, or follow the system.
- Files (Mac and Windows): download location. Files from other devices are saved to your Downloads folder by default. You can choose another folder or switch back. Files with the same name are saved as `name (1).ext`. Files you send are not copied there.
- Updates: current version, update check and automatic downloads.

## Windows and Android updates

For the first upgrade, get the Windows x64 setup EXE or Android APK from [Releases](https://github.com/ccjr1120/lan-chat/releases/latest). Close the Windows app before installing and use the Start menu shortcut afterwards.

Starting with 1.4.0, LAN Chat checks GitHub at launch and every 12 hours while running. Use Settings to check manually or disable automatic downloads. Installation waits for file transfers to finish. Windows installs on quit or restarts for a manual update. Android asks you to confirm installation in the foreground. Only update checks and downloads use GitHub. Messages and shared files stay on the local network.

## Network permissions

On Android, select Update in Settings and allow installs from LAN Chat if prompted. Return to the app to confirm installation. Windows installs for the current user without administrator rights.

On Mac and iPhone, allow LAN Chat to access the local network to find and connect to nearby devices.

The Mac app runs in the system sandbox. It can write to Downloads by default. When you choose another download folder in Settings, macOS remembers the permission, so you don't need to choose it again after restarting.

When a Windows PC is the host, Windows Firewall prompts the first time you create a session. Allow access on **private networks**. If the current network is marked as public, change it to private in Settings, or allow the app in Windows Firewall.

## Troubleshooting

**Can't connect?**

Make sure the devices are on the same Wi-Fi network or hotspot, and use the complete current address and port shown by the host. Refresh the address after changing networks. Some public or corporate networks isolate devices; try a personal hotspot instead.

**Why did the session disconnect when the host went to the background?**

The operating system may suspend or stop background apps. Keep the host app in the foreground during transfers.

**Why isn't my previous chat in the new session?**

Every new session starts empty. Previous history remains archived locally on the host and is not automatically displayed in the new session. Received files remain on the host.

**Is the connection encrypted?**

The connection uses plain HTTP and WebSocket and does not provide end-to-end encryption. Use it on a trusted local network. Join approval controls access to the session; it does not encrypt traffic.

## Mac updates

Starting in 1.2.0, LAN Chat checks at launch and every 12 hours. Use Settings or right-click the menu bar cat to check manually. Automatic downloads and installation on quit can be disabled in Settings. Closing the window keeps LAN Chat running. If you choose to restart for an update during a file transfer, the app waits for transfers to finish.
