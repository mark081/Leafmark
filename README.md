# Leafmark

Leafmark is a read-only Markdown viewer for macOS. Choose **File → Open** (⌘O), drop a document into the window, or use **Open With → Leafmark** in Finder. You can select multiple files to open them in separate windows.

## Reading

- Click a heading in the outline to jump to that section.
- Preview and Source use the full reading pane. Hide the sidebar with **⌥⌘S** for more room.
- Use **⌘F** to search and **⌘G** to find the next match.
- Click **Source** or press **⇧⌘M** to see the original Markdown.
- Use **Aa** to pick a typeface and switch between light, dark, and system appearance.
- Use **⌘P** for printing or the macOS **Save as PDF** action.
- Edit the original in any text editor. Leafmark checks for saved changes every 1.5 seconds while the window is visible.

## Mermaid diagrams

Leafmark renders diagrams offline in Preview. Open a standalone `.mmd` or `.mermaid` file directly, or put a fenced `mermaid` block in a Markdown document.

````markdown
```mermaid
flowchart LR
    A([Boat launch]) --> B{Calm water?}
    B -->|Yes| C[Paddle to the island]
    B -->|No| D[Walk the lakeshore]
```
````

Diagrams keep their natural size in a wide window. In a narrow window they shrink by up to 15%, then scroll sideways within the diagram to keep labels readable.

Choose **Expand** to view a diagram at 100% and adjust its zoom. **Fit** shows the entire diagram. **Fit Width** lets you enlarge it to fill the pane. Press **Esc** or choose **Done** to return to the document.

Choose **Code** above a diagram to see or copy the Mermaid syntax. If a block fails to render, Leafmark shows the original code and an error beside it. The rest of the document stays readable.

The bundled renderer supports flowcharts, sequence diagrams, class diagrams, entity relationships, state diagrams, Gantt charts, and more. Diagrams are static. External images, links, and scripts inside diagrams are disabled.

## File support and privacy

Leafmark reads UTF-8 and byte-order-marked UTF-16 text. The preview supports headings, emphasis, lists, tasks, blockquotes, tables, fenced code, strikethrough and links. Embedded HTML appears as plain text.

Images referenced with relative paths can load from the document's folder and its subfolders. HTTPS images require a click to load. External links open in the default browser or email app. Links to other local Markdown files open in the viewer.

Use **File → Open Recent → Clear Recent Files** to remove the file history. Leafmark registers as an alternate viewer and leaves the default Markdown app unchanged.

## Build and test

Build on a Mac with Xcode 26 and its command-line tools. No package downloads are needed. The build targets the current Mac architecture and macOS 14 or later.

```sh
./build.sh
open build/Leafmark.app
```

The app is ad hoc signed for local use. The build includes the prebuilt icon. Its vector drawing source is in `Icon/DrawIcon.swift`.

Run `./build.sh --test` in a logged-in Mac desktop session. A separate test window checks rendering and file handling using temporary documents and exits automatically.

## Bundled dependencies

The offline parser is markdown-it 15.3.0, bundled from the official npm package's `dist/browser/markdown-it.umd.min.js`. Its MIT license is included in `Resources/Vendor/markdown-it.LICENSE`.

The parser's SHA-256 digest is `d8cd5e99cbd1d729ca6baf67f749bccf02dcddd3e894edb7b4b302c6c45f8224`.

The diagram renderer is Mermaid 13.0.0, bundled from the official npm package's `dist/mermaid.min.js`. Its [MIT license](Resources/Vendor/mermaid.LICENSE) and [third-party notices](Resources/Vendor/mermaid.THIRD_PARTY_NOTICES) are included in the app.

The renderer's SHA-256 digest is `bf855332d909c8a5ec994c173e012110dea009ff1fc5d562cd736a76d4971bc5`.
