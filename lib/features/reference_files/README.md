# Reference Files Feature

Local file-system browser for inspecting project/device reference folders, viewing images with pan/zoom, reading text files, and opening `.dst`, `.dhp`, and `.emb` designs directly in `ViewerScreen`.

## What lives here

- `FolderBrowserScreen`: Browses subdirectories and files under `baseDirectoryPath`.
- `FolderBrowserBloc`: Manages folder loading, folder search, file listing, and file search.
- `ImageViewerScreen`: Full-screen pan/zoom viewer for image files.
- `FilePreviewScreen`: Plain-text viewer and metadata preview for unknown files.
- `ReferenceFilesRepository`: Discovers live directories and files from disk.

## Files

- `lib/features/reference_files/reference_files.dart`
- `lib/features/reference_files/presentation/screens/folder_browser_screen.dart`
- `lib/features/reference_files/presentation/screens/viewer_screens.dart`
- `lib/features/reference_files/presentation/bloc/folder_browser_bloc.dart`
- `lib/features/reference_files/data/repositories/reference_files_repository_impl.dart`

## Flow chart

```
┌─────────────────────┐
│ FolderBrowserScreen │
└──────────┬──────────┘
           │ Tap Folder
           ▼
┌─────────────────────┐
│  FolderFilesPanel   │
└───┬──────┬──────┬───┘
    │      │      │
    ▼      ▼      ▼
 Image   Text/   .dst/.dhp/.emb
Viewer  Preview   ViewerScreen
```

### Mermaid

```mermaid
flowchart TD
    Browser[FolderBrowserScreen] --> Files[FolderFilesPanel]
    Files -->|Image| Img[ImageViewerScreen]
    Files -->|Text/Other| Prev[FilePreviewScreen]
    Files -->|Embroidery| Viewer[ViewerScreen]
```
