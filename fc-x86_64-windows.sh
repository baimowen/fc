#!/usr/bin/env bash
set -eu

# author: baimowen
# date: 2026-07-22T00:56:47+08:00
# dependencies: bash 4.0+, coreutils, ffmpeg, imagemagick/pdfoppm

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

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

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

# checkout_imagemagick() {
#   local imgmgk_path="./convert.exe"
#   local imgmgk_url="https://github.com/ImageMagick/ImageMagick/releases/download/7.1.2-27/ImageMagick-7.1.2-27-portable-Q16-x64.7z"
# }

checkout_ffmpeg() {
  FFMPEG_PATH="./ffmpeg.exe"
  local ffmpeg_url="https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz"
  if [ ! -f "${ffmpeg_path:-./ffmpeg.exe}" ]; then
  # if ! command -v ffmpeg >/dev/null 2>&1; then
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
        "$FFMPEG_PATH" -i "$INPUT_FILE" -c:v libx264 -crf 18 -c:a aac "$output_file"
        # ffmpeg -i "$INPUT_FILE" -c copy "${INPUT_FILE%.*}.$target_type" 2>&1 >"$LOGFILE"  # for format conversion only, no re-encoding
      elif [[ "$source_type" == "quicktime" ]]; then
        "$FFMPEG_PATH" -i "$INPUT_FILE" -c:v libx264 -c:a aac -movflags +faststart "${INPUT_FILE%.*}.$target_type"
      fi
      ;;
    mp3)
      log_info "Convertering format: $INPUT_FILE -> ${INPUT_FILE%.*}.$target_type"
      if [[ "$source_type" == "flac" ]]; then
        "$FFMPEG_PATH" -i "$INPUT_FILE" -c:a libmp3lame -b:a 320k "${INPUT_FILE%.*}.$target_type"
      elif [[ "$source_type" == "mp4" ]]; then
        "$FFMPEG_PATH" -i "$INPUT_FILE" -vn -c:a libmp3lame -b:a 192k "${INPUT_FILE%.*}.$target_type"
      fi
      ;;
    jpg)
      log_info "Convertering format: $INPUT_FILE -> ${INPUT_FILE%.*}.$target_type"
      if [[ "$source_type" =~ png|webp ]]; then
        "$FFMPEG_PATH" -i "$INPUT_FILE" -q:v 2 "${INPUT_FILE%.*}.$target_type"
      # elif [[ "$source_type" == "heic" ]]; then
      #   convert "$INPUT_FILE" -quality 100 "${INPUT_FILE%.*}.$target_type"
      elif [[ "$source_type" == "pdf" ]]; then
        # use imagemagick
        convert -density 300 "$INPUT_FILE" -append -quality 100 "${INPUT_FILE%.*}.$target_type"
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

tip: Windows users, please install MSYS2 or Git Bash and 7zip first
msys2: https://github.com/msys2/msys2-installer/releases/download/2026-06-11/msys2-x86_64-20260611.exe
Git Bash: https://github.com/git-for-windows/git/releases/download/v2.55.0.windows.3/Git-2.55.0.3-64-bit.exe
7zip: https://github.com/ip7z/7zip/releases/download/26.02/7z2602-x64.exe
EOF
}

main() {
  parse_args "$@"
  checkout_ffmpeg
  converter_file
}

main "$@"
