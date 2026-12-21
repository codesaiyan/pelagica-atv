# Pelagica for Apple TV

This is the Apple TV app for [Pelagica](https://github.com/PelagicaApp/pelagica), a client for [Jellyfin](https://jellyfin.org).

![Home](./.github/assets/pelagica-appletv-home.png)

## Screenshots

## tvOS

<table>
  <tr>
    <td>
      <img src="./.github/assets/pelagica-appletv-series.png" />
    </td>
    <td>
      <img src="./.github/assets/pelagica-appletv-homerows.png" />
    </td>
  </tr>
  <tr>
    <td>
      <img src="./.github/assets/pelagica-appletv-library.png" />
    </td>
    <td>
      <img src="./.github/assets/pelagica-appletv-search.png" />
    </td>
  </tr>
</table>

> Screenshots may include media artwork used for demonstration purposes only.

## Installation

### App Store

You can download the app on the [App Store](https://apps.apple.com/app/pelagica/id6811079730).

### TestFlight

You can join the [TestFlight beta](https://testflight.apple.com/join/CUsEZtDK) to try out beta builds of Pelagica for Apple TV. TestFlight builds may be unstable and are not guaranteed to work.

### Building it yourself

1. Install [Xcode](https://apps.apple.com/app/xcode/id497799835) 27 or later (the project targets tvOS 26.5 and uses the LazyState macro).
2. Clone the repository:

```bash
git clone https://github.com/PelagicaApp/pelagica-atv.git
cd pelagica-atv
```

3. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) and generate the project. The Xcode project is not in the repository; `project.yml` is the source of truth:

```bash
brew install xcodegen
./tools/generate-project.sh
```

4. Open the generated `Pelagica.xcodeproj` in Xcode. Swift Package Manager will resolve the [jellyfin-sdk-swift](https://github.com/jellyfin/jellyfin-sdk-swift) dependency on first build.
5. Select the `Pelagica` scheme and an Apple TV simulator or a physical Apple TV as the run destination.
6. If deploying to a physical Apple TV, select your own team under the target's _Signing & Capabilities_ tab so Xcode can code-sign the build.
7. Build and run (`Cmd+R`). On the first build, Xcode asks you to trust the LazyState macro. Allow it.

Re-run `./tools/generate-project.sh` after you change sources, `project.yml`, or `Package.resolved`.

## Discord

For discussions about Pelagica, join the [JellyfinCommunity](https://discord.gg/VKqprjh3Wr) and head to the `#pelagica` channel.

## Disclaimer

This project is a third-party frontend for Jellyfin and is not affiliated with the Jellyfin project.

Jellyfin is a media server designed to organize and stream legally obtained media. This project does not provide, host, or encourage access to pirated content.

The movie posters and images shown in the examples are not owned by me and are only used for demonstration purposes. All rights belong to their respective owners.

## License

This project is licensed under the GNU General Public License v3.0 - see the [LICENSE](./LICENSE) file for details.
