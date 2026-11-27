#!/usr/bin/env bash
# Exit 1 while an SVG <Text fontVariationSettings="'wdth' 75"> ends the app with Android's "Failed to parse float
# string", 0 once it draws and the app lives on, 2 when another step fails. Needs adb with one Android device of
# Android 8 or later attached (ANDROID_SERIAL picks one of several), node, yarn and a JDK.
set -u

package=com.reproducerapp
plain_label="plain text drawn"
variation_label="variation text drawn"
# The run's scratch folder, which the exit trap removes.
work=""

fail_step() {
    echo "step failed: $1"
    exit 2
}

# The path as the platform's own programs take it: Git Bash's /c/... becomes C:/... for adb on Windows.
native_path() {
    if command -v cygpath > /dev/null; then
        cygpath -m "$1"
    else
        printf '%s\n' "$1"
    fi
}

# Sets the named variable to a device property, without the carriage return adb's shell ends it with.
read_device_property() {
    local value
    value="$(adb shell getprop "$2")" || fail_step "adb shell getprop $2: ${value}"
    printf -v "$1" '%s' "${value//$'\r'/}"
}

dump_window() {
    adb shell uiautomator dump /sdcard/reproducer-window.xml > /dev/null 2>&1
    adb exec-out cat /sdcard/reproducer-window.xml > "$1" 2> /dev/null
    adb shell rm -f /sdcard/reproducer-window.xml
}

app_running() {
    local pid
    pid="$(adb shell pidof "${package}" 2> /dev/null)"
    [[ -n "${pid//$'\r'/}" ]]
}

# Prints what the run saw and exits with its verdict: whether the plain text drew (1 or 0), whether the text with
# fontVariationSettings drew (1 or 0), whether the app is running (1 or 0), and the crash buffer's lines.
verdict() {
    local plain=$1 variation=$2 alive=$3 crash=$4
    local plain_word=no variation_word=no alive_word=no
    [[ "${plain}" -eq 1 ]] && plain_word=yes
    [[ "${variation}" -eq 1 ]] && variation_word=yes
    [[ "${alive}" -eq 1 ]] && alive_word=yes
    echo "the SVG text with no fontVariationSettings drew: ${plain_word}"
    echo "the SVG text with fontVariationSettings=\"'wdth' 75\" drew: ${variation_word}; the app is running: ${alive_word}"
    if [[ -n "${crash}" ]]; then
        echo "the crash buffer:"
        printf '  %s\n' "${crash}"
    fi
    [[ "${plain}" -eq 1 ]] || { echo "SUMMARY: the app never drew the text with no fontVariationSettings, so the run cannot tell"; exit 2; }
    if [[ "${variation}" -eq 1 && "${alive}" -eq 1 ]]; then
        echo "SUMMARY: the text with fontVariationSettings draws and the app lives on; exit 0"
        exit 0
    fi
    if grep -qF 'Failed to parse float string' <<< "${crash}"; then
        echo "SUMMARY: drawing an SVG text with fontVariationSettings=\"'wdth' 75\" ends the app with Android's \"Failed to parse float string\"; exit 1"
        exit 1
    fi
    echo "SUMMARY: the text with fontVariationSettings did not draw, and the crash buffer holds no \"Failed to parse float string\", so the run cannot tell"
    exit 2
}

main() {
    local here app
    here="$(cd "$(dirname "$0")" && pwd)"
    app="${here}/ReproducerApp"
    work="$(mktemp -d)"
    trap 'if [[ -n "${work}" ]]; then rm -rf "${work}"; fi' EXIT

    local system node_version java_version
    system="$(uname -sm)"
    node_version="$(node --version 2>&1)" || fail_step "node --version: ${node_version}"
    java_version="$(java -version 2>&1)" || fail_step "java -version: ${java_version}"
    echo "${system}, node ${node_version}, ${java_version%%$'\n'*}"

    local device_state
    device_state="$(adb get-state 2>&1)"
    [[ "${device_state}" == "device" ]] || fail_step "adb get-state: ${device_state}"
    local model release sdk abi
    read_device_property model ro.product.model
    read_device_property release ro.build.version.release
    read_device_property sdk ro.build.version.sdk
    read_device_property abi ro.product.cpu.abi
    echo "device: ${model}, Android ${release} (API ${sdk}), ${abi}"
    [[ "${sdk}" -ge 26 ]] || fail_step "fontVariationSettings reaches Android from API 26; the device runs API ${sdk}"

    local install_output versions
    install_output="$(cd "${app}" && yarn install --frozen-lockfile --non-interactive 2>&1)" ||
        { printf '%s\n' "${install_output}" | tail -n 20; fail_step "yarn install"; }
    versions="$(cd "${app}" && node -p '["react-native", "react-native-svg"].map(n => n + " " + require(n + "/package.json").version).join(", ")' 2>&1)" ||
        fail_step "reading the versions: ${versions}"
    local svg_commit
    svg_commit="$(cd "${app}" && node -p 'require("./package.json").dependencies["react-native-svg"].split("#")[1]' 2>&1)" ||
        fail_step "reading react-native-svg's commit: ${svg_commit}"
    echo "${versions}, react-native-svg from software-mansion/react-native-svg@${svg_commit}"

    echo "== ./gradlew :app:assembleRelease -PreactNativeArchitectures=${abi}"
    local build_output
    build_output="$(cd "${app}/android" && ./gradlew --no-daemon --console=plain :app:assembleRelease \
        "-PreactNativeArchitectures=${abi}" 2>&1)" ||
        { printf '%s\n' "${build_output}" | tail -n 40; fail_step "the release build"; }

    local apk install_result
    apk="$(native_path "${app}/android/app/build/outputs/apk/release/app-release.apk")"
    install_result="$(adb install -r "${apk}" 2>&1)" || fail_step "adb install: ${install_result}"

    adb shell am force-stop "${package}"
    adb logcat -c || fail_step "adb logcat -c"
    adb shell am start -W -n "${package}/.MainActivity" > /dev/null || fail_step "starting ${package}"
    local hierarchy="${work}/window.xml" attempt plain=0 variation=0
    for ((attempt = 1; attempt <= 30; attempt += 1)); do
        dump_window "${hierarchy}"
        if grep -qF "content-desc=\"${plain_label}\"" "${hierarchy}"; then
            plain=1
        fi
        if grep -qF "content-desc=\"${variation_label}\"" "${hierarchy}"; then
            variation=1
            break
        fi
        if [[ "${plain}" -eq 1 ]] && ! app_running; then
            break
        fi
        sleep 1
    done
    sleep 2
    local alive=0 crash
    app_running && alive=1
    local crash_buffer="${work}/crash.txt"
    adb logcat -d -b crash > "${crash_buffer}" 2>&1 || fail_step "adb logcat -d -b crash"
    crash="$(tr -d '\r' < "${crash_buffer}" | grep -E 'FATAL EXCEPTION|IllegalArgumentException|Failed to parse float string|at com\.horcrux\.svg\.' | head -n 6 || true)"
    verdict "${plain}" "${variation}" "${alive}" "${crash}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
