checkout_filename() {
  local output="${1%.*}.${FORMAT}"
  local base_dir="${output%/*}"
  local full_name="${output##*/}"
  local file_name="${full_name%.*}"
  local file_ext="${full_name##*.}"
  
  if [ ! -f "$output" ]; then
    printf "%s" "$output"
    return 0
  fi

  local base_name
  local count
  
  if [[ "$file_name" =~ .*\(([0-9]+)\)$ ]]; then
    base_name="${file_name%(*}"
    count="${BASH_REMATCH[1]}"
    ((count++))
  else
    base_name="$file_name"
    count=1
  fi

  while true; do
    local new_file_name="${base_dir}/${base_name}(${count}).${file_ext}"
    if [ ! -f "$new_file_name" ]; then
      output="$new_file_name"
      break
    fi
    ((count++))
  done

  printf "%s" "$output"
}

main() {
  checkout_filename "$@"
}

main "$@"