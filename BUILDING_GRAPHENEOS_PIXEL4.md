# Building GrapheneOS for Pixel 4 (flame) — Unofficial DIY Guide

Status: living document — maintained as we progress
Last updated: 2025-11-06 14:52
Current Stage: Keys generated, waiting for factory image download

IMPORTANT
- Pixel 4/4 XL (flame/coral) are end-of-life. Firmware, vendor blobs, and bootloader will not receive fixes. This guide is purely for personal experimentation.
- GrapheneOS upstream does not support this device anymore; you are responsible for pinning repos, integrating device trees, and maintaining your own builds.

What you’ll produce
- A reproducible, signed GrapheneOS-derived build for Pixel 4 (flame):
  - OTA package (for sideload updates)
  - Factory images package (for fastboot flashing)
  - Your own AVB/boot verification keys so you can lock the bootloader with your key

High-level flow
1) Prepare host (Debian) build environment
2) Choose Android base (likely Android 13, last major for Pixel 4)
3) Initialize repo with GrapheneOS manifest for that base
4) Add/override device+kernel repos for Pixel 4 via local manifest (pin exact commits)
5) Sync sources
6) Download last Pixel 4 factory images, extract vendor blobs into the tree
7) Generate signing keys (APK/signing and AVB)
8) Build target-files and tools
9) Sign, then generate OTA and factory images
10) Flash images and lock with your AVB key; then update via OTA going forward

Forking strategy (recommended)
- Do NOT fork all GrapheneOS repos. Maintain:
  - Your own manifest repo (or just local_manifests in your workspace) pinning exact commits
  - Fork only repos you actually modify (likely device, kernel, and possibly vendor-related scripts)
- Pin every project to an immutable commit for reproducible builds. Avoid floating branches.

Hardware and OS requirements
- Host OS: Debian stable (bookworm) or newer
- Storage: 250–400GB free (source, out/, and caches)
- RAM: 32GB+ recommended (16GB minimum with patience)
- CPU: 8+ cores recommended

1) Prepare host environment (Debian)
Packages (baseline):
- OpenJDK 17 JDK, git, curl, python3, rsync, zip, unzip, bc, build-essential, ccache, libxml2-utils, xsltproc, lz4, zstd, jq, gnupg, repo tool

Install repo tool (preferred upstream binary):
- Place repo in ~/bin to keep system clean.

Commands (proposed):

```bash
sudo apt update
sudo apt install -y openjdk-17-jdk git curl python3 rsync zip unzip bc build-essential ccache libxml2-utils xsltproc lz4 zstd jq gnupg
mkdir -p "$HOME/bin"
curl -o "$HOME/bin/repo" https://storage.googleapis.com/git-repo-downloads/repo
chmod a+x "$HOME/bin/repo"
# Ensure ~/bin precedes other PATH entries in your shell init (~/.profile for login shells, or ~/.zshrc for zsh):
if ! grep -q 'export PATH="$HOME/bin:$PATH"' "$HOME/.zshrc"; then echo 'export PATH="$HOME/bin:$PATH"' >> "$HOME/.zshrc"; fi
# Activate for current shell
export PATH="$HOME/bin:$PATH"
```

Java toolchain setup:
- Ensure Java 17 is default:

```bash
java -version
# If not 17, set via update-alternatives:
sudo update-alternatives --config java
sudo update-alternatives --config javac
```

Optional quality-of-life:

```bash
# ccache speeds up rebuilds
export USE_CCACHE=1
ccache -M 100G  # adjust to taste
```

2) Choose Android base
- Pixel 4 last OS major: Android 13 (T). Choose a specific AOSP tag (e.g., android-13.0.0_rXX) and the corresponding GrapheneOS branch.
- Decision needed: exact tag/branch pair to pin. Fill when selected:
  - AOSP tag: TODO_AOSP_TAG (e.g., android-13.0.0_r84)
  - GrapheneOS manifest branch: TODO_GOS_BRANCH (e.g., 13)

