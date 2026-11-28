#!/bin/bash
# split_md.sh <mp3> <tracklist> <outdir> <cuename>
# One 44.1 kHz 16-bit stereo WAV a track (Track02.wav on; Track01.bin = 150 blank data sectors, as a CD's track 1)
# and a .cue that MD+ (krikzz's mdp.sv, ares's model) and a CD burner both take. The tracklist: "mm:ss name" lines,
# each a track's start; the last runs to the file's end. Needs ffmpeg / ffprobe. The output is the owner's music:
# it stays in the work folder (music/mdplus), never in a repository.
# The tracklist's lines go to a scratch file outside <outdir> (the owner's folder does not allow deleting); it is left
# behind in $TMPDIR (or $HOME) for the shell's owner to clear.
set -e
mp3="$1"; tl="$2"; out="$3"; cue="$4"
mkdir -p "$out"
tmp="${TMPDIR:-$HOME}/.split_md_tl"
total=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$mp3")
tr -d '\r' < "$tl" | grep -E '^[0-9]+:[0-9]+' > "$tmp"
n=$(wc -l < "$tmp")
head -c $((2352*150)) /dev/zero > "$out/Track01.bin"
{ echo 'FILE "Track01.bin" BINARY'; echo '  TRACK 01 MODE1/2352'; echo '    INDEX 01 00:00:00'; } > "$out/$cue"
: > "$out/tracks.txt"
i=0
while IFS= read -r line; do
  i=$((i+1)); t=${line%% *}; name=${line#* }
  s=$(( 10#${t%%:*} * 60 + 10#${t##*:} ))
  if [ $i -lt $n ]; then nt=$(sed -n "$((i+1))p" "$tmp" | cut -d' ' -f1); e=$(( 10#${nt%%:*} * 60 + 10#${nt##*:} )); else e=$total; fi
  tn=$(printf '%02d' $((i+1)))
  ffmpeg -v error -y -ss $s -to $e -i "$mp3" -ar 44100 -ac 2 -c:a pcm_s16le "$out/Track$tn.wav" < /dev/null
  { echo "FILE \"Track$tn.wav\" WAVE"; echo "  TRACK $tn AUDIO"; [ $i = 1 ] && echo '    PREGAP 00:02:00'; echo '    INDEX 01 00:00:00'; } >> "$out/$cue"
  d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/Track$tn.wav")
  printf 'track %s  %s-%s  %7.2f s  %s\n' $tn "$t" "$( [ $i -lt $n ] && echo $nt || echo end)" "$d" "$name" >> "$out/tracks.txt"
done < "$tmp"
cat "$out/tracks.txt"
