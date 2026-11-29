# AppNexus — Phone & Windows App Manager

A native **Flutter Windows** desktop application to manage your **Android phone (via ADB or Direct Wi-Fi QR / USB MTP)** and **Windows PC apps & caches** from one place.

## Download
- **Latest Windows Installer**: [GitHub Releases](https://github.com/ivaibhavshah/app-nexus/releases/latest) (all versions: [Releases](https://github.com/ivaibhavshah/app-nexus/releases))

## Features
- **Overview**: Live Windows PC RAM/drives + Android phone RAM, storage, battery, screenshot capture, and Wireless ADB pairing.
- **Android Apps**: Category segregation, usage time, live RAM (`dumpsys meminfo`), APK install, uninstall/disable (with OEM fallback), force stop, and cache trim.
- **Phone Gallery & Files**: Gallery View (default) + List View, image previews, multi-select Copy/Move/Delete, **1-Click Copy/Move All to PC** organized strictly by **File Type** (`Images/`, `Videos/`, `Audio/`, `Documents/`, `APKs/`, `Other/`), and **PC → Phone** multi-file & folder transfer.
- **Direct Connect (No USB Debugging)**: Wi-Fi QR Code file transfer + USB MTP folder copy.
- **Windows PC**: Installed apps + live RAM/CPU, process killer, WinGet search & install, Startup Manager.
- **Cache & Tools**: Windows Temp/Browser/Thumbnail cache cleaner + Android cache trim & power tools.

## Project Structure
```
├── lib/
│   ├── main.dart                  # App shell, dark theme & navigation
│   ├── models/app_models.dart     # Shared data models & app categorizer
│   ├── services/                  # adb_service, windows_service, direct_transfer_service
│   ├── screens/                   # Overview, AndroidApps, PhoneMedia, DirectConnect, WindowsApps, CacheCleaner
│   ├── widgets/nexus_ui.dart      # Custom dark-theme UI components
│   └── utils/process_runner.dart  # Process, PowerShell & native Windows dialogs
├── windows/                       # Flutter Windows C++ runner
├── adb_tools/                     # Bundled adb.exe + DLLs for standalone distribution
├── installer/AppNexus.iss         # Inno Setup script for single-file Windows installer
└── pubspec.yaml
```

## Build & Create Standalone Installer
```powershell
flutter pub get
flutter build windows --release
Copy-Item adb_tools\* build\windows\x64\runner\Release\adb_tools\ -Force
# Compile single installer (requires Inno Setup 6)
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\AppNexus.iss
```
The output installer is generated at `release\AppNexus-Setup-v1.0.0.exe`.
