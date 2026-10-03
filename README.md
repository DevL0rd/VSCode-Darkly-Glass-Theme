# VSCode Darkly Glass Theme

Darkly Glass gives Visual Studio Code a KDE-friendly Darkly glass appearance with real per-pixel window transparency, an 80%-opaque Darkly base, transparent custom window controls, and KWin blur integration.

## What the installer does

- Installs the `Darkly Glass` VS Code color theme from the bundled VSIX.
- Selects the theme and VS Code's supported custom window controls.
- Enables Better Blur DX matching for the `code` window class when KDE tools are available.
- Applies two small, marked, reversible changes to VS Code's Electron `main.js` (or `mainImpl.js` next to it, where VS Code 1.140 and later moved that code) so the window is created with transparency and without an opaque native backing layer.
- Installs a `pacman` post-transaction hook that reapplies the patch after VS Code package updates.
- Preserves the previous VS Code and KWin settings for uninstall.

The patch does not alter VS Code's checksum-protected workbench files and does not suppress its integrity checker.

## Requirements

- Arch Linux, CachyOS, or another pacman-based distribution
- Visual Studio Code (`visual-studio-code-bin`) or a compatible Code installation
- `bash`, `perl`, `python`, `sudo`, and the `code` command
- KDE Plasma with Better Blur DX for background blur

## Install

```bash
git clone https://github.com/DevL0rd/VSCode-Darkly-Glass-Theme.git
cd VSCode-Darkly-Glass-Theme
./install.sh
```

Fully quit every VS Code process and reopen it after installation. A normal window reload is not sufficient because Electron window transparency is selected when the native window is created.

## Uninstall

```bash
./uninstall.sh
```

The uninstaller removes the update hook and VSIX, reverses the marked Electron patch, and restores settings captured during installation. It does not uninstall VS Code, Better Blur DX, or any system package.

## Update behavior

The installed pacman hook runs after supported Code packages are installed or upgraded. The patcher is idempotent: already-patched files are left alone, unmodified supported files are patched atomically, and unknown source layouts are rejected without changing the file.

If a future VS Code release changes its Electron bootstrap enough that the safe anchors no longer match, the package update still completes normally and the hook prints an unsupported-layout error. Update this project before forcing a patch onto that release.

## Supported installation paths

- `/usr/share/code/resources/app/out/main.js`
- `/usr/share/code-insiders/resources/app/out/main.js`
- `/usr/lib/code/out/main.js`
- `/opt/visual-studio-code/resources/app/out/main.js`
- `/opt/visual-studio-code-insiders/resources/app/out/main.js`

An explicit `main.js` path can also be passed to `lib/patch-vscode.pl`. When an `out/mainImpl.js` sits next to it, that file is patched instead.

## Development checks

```bash
./tests/test-patcher.sh
./lib/verify-vscode-integrity.sh
```

The color theme derives from Visual Studio Code's MIT-licensed default dark theme files. See [NOTICE](NOTICE).
