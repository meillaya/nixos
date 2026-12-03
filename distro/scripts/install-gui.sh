# Graphical installer for the live medium.
#
# The script asks which host this is and whether to encrypt the disk, shows the
# eligible disks, asks for the login password and (when encrypting) the LUKS
# passphrase, then runs nixos-install-tui with the same eligibility and label
# checks the console installer uses. Presentation lives here; disk handling
# stays in install.py.

set -euo pipefail

# The live session runs as a normal user. Resolve the NixOS sudo wrapper and
# the system tools before the store PATH that writeShellApplication provides.
PATH="/run/wrappers/bin:/run/current-system/sw/bin:$PATH"

installer=${NIXOS_INSTALLER:?NIXOS_INSTALLER is not set}
live_user=${NIXOS_LIVE_USER:?NIXOS_LIVE_USER is not set}
distro_name=${NIXOS_DISTRO_NAME:?NIXOS_DISTRO_NAME is not set}

password_file=$(mktemp)
luks_file=$(mktemp)
log_file=$(mktemp)
chmod 600 "$password_file" "$luks_file" "$log_file"
trap 'rm -f "$password_file" "$luks_file" "$log_file"' EXIT

# Which host is this? The medium carries one prebuilt system per host, so this
# is a choice of identity, not of package set.
if ! hosts_json=$("$installer" --list-hosts 2>"$log_file"); then
  zenity --error \
    --title="Cannot list hosts" \
    --text="The installer could not list the installed hosts. Run 'sudo nixos-install-tui' in a terminal to use the console flow." \
    --width=500
  exit 1
fi

mapfile -t host_rows < <(
  jq -r '.[] | [.name, ((.description // "") | gsub("\\|"; "/"))] | @tsv' <<<"$hosts_json" \
    | tr '\t' '|'
)
host=$(zenity --list \
  --title="Which host is this?" \
  --text="Choose the host this machine is. The installed system is the real workstation profile of that host." \
  --column="Host" \
  --column="Description" \
  --print-column=1 \
  --width=700 \
  --height=320 \
  "${host_rows[@]}") || exit 0
[ -n "$host" ] || exit 0

if zenity --question \
  --title="Encrypt the disk?" \
  --text="Encrypt the root partition with LUKS2? The ESP stays unencrypted so the firmware can boot it.\n\nWithout encryption the disk is readable by anyone who takes it." \
  --ok-label="Encrypt (LUKS2)" \
  --cancel-label="No encryption" \
  --width=500; then
  encrypt_flag=--encrypt
  encrypted=1
else
  encrypt_flag=--no-encrypt
  encrypted=0
fi

# Ask the installer for the eligible disks. The list excludes read-only disks,
# the live medium, disks below 16 GiB, and USB transports.
if ! disks_json=$("$installer" --list-disks 2>>"$log_file"); then
  zenity --error \
    --title="Cannot list disks" \
    --text="The installer could not list the disks. Run 'sudo nixos-install-tui' in a terminal to use the console flow." \
    --width=500
  exit 1
fi

disk_count=$(jq 'length' <<<"$disks_json")
if [ "$disk_count" -eq 0 ]; then
  zenity --error \
    --title="No target disk" \
    --text="No whole disk meets the installer requirements: UEFI boot, at least 16 GiB, internal, and not the live medium." \
    --width=500
  exit 1
fi

# One disk needs no selection dialog. Several disks use one list so the model
# and size stay visible while the operator chooses.
if [ "$disk_count" -eq 1 ]; then
  disk=$(jq -r '.[0].name' <<<"$disks_json")
  size=$(jq -r '.[0].size_human' <<<"$disks_json")
  model=$(jq -r '.[0].model // "unknown"' <<<"$disks_json")
else
  mapfile -t rows < <(
    jq -r '.[] | [.name, .size_human, ((.model // "unknown") | gsub("\\|"; "/")), (.tran // "")] | @tsv' <<<"$disks_json" \
      | tr '\t' '|'
  )
  selection=$(zenity --list \
    --title="Select the target disk" \
    --text="Choose the disk to erase and install ${distro_name} on." \
    --column="Disk" \
    --column="Size" \
    --column="Model" \
    --column="Transport" \
    --print-column=1 \
    --width=800 \
    --height=400 \
    "${rows[@]}") || exit 0
  disk=$selection
  size=$(jq -r --arg disk "$disk" '.[] | select(.name == $disk) | .size_human' <<<"$disks_json")
  model=$(jq -r --arg disk "$disk" '.[] | select(.name == $disk) | .model // "unknown"' <<<"$disks_json")
