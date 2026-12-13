# Mumixic Legacy (V1.0.0)

## About the App

Mumixic Legacy is a lightweight native music streaming client designed specifically for classic 32-bit Apple devices. Inspired by the clean, typographic Windows Phone music experience, it brings modern music discovery, queue radio recommendations, synced lyrics, offline downloads, and high-quality audio playback to legacy hardware without requiring modern iOS runtimes.

## Features

* **Home & Discovery**
  * Multi-section YouTube Music Home and Explore feed featuring Recently Played, Quick Picks, New Releases, Curated Moods, and Trending Music Videos.
  * Switchable **Grid View** and **List View** across Home, Artist pages, and Playlists to browse songs and albums as square cover tiles or classic lists.
  * Edge-to-edge hero artwork headers on Artist and Playlist pages with overlaid titles, bottom gradient scrims, and quick Play/Shuffle controls.
  * Direct access to community playlists, artist profiles, top songs, albums, singles and EPs, featured playlists, similar artists, and artist biographies.
  * Full "See All" views for browsing extended artist catalogs and playlists.

* **Live Search**
  * Instant debounced search across songs, artists, and community playlists.
  * Automatic keyboard dismissal when scrolling through search results.

* **Rich Audio Streaming & Fallback**
  * Streams audio directly from YouTube Music with quality selection across High AAC, Lossless (where available), and Data Saver modes.
  * Built-in JioSaavn stream fallback (up to 320 kbps AAC) to ensure reliable playback while keeping YouTube Music queue recommendations.
  * Configurable stream priority (Both YouTube + JioSaavn, YouTube Only, JioSaavn Only, or JioSaavn Preferred).
  * Local stream relaying for smooth progressive and segmented audio playback on older media engines.

* **Lyrics Support**
  * Time-synced lyrics support with automatic scrolling, active-line highlighting, and tap-to-seek to jump to any timestamp.
  * Automatic fallback to plain lyrics when synced timing is unavailable.
  * Accessible in both Portrait mode and side-by-side Landscape split view.

* **Now Playing & Queue Management**
  * Draggable Now Playing sheet with stacked MiniPlayer bar and swipe-to-dismiss gesture.
  * Single unified **Cover / Lyrics / Up Next** mode button (single-tap to cycle views, long-press to select directly).
  * Up Next radio seeding that automatically populates recommended tracks when a song starts playing, advancing sequentially through the queue.
  * Full queue controls: Play Next, Add to Up Next, skip to track, swipe-to-remove, shuffle, and repeat one.
  * Optional live audio codec and bitrate stats display (toggleable in Settings).

* **Library, Playlists & Offline Mode**
  * Dedicated Favourites collection with one-tap star toggling across Now Playing and playlist views.
  * Create, manage, and customize personal playlists with custom cover artwork from the photo library for both tracks and playlists.
  * Save community playlists directly into your personal library.
  * Offline music downloads saved locally for playback without an internet connection, with download progress tracking.

* **Background Audio & System Integration**
  * Continuous background playback while locked or switching apps.
  * Lock screen artwork, song title, artist, album, and elapsed duration display.
  * Lock screen controls and wired earphone inline button support (play/pause, next, previous).

* **Account & Settings**
  * Optional Google sign-in and manual cookie import for personalized YouTube Music recommendations, displaying the connected account profile photo, name, and email/handle.
  * Audio quality, stream source, Now Playing Playback Stats visibility, and image/URL cache management options.

* **Adaptive Responsive Interface**
  * Pure vector-drawn interface icons for crisp rendering across Retina and non-Retina screens.
  * Automatic layout scaling across compact iPod touch/iPhone displays and large iPad screens in both Portrait and Landscape orientations.

## Compatibility

* **Operating System Support:**
  * **iOS 5.0 - 6.x:** Binary compatibility, legacy networking, classic alert/action sheet presenters, and legacy remote control event handling. *(Note: On stock iOS 5 - 8 devices without updated root certificates or modern TLS 1.2 cipher support, HTTPS requests to modern streaming CDNs may require updated certificates or a TLS-capable relay.)*
  * **iOS 7.0 - 8.x:** Native session networking, pull-to-refresh, and iPad popover action sheet support.
  * **iOS 9.0 - 10.3.4:** Full native streaming, lock screen integration, background audio, and direct TLS playback (tested target profile for iPod touch 5th generation on iOS 9.3.5).
  * **iOS 11.0 and later:** Not supported, as Apple removed support for 32-bit applications starting with iOS 11.

* **Supported Hardware (32-bit Universal):**
  * **iPod touch:** 3rd generation (32GB/64GB), 4th generation, and 5th generation.
  * **iPhone:** iPhone 3GS, iPhone 4, iPhone 4S, iPhone 5, iPhone 5c, and newer devices running iOS 10.3.3 or earlier.
  * **iPad:** Original iPad, iPad 2, iPad 3, iPad 4, iPad mini (1st generation), and later models running iOS 10.3.3 or earlier.

* **Display & Orientation Support:**
  * Supports Portrait and Landscape orientations on iPhone and iPod touch.
  * Supports all four orientations (Portrait, Portrait Upside Down, Landscape Left, Landscape Right) on iPad with a two-column split Now Playing layout.

## No Affiliation Disclaimer

Mumixic Legacy is an independent, community-developed open-source project. It is **not affiliated with, endorsed by, sponsored by, or connected to YouTube, Google, JioSaavn, LRCLIB, Microsoft, or Apple Inc.** All product names, logos, brands, and trademarks are the property of their respective owners and are used strictly for identification and compatibility purposes.

## License

This project is licensed under the **MIT License**. See the accompanying license terms for full details.
