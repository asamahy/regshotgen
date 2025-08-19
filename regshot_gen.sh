#!/usr/bin/env bash
# The script creates a .reg file from a regshot comparison output.
# It reads the input from a file or stdin, processes the entries,
# and outputs a .reg file with the added and modified keys and values.

# Usage: ./regshot_gen.sh [input_file]
# Reads from stdin if no file is given.

export LC_ALL=C
input="${1:-/dev/stdin}"
output="${2:-output_reg}"

# header counts
# keys_added=0
# values_added=0
# values_modified=0
# total_changes=0

# arrays for each section
keys_added_entries=()
values_added_entries=()
values_modified_entries=()

current_section=""

print_header_info() {
    echo
    grep -E '^(Regshot|Comments:|Datetime:|Computer:|Username:)' "$input"
    echo
}

# print simple .reg key entries
print_reg_keys() {
    echo "Windows Registry Editor Version 5.00"
    echo
    for key in "$@"; do
        echo "[$key]"
        echo
    done
}

print_reg_values() {
#   echo "Windows Registry Editor Version 5.00"
#   echo

  local parent_keys=()
  local parent_entries=()

  for entry in "$@"; do
    entry="${entry//$'\r'/}"
    entry="${entry#"${entry%%[![:space:]]*}"}"
    entry="${entry%"${entry##*[![:space:]]}"}"

    # split on first colon
    if [[ $entry =~ ^([^:]+):[[:space:]]*(.*)$ ]]; then
      path_prop="${BASH_REMATCH[1]}"
      raw_val="${BASH_REMATCH[2]}"
    else
      continue
    fi

    # expand shortcuts
    path_prop="${path_prop/#HKLM\\/HKEY_LOCAL_MACHINE\\}"
    path_prop="${path_prop/#HKCU\\/HKEY_CURRENT_USER\\}"
    path_prop="${path_prop/#HKCR\\/HKEY_CLASSES_ROOT\\}"
    path_prop="${path_prop/#HKU\\/HKEY_USERS\\}"
    path_prop="${path_prop/#HKCC\\/HKEY_CURRENT_CONFIG\\}"

    # derive parent and prop
    parent="${path_prop%\\*}"
    prop="${path_prop##*\\}"

    # format value
    if [[ $raw_val =~ ^\"(.*)\"$ ]]; then
      val="${BASH_REMATCH[1]//\\/\\\\}"
      formatted=$(printf '"%s"="%s"' "$prop" "$val")
    else
      hex="${raw_val#0x}"
      formatted=$(printf '"%s"=dword:%08s' "$prop" "$hex")
    fi

    # reset idx for this entry
    idx=
    for i in "${!parent_keys[@]}"; do
      if [[ "${parent_keys[i]}" == "$parent" ]]; then
        idx=$i
        break
      fi
    done

    if [[ -z $idx ]]; then
      parent_keys+=("$parent")
      parent_entries+=("$formatted")
    else
      parent_entries[$idx]="${parent_entries[$idx]}"$'\n'"$formatted"
    fi
  done

  for i in "${!parent_keys[@]}"; do
    echo
    echo "[${parent_keys[i]}]"
    printf '%s\n' "${parent_entries[i]}"
  done
  echo
}


while IFS= read -r line; do
  # strip CR
  line="${line//$'\r'/}"

  # detect section headers
  if [[ $line =~ ^Keys\ added:([0-9]+) ]]; then
    # keys_added="${BASH_REMATCH[1]}"
    current_section="keys"; continue
  elif [[ $line =~ ^Values\ added:([0-9]+) ]]; then
    # values_added="${BASH_REMATCH[1]}"
    current_section="values"; continue
  elif [[ $line =~ ^Values\ modified:([0-9]+) ]]; then
    # values_modified="${BASH_REMATCH[1]}"
    current_section="modified"; continue
  elif [[ $line =~ ^Total\ changes:([0-9]+) ]]; then
    # total_changes="${BASH_REMATCH[1]}"
    current_section=""; continue
  fi

  # expand root‑key shortcuts
  processed="${line/#HKLM\\/HKEY_LOCAL_MACHINE\\}"
  processed="${processed/#HKCU\\/HKEY_CURRENT_USER\\}"
  processed="${processed/#HKCR\\/HKEY_CLASSES_ROOT\\}"
  processed="${processed/#HKU\\/HKEY_USERS\\}"
  processed="${processed/#HKCC\\/HKEY_CURRENT_CONFIG\\}"
  processed="${processed#"${processed%%[![:space:]]*}"}"
  processed="${processed%"${processed##*[![:space:]]}"}"

  # collect entries
  if [[ -n $current_section && $processed == HKEY_* ]]; then
    case "$current_section" in
      keys)     keys_added_entries+=("$processed") ;;
      values)   values_added_entries+=("$processed") ;;
      modified) values_modified_entries+=("$processed") ;;
    esac
  fi
done < "$input"

print_header_info

print_reg_keys "${keys_added_entries[@]}" > "$output".reg
print_reg_values "${values_added_entries[@]}" >> "$output".reg
