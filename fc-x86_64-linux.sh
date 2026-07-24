#!/usr/bin/env bash
set -eu

# author: baimowen
# date: 2026-07-22T00:56:47+08:00
# dependencies: bash 4.0+, coreutils, ffmpeg, imagemagick/pdfoppm

readonly LOGFILE="/tmp/converter.log"
[ ! -f "$LOGFILE" ] && { rm -f "$LOGFILE"; touch "$LOGFILE"; }

readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[0;33m'
readonly NC='\033[0m' # No Color

declare -A SUPPORT_CONVERTERSIONS=(
  ["mp4:mp4"]=1  # h265:h264
  ["quicktime:mp4"]=1  # mov:mp4
  ["x-msvideo:mp4"]=1  # avi:mp4
  ["x-matroska:mp4"]=1  # mkv:mp4
  ["flac:mp3"]=1
  ["mp4:mp3"]=1
  ["pdf:jpg"]=1
  ["png:jpg"]=1
  ["webp:jpg"]=1
  # ["heic:jpg"]=1
)

log_info() { echo -e "${GREEN}[INFO]${NC} $1" | tee -a "$LOGFILE"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOGFILE"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1" | tee -a "$LOGFILE"; }

parse_args() {
  local args=("$@")
  OPTIND=1
  local has_f_option=false
  FORMAT=""

  while getopts "f:h" opt; do
    case $opt in
      f) FORMAT="$OPTARG"; has_f_option=true;;
      h) show_help; exit 0;;
      :) log_error "Option -$OPTARG requires an argument."; show_help; exit 1;;
      \?) log_error "Invalid option: -$OPTARG"; show_help; exit 1;;
    esac
  done

  shift $((OPTIND-1))
  [[ "$has_f_option" == false ]] && { log_error "Option -f is required."; show_help; exit 1; }
  [ $# -eq 0 ] && { log_error "Input file is required."; show_help; exit 1; }
  INPUT_FILE="$1"
  # [ ! -f "$INPUT_FILE" ] && { log_error "Input file not found."; exit 1; }
  test -f "$INPUT_FILE" || { log_error "Input file not found."; exit 1; }
}

checkout_ffmpeg() {
  local ffmpeg_path="./ffmpeg"
  local ffmpeg_url="https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz"
  # if [ ! -f "${ffmpeg_path:-/bin/ffmpeg}" ]; then
  if ! command -v ffmpeg >/dev/null 2>&1; then
    log_warn "ffmpeg not found at: $ffmpeg_path"
    log_info "downloading ffmpeg from github releases..."
    if curl -fsSL "$ffmpeg_url" | xz -dc | tar -xf -; then
      log_info "ffmpeg downloaded successfully!"
      mv ffmpeg-master-latest-linux64-gpl/bin/ffmpeg "$ffmpeg_path"
      log_info "cleaning up downloaded files"
      rm -rf ffmpeg-master-latest-linux64-gpl*
    else
      log_error "ffmpeg download failed! Please manually download from: $ffmpeg_url"
      exit 1
    fi
  fi
}

check_converter_support() {
  local source_type="$1"
  local target_type="$2"
  local key="${source_type}:${target_type}"

  if [ -n "${SUPPORT_CONVERTERSIONS[$key]}" ]; then
    return 0
  else
    return 1
  fi
}

# check if the filename is duplicate
# /video/input.mp4 -> /video/input(1).mp4
checkout_filename() {
  local output="${1%.*}.${FORMAT}"  # /video/input.mkv -> /video/input.mp4
  local base_dir=$(dirname "$output")  # /video
  local full_name=$(basename "$output")  # input.mp4
  local file_name="${full_name%.*}"  # input
  local file_ext="${full_name##*.}"  # mp4
  
  if [ ! -f "$output" ]; then
    echo "$output"
    return 0
  fi

  local new_file_name

  if [[ "$file_name" =~ .*\(([0-9]+)\)$ ]]; then  # greddy match, inputxxx(1)
    local file_name_without_num="${file_name%(*}"  # inputxxx
    local count="${BASH_REMATCH[1]}"  # the first catpure group, 1
    while true; do
      ((count++))
      new_file_name="${base_dir}/${file_name_without_num}(${count}).${file_ext}"  # inputxxx(2).mp4
      if [ ! -f "$new_file_name" ]; then
        output="$new_file_name"
        break
      fi
    done
  else
    local count=1
    while true; do
      new_file_name="${base_dir}/${file_name}(${count}).${file_ext}"
      if [ ! -f "$new_file_name" ]; then
        output="$new_file_name"
        break
      fi
      ((count++))
    done
  fi

  echo "$output"
}

