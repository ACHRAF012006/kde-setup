# Catalog and publisher reference

## Item identifiers

The app reads `items/<category>/<slug>/store.json` on `main` and `user/<github-login>`. The catalog uses each item's Git tree ID to detect changes, including a changed script or asset without a version bump. Set a meaningful `version` on every release so users can compare versions. A component update becomes visible to every installed theme that uses it. Unchanged components and the theme record retain their installed revision.

| Category | Content |
| --- | --- |
| `setup` | Complete theme manifests and existing scripted setups |
| `theme` | Base artwork, existing themes, splash screens and legacy publisher packages |
| `global`, `plasma`, `colors`, `style` | Global themes, Plasma styles, color schemes and application styles |
| `icons`, `cursor`, `decoration` | Icon themes, pointers and window frames |
| `fx`, `ks`, `widget` | KWin effects and scripts, Plasma widgets and docks |
| `app`, `integration`, `layout`, `wall` | Applications, integration services, desktop layouts and wallpapers |

Additional categories appear under Other. The publisher retains the original category assignments for existing component formats to preserve published IDs.

## Complete themes

Only `kind: "theme-pack"` in the setup category creates a complete theme. Older setup manifests keep their scripts. The following example references existing main-catalog components and works on a publisher branch.

```json
{
  "kind": "theme-pack",
  "name": "Evening",
  "version": "1.0.0",
  "description": "A Willow appearance with an optional wallpaper.",
  "author": "Your GitHub login",
  "license": "GPL-3.0-only",
  "requires": [
    {"id": "main/theme/clean", "version": ">=1.2,<2"}
  ],
  "optional": ["main/wall/hanabi"],
  "compatibility": {
    "distributions": ["arch", "cachyos"],
    "plasma": ">=6.0,<7",
    "sessions": ["wayland", "x11"]
  },
  "modes": ["dark"],
  "previewComponents": ["main/theme/clean"]
}
```

* In a manifest, `widget/clock` resolves on the same branch. `main/widget/clock` explicitly selects main and `@alice/widget/clock` selects Alice’s branch. In the GUI and CLI, an unprefixed ID always denotes main. The publisher writes explicit cross-branch references.
* Provide at least one required component. Required and optional IDs must be disjoint. Theme packs reference independently installable components. Put the payload, setup code and packages in those components. A cover can be local to the pack.
* Each edge accepts an ID or an object with `id` and `version`. Numeric dotted releases support `=`, `==`, `!=`, `<`, `<=`, `>` and `>=`. Separate simultaneous bounds with commas. A missing comparison operator means equality. Legacy free-form display versions continue to work without a requirement. Setup Store uses the current published revision and reports a mismatch when it cannot satisfy a bound.
* `conflicts` lists incompatible item IDs. Resolution checks both directions, shared version requirements and installed dependents. Installation walks required edges and selected extras once, dependencies first. Missing items, cycles, version conflicts and unsupported software block the plan. Publisher validation includes all optional paths.
* `compatibility` can constrain `plasma`, `kwin`, `distributions` and `sessions`. Distribution checks include `ID_LIKE`. `hardware` can request `laptop`, `wifi`, `bluetooth`, `touchpad` and `hotspot`. Only hardware problems can be overridden. `manual: true` excludes an item from the default bulk selection.
* Presentation fields include `summary`, `icon`, `homepage`, `modes`, `warnings`, `featured` (0–90), `previews` and `previewComponents`. A preview entry has `path`, `label` and optional `thumbnail` of `crop`, `top` or `fit`. Use relative PNG, JPEG or WebP paths. A legacy `screenshot` works too. Preview borrowing reads an item's own images without creating dependency edges or copying files. A pack can borrow previews only from its members.

## Individual components

A script item runs `install.sh` through Bash and may provide `uninstall.sh` and `configure.sh`. It receives `STORE_ITEM_DIR` and, when present, `STORE_CUSTOM_FILE`. The existing `customize` controls and deferred tray restart request are supported. A plain manifest with no installer is invalid unless it is a theme pack.

For new items the `managed` object gives Setup Store enough information to track files, settings and backups. An item may also provide legacy script fallbacks for older clients. The current engine always prefers the managed recipe. For example, a color scheme with a neighboring `Evening.colors` file can use the following manifest.

```json
{
  "name": "Evening Colors",
  "version": "1.0",
  "packages": {"pacman": ["kconfig"]},
  "managed": {
    "files": {"item/Evening.colors": "data/color-schemes/Evening.colors"}
  }
}
```