3) Create workspace

```bash
# choose a workspace directory (example uses current one)
mkdir -p src keys
```

4) Initialize repo (GrapheneOS manifest)
- GrapheneOS uses a manifest that replaces stock AOSP repos with hardened forks.
- Manifest URL (confirm upstream): https://github.com/GrapheneOS/platform_manifest

```bash
cd src
repo init -u https://github.com/GrapheneOS/platform_manifest -b TODO_GOS_BRANCH
```

5) Add Pixel 4 device+kernel via local manifest
- Since Pixel 4 is unsupported upstream, you must inject device and kernel repos (and pin them). Two approaches:
  A) Use GrapheneOS’s historical device/kernel forks at the last commit that supported flame/coral
  B) Fall back to AOSP device/kernel repos for coral/flame (works if GrapheneOS framework changes remain compatible; may require patching)

- Create local manifest directory and file:

```bash
mkdir -p .repo/local_manifests
$EDITOR .repo/local_manifests/pixel4.xml
```

- Example skeleton (fill in real commits; pick either GrapheneOS forks or AOSP upstream for these projects):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <!-- Default GrapheneOS remote & branch are defined by the main manifest via repo init -->

  <!-- Option 1: AOSP device+kernel for coral/flame pinned to an Android 13 tag -->
  <remote  name="aosp" fetch="https://android.googlesource.com/" />
  <project name="device/google/coral" path="device/google/coral" remote="aosp" revision="TODO_AOSP_TAG" />
  <project name="kernel/google/coral" path="kernel/google/coral" remote="aosp" revision="TODO_KERNEL_TAG_OR_COMMIT" />

  <!-- Option 2: GrapheneOS forks (historical). Use exact commits, not branches. Uncomment and fill if available. -->
  <!--
  <remote  name="grapheneos" fetch="https://github.com/GrapheneOS/" />
  <project name="device_google_coral" path="device/google/coral" remote="grapheneos" revision="TODO_COMMIT_SHA" />
  <project name="kernel_google_coral" path="kernel/google/coral" remote="grapheneos" revision="TODO_COMMIT_SHA" />
  -->

  <!-- If vendor extraction scripts/repos need overrides, add them here too. -->
</manifest>
```

Notes
- Pixel 4 codename: flame; Pixel 4 XL: coral. The shared board/device tree is typically under device/google/coral.
- Vendor blobs live under vendor/google_devices/flame and vendor/google_devices/coral after extraction.

6) Sync sources

```bash
repo sync -c -j"$(nproc)" --force-sync --no-clone-bundle --prune
```

7) Acquire factory images and extract vendor blobs
- Download the last official Pixel 4 (flame) factory images that match your chosen Android 13 build (exact build ID must correspond to the device trees you pinned).
- Verify checksums:

```bash
sha256sum flame-*.zip
```

- Extract proprietary blobs using the device tree scripts:

```bash
# Example paths; adjust the -i path to your downloaded factory image zip
cd device/google/coral
./extract-files.sh -n -i /path/to/flame-factory-image.zip
# If required, also extract coral XL for completeness:
./extract-files.sh -n -i /path/to/coral-factory-image.zip
cd -
```

- After extraction, verify vendor directories exist:
  - vendor/google_devices/flame/proprietary
  - vendor/google_devices/coral/proprietary (if extracted)

8) Generate signing keys
- Two sets: APK/release keys and AVB key (for Verified Boot).

APK/signing keys (AOSP tooling):

```bash
# From the source tree root
mkdir -p "$PWD/../keys"
for k in releasekey platform shared media networkstack bluetooth sdk_sandbox; do \
  development/tools/make_key "$PWD/../keys/$k" "CN=$k, O=Personal Build, C=US"; \
done
```

AVB key and public key (pkmd):

```bash
# RSA 4096 for AVB
openssl genrsa -out "$PWD/../keys/avb.pem" 4096
# avbtool is in external/avb when the tree is synced; use the wrapper from PATH if provided
python3 external/avb/avbtool extract_public_key \
  --key "$PWD/../keys/avb.pem" \
  --output "$PWD/../keys/avb_pkmd.bin"
