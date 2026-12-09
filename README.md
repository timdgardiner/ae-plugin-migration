# ae-plugin-migration

A shell script for macOS that copies your third-party plug-ins, scripts and presets from one After Effects installation to another, for example from After Effects 2026 to 2027.

It only adds items the new installation is missing. It never overwrites or deletes anything, and by default it only shows what it would copy.

## Quick start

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

## Requirements

macOS and the built-in `/bin/bash`. The script uses `ditto` to copy, which comes with macOS.

## License

MIT. See [LICENSE](LICENSE).