| Recipe field | Meaning |
| --- | --- |
| `files` | Source to destination map. Sources are `item/`, `stage/` or a source alias. Targets use `data/` for XDG user data, `config/` for XDG user settings or `bin/` for `~/.local/bin`. Claim a whole directory only for a component-owned package. |
| `sources` | A lowercase alias maps to a GitHub `repo` and a full 40-character `commit` hash. The builder exports each revision once per transaction. |
| `prepare` | Relative Bash script that produces files under `$STORE_STAGE`. Source aliases become `$STORE_SOURCE_<ALIAS>` in uppercase. `$STORE_COMPONENTS` contains the planned installed IDs as JSON. A staged `settings.json` can add generated settings. Keep preparation free of desktop side effects. |
| `settings` | KConfig file → group → key → value. Use `/` for nested groups. Shared files can have different owners for different keys. |
| `apply`, `watch`, `preserve` | Apply script, list of extra KConfig paths it can change, and files whose pre-apply bytes must be preserved. Declare all affected paths. |
| `variants`, `palettes` | Known preset values and Plasma palettes for changes made by mode switching. |
| `native`, `project` | Shared CMake build profiles for `effect`, `menu`, `shape` and `dock`, plus the source project directory. Each profile owns a distinct user plugin location. |
| `widgets`, `unit`, `wallpaper`, `layout` | IDs of provided applets, a user service or path unit, an installed wallpaper target or an opt-in layout script. Layouts need the panel result contract in [panels.py](../store/panels.py). |

Use `packages.pacman` and `packages.aur` for system requirements. Keep privileged operations out of preparation and apply scripts. AUR items still require paru or yay. Scripts, upstream build files and publishers must be trusted. Declarative paths do not sandbox executable code.

## Publish and update

1. Use **Publish** to choose an existing local component or choose **Complete theme**. Enter a name and version. For themes, assign required and optional roles. Use a cover or let the store show existing component images.
2. Choose **Check draft** and inspect **View metadata**. Local preview supports validation without contacting GitHub. The release step requires a signed-in account with push access to the selected repository.
3. Publish from the installed application. The publisher stages the selected item in a private working clone under the store data directory, checks the previous tree and pushes `user/<login>`. Save any local edits in that clone before publishing. Refresh the catalog if the item changed. Keep package symlinks relative and point them at existing files inside the component. The main application branch remains separate.
4. Reuse the same name and category to publish an update. Keeping a component ID stable lets every theme resolve it automatically. To edit an existing bundle choose it in the theme publisher. A new cover is optional.

The CLI can validate a bundle with version requirements without publishing.

```bash
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store publish theme-pack "Evening" \
  --required 'theme/clean>=1.2,<2' --optional wall/hanabi \
  --version 1.0.0 --dry-run
```

Omitting `--dry-run` submits a release to GitHub. Review the repository and account first.

## Implementation map

* [backend.py](../store/backend.py) provides branch discovery, the working-tree preview, package installation and the original public API.
* [marketplace.py](../store/marketplace.py) normalizes metadata and resolves the graph. [planner.py](../store/planner.py) produces the shared review. The installer rechecks the reviewed trees, state, compatibility and package decisions under an exclusive lock.
* [engine.py](../store/engine.py) handles a single component and a full theme through the same transaction. [build.py](../store/build.py) stages artifacts. [managed.py](../store/managed.py) tracks ownership. [transaction.py](../store/transaction.py) records recoverable preimages. [panels.py](../store/panels.py) and [wallpaper.py](../store/wallpaper.py) handle the Plasma-specific lifecycle.
* [publishing.py](../store/publishing.py) creates drafts, validates references and handles publisher branches. [app.py](../store/app.py) and [cli.py](../store/cli.py) expose the same backend to Kirigami and the terminal.

## Switching complete themes

Use `conflicts` for components that cannot coexist. The planner checks both declarations and saved installed records. Internal conflicts block the selection. An installed conflict can be removed in the same transaction after approval. Required theme owners are also listed for removal. Optional edges detach, independent apps can block the operation, and automatic dependencies are collected only after their last owner goes away. A retained shared component is installed or updated once.

The CLI requires `--replace-conflicts` for this review and a separate `--confirm-layout` for destructive panel changes. Updating all items cannot grant either permission. The engine rebuilds and compares the reviewed plan under the install lock, prepares artifacts before removal, and restores managed files and KConfig on failure.
