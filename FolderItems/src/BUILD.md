# Building the macOS extension

Use the official Cockos REAPER SDK headers in a sibling `sdk/` directory and WDL in a sibling `WDL/` directory, as required by the SDK include paths. With Xcode command-line tools installed, build on Apple Silicon using

```sh
clang++ -std=c++17 -O2 -arch arm64 -dynamiclib -framework AppKit src/folder_items.mm -o reaper_folderitems-arm64.dylib
codesign --force --sign - reaper_folderitems-arm64.dylib
```

Run this command from the FolderItems directory. The `sdk/` and `WDL/` directories belong next to `folder_items.mm`. [REAPER SDK](https://github.com/justinfrankel/reaper-sdk) and [WDL](https://github.com/justinfrankel/WDL) provide these dependencies. The published binary was built for native REAPER on Apple Silicon. Restart REAPER after replacing it.
