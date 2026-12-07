#!/usr/bin/env bash
# Makes looping H.264 test streams for fake_camera.py (needs ffmpeg: brew install ffmpeg).
#
#   ./make_streams.sh OUT_DIR [picture.jpg]
#
# Without a picture: synthetic scenes only. With a picture (use one you own or
# one with a free licence): it also becomes a slowly zooming "camera view"
# (view_main / view_sub).
set -euo pipefail
OUT="${1:?usage: make_streams.sh OUT_DIR [picture.jpg]}"
PIC="${2:-}"
mkdir -p "$OUT"
X=(-c:v libx264 -profile:v baseline -preset veryfast -tune zerolatency -g 15 -r 15
   -x264-params aud=1:repeat-headers=1 -bsf:v h264_mp4toannexb -f h264)
FF=(ffmpeg -hide_banner -loglevel error -y)

# Colour test pattern (daytime), HD + grid sizes.
"${FF[@]}" -f lavfi -i testsrc2=s=1280x720:r=15 -t 8 -vf format=yuv420p "${X[@]}" "$OUT/main.h264"
"${FF[@]}" -f lavfi -i testsrc2=s=640x360:r=15 -t 8 -vf format=yuv420p "${X[@]}" "$OUT/sub.h264"

# Greyscale "night vision" scene (infrared look): exercises night detection + filter.
"${FF[@]}" -f lavfi -i testsrc2=s=1280x720:r=15 -t 8 -vf "format=gray,eq=brightness=0.06:contrast=0.55,noise=c0s=8:allf=t,format=yuv420p" "${X[@]}" "$OUT/night_main.h264"
"${FF[@]}" -f lavfi -i testsrc2=s=640x360:r=15 -t 8 -vf "format=gray,eq=brightness=0.06:contrast=0.55,noise=c0s=8:allf=t,format=yuv420p" "${X[@]}" "$OUT/night_sub.h264"

# A bright block crossing a dark, grainy street: exercises motion zones.
"${FF[@]}" -f lavfi -i "color=c=0x2c2c2c:s=640x360:r=15:d=8" -f lavfi -i "color=c=0xd0d0d0:s=40x70:r=15:d=8" \
  -filter_complex "[0:v]noise=c0s=10:allf=t[bg];[bg][1:v]overlay=x='-40+t*100':y=40:shortest=1,format=yuv420p" \
  -t 8 "${X[@]}" "$OUT/motion.h264"

# A camera with sound: quiet hiss with a loud half-second beep 4 s into each 8 s loop.
cp "$OUT/sub.h264" "$OUT/sound.h264"
"${FF[@]}" -f lavfi -i "aevalsrc='if(between(mod(t\,8)\,4\,4.5)\,0.8*sin(2*PI*880*t)\,0.01*(random(0)-0.5))':s=8000:d=8" \
  -ac 1 -c:a aac -b:a 32k -f adts "$OUT/sound.aac"

if [[ -n "$PIC" ]]; then
  "${FF[@]}" -loop 1 -i "$PIC" -t 8 -vf "scale=1920:1080,zoompan=z='1+0.0008*on':d=1:s=1280x720:fps=15,format=yuv420p" "${X[@]}" "$OUT/view_main.h264"
  "${FF[@]}" -loop 1 -i "$PIC" -t 8 -vf "scale=1280:720,zoompan=z='1+0.0008*on':d=1:s=640x360:fps=15,format=yuv420p" "${X[@]}" "$OUT/view_sub.h264"
fi
echo "Streams written to $OUT:"; ls -1 "$OUT"
