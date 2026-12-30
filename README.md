# Macrium Restore Menu for Windows 11

Adds **Restore** to the new Windows 11 context menu for Macrium Reflect `.mrimg` images, without switching back to the classic Windows 10 menu.

## Requirements

- Windows 11, 64-bit (x64)
- Macrium Reflect installed in `C:\Program Files\Macrium\Reflect`
- An administrator account

Confirmed to appear in the menu on Windows 11 26H2 (build 26300.10253) with Macrium Reflect 8.0.7783.

## Installation

1. Open the [latest release](https://github.com/lokisaus/macrium-restore-menu-win11/releases/latest) and download the `MacriumRestoreMenuWin11` ZIP file.
2. Right-click the ZIP, choose **Extract All** and extract it to a folder. Do not run the installer from inside the ZIP.
3. Save your work. Explorer will restart, and open folder windows will close.
4. Open the extracted folder and double-click `Install.bat`.
5. If Windows shows a security warning, check that the file came from this repository before you continue.
6. Select **Yes** in the User Account Control (UAC) prompt.
7. Type `1` and press **Enter**.
8. Wait for the green **Installed.** message, then press **Enter** to close the window.
9. Right-click a `.mrimg` file and choose **Restore**.

> **Warning:** a restore overwrites the destination. Always check the target disk in Macrium Reflect before you confirm.

## Uninstallation

1. Run `Install.bat` again and select **Yes** in the UAC prompt.
2. Type `2` and press **Enter**.

This removes both the package and its certificate.

## Troubleshooting

**The item does not appear**

1. On Windows versions with the customizable menu, open **Settings > Personalization > Context menu** and check that the extension is turned on. It is listed as `Restore for .mrimg files`.
2. Run `Install.bat`, type `3` and press **Enter**. This creates `diagnostics.txt` in the same folder. The file may contain your Windows user name, so check it before sharing.

**"Class not registered" in the diagnostics**

This can happen even when the item works, because the test runs as administrator. If **Restore** appears in the menu, ignore it.

**Installation is blocked**

Smart App Control or an antivirus may block the extension, because its certificate does not come from a recognized authority.

## How it works

The first level of the Windows 11 menu accepts `IExplorerCommand` handlers from apps with package identity. This project is a small DLL that implements that command, delivered in an MSIX package. It runs:

```
"C:\Program Files\Macrium\Reflect\ReflectBin.exe" /r "file.mrimg"
```

The `/r` switch is not listed in the Macrium command-line documentation we checked.

### Certificate

The package is signed with its own self-signed certificate, which the installer adds to the computer's **Trusted People** store. The private key was deleted after signing.

## Building

| Path | Content |
| --- | --- |
| `src/` | Extension source code |
| `package/` | MSIX manifest and icons |
| `dist/` | Signed package and installer |
| `build.sh` | Compiles, packs and signs (Linux) |

`build.sh` creates a new certificate on every run. Uninstall the old version with its own installer before installing a new build.

## Credits

Created by **lokisaus ([@lokisaus](https://github.com/lokisaus))** and **Claude** (Anthropic).

Unofficial project, not affiliated with Macrium (Paramount Software UK Ltd).
