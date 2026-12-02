# iPod Nano

<img src="docs/icon.png" width="128" alt="iPod Nano icon">

A small macOS app to fill a classic iPod nano from Spotify links. Paste a Spotify track, album or playlist link and the app finds a matching audio source, downloads it as a tagged AAC file, adds it to a playlist in the Music app, and lets Finder sync it to your iPod.

## Highlights

- Paste or drop Spotify track, album and playlist links; metadata comes from Spotify's public embed pages (no Spotify account or API key).
- Finds a matching source with [yt-dlp](https://github.com/yt-dlp/yt-dlp), preferring results whose duration matches the track.
- Converts with ffmpeg to AAC 256 kbps `.m4a` with title, artist, album and cover art, the format the iPod handles best.
- Adds songs to a `Nano` playlist in the Music app (or another playlist you choose); files live in `~/Music/Nano`.
- Shows what is already on the playlist, with search, sorting and removal.
- Opens Finder so the iPod syncs when plugged in.

## Requirements

- macOS 26 or later
- Swift 5.10 toolchain (Xcode 26 or newer)
- `yt-dlp` and `ffmpeg` (Homebrew: `brew install yt-dlp ffmpeg`), found in `/opt/homebrew/bin` or `/usr/local/bin`
- Automation permission for the Music app (asked on first use)
- An iPod that syncs through Finder, set to sync the playlist

## Build and run

```sh
./build.sh            # builds build/iPod Nano.app
./build.sh --install  # also copies it to /Applications
```

Compile only:

```sh
cd app && swift build -c release
```

`build.sh` signs with a local self-signed identity if present (default `Kevyn Dev`, override with `SIGN_IDENTITY`). Otherwise it signs ad-hoc with a designated requirement pinned to the bundle identifier.

The UI is in Brazilian Portuguese.

## Disclaimer

This is a personal project, intended for personal use with music you have the rights to (for example, tracks you own or that are licensed for download). You are responsible for complying with the terms of service of YouTube and any other source, with the yt-dlp license, and with copyright law in your country. The app does not bypass DRM and does not download anything from Spotify.

Not affiliated with, endorsed by or sponsored by Spotify, Apple, or YouTube. Spotify, iPod, Music and Finder are trademarks of their respective owners.

## License

MIT, see [LICENSE](LICENSE).
