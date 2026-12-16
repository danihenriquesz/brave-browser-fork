#!/bin/bash
# Build the arm64 device app on macOS, with a separate, clean output directory.
set -euo pipefail
mobile="$(cd "$(dirname "$0")" && pwd)"
root="${1:?Pass an empty build directory}"
mkdir -p "$root"
root="$(cd "$root" && pwd)"
if [[ -e "$root/src" || -e "$root/Payload" || -e "$root/Brave-Profiles.ipa" ]]; then
  echo "Use a fresh build directory to avoid mixing revisions." >&2
  exit 1
fi
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
node --version
pnpm --version
df -h "$root"
python3 "$mobile/prepare.py" ios "$root/src/brave"
# Public builds do not have Brave's service credentials. Developers can supply
# their own build configuration; the default placeholders leave services that
# require authentication unavailable.
if [[ -n "${BRAVE_IOS_BUILD_ENV_FILE:-}" ]]; then
  cp "$BRAVE_IOS_BUILD_ENV_FILE" "$root/src/brave/.env"
else
  cat > "$root/src/brave/.env" <<'BRAVE_CONFIG'
brave_services_key=dummy
service_key_aichat=dummy
service_key_search=dummy
service_key_stt=dummy
gn_args_brave_ios_developer_options_code=dummy
# iOS framework links do not produce this optional copy of the binary.
gn_args_save_unstripped_output=false
BRAVE_CONFIG
fi
cd "$root/src/brave"
export PATH="$PWD/vendor/depot_tools:$PATH"
pnpm run init --target_os=ios --no-history
df -h .
# The bundled Node binary defaults to a 2 GiB heap, which is too small for the
# wallet Webpack build. Set the limit in the GN action so Siso always sees it.
python3 - "$root/src/brave/build/node_action.gni" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
before = '''    response_file_contents = [
      rebase_path(node_bin, root_build_dir),
      rebase_path(_node_script, root_build_dir),'''
after = '''    response_file_contents = [
      rebase_path(node_bin, root_build_dir),
      "--max-old-space-size=4096",
      rebase_path(_node_script, root_build_dir),'''
if source.count(before) != 1:
    raise SystemExit("Could not safely configure Node build memory")
path.write_text(source.replace(before, after))
PY
# Run the official pre-action explicitly and stream each Node subprocess so CI
# shows build progress while preserving its failure status.
python3 - ios/brave-ios/scripts/scheme_preaction.py --platform_name iphoneos --configuration Release <<'PY'
import importlib.util
import subprocess
import sys

script = sys.argv.pop(1)
spec = importlib.util.spec_from_file_location("brave_scheme_preaction", script)
if spec is None or spec.loader is None:
    raise SystemExit("Could not load Brave's iOS build pre-action")
preaction = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preaction)

def run_node_streaming(args, stdout=None):
    subprocess.run([preaction.node.GetBinaryPath(), *args], stdout=stdout, check=True)
    return ""

preaction.node.RunNode = run_node_streaming
sys.exit(preaction.main())
PY
test -d ../out/ios_current_link/BraveCore.xcframework
test -f ../out/ios_current_link/args.xcconfig
xcodebuild -project ios/brave-ios/App/Client.xcodeproj \
  -scheme 'Release (No Core)' -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$root/DerivedData" \
  -archivePath "$root/Brave.xcarchive" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY='' DEVELOPMENT_TEAM='' BASE_BUNDLE_ID=io.github.danihenriquesz.brave \
  COMPILER_INDEX_STORE_ENABLE=NO archive
cd "$root"
app=Brave.xcarchive/Products/Applications/Client.app
test -s "$app/Client"
xcrun lipo -verify_arch arm64 "$app/Client"
mkdir Payload
ditto "$app" Payload/Client.app
/usr/bin/zip -qy -r Brave-Profiles.ipa Payload
python3 "$mobile/verify-ipa.py" Brave-Profiles.ipa
