set -euo pipefail
cd "$HOME/work/sahab-reconstructed"
desk="$1"; snow="$2"
encode(){ local src="$1" start="$2" len="$3" label="$4"; ffmpeg -v error -ss "$start" -i "$src" -t "$len" -an -vf 'fps=15,scale=320:180:flags=lanczos,setsar=1' -c:v libwebp_anim -quality 76 -compression_level 4 -loop 0 -y "assets/lumi_motion/$label.webp"; }
encode "$desk" 0.02 1.8 attentive
encode "$desk" 2.45 1.38 thinking
encode "$desk" 4.25 3.1 writing
encode "$snow" 0.00 0.90 idle
encode "$snow" 5.45 2.36 ready
