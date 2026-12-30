# Third-party notices for Skift

These notices identify third-party material and its upstream licenses. Skift's original source code is licensed under [GPL-3.0-only](LICENSE). See [NOTICE](NOTICE) for scope. The applicable license texts govern each component. See the [license directory](assets/licenses/) for local copies.

## Source adaptations

Skift modified and integrated the following components by 30 December 2026. The changes include package names, Android and Flutter integration, playback routing and ports to Dart and Java. File headers give additional details.

- [BitChord](https://github.com/TeamBitChord/BitChord/tree/7709344e7a1210945693155a7d61649e04b7bb0e) by Kushagra Singh and contributors and [ReChord v1.32.0](https://github.com/dabestakoh/ReChord/tree/v1.32.0) by @dabestakoh and contributors. Copyright (C) 2026 BitChord Project and ReChord Project, respectively. The projects use [GPL version 3](assets/licenses/GPL-3.0.txt), with separate terms for specific files. Skift includes adaptations of the Android USB DAC session and telemetry, device profiles, DSD playback, token handling and the Java port of ChunkedDataSource in the local just_audio package. See [ReChord's upstream notices](https://github.com/dabestakoh/ReChord/blob/v1.32.0/NOTICE).
- The audio fidelity report includes a Dart port of [ReChord's AudioFidelity](https://github.com/dabestakoh/ReChord/blob/v1.32.0/app/src/main/java/com/music/bitchord/playback/audio/AudioFidelity.kt), adapted from [Auris](https://github.com/OreoMuncher45/Auris) by OreoMuncher45. Copyright (C) 2026 BitChord Project and Auris contributors. The upstream file uses GPL-3.0-or-later.
- [Mornye](https://github.com/mornyeapp/Mornye/blob/main/NOTICE), Copyright 2026 zarzet, and BitChord Project, Copyright (C) 2026. The marked PCM, mixer, exclusive output and USB transport files under Android's bitperfect directories use [LGPL version 3 only](assets/licenses/LGPL-3.0.txt), which incorporates [GPL version 3](assets/licenses/GPL-3.0.txt).
- The BitChord audio sinks, routing, format conversion, device control and Bluetooth files marked Apache-2.0 retain the [Apache License 2.0](assets/licenses/Apache-2.0.txt). Copyright (C) 2026 BitChord Project.
- [Levyra DeepSound](https://github.com/LUC4N3X/Levyra-deepsound/tree/be2d992070b3c792d9d808d969235f6013526bcd) by LUC4N3X and contributors, [GPL version 3](assets/licenses/GPL-3.0.txt). Skift ports Spotify playlist detection, playlist loading and response parsing to Dart.

## Build and installation tools

- Android NDK runtime libraries include [LLVM runtime license notices](assets/licenses/LLVM-runtime.txt). The Android audio effect ABI definitions reference Android Open Source Project headers under Apache-2.0.
- [Gradle 9.5.0 wrapper](https://github.com/gradle/gradle/tree/v9.5.0/gradle/wrapper) and launchers, Gradle contributors, [Apache License 2.0](assets/licenses/Apache-2.0.txt).
- The optional root audio module installer adapts the [Magisk module installer](https://github.com/topjohnwu/Magisk/blob/master/scripts/module_installer.sh) by John Wu and contributors under [GPL version 3](assets/licenses/GPL-3.0.txt). Skift changed the installer message for supported module managers.

## Android libraries

| Component | Terms and credits |
| --- | --- |
| [usbdac 0.2.6](https://github.com/johnneerdael/usbdac/tree/v0.2.6) | GPL-3.0-only. Copyright (c) 2026 Flick Player Contributors and usbdac contributors. See the [upstream notice and Flick MIT terms](assets/licenses/usbdac-NOTICE.txt). |
| [InnerTubeX v0.13.2](https://github.com/MetrolistGroup/innertubex/tree/v0.13.2) | Metrolist contributors, GPL version 3. |
| [QuackJS 0.1.4](https://github.com/MetrolistGroup/quackjs/tree/0.1.4) | Metrolist contributors, GPL-3.0-only. [Upstream notices](https://github.com/MetrolistGroup/quackjs/blob/0.1.4/THIRD_PARTY_NOTICES.md) also describe the upstream test fixtures. |
| [libusb 1.0.27](https://github.com/libusb/libusb/tree/v1.0.27) | [Authors](assets/licenses/libusb-AUTHORS.txt), [LGPL version 2.1 or later](assets/licenses/LGPL-2.1.txt). The Android USB library links this code statically. |
| [Oboe 1.11.0](https://github.com/google/oboe/tree/1.11.0), AndroidX Media3, Kotlin, Ktor and OkHttp | Apache License 2.0. |
| AndroidX Camera and DataStore | Additional [libyuv](assets/licenses/libyuv-BSD.txt) and [Protobuf](assets/licenses/AndroidX-DataStore-Protobuf.txt) terms. |
| Jakarta Inject and SLF4J | [Jakarta notice](assets/licenses/Jakarta-Inject-NOTICE.md) and [SLF4J MIT license](assets/licenses/SLF4J-MIT.txt). |
| Google Play services, ML Kit and ODML | [Bundled third-party notices](assets/licenses/Google-SDK-notices.txt). The SDKs have separate [Google terms](https://developers.google.com/ml-kit/terms). |

## Flutter, visualization and data

- [Flutter](assets/licenses/Flutter-BSD.txt) and its packages retain their own terms. Flutter generates a separate NOTICES.Z file at build time. The local forks of [audio_service](packages/audio_service/LICENSE) and [just_audio](packages/just_audio/LICENSE) retain Ryan Heise and contributors' MIT notices. The latter also includes the ExoPlayer license. ReChord-derived additions are identified separately above.
- [Three.js r160](assets/licenses/Three.js-MIT.txt), Copyright © 2010-2023 three.js authors, MIT. The visualizer includes the minified module.
- [AutoEq](assets/licenses/AutoEq-MIT.txt), Copyright (c) 2018-2022 Jaakko Pasanen, MIT. Skift packages a derived fixed-band index. Measurement sources are credited in the index and may have separate rights.
- [Bricolage Grotesque](assets/fonts/bricolagegrotesque/OFL.txt), [Plus Jakarta Sans](assets/fonts/plusjakartasans/OFL.txt), [NDot](assets/fonts/ndot/OFL.txt) and [Urbanist](assets/fonts/urbanist/OFL.txt) include their SIL Open Font License 1.1 texts. Urbanist is Copyright 2021 The Urbanist Project Authors.

The upstream licenses include warranty disclaimers. The covered software is supplied without warranty to the extent provided by those licenses.
