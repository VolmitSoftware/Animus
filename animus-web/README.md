# Animus Editor

The browser editor for Animus: NPCs, behaviors, conversations, quests, shops, GUIs, rigs and recordings. It opens a data folder or a zip in the browser, or edits a paired server live. Firebase Hosting serves it at `animus.volmitsoftware.com`.

| Folder | Contents |
| --- | --- |
| `app/` | The editor in plain Dart on Arcane UI. It imports no browser library, and its tests run on the Dart VM. |
| `web/` | The page around it: storage, connections, files and pictures of the browser, and `index.html` with the assets |
| `block_stage/` | The 3D picture of every stage, with its own [README](block_stage/README.md). The Gloss Editor holds the same package |
| `mcp_link/` | The connection to MCP clients on the same computer, with [its protocol](mcp_link/README.md). The same package stands in the other editors |
| `tool/` | The build and the browser checks |

Servers without an open port are reached through the relay that all Volmit editors share. It is in [VolmLib](https://github.com/VolmitSoftware/VolmLib/tree/master/editor-relay).

## Build and open

Needs Dart 3.13 or newer and Python 3.

```sh
(cd mcp_link && dart pub get)
(cd app && dart pub get)
(cd web && dart pub get)
tool/web.sh
```

`build/local/index.html` opens with a double click. It edits files but cannot pair with a server, because servers accept only `http` and `https` origins. In Chrome every HTML file that is opened from disk can read what this page stores, the workspaces and the key of its `animus-mcp.mjs` too. `build/jaspr/` is the site for hosting.

To build against local copies of Arcane UI, put a `pubspec_overrides.yaml` into `app/`, `web/` and `mcp_link/`. Git ignores it.

The 3D stage draws with textures and models of the Minecraft client. They belong to Mojang and never go into git, so every checkout makes them once from a client jar that a launcher, Loom or NeoForm keeps on your computer:

```sh
cd app
dart run tool/extract_minecraft_world_assets.dart --jar=<26.4.1 client jar> --version=26.4.1
```

Without them the editor works and draws no 3D. `test/model_pack_test.dart` fails when they are too old.

## MCP

**Agent access (MCP)** at the bottom right of an open workspace lets a program on the computer read the files, and change them in the browser. Its tools are in `app/lib/mcp/surface.dart`. `tool/web.sh` writes them into `animus-mcp.mjs`, the program that a person downloads from the panel and adds to an MCP client. It needs Node 20.

The access is off after every start, and goes off with another workspace or server. Every edit of a program is one step for undo. Nothing reaches a server until the person presses Apply.

## Test

```sh
(cd mcp_link && dart analyze && dart test && node --test program/test/*.test.mjs)
(cd block_stage && dart pub get && dart analyze && dart test)
(cd app && dart analyze && dart test)
(cd web && dart analyze && dart test -p vm)
node tool/walk.cjs
for check in tool/checks/*.cjs; do node "$check"; done
```

In `app/`, `dart test -x socket` leaves out the tests that open a port. The test of the workspace storage needs Chrome:

```sh
cd web && CHROME_EXECUTABLE=<Chrome> dart test -p chrome test/workspace_storage_browser_test.dart
```

`tool/walk.cjs` opens every screen, menu and dialog in eight runs: four widths, each light and dark, half of them hosted and half from disk. `node tool/walk.cjs hosted` is the short form with the four hosted runs, one theme for each width. The deploy workflow uses it, because the full form takes twice as long: 13 minutes on an M-series Mac. Run the full form before a pull request that changes how the editor looks.

The files in `tool/checks/` each go through one job, such as editing a chest window or sending changes to a server.

The walk and the checks load the finished build in a headless Chromium without a server. `PLAYWRIGHT_MODULE` names the folder of Playwright, `BUILD_DIR` another build, and `SHOTS_DIR` a folder for pictures.

`dart run tool/fake_server.dart`, started in `app/`, is a Minecraft server for the editor in memory. It prints a pairing link. Its options are at the top of that file, its test controls in `tool/fake_server/control.dart`.

## Generated files

Run these from `app/`:

| After a change of | Run |
| --- | --- |
| `schema/` | `dart run tool/embed_schemas.dart` |
| `examples/packs/` | `dart run tool/embed_starter_packs.dart` |
| the Minecraft version | `dart run tool/generate_entity_layers.dart --jar=<client jar> --classpath=<its libraries, joined by :>` |
| `lib/logic/npc/placeholder_skins.dart` | `dart run tool/generate_placeholder_skins.dart` |
| the Blockbench import | `dart run tool/write_pack_fixture.dart` |
| what the GUI editors create | `ANIMUS_WRITE_FIXTURES=1 dart test test/gui_defaults_contract_test.dart` |

The icons beside `index.html` are drawn from `web/web/assets/brand/animus-mark.svg`. Browsers keep `/assets/brand/` for a year, so a changed mark needs a new file name.

## Deploy

Pushes to master that change `animus-web/`, `schema/` or `examples/` go live through `.github/workflows/animus-web-firebase-hosting.yml` after its tests, build and browser checks. By hand, with the client textures extracted:

```sh
tool/web.sh
GOOGLE_APPLICATION_CREDENTIALS=<service account path> npx -y firebase-tools deploy --only hosting --project animus-editor --non-interactive
```

Never paste, print or commit the service account key.
