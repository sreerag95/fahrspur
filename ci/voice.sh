# The natural voice: network and iPhone library, too large for the repository
set -e
B=https://github.com/k2-fsa/sherpa-onnx/releases/download
mkdir -p Vendor Fahrspur/Speech
[ -d Vendor/build-ios/ios-onnxruntime/1.27.0 ] || curl -fsSL --retry 4 $B/v1.13.4/sherpa-onnx-v1.13.4-ios.tar.bz2 | tar xj -C Vendor
[ -f Fahrspur/Speech/voice.bin ] || curl -fsSL --retry 4 $B/tts-models/sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2 | tar xj -C Fahrspur/Speech --strip-components 1
rm -f Fahrspur/Speech/README.md; ls -la Fahrspur/Speech