fi

# Confirm the erase with the exact device, size, and model.
if [ "$encrypted" -eq 1 ]; then
  encryption_text="The root partition will be encrypted (LUKS2); the ESP stays unencrypted."
else
  encryption_text="The root partition will not be encrypted."
fi
text=$(printf 'Install %s (%s) on %s (%s, %s)?\n\nEverything on this disk will be erased.\n%s\n\nUSB disks and the live medium are not eligible.' \
  "$distro_name" "$host" "$disk" "$size" "$model" "$encryption_text")
zenity --question \
  --title="Erase disk?" \
  --text="$text" \
  --ok-label="Erase and install" \
  --cancel-label="Cancel" \
  --width=500 || exit 0

# Collect the password before the first disk write. A newline separator keeps
# passwords that contain a pipe intact.
while true; do
  form=$(zenity --forms \
    --title="Set the login password" \
    --text="Password for ${live_user}" \
    --add-password="Password" \
    --add-password="Repeat password" \
    --separator=$'\n') || exit 0
  mapfile -t fields <<<"$form"
  password=${fields[0]:-}
  repeat=${fields[1]:-}

  if [ -z "$password" ]; then
    zenity --error --title="Password required" --text="The password must not be empty." --width=400
    continue
  fi
  if [ "$password" != "$repeat" ]; then
    zenity --error --title="Passwords differ" --text="The two passwords do not match." --width=400
    continue
  fi
  break
done

printf '%s\n' "$password" > "$password_file"
unset password repeat

luks_args=()
if [ "$encrypted" -eq 1 ]; then
  while true; do
    form=$(zenity --forms \
      --title="Set the LUKS passphrase" \
      --text="This passphrase opens the disk at every boot. It is the only way in." \
      --add-password="Passphrase" \
      --add-password="Repeat passphrase" \
      --separator=$'\n') || exit 0
    mapfile -t fields <<<"$form"
    passphrase=${fields[0]:-}
    repeat=${fields[1]:-}

    if [ -z "$passphrase" ]; then
      zenity --error --title="Passphrase required" --text="The passphrase must not be empty." --width=400
      continue
    fi
    if [ "$passphrase" != "$repeat" ]; then
      zenity --error --title="Passphrases differ" --text="The two passphrases do not match." --width=400
      continue
    fi
    break
  done
  printf '%s' "$passphrase" > "$luks_file"
  unset passphrase repeat
  luks_args=(--luks-password-file "$luks_file")
fi

if [ "$encrypted" -eq 1 ]; then
  progress_text="Partitioning and encrypting, copying the prebuilt system, and setting the password."
else
  progress_text="Partitioning, copying the prebuilt system, and setting the password."
fi

# Run the console installer and keep a progress dialog alive until it exits.
# The installer writes the disk, the closure, and the password. The redirect
# belongs to this user shell, so the log stays readable by the dialog.
# shellcheck disable=SC2024
sudo -n "$installer" \
  --disk "$disk" \
  --host "$host" \
  "$encrypt_flag" \
  --yes \
  --non-interactive \
  --password-file "$password_file" \
  "${luks_args[@]}" >"$log_file" 2>&1 &
installer_pid=$!

( while kill -0 "$installer_pid" 2>/dev/null; do printf '#\n'; sleep 1; done ) \
  | zenity --progress \
    --pulsate \
    --no-cancel \
    --auto-close \
    --title="Installing ${distro_name}" \
    --text="$progress_text" \
    --width=500 || true

if wait "$installer_pid"; then
  status=0
else
  status=$?
fi

if [ "$status" -ne 0 ]; then
  zenity --text-info \
    --title="Install failed" \
    --filename="$log_file" \
    --width=900 \
    --height=600
  exit 1
fi

if zenity --question \
  --title="Install complete" \
  --text="Remove the USB drive, then reboot into the installed system." \
  --ok-label="Reboot now" \
  --cancel-label="Close" \
  --width=500; then
  sudo -n systemctl reboot
fi