converter_file() {
  local mime_type=$(file -Lb --mime-type "$INPUT_FILE")
  local source_type=${mime_type##*/}
  local target_type="$FORMAT"
  if ! check_converter_support "$source_type" "$target_type"; then
    log_error "Not supported converter."
    show_help
    exit 1
  fi
  case "$target_type" in
    mp4)
      log_info "Convertering format: $INPUT_FILE -> ${INPUT_FILE%.*}.$target_type"
      if [[ "$source_type" =~ x-matroska|avi|mp4 ]]; then
        local output_file=$(checkout_filename "$INPUT_FILE")
        # ffmpeg -i "$INPUT_FILE" -c:v libx264 -crf 18 -c:a aac "${INPUT_FILE%.*}.${target_type}" 2>&1 | tee -a "$LOGFILE"  # usually used for converting from h265 to h264
        ffmpeg -i "$INPUT_FILE" -c:v libx264 -crf 18 -c:a aac "$output_file" 2>&1 >"$LOGFILE"
        # ffmpeg -i "$INPUT_FILE" -c copy "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"  # for format conversion only, no re-encoding
      elif [[ "$source_type" == "quicktime" ]]; then
        ffmpeg -i "$INPUT_FILE" -c:v libx264 -c:a aac -movflags +faststart "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"  # mov2mp4
      fi
      ;;
    mp3)
      log_info "Convertering format: $INPUT_FILE -> ${INPUT_FILE%.*}.$target_type"
      if [[ "$source_type" == "flac" ]]; then
        ffmpeg -i "$INPUT_FILE" -c:a libmp3lame -b:a 320k "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"  # flac2mp3
      elif [[ "$source_type" == "mp4" ]]; then
        ffmpeg -i "$INPUT_FILE" -vn -c:a libmp3lame -b:a 192k "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"  # mp42mp3
      fi
      ;;
    jpg)
      log_info "Convertering format: $INPUT_FILE -> ${INPUT_FILE%.*}.$target_type"
      if [[ "$source_type" =~ png|webp ]]; then
        ffmpeg -i "$INPUT_FILE" -q:v 2 "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"
      # elif [[ "$source_type" == "heic" ]]; then
      #   convert "$INPUT_FILE" -quality 100 "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"
      elif [[ "$source_type" == "pdf" ]]; then
        # use imagemagick
        convert -density 300 "$INPUT_FILE" -append -quality 100 "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"
      fi
      ;;
    \?)
      log_error "Not support converter."
      show_help
      exit 1
      ;;
  esac
}

show_help() {
  cat <<EOF
Usage: $0 -f FORMAT <input_file>
eg: $0 -f mp4 input.mkv  # converter mkv to mp4
Supported converter:
- mp4 (h265) -> mp4 (h264)
- mkv (h264) -> mp4 (h264)
- mov        -> mp4 (h264)
- avi        -> mp4 (h264)
- flac       -> mp3
- mp4        -> mp3
- pdf        -> jpg
- png        -> jpg
- webp       -> jpg
EOF
# - heic       -> jpg
# 编码：负责将原始的视频/音频数据压缩，以便存储和传输；编码决定了最终的画质/音质和文件大小。
# 文件格式：负责把压缩后的视频流、音频流、字幕、章节信息等打包成一个文件；格式决定了文件的兼容性（哪些播放器能打开）和功能（是否支持多音轨、流媒体播放等）。
}

main() {
  parse_args "$@"
  checkout_ffmpeg
  converter_file
}

main "$@"
