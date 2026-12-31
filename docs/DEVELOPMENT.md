# Development

Isola is two native-feeling apps that share a design and a configuration format, not code. Comments and interface text are in Italian.

## Windows

```
isola-media.exe (Rust)  <-- lines of JSON -->  main process (Electron)  <-- IPC -->  windows (HTML)
reads the media controls                       music.js, claude.js,                  island, question bubble,
of Windows, sends commands                     claude-api.js, config.js              capture, script editor
```

The helper is separate so a media player that stops responding can't freeze the interface: if it goes silent, the app restarts it. The windows run sandboxed with context isolation and can only exchange a fixed set of messages.

You need Node.js 24 and Rust.

```sh
cd windows/helper
cargo build --release
mkdir ../app/bin
cp target/release/isola-media.exe ../app/bin/

cd ../app
npm ci
npm start          # run it
npm test           # unit tests
npm run package    # create windows/dist/Isola-win32-x64
```

From Linux, `windows/helper/build.sh` cross-compiles the helper with mingw-w64.

### Test the whole app

`windows/test/app.js` starts the real app with a fake player and a fake Claude, uses every feature with a real mouse and checks the result. It runs on Linux:

```sh
(cd windows/app && npx install-electron)
xvfb-run -a -s "-screen 0 1440x900x24" windows/app/node_modules/electron/dist/electron \
  --no-sandbox --disable-gpu windows/test/app.js
```

`windows/test/windows.js` needs a real Windows PC: it copies text and images from another program, checks that private items are skipped, and asks Windows whether the coffee widget keeps it awake. GitHub Actions runs both.

### Record the README clips

`bash windows/demo/record.sh` plays the scenes and writes the GIFs in `docs/media`. Songs, covers, lyrics and answers are invented for the demo.

## macOS

You need the Xcode command line tools, and Node.js for the tests.

```sh
bash macos/build.sh             # build, install in ~/Applications and open
bash macos/build.sh --package   # create macos/dist/Isola-macOS.zip for both architectures
bash macos/Tests/run.sh         # tests
```

Spotify and Music are read and controlled with AppleScript.

## Release

1. Update the version in `windows/app/package.json`, `windows/app/package-lock.json` and `macos/Info.plist`.
2. Add a section to `CHANGELOG.md`.
3. Push a tag such as `v3.3.0`, or publish a release with that tag from the GitHub website.

GitHub Actions tests both apps, builds them and publishes the release with the two downloads and their checksums.
