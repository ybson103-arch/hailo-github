#!/bin/bash
# best.pt → best.hef 변환 스크립트
# 대상: Raspberry Pi 5 + AI HAT+ (Hailo-8, 26 TOPS)
# 실행: bash hailo_convert.sh

set -e

MODEL_PT="best.pt"
MODEL_ONNX="best.onnx"
MODEL_HAR="best.har"
MODEL_HEF="best.hef"
NET_NAME="best"
HW_ARCH="hailo8"
IMAGE_SIZE=640
WHL_NAME=$(ls hailo_dataflow_compiler-*.whl 2>/dev/null | head -1)

# ── 파일 확인 ──────────────────────────────────────────────
if [ ! -f "$MODEL_PT" ]; then
    echo "[오류] $MODEL_PT 파일이 없습니다."
    exit 1
fi

if [ -z "$WHL_NAME" ]; then
    echo "[오류] hailo_dataflow_compiler-*.whl 파일이 없습니다."
    exit 1
fi

# ── 시스템 패키지 설치 ─────────────────────────────────────
echo "[1/5] 시스템 패키지 설치..."
sudo apt-get install -y graphviz graphviz-dev -q

# ── Python 패키지 설치 ─────────────────────────────────────
echo "[2/5] Python 패키지 설치..."
pip install ultralytics onnx onnxsim -q
pip install "$WHL_NAME" -q
pip install "pyparsing>=3.1" -q

# ── best.pt → best.onnx ────────────────────────────────────
echo "[3/5] best.pt → best.onnx 변환 중..."
python3 - <<PYEOF
from ultralytics import YOLO
model = YOLO("$MODEL_PT")
model.export(format="onnx", imgsz=$IMAGE_SIZE, opset=11, simplify=True, dynamic=False)
PYEOF

if [ ! -f "$MODEL_ONNX" ]; then
    echo "[오류] ONNX 변환 실패"
    exit 1
fi
echo "    완료: $MODEL_ONNX"

# ── best.onnx → best.har ───────────────────────────────────
echo "[4/5] best.onnx → best.har 변환 중..."
HAILO_BIN=$(which hailo || find /usr /root -name hailo -type f 2>/dev/null | head -1)

if [ -z "$HAILO_BIN" ]; then
    echo "[오류] hailo 실행파일을 찾을 수 없습니다."
    exit 1
fi

$HAILO_BIN parse onnx "$MODEL_ONNX" \
    --net-name "$NET_NAME" \
    --hw-arch  "$HW_ARCH"

if [ ! -f "$MODEL_HAR" ]; then
    echo "[오류] HAR 변환 실패"
    exit 1
fi
echo "    완료: $MODEL_HAR"

# ── best.har → best.hef ────────────────────────────────────
echo "[5/5] best.har → best.hef 컴파일 중..."
$HAILO_BIN compile "$MODEL_HAR" \
    --hw-arch    "$HW_ARCH" \
    --output-dir "."

if [ ! -f "$MODEL_HEF" ]; then
    echo "[오류] HEF 컴파일 실패"
    exit 1
fi

echo ""
echo "========================================"
echo "  변환 완료: $MODEL_HEF"
echo "  탐색기에서 우클릭 → Download"
echo "========================================"