```

9) Build target-files and tools

```bash
# From repo top (src)
source build/envsetup.sh
# Product name for Pixel 4 is typically aosp_flame for AOSP-derived builds
lunch aosp_flame-user
# Build target-files and releasetools
m -j"$(nproc)" target-files-package otatools
```

Artifacts location
- target-files: out/target/product/flame/obj/PACKAGING/target_files_intermediates/*-target_files-*.zip

10) Sign and create OTA/factory images

```bash
# Paths
TF="$(ls out/target/product/flame/obj/PACKAGING/target_files_intermediates/*-target_files-*.zip | tail -n1)"
KEYDIR="$PWD/../keys"
SIGNED_TF="out/target/product/flame/signed-target_files.zip"

# Sign target-files with your keys
build/tools/releasetools/sign_target_files_apks \
  -o -d "$KEYDIR" "$TF" "$SIGNED_TF"

# Generate OTA package (incremental requires a base; start with full)
build/tools/releasetools/ota_from_target_files \
  -k "$KEYDIR/releasekey" "$SIGNED_TF" \
  "out/target/product/flame/ota-flame.zip"

# Generate factory images (fastboot-flashable images + scripts)
build/tools/releasetools/img_from_target_files \
  "$SIGNED_TF" "out/target/product/flame/factory-flame.zip"
```

11) Flashing + locking with your AVB key
WARNING: Unlocking wipes data.

```bash
# Boot to bootloader (adb reboot bootloader)
fastboot flashing unlock   # confirm on device; this wipes data

# Flash your AVB public key so you can lock the bootloader with your key
fastboot flash avb_custom_key "$PWD/../keys/avb_pkmd.bin"

# Flash factory images (script is inside the factory zip)
cd out/target/product/flame
unzip -o factory-flame.zip -d factory-flame
cd factory-flame
# This runs series of fastboot flash commands; review the script first
./flash-all.sh

# After successful boot and verification, re-lock
fastboot flashing lock
```

12) Updating your device (future OTAs)
- Build a new signed target-files/OTA as above, then sideload from recovery:

```bash
adb reboot recovery
adb sideload out/target/product/flame/ota-flame.zip
```

13) Maintenance and repo pinning
- Keep a copy of your .repo/manifests and .repo/local_manifests with exact revisions.
- Consider mirroring/forking only the device+kernel repos and your manifest. Upstream GrapheneOS repos can remain tracked by commit SHA.
- If the GrapheneOS framework diverges from AOSP device repos, you may need to cherry-pick device/kernel patches from historical GrapheneOS commits.

14) Troubleshooting
- Lunch target missing aosp_flame: ensure device/google/coral repo exists and envsetup.sh ran without errors.
- Proprietary vendor not found: verify extract-files.sh ran against the correct factory image build matching your chosen tag.
- AVB errors or red state: ensure you flashed avb_custom_key derived from your avb.pem before locking; ensure images were signed using that same avb key (signing step above embeds it).
- Build breaks in frameworks-kernel interface: your device repos may not match framework branch; revisit pinned commits or switch to historical GrapheneOS device/kernel forks.

Appendix — Selecting good revisions
- Find last GrapheneOS release that supported flame/coral (release notes, tags, or commit history) and harvest exact SHAs for:
  - device/google/coral (GrapheneOS fork if available)
  - kernel/google/coral (GrapheneOS fork if available)
  - Any vendor extraction overlays used back then
- If unavailable, start with AOSP’s android-13.0.0_rXX for device/google/coral and the matching kernel tag (or commit referenced by AOSP manifests for that tag).

Appendix — Key hygiene
- Back up keys/ securely and offline. Losing keys means you cannot generate matching OTAs or re-sign images compatible with your installed AVB key.
- Never publish private keys.
