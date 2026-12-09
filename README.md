# ae-plugin-migration

Scripts that copy your third-party plug-ins, scripts and presets from one After Effects installation to another, for example from After Effects 2026 to 2027. There's a shell script for macOS and a PowerShell script for Windows.

It only adds items the new installation is missing. It never overwrites or deletes anything, and by default it only shows what it would copy.

## Quick start (macOS)

For Windows, see [Windows](#windows) below.

```bash
git clone https://github.com/timdgardiner/ae-plugin-migration.git
cd ae-plugin-migration
./ae-migration.sh            # preview: lists what would be copied
./ae-migration.sh --apply    # actually copy
```

With no options, the script copies from your second-newest After Effects installation to the newest one in `/Applications`.

## Options

| Option | What it does |
| --- | --- |
| `--from YEAR\|PATH` | Source installation. Default: the second-newest one found. |
| `--to YEAR\|PATH` | Destination installation. Default: the newest one found. |
| `--apply` | Copy the items. Without it, the script only lists them. |
| `--no-presets` | Skip the `Presets` folder. |
| `--exclude PATTERN` | Skip another path, relative to the After Effects folder, e.g. `"Plug-ins/Effects/SomePlugin"`. Can be repeated. |
| `-h`, `--help` | Show the help. |

`YEAR` must be a full four-digit year, such as `2026`. Otherwise, give the full path to the installation folder.

### Examples

```bash
./ae-migration.sh --from 2026 --to 2027 --apply
./ae-migration.sh --from "/Applications/Adobe After Effects 2025" --to 2027
./ae-migration.sh --to "/Applications/Adobe After Effects (Beta)"
```

## What it copies

The script compares the `Plug-ins`, `Scripts` and `Presets` folders of the two installations and lists every file or folder the destination doesn't have.

- Plug-in bundles (`.plugin`, `.bundle`, `.aex` and similar) are copied whole and never merged.
- Folders that ship with After Effects are skipped, because Adobe sometimes renames or removes files in them between versions:
  - `Plug-ins/(AdobePSL)`
  - `Plug-ins/Cineware by Maxon`
  - `Plug-ins/Extensions`
  - `Plug-ins/Keyframe`
  - `Plug-ins/Effects/mochaAE`
  - `Scripts/(support)`
  - `Scripts/(instructional)`

## Things to know

- **Quit After Effects first.** The script won't copy while it's running.
- **You may be asked for your Mac password.** The script asks only when a destination folder isn't writable by your user, which is common for folders inside `/Applications`.
- **Some plug-ins need reinstalling or reactivating** for a new version, even after copying. For example, Red Giant and Trapcode plug-ins are managed through the Maxon App.
- **Beta builds** such as "Adobe After Effects (Beta)" have no year in their folder name, so they aren't picked automatically. Pass them with `--from PATH` or `--to PATH`.

### Not covered

- Plug-ins in the shared Adobe folder, `/Library/Application Support/Adobe/Common/Plug-ins/`. All After Effects versions already use these, so they don't need copying.
- Your own presets and preferences in `~/Documents/Adobe/After Effects 20XX/` and `~/Library/Preferences/Adobe/After Effects/`.

## Windows

`ae-migration.ps1` does the same job on Windows. It looks for installations in `C:\Program Files\Adobe` and works on the `Plug-ins`, `Scripts` and `Presets` folders inside each one's `Support Files` folder.

Windows blocks downloaded scripts by default, so run it with `-ExecutionPolicy Bypass`. In a PowerShell window, from the repository folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\ae-migration.ps1           # preview
powershell -ExecutionPolicy Bypass -File .\ae-migration.ps1 -Apply    # actually copy
```

The options match the macOS script, written PowerShell-style:

| Option | What it does |
| --- | --- |
| `-From YEAR\|PATH` | Source installation. Default: the second-newest one found. |
| `-To YEAR\|PATH` | Destination installation. Default: the newest one found. |
| `-Apply` | Copy the items. Without it, the script only lists them. |
| `-NoPresets` | Skip the `Presets` folder. |
| `-Exclude PATTERN` | Skip more paths, relative to `Support Files`, e.g. `"Plug-ins\Effects\SomePlugin"`. Separate several with commas. |
| `-Help` | Show the help. |

A path can be the installation folder (`C:\Program Files\Adobe\Adobe After Effects 2026`) or its `Support Files` folder.

Differences from macOS:

- **Run PowerShell as administrator** when the destination is in `Program Files`, which is usual. The script checks before copying and tells you if it needs this: right-click PowerShell and choose **Run as administrator**.
- It checks whether After Effects is running by looking for the `AfterFX` process.

The Windows script hasn't yet been tested on a Windows machine, so run a preview first and check the list before using `-Apply`.

## Requirements

- **macOS:** the built-in `/bin/bash`. The script uses `ditto` to copy, which comes with macOS.
- **Windows:** Windows PowerShell 5.1, which comes with Windows 10 and 11, or PowerShell 7.

## License

MIT. See [LICENSE](LICENSE).
