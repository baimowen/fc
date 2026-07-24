#!/usr/bin/env bash
set -eu

# /video/input.mp4 -> /video/input(1).mp4
checkout_filename() {
  local output
  local base_dir=$(dirname "$1")  # /video
  local full_name=$(basename "$1")  # input.mp4
  local file_name="${full_name%.*}"  # input
  local file_ext="${full_name##*.}"  # mp4
  
  if [ ! -f "$1" ]; then
    output="$1"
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

main() {
  INPUT_FILE="$1"
  OUTPUT_FILE=$(checkout_filename "$INPUT_FILE")
  echo "$OUTPUT_FILE"
}

main "$@"