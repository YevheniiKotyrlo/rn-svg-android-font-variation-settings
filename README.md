# Android: an SVG text with `fontVariationSettings` ends the app

![Build](https://github.com/YevheniiKotyrlo/rn-svg-android-font-variation-settings/workflows/Pre%20Merge%20Checks/badge.svg)

React Native 0.88.1, from the [React Native reproducer template](https://github.com/react-native-community/reproducer-react-native), with `react-native-svg` from its `main` at 8dbe875955d773a7d872f05b55f51b15d988bc42. `App.tsx` draws an SVG `<Text>` with no `fontVariationSettings` at once, and an SVG `<Text fontVariationSettings="'wdth' 75">` two seconds later, each with a caption under it.

## Steps

By hand, on an Android 8 or later device:

1. Build and install the release APK: `cd ReproducerApp && yarn install && cd android && ./gradlew assembleRelease && adb install -r app/build/outputs/apk/release/app-release.apk`.
2. Open the app. The first text draws; two seconds later the app closes, and `adb logcat -b crash` shows `java.lang.IllegalArgumentException: Failed to parse float string`.

Scripted: `./reproduce.sh`, with one Android device attached, builds and installs the app, opens it, and reads the window and the crash buffer. It exits 1 while the app ends with `Failed to parse float string`, 0 once the second text draws and the app lives on, and 2 when a step fails.
