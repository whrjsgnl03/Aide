#!/bin/bash
# 내장 로컬 음성 준비: ONNX Runtime(Microsoft 공식 NuGet) + Supertonic 3 모델(고정 리비전)을
# build.noindex/vendor 에 받아 둔다. 이미 있으면 건너뛴다. (용량이 커서 git 에는 넣지 않는다)
set -euo pipefail
cd "$(dirname "$0")/.."
V=build.noindex/vendor
ORT_VER=1.32.0
ST_REPO=Supertone/supertonic-3
ST_REV=724fb5abbf5502583fb520898d45929e62f02c0b   # supertonic 1.3.1 파이썬 패키지가 쓰는 리비전과 같다
mkdir -p "$V"

if [ ! -f "$V/libonnxruntime.dylib" ]; then
  echo "ONNX Runtime $ORT_VER 받는 중 (Microsoft NuGet)…"
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  curl -fsSL -o "$T/ort.nupkg" "https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/$ORT_VER/microsoft.ml.onnxruntime.$ORT_VER.nupkg"
  unzip -q -o "$T/ort.nupkg" "runtimes/osx-arm64/native/libonnxruntime.dylib" LICENSE ThirdPartyNotices.txt -d "$T/x"
  cp "$T/x/runtimes/osx-arm64/native/libonnxruntime.dylib" "$V/libonnxruntime.dylib"
  mkdir -p "$V/licenses"; cp "$T/x/LICENSE" "$V/licenses/onnxruntime-LICENSE.txt"; cp "$T/x/ThirdPartyNotices.txt" "$V/licenses/onnxruntime-ThirdPartyNotices.txt"
fi

M="$V/Supertonic"
if [ ! -f "$M/onnx/vector_estimator.onnx" ]; then
  echo "Supertonic 3 모델 받는 중 (약 380MB)…"
  mkdir -p "$M/onnx" "$M/voice_styles"
  base="https://huggingface.co/$ST_REPO/resolve/$ST_REV"
  for f in onnx/duration_predictor.onnx onnx/text_encoder.onnx onnx/vector_estimator.onnx onnx/vocoder.onnx \
           onnx/tts.json onnx/unicode_indexer.json LICENSE \
           voice_styles/F1.json voice_styles/F2.json voice_styles/F3.json voice_styles/F4.json voice_styles/F5.json \
           voice_styles/M1.json voice_styles/M2.json voice_styles/M3.json voice_styles/M4.json voice_styles/M5.json; do
    curl -fsSL -o "$M/$f" "$base/$f"
  done
fi
if [ ! -f "$V/licenses/supertonic-code-MIT.txt" ]; then   # 추론 코드는 공식 Swift 예제를 옮김
  mkdir -p "$V/licenses"
  curl -fsSL -o "$V/licenses/supertonic-code-MIT.txt" https://raw.githubusercontent.com/supertone-inc/supertonic/main/LICENSE
fi
echo "내장 음성 준비 완료: $V"
