# LUMI state animations

States (assets/lumi_motion/<state>.json + poster .png + fr_<state>_*.webp):
greeting (welcome), idle, sleeping (idle 25s), attentive (composing),
processing (reading an attachment), thinking (waiting for reply),
writing (explaining the reply), ready (reply celebration), error (failed send).

Pipeline: tool/gen_lumi_frames.py DESK.mp4 SNOW.mp4 [states...] extracts 12fps
frames, removes backgrounds (u2net alpha matting), crops to a stable union box.
tool/make_lumi_lottie.py rebuilds the Lottie JSONs + posters. Re-run both after
swapping a clip (e.g. an enhanced desk video), then rebuild the APK per
OFFLINE-BUILD.md.
