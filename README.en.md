# Dextra

<img src="docs/icon.png" width="96" alt="Dextra icon">

[简体中文](README.md) | English

A Finder right-click tool for macOS, written with Swift 6, SwiftUI, and Finder Sync. Empty areas, folders, single files, and multiple items each get their own menu. It is a native Xcode project with no third-party dependencies.

*Dextra* is Latin for "right hand". The icon is the letter D with a menu item sliding out to the right.

[Help](https://0xxu.github.io/dextra/en/) · [Privacy policy](https://0xxu.github.io/dextra/en/privacy.html)

<img src="docs/appstore/Screenshots%20%28English%29/1-new-file.png" alt="Create files with a right-click">

| <img src="docs/appstore/Screenshots%20%28English%29/2-your-menu.png" alt="Arrange your own menu"> | <img src="docs/appstore/Screenshots%20%28English%29/3-templates.png" alt="Keep your files as templates"> |
|---|---|
| <img src="docs/appstore/Screenshots%20%28English%29/4-quick-panel.png" alt="Copy paths and links in one click"> | <img src="docs/appstore/Screenshots%20%28English%29/5-search.png" alt="Find any action from the keyboard"> |

## Features

- **Create files.** Word, Excel, PowerPoint, plain text, Markdown, meeting notes, JSON, Swift, and CSV templates are built in, and you can write your own. File names and text can use `{{date}}`, `{{time}}`, and `{{folder}}`. Text can also use `{{name}}`. If a name is taken, Dextra adds a number and never overwrites the original file.
- **Name it first.** Choose New File with Name… to pick a template, edit the file name, and preview the text before you create it.
- **Save the clipboard.** Choose New from Clipboard… to save text as TXT or Markdown, or a screenshot as PNG.
- **Copy as.** Full path, file name, name without extension, shell arguments, relative path, file URL, Markdown link, Markdown checklist, and JSON array.
- **Open in your apps.** Choose which apps appear, and for which file extensions. Open in Terminal opens the current folder.
- **Favorite folders.** Jump to saved folders from the right-click menu or the menu bar icon.
- **Create a companion note.** Makes a Markdown note next to the files you select, with relative links to them.
- **AirDrop.** Opens the AirDrop window for the selected files.
- **Delete immediately.** Skips the Trash and can't be undone, so Dextra always asks first. Disks, apps, and personal folders such as Desktop and Documents can't be deleted this way.
- **Hide or unhide.** Off by default. Turn it on from the Hidden section of the Menu page.

## The app

- **Menu.** Edit the menu on the left and see it in Finder on the right. Items above the Dextra row show directly, and items below it go in its submenu. The preview never changes files.
- **Quick Panel.** Drop files to see every copy format and run menu actions. It works without the Finder extension.
- **Search.** Press ⌘K to find actions, templates, and favorite folders. Press ⌘1 to ⌘6 to switch pages.
- **Menu bar icon.** Dextra stays in the menu bar when you close its window. You can turn this off in Settings.
- **Backup.** Export your menu layouts, app rules, and templates as JSON, then import them on another Mac. Template text isn't encrypted, so check it before you share the file. Favorite folders and folder access stay on each Mac.

Dextra supports English and Simplified Chinese and follows the system language.

## Get started

1. Move `Dextra.app` to `/Applications` and open it. A four-step guide appears.
2. Open System Settings → General → Login Items & Extensions, choose By App, click the info button next to Dextra, and turn on File Providers. Some macOS versions call it Finder Extensions.
3. Choose your home folder and allow access. You won't be asked again for the folders inside it.
4. Right-click in a regular local folder. You can quit Dextra, because macOS loads the extension by itself.

## Access and limits

- The app and the extension are both sandboxed, use no temporary exception entitlements, and can only read and write folders you allow. Remove access at any time in Settings → Allowed Folders.
- Dextra doesn't use the network, collects no data, and doesn't need Full Disk Access or Accessibility access. It reads the clipboard only when you choose New from Clipboard…
- External disks aren't inside your home folder, so allow them separately. Writing to external disks hasn't been tested yet.
- macOS may not show the menu in iCloud Drive and other cloud folders, and other Finder extensions can conflict with it. Use Services → Use Selection in Dextra or the Quick Panel there.

## Build and test

You need a Mac with Apple silicon, macOS 14 or later, and Xcode with Swift 6. To build with your own account, change `DEVELOPMENT_TEAM` in `Config/Base.xcconfig` and the `com.Dextra` bundle ID. The App Group name must start with your team ID.

```sh
xcodebuild -project Dextra.xcodeproj -scheme Dextra -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData test
xcodebuild -project Dextra.xcodeproj -scheme Dextra -destination 'platform=macOS' \
  -configuration Release -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Release/Dextra.app
```

`App/` holds the settings window, system service, and Quick Panel. `Finder/` holds the Finder extension. `Shared/` holds menu rules, templates, and actions. `Tests/` uses Swift Testing. Translations are in `Shared/Localizable.xcstrings`. The source language is Chinese, so add English for any new text.

## License

The source is available for noncommercial use only under the [PolyForm Noncommercial License 1.0.0](LICENSE.md). You may view, use, change, and share it for free. You may not sell it or use it for any other commercial purpose. This is not an OSI-approved open source license.
