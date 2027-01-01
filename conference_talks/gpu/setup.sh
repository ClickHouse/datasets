#!/usr/bin/env bash
# Prepares a GPU machine (AWS Deep Learning Base AMI, Ubuntu 24.04, NVIDIA L4 or better) and starts the
# transcription as a systemd service. Run there, next to the .py files and jobs.jsonl:  bash setup.sh
#
# The results go to ~/talks/out on the EBS root disk. Videos, the venv and the models are on the
# instance's local NVMe, which a stop erases; running this again restores them.
set -euo pipefail
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAST=/opt/dlami/nvme/talks; OUT="$HOME/talks"
sudo mkdir -p "$FAST"; sudo chown "$USER" "$FAST"; mkdir -p "$OUT/out" "$OUT/err" "$FAST/media"
[ -L "$OUT/media" ] || ln -sfn "$FAST/media" "$OUT/media"
command -v ffmpeg >/dev/null || { sudo apt-get -qq update; sudo DEBIAN_FRONTEND=noninteractive apt-get -qq -o DPkg::Lock::Timeout=300 install -y ffmpeg python3-venv; }
if [ ! -x "$FAST/venv/bin/python" ]; then
    python3 -m venv "$FAST/venv"
    "$FAST/venv/bin/pip" -q install torch==2.14.1 torchvision --index-url https://download.pytorch.org/whl/cu126
    "$FAST/venv/bin/pip" -q install faster-whisper==1.2.1 rapidocr==3.10.1 onnxruntime opencv-python-headless nvidia-cublas-cu12 'nvidia-cudnn-cu12==9.*'
fi
export HF_HOME="$FAST/hf"
# Each model once, before the workers start: processes that download the same file at once corrupt it.
( cd "$SRC"; S="$("$FAST/venv/bin/python" -c 'import site; print(site.getsitepackages()[0])')"
  printf 'HF_HOME=%s\nLD_LIBRARY_PATH=%s\nPYTHONPATH=%s\nPYTHONUNBUFFERED=1\nPYTHONWARNINGS=ignore\n' \
      "$FAST/hf" "$S/nvidia/cublas/lib:$S/nvidia/cudnn/lib" "$SRC" > "$OUT/env"
  set -a; . "$OUT/env"; set +a
  "$FAST/venv/bin/python" -c 'import speech; speech.model()
import numpy as np, cv2, slides
img = np.full((1080, 1920, 3), 255, np.uint8); cv2.putText(img, "Hello slides", (200, 400), 0, 4, (0, 0, 0), 8)
assert slides.ocr(img)[0], "OCR reads nothing"' )
sudo tee /etc/systemd/system/talks.service >/dev/null <<U
[Unit]
Description=Transcribe conference talks
After=network-online.target
StartLimitIntervalSec=0
[Service]
User=$USER
WorkingDirectory=$SRC
EnvironmentFile=$OUT/env
# MPS lets the speech and OCR processes run on the GPU together; without it they take turns. Its server
# hangs when a client is killed, and every later process then waits for it for ever, so it lives and
# dies with this service: a leftover is killed first, and the new one is in this unit's control group.
ExecStartPre=-/usr/bin/pkill -9 -f nvidia-cuda-mps
ExecStartPre=/bin/sleep 2
ExecStartPre=/usr/bin/nvidia-cuda-mps-control -d
ExecStartPre=-/usr/bin/find $FAST/media -type f -delete
ExecStart=$FAST/venv/bin/python $SRC/worker.py $SRC/jobs.jsonl $OUT
Restart=on-failure
RestartSec=300
TimeoutStopSec=20
# All done: stop the machine in an hour, so that it does not go on costing money. The results are on the
# root disk, which a stop keeps. "sudo shutdown -c" calls it off. Not OnSuccess=, which a plain
# "systemctl stop" triggers as well.
ExecStopPost=+/bin/sh -c 'if [ "\$\$EXIT_CODE" = exited ] && [ "\$\$EXIT_STATUS" = 0 ]; then shutdown -h +60; fi'
[Install]
WantedBy=multi-user.target
U
# Without this, logind deletes the semaphores of the workers when the last SSH session of the user ends (RemoveIPC).
sudo loginctl enable-linger "$USER"
sudo systemctl daemon-reload
sudo systemctl enable --now talks.service
systemctl --no-pager status talks.service | head -5
